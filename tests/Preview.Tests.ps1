#requires -Version 7.4
# 使用獨立 PowerShell 處理互動確認。測試副本不啟用真正的 ADB、PnP 或序列埠。
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (!$IsWindows) { 'SKIP Windows phone CLI'; return }
$base = Split-Path $PSScriptRoot -Parent
. (Join-Path $base 'src/Console.ps1')
. (Join-Path $base 'src/Policy.ps1')
$root = Join-Path $base ('work/tests/pair-' + [guid]::NewGuid().ToString('N'))
$src = Join-Path $root 'src'
$entry = Join-Path $root 'TWSamsung_5GSA.ps1'
$backup = Join-Path $root 'backups'
$null = New-Item -ItemType Directory -Path $src
Copy-Item -LiteralPath (Join-Path $base 'TWSamsung_5GSA.ps1') -Destination $entry
foreach ($file in 'Console.ps1','Policy.ps1','PolicyRoutes.ps1','PolicyXml.cs','SamsungPolicyPort.cs','Adb.ps1','Device.ps1','Registration.ps1','Report.ps1') {
    Copy-Item -LiteralPath (Join-Path $base "src/$file") -Destination $src
}
$mock = @'
function Resolve-TwAdb($Adb,$Serial) {
    [pscustomobject]@{ Serial=($Serial ? $Serial : 'test-device') }
}
# 僅替換 ADB 輸入，讓預覽、每次寫入與最終驗證都走正式的卡槽與註冊核對。
function Read-TwAdb($Device,[string[]]$Arguments) {
    $simState = $env:TWSA_TEST_SIM ?? 'LOADED,ABSENT'
    $plmn = $env:TWSA_TEST_PLMN ?? '46692,'
    $slot = [int]($simState -ceq 'ABSENT,LOADED')
    $subId = $env:TWSA_TEST_SUB_ID ?? '739152'
    if ($Arguments[0] -eq 'getprop') {
        $props = @{
            'ro.product.model'='SM-S9990'; 'ro.build.PDA'='S9990ZHS1TEST'; 'gsm.version.baseband'=($env:TWSA_TEST_CP ?? 'S9990ZCS1TEST')
            'ro.build.version.release'='17'; 'ro.build.version.oneui'='90000'; 'ro.product.manufacturer'='samsung'
            'ro.hardware'='qcom'; 'ro.soc.manufacturer'='Qualcomm'; 'ro.boot.sales_code'='BRI'
            'sys.usb.state'='acm,diag,adb'; 'ro.boot.warranty_bit'='0'; 'ro.boot.flash.locked'='1'
            'ro.boot.verifiedbootstate'='green'; 'gsm.network.type'='LTE'; 'gsm.sim.state'=$simState
            'gsm.sim.operator.numeric'=$plmn; 'gsm.operator.numeric'=$plmn
        }
        return $props[$Arguments[1]]
    }
    switch ($Arguments -join ' ') {
        'id -u' { '2000' }
        'cat /proc/sys/kernel/random/boot_id' { '00000000-0000-4000-8000-000000000000' }
        'dumpsys isub' {
            $mnc = $env:TWSA_TEST_MNC ?? ($plmn -split ',')[$slot].Substring(3)
            "defaultDataSubId=$subId"
            "{id=$subId simSlotIndex=$slot mcc=466 mnc=$mnc name=PRIVATE_FIXTURE areUiccApplicationsEnabled=1}"
        }
        'dumpsys telephony.registry' {
            $reg = $env:TWSA_TEST_REG ?? 'HOME'
            "mActiveDataSubId=$subId"
            "Phone Id=$slot"
            "mServiceState=domain=PS transportType=WWAN registrationState=$reg accessNetworkTechnology=LTE"
            'mCallState=0'
        }
        default { throw 'Unexpected simulated query' }
    }
}
# 一般情境由 MI_02 直接讀取。指定 MI_03 的模擬埠時，MI_02 只允許第一次唯讀交握。
$script:testMI03 = $env:TWSA_TEST_MI03
$script:testMI02 = if ($script:testMI03 -eq 'COM91') { 'COM92' } else { $env:TWSA_TEST_MI02 ?? 'COM91' }
$script:testOpens = 0
function Resolve-TwPort($Serial,$Port,$Interface='MI_02') {
    $com = switch ($Interface) {
        'MI_02' { $script:testMI02 }
        'MI_03' { $script:testMI03 }
        default { throw 'Unexpected diagnostic interface' }
    }
    if ($Serial -cnotin 'test-device','test-device-2' -or !$com -or ($Port -and $Port -cne $com)) { throw 'Unexpected port pairing' }
    return $com
}
function Open-TwPort([string]$Name,[bool]$Writable) {
    $script:testOpens++
    if ($script:testOpens -eq 1) {
        if ($Writable -or $Name -cne $script:testMI02) { throw 'Expected initial read-only MI_02 probe' }
        if ($script:testMI03) { throw [InvalidOperationException]::new('Device rejected Hello (0x13).') }
    }
    if ($script:testMI03) {
        if ($Name -cne $script:testMI03 -or ($script:testOpens -eq 2 -and $Writable)) { throw 'Expected MI_03 after refusal' }
    } elseif ($Name -cne $script:testMI02) { throw 'Unexpected port change' }
    $port = [pscustomobject]@{ Source=$PSScriptRoot; Writable=$Writable }
    $port | Add-Member ScriptMethod Dispose {}
    $port | Add-Member ScriptMethod Read {
        param($leaf)
        if ($leaf -cnotin 'carrier_policy.xml','policies.xml') { throw 'Unexpected path' }
        return ,([IO.File]::ReadAllBytes((Join-Path $this.Source $leaf)))
    }
    $port | Add-Member ScriptMethod ReadOptional {
        param($leaf)
        if ($leaf -in 'carrier_policy.xml','policies.xml') { return ,($this.Read($leaf)) }
        return $null
    }
    $port | Add-Member ScriptMethod ReplaceXml {
        param($leaf,$original,$new,$kind,$restore)
        if (!$this.Writable -or $kind -cne 'B' -or ![Linq.Enumerable]::SequenceEqual[byte]($original,$this.Read($leaf))) {
            throw 'Mock write check'
        }
        $value = [TwSa.PolicyXml]::Value($leaf,$new,$kind)
        if ($restore -ne ($value -cin 'none','true')) { throw 'Wrong XML write direction' }
        if ($env:TWSA_TEST_FAULT -eq 'private-path') {
            throw [IO.IOException]::new("Mock I/O failure at 'C:\Users\PRIVATE_ACCOUNT\My Files\$leaf'")
        }
        [IO.File]::WriteAllBytes((Join-Path $this.Source $leaf),$new)
    }
    $port | Add-Member ScriptMethod Replace {
        param($leaf,$original,$new)
        $this.ReplaceXml($leaf,$original,$new,'B',$false)
    }
    $port
}
# 全形字元不經主控台編碼傳入，避免測試結果受字碼頁影響。
if ($env:TWSA_TEST_ANSWER) { function Read-Host { $env:TWSA_TEST_ANSWER } }
'@
Add-Content -LiteralPath (Join-Path $src 'Device.ps1') -Value ([Environment]::NewLine + $mock)

function Invoke-PreviewCase([string[]]$Options,[string]$Answer='N',[switch]$Reject,[string]$MI03) {
    $previousPort = $env:TWSA_TEST_MI03
    try {
        $env:TWSA_TEST_MI03 = $MI03
        $messages = $Answer | & pwsh -NoProfile -File $entry -Adb 'test-no-adb.exe' @Options 2>&1
    } finally { $env:TWSA_TEST_MI03 = $previousPort }
    $out = ($messages | Out-String) -replace '\x1b\[[0-9;]*m',''
    if ($out -match 'test-device|PRIVATE_FIXTURE|\b73915[23]\b') { throw 'Device or subscription data in CLI output' }
    if ($out -match 'PRIVATE_ACCOUNT|\b[A-Z]:[\\/]|work[\\/]tests[\\/]pair-' -or $out.Contains($root)) {
        throw 'Private or absolute path in CLI output'
    }
    if (($LASTEXITCODE -ne 0) -ne [bool]$Reject) { throw "Unexpected exit code $LASTEXITCODE for $($Options[1]) $out" }
    return $out
}
function Assert-MenuPreview([string]$Expected) {
    $token = [guid]::NewGuid().ToString('N')
    $path = Get-TwMenuPreviewPath $token
    try {
        $out = Invoke-PreviewCase @('-Action','Apply','-Serial','test-device','-MenuPreview',$token,'-WhatIf')
        $state = [IO.File]::ReadAllText($path)
        if (($Expected -cne 'Ready' -and $state -cne $Expected) -or $out.Contains($token) -or $out -match '-PreviewId|-MenuReadyId') {
            throw 'Unexpected status file or command line hints in the menu'
        }
        if ($Expected -eq 'Unchanged') {
            if ($out -notmatch '已符合目標狀態' -or $out -match '本次預覽碼') { throw 'Unexpected no-op preview' }
        } elseif ($Expected -eq 'Ready') {
            if ($state -cnotmatch '\AReady:([A-F0-9]{16})\z') { throw 'Missing bound menu preview' }
            $binding = $Matches[1]
            if ($out.Contains($binding) -or $out -notmatch '本次無需預覽碼' -or $out -match '本次預覽碼') {
                throw 'Unexpected known preview'
            }
            return $binding
        } else {
            $code = $Expected.Substring(5)
            if (!$out.TrimEnd().EndsWith($code) -or [regex]::Matches($out,$code).Count -ne 1) {
                throw 'The menu must show exactly one code at the end'
            }
        }
    } finally {
        if ([IO.File]::Exists($path)) { Remove-Item -LiteralPath $path }
    }
}
function Get-Preview([string[]]$Options,[string]$MI03) {
    $out = Invoke-PreviewCase ($Options + '-WhatIf') -MI03 $MI03
    if ($out -cnotmatch '-PreviewId ([A-F0-9]{16})' -or
        ('SA' -notin $Options -and $out -notmatch 'refresh_on_sim_change') -or
        ('Refresh' -notin $Options -and $out -notmatch 'rf_bands_no_SA_roam')) {
        throw "No preview $out"
    }
    $code = [regex]::Match($out,'-PreviewId ([A-F0-9]{16})').Groups[1].Value
    $parts = $out -split '【預覽完成】',2
    if ($parts.Count -ne 2 -or $parts[0] -notmatch '(Apply|RestoreBackup|Restore) / (Both|SA|Refresh)' -or
        $parts[1] -notmatch 'SM-S9990' -or $parts[1] -cnotmatch "(?m)^[^\S\r\n]*$code[^\S\r\n]*\r?$") {
        throw "Expected the matching 16-digit code on its own line after WhatIf $out"
    }
    $summary = $parts[1]
    $current = Read-TwFolder $src -PairOnly
    if ('SA' -in $Options -and $summary -notmatch "換卡刷新.*$(Get-TwRefreshSummary $current).*不變") {
        throw "Missing unchanged refresh value $summary"
    }
    if ('Refresh' -in $Options -and $summary -notmatch "SA.*$((Get-TwPolicyRoute $current).SaBase).*不變") {
        throw "Missing unchanged SA value $summary"
    }
    if ('Apply' -in $Options -and 'SA' -notin $Options -and 'Refresh' -notin $Options -and
        ($summary -notmatch 'SA.*none\s*→\s*hardware' -or $summary -notmatch '換卡刷新.*true\s*→\s*false')) {
        throw "Missing changes in preview summary $summary"
    }
    $code
}
function Assert-SavedSettings($Path,$Files,$SimPlmn='466-92') {
    Assert-TwEqual $Files (Read-TwFolder $Path -PairOnly) -AllowMissing
    $json = Get-Content -LiteralPath (Join-Path $Path 'backup.json') -Raw
    $info = $json | ConvertFrom-Json -AsHashtable
    $allowed = 'Version','CreatedUtc','Model','AP','CP','Kind','SA','Refresh','SHA256'
    if ($json -match 'test-device|PRIVATE_FIXTURE|\b73915[23]\b|00000000-0000-4000-8000-000000000000' -or
        (Compare-Object $allowed @($info.Keys)) -or (Compare-Object $TwTargets @($info.SHA256.Keys))) {
        throw 'Unexpected fields or identifying data in backup metadata'
    }
    $route = Get-TwPolicyRoute $Files $SimPlmn
    if ($info.Version -ne 1 -or !$info.CreatedUtc -or $info.Model -cne 'SM-S9990' -or
        $info.AP -cne 'S9990ZHS1TEST' -or $info.CP -cne 'S9990ZCS1TEST' -or $info.Kind -cne $route.Kind -or
        $info.SA -cne $route.SaBase -or $info.Refresh -cne (Get-TwRefreshSummary $Files)) {
        throw 'Backup metadata does not match the device or saved settings'
    }
    foreach ($file in $TwTargets) {
        if ($info.SHA256[$file] -cne (Get-TwHash $Files[$file])) { throw "Unexpected $file hash in backup metadata" }
    }
}

$carrier = @'
<policy><initial><rf_band_list name="rf_bands_no_SA_roam">
    <nr5g_sa_bands base="none" />
    <nr5g_nsa_bands base="hardware" />
</rf_band_list></initial>
<select><case><true/><then><rf_bands list="rf_bands_no_SA_roam"/><rat_capability base="hardware"/></then></case></select></policy>
'@
$carrier = $carrier.Replace([Environment]::NewLine,[string][char]10)
$loader = '<policy_list><policy file="/policyman/carrier_policy.xml" execute_for="subs" load_for="subs" refresh_on_sim_change="true" /></policy_list>'
$loaderPath = Join-Path $src 'policies.xml'
[IO.File]::WriteAllText($loaderPath,$loader)
[IO.File]::WriteAllText((Join-Path $src 'carrier_policy.xml'),$carrier)
$before = Read-TwFolder $src -PairOnly
$check = Invoke-PreviewCase @('-Action','Check')
if ($check -notmatch '即時註冊.*PS/WWAN HOME / LTE' -or $check -notmatch '受限（B 類' -or
    $check -notmatch '新 XML 組合.*預覽碼' -or $check -match '已註冊 5G SA|離線模式|test-device') {
    throw "Unexpected simulated stock report $check"
}
$expected = (Get-TwPlan $before Apply).After

# 其他電信商與卡槽 2 可以預覽並顯示提醒。雙卡，或 SIM 另有專屬分支時停止。
$carrierPath = Join-Path $src 'carrier_policy.xml'
try {
    $env:TWSA_TEST_PLMN = '46697,'
    $out = Invoke-PreviewCase @('-Action','Apply','-WhatIf')
    if ($out -notmatch '466-97.*尚未驗證' -or $out -match '卡槽 2') { throw "Other carrier preview $out" }
    $env:TWSA_TEST_MNC = '92'
    $out = Invoke-PreviewCase @('-Action','Apply','-WhatIf') -Reject
    if ($out -notmatch '不一致' -or $out -match '已配對診斷埠|-PreviewId') { throw "SIM mismatch $out" }
    Remove-Item Env:TWSA_TEST_MNC

    # 同一張 466-97 SIM 分別落在專屬 C 類與共用 B 類，核對命令列與真正輸出的清單。
    $ownBranch = '<case><imsi_plmn_in list="own"/><then><rf_bands base="hardware"/><rat_capability base="hardware"/></then></case>'
    foreach ($exception in '466-97','466-92') {
        $state,$value,$label = if ($exception -eq '466-97') { 'Allowed','hardware','已允許 SA（C 類' } else { 'Parsed','none','受限（B 類' }
        $split = $carrier.Replace('<initial>',"<initial><plmn_list name=""own"">$exception</plmn_list>").Replace('<select>',"<select>$ownBranch")
        [IO.File]::WriteAllText($carrierPath,$split)
        $dir = Join-Path $root "backup-$exception"
        $table = "carrier_policy\.xml\s+$state\s+$value\b"
        $check = Invoke-PreviewCase @('-Action','Check')
        $backupPort = if ($exception -eq '466-97') { 'COM92' } else { '' }
        $saved = Invoke-PreviewCase @('-Action','Backup','-BackupRoot',$dir) -MI03 $backupPort
        if ($backupPort -and $saved -notmatch 'COM92.*MI_03') { throw 'Unexpected backup interface' }
        foreach ($report in $check,$saved) {
            if ($report -notmatch '模擬台灣大哥大 SIM（466-97）' -or $report -notmatch $label -or
                $report -notmatch $table -or $report -notmatch '不同.*無法啟用') { throw "Wrong SIM report $report" }
        }
        $csv = Get-ChildItem -LiteralPath $dir -Filter SHA256.csv -Recurse -File
        $row = Import-Csv -LiteralPath $csv.FullName | Where-Object File -ceq 'carrier_policy.xml'
        if ($row.State -cne $state -or $row.Value -cne $value -or
            (Get-Content -LiteralPath $csv.FullName -Raw) -match 'test-device|PRIVATE_FIXTURE|\b739152\b') { throw 'Wrong SIM manifest' }
        Assert-SavedSettings $csv.DirectoryName (Read-TwFolder $src -PairOnly) '466-97'
        $out = Invoke-PreviewCase @('-Action','Apply','-WhatIf') -Reject
        if ($out -notmatch $table -or $out -notmatch '466-97.*不同' -or $out -match '-PreviewId') { throw "Carrier branch mismatch $out" }
    }
    [IO.File]::WriteAllText($carrierPath,$carrier)
    $env:TWSA_TEST_SIM = 'ABSENT,LOADED'; $env:TWSA_TEST_PLMN = ',46692'
    $out = Invoke-PreviewCase @('-Action','Apply','-WhatIf')
    if ($out -notmatch '卡槽 2' -or $out -match '466-92.*尚未驗證|無法判讀|訂閱資料不完整') { throw "Second slot preview $out" }
    $env:TWSA_TEST_REG = 'DENIED'
    $out = Invoke-PreviewCase @('-Action','Apply','-WhatIf') -Reject
    if ($out -notmatch 'SIM 2.*DENIED' -or $out -match '已配對診斷埠|-PreviewId') { throw "Denied registration $out" }
    $env:TWSA_TEST_REG = 'UNKNOWN'
    $out = Invoke-PreviewCase @('-Action','Apply','-WhatIf')
    if ($out -notmatch '無法判讀.*SIM 2.*PS/WWAN' -or $out -notmatch '-PreviewId [A-F0-9]{16}') { throw "Unknown registration $out" }
    Remove-Item Env:TWSA_TEST_REG
    $env:TWSA_TEST_SIM = 'LOADED,LOADED'; $env:TWSA_TEST_PLMN = '46692,46697'
    if ((Invoke-PreviewCase @('-Action','Apply','-WhatIf') -Reject) -notmatch '單卡') { throw 'Dual SIM not rejected' }
} finally {
    [IO.File]::WriteAllText($carrierPath,$carrier)
    Remove-Item Env:TWSA_TEST_SIM,Env:TWSA_TEST_PLMN,Env:TWSA_TEST_MNC,Env:TWSA_TEST_REG -ErrorAction SilentlyContinue
}
'PASS simulated SIM identity, registration, carrier-specific check, backup and preview.'
$apply = @('-Action','Apply')
$id = Get-Preview $apply
Assert-MenuPreview "Code:$id"
$confirmed = $apply + @('-PreviewId',$id,'-Confirm:$false')
try {
    $env:TWSA_TEST_SUB_ID = '739153'
    $out = Invoke-PreviewCase $confirmed -Reject
    if ($out -notmatch '請重新預覽') { throw 'Changed subscription should invalidate the preview' }
} finally { Remove-Item Env:TWSA_TEST_SUB_ID }
$null = Invoke-PreviewCase ($apply + '-Confirm:$false') 'Y' -Reject
$null = Invoke-PreviewCase ($confirmed + @('-Scope','SA')) -Reject
[IO.File]::WriteAllText($loaderPath,"<!-- drift -->$loader")
$null = Invoke-PreviewCase $confirmed -Reject
[IO.File]::WriteAllText($loaderPath,$loader)
$null = Invoke-PreviewCase $confirmed 'N'
$null = Invoke-PreviewCase $confirmed ''

# 相同 COM 改配另一介面、相同介面改配另一 COM，都必須使原本的預覽碼失效。
$out = Invoke-PreviewCase $confirmed 'Y' -MI03 COM91 -Reject
if ($out -notmatch '請重新預覽') { throw 'Reusing COM91 on MI_03 should invalidate the MI_02 preview' }
$id03 = Get-Preview $apply -MI03 COM92
$confirm03 = $apply + @('-PreviewId',$id03,'-Confirm:$false')
$out = Invoke-PreviewCase $confirm03 'Y' -MI03 COM94 -Reject
if ($out -notmatch '請重新預覽') { throw 'Moving MI_03 to COM94 should invalidate the COM92 preview' }
if (Test-Path -LiteralPath $backup) { throw 'Preview, cancellation or stale ID created backups' }
Assert-TwEqual $before (Read-TwFolder $src -PairOnly) -AllowMissing
$success = Invoke-PreviewCase $confirm03 'Y' -MI03 COM92
Assert-MenuPreview 'Unchanged'
$check = Invoke-PreviewCase @('-Action','Check') -MI03 COM92
if ($check -notmatch 'COM92.*MI_03') { throw "Missing selected MI_03 port in Check output $check" }
if ($check -notmatch '即時註冊.*PS/WWAN HOME / LTE' -or $check -notmatch '已允許 SA（B 類' -or
    $check -notmatch '兩項均已符合啟用設定' -or $check -match '已註冊 5G SA|預覽碼') {
    throw "Unexpected simulated changed report $check"
}
Assert-TwEqual $expected (Read-TwFolder $src -PairOnly) -AllowMissing
$session = @(Get-ChildItem -LiteralPath $backup -Directory)
if ($session.Count -ne 1) { throw 'Expected one confirmed run' }
if (!$success.Contains("backups\$($session[0].Name)") -or $success -notmatch '檔案已驗證') {
    throw "Missing relative backup path or verification result $success"
}
$original = Join-Path $session[0].FullName 'before'
$applied = Join-Path $session[0].FullName 'after'
Assert-SavedSettings $original $before
$manifest = @(Import-Csv -LiteralPath (Join-Path $original 'SHA256.csv'))
if ($manifest.Count -ne 2 -or ($manifest.File -join ',') -cne ($TwTargets -join ',')) { throw 'Unexpected backup manifest' }
Assert-SavedSettings $applied $expected
$null = Invoke-PreviewCase @('-Action','Restore','-WhatIf') -Reject
$restore = @('-Action','Restore','-OriginalDirectory',$original)
$restoreId = Get-Preview $restore -MI03 COM92
if ($id03 -ceq $restoreId) { throw 'Reused preview' }
$null = Invoke-PreviewCase ($restore + @('-PreviewId',$restoreId)) 'Y' -MI03 COM92
Assert-TwEqual $before (Read-TwFolder $src -PairOnly) -AllowMissing
'PASS simulated MI_02 refusal, MI_03 check, apply and restore, pinned COM/interface, confirmation and drift.'

# 從 after 還原會再次啟用兩項設定。即使結果相同，也不能沿用 Apply 的預覽碼。
$fromAfter = @('-Action','RestoreBackup','-BackupDirectory',$applied,'-Scope','Both')
$afterId = Get-Preview $fromAfter
if ($afterId -ceq $id) { throw 'RestoreBackup accepted an Apply preview' }
$resume = $fromAfter + @('-PreviewId',$afterId,'-Confirm:$false')
$null = Invoke-PreviewCase ($fromAfter + '-Confirm:$false') 'Y' -Reject
try {
    $env:TWSA_TEST_CP = 'S9990ZCS2TEST'
    $null = Invoke-PreviewCase ($fromAfter + '-WhatIf') -Reject
    Remove-Item Env:TWSA_TEST_CP
    $env:TWSA_TEST_SUB_ID = '739153'
    $out = Invoke-PreviewCase $resume 'Y' -Reject
    if ($out -notmatch '請重新預覽') { throw 'Changed subscription should invalidate the backup preview' }
} finally { Remove-Item Env:TWSA_TEST_CP,Env:TWSA_TEST_SUB_ID -ErrorAction SilentlyContinue }
$null = Invoke-PreviewCase $resume 'N'
Assert-TwEqual $before (Read-TwFolder $src -PairOnly) -AllowMissing
$null = Invoke-PreviewCase $resume 'Y'
$restored = @(Get-ChildItem -LiteralPath $backup -Directory -Filter '*-RestoreBackup-*')
if ($restored.Count -ne 1) { throw 'Expected only the confirmed backup restore to create a session' }
Assert-SavedSettings (Join-Path $restored[0].FullName 'before') $before
Assert-SavedSettings (Join-Path $restored[0].FullName 'after') $expected
Assert-TwEqual $expected (Read-TwFolder $src -PairOnly) -AllowMissing

# 同時恢復兩份不同方向的設定，任何一項會啟用時，必須符合 Apply 條件。
$saOnly = (Get-TwPlan $before Apply SA).After
$refreshOnly = (Get-TwPlan $before Apply Refresh).After
$standalone = Join-Path $root 'backup with spaces'
$model = [pscustomobject]@{ Model='SM-S9990'; AP='S9990ZHS1TEST'; CP='S9990ZCS1TEST' }
Save-TwFolder $standalone $saOnly -PairOnly -DeviceState $model
$undoSA = @('-Action','RestoreBackup','-BackupDirectory',$original,'-Scope','SA')
$mixed = @('-Action','RestoreBackup','-BackupDirectory',$standalone)
$disableRefresh = @('-Action','RestoreBackup','-BackupDirectory',$applied,'-Scope','Refresh')
try {
    $env:TWSA_TEST_REG = 'DENIED'
    $null = Invoke-PreviewCase ($undoSA + @('-PreviewId',(Get-Preview $undoSA))) 'Y'
    Assert-TwEqual $refreshOnly (Read-TwFolder $src -PairOnly) -AllowMissing
    $out = Invoke-PreviewCase ($mixed + '-WhatIf') -Reject
    if ($out -notmatch 'DENIED' -or $out -match '-PreviewId') { throw "Mixed restore missed Apply validation $out" }
    Remove-Item Env:TWSA_TEST_REG
    $null = Invoke-PreviewCase ($mixed + @('-PreviewId',(Get-Preview $mixed -MI03 COM92))) 'Y' -MI03 COM92
    Assert-TwEqual $saOnly (Read-TwFolder $src -PairOnly) -AllowMissing
    $refreshId = Get-Preview $disableRefresh
    $env:TWSA_TEST_REG = 'DENIED'
    $out = Invoke-PreviewCase ($disableRefresh + @('-PreviewId',$refreshId)) 'Y' -Reject
    if ($out -notmatch 'DENIED') { throw "Refresh restore missed Apply validation $out" }
    Assert-TwEqual $saOnly (Read-TwFolder $src -PairOnly) -AllowMissing
    $env:TWSA_TEST_SIM = 'ABSENT,ABSENT'
    $env:TWSA_TEST_PLMN = ','
    $null = Invoke-PreviewCase ($undoSA + @('-PreviewId',(Get-Preview $undoSA))) 'Y'
} finally { Remove-Item Env:TWSA_TEST_REG,Env:TWSA_TEST_SIM,Env:TWSA_TEST_PLMN -ErrorAction SilentlyContinue }
Assert-TwEqual $before (Read-TwFolder $src -PairOnly) -AllowMissing
Assert-SavedSettings $original $before
Assert-SavedSettings $applied $expected
Assert-SavedSettings $standalone $saOnly
'PASS backup settings, metadata privacy, preview binding, mixed write directions, registration and SIM-free rollback.'

$saved = Invoke-PreviewCase @('-Action','Backup')
$manual = @(Get-ChildItem -LiteralPath $backup -Directory -Filter '*-Backup-*')
if ($manual.Count -ne 1 -or !$saved.Contains("backups\$($manual[0].Name)")) { throw "Missing relative backup path $saved" }
Assert-SavedSettings $manual[0].FullName $before

# 模擬備份完成後，第一份檔案寫入時發生含私人路徑的錯誤。保留可辨識的相對備份位置。
try {
    $env:TWSA_TEST_FAULT = 'private-path'
    $failed = Invoke-PreviewCase $confirmed 'Y' -Reject
} finally { Remove-Item Env:TWSA_TEST_FAULT }
$failedName = [regex]::Match($failed,'未完成所有驗證.*backups\\([\w-]+-Apply-\w+)').Groups[1].Value
if (!$failedName -or $failed -match '檔案已驗證') {
    throw "Missing relative recovery path on failure $failed"
}
$failedRun = Join-Path $backup $failedName
Assert-SavedSettings (Join-Path $failedRun 'before') $before
Assert-TwEqual $before (Read-TwFolder $src -PairOnly) -AllowMissing

# 備份資料夾無法建立時，須明確告知尚未寫入手機。
$blocked = Join-Path $root 'blocked'
Set-Content -LiteralPath $blocked -Value 'file'
$failed = Invoke-PreviewCase ($confirmed + @('-BackupRoot',$blocked)) 'Y' -Reject
if ($failed -notmatch '備份未完成.*尚未寫入手機' -or $failed -match '未完成所有驗證|檔案已驗證|本次備份') {
    throw "Backup failure must say the phone was not modified $failed"
}
Assert-TwEqual $before (Read-TwFolder $src -PairOnly) -AllowMissing

# 中文輸入法的全形 Ｙ 與半形 Y 相同，其他全形字元仍為取消。
try {
    $env:TWSA_TEST_ANSWER = 'Ｎ'
    if ((Invoke-PreviewCase $confirmed) -notmatch '已取消') { throw 'Full-width N must cancel' }
    Assert-TwEqual $before (Read-TwFolder $src -PairOnly) -AllowMissing
    $env:TWSA_TEST_ANSWER = 'Ｙ'
    if ((Invoke-PreviewCase $confirmed) -notmatch '檔案已驗證') { throw 'Full-width Y must confirm' }
} finally { Remove-Item Env:TWSA_TEST_ANSWER }
Assert-TwEqual $expected (Read-TwFolder $src -PairOnly) -AllowMissing
'PASS preview summary, explicit final consent and backup path privacy on success and failure.'

# 只在測試副本登記合成 B 類樣本。即使沒有實機備份，也能跑完整的已知組合分支。
foreach ($name in $TwTargets) { [IO.File]::WriteAllBytes((Join-Path $src $name),$before[$name]) }
$sample = @'
$TwCarrierRules.Mock = New-TwCarrierRule B {0} '{1}' '{2}'
$TwRefreshRules.Mock = New-TwRefreshRule {3} '{4}' '{5}'
$TwProfiles.Mock = @{{ Carrier='Mock'; 'policies.xml'='{4}' }}
$TwCarrierSamples['{1}'] = $TwCarrierSamples['{2}'] = 'B'
'@ -f $carrier.IndexOf('none'),(Get-TwHash $before['carrier_policy.xml']),(Get-TwHash $expected['carrier_policy.xml']),
    $loader.IndexOf('true'),(Get-TwHash $before['policies.xml']),(Get-TwHash $expected['policies.xml'])
Add-Content -LiteralPath (Join-Path $src 'Device.ps1') -Value ([Environment]::NewLine + $sample)

$count = @(Get-ChildItem -LiteralPath $backup -Directory).Count
$readyId = Assert-MenuPreview 'Ready'
$ready = $apply + @('-Serial','test-device','-MenuReadyId',$readyId,'-Confirm:$false')
function Assert-ReadyRejected([string[]]$Options,[string]$MI03) {
    $out = Invoke-PreviewCase $Options 'Y' -Reject -MI03 $MI03
    if ($out -notmatch '重新預覽' -or $out.Contains($readyId) -or $out -match '最後確認|本次備份|檔案已驗證') {
        throw 'Changed menu preview should stop before final confirmation without showing the binding'
    }
}
Assert-ReadyRejected ($ready -replace '^test-device$','test-device-2')
Assert-ReadyRejected ($ready + @('-Scope','SA'))
Assert-ReadyRejected $ready -MI03 COM91
try {
    $env:TWSA_TEST_CP = 'S9990ZCS2TEST'
    Assert-ReadyRejected $ready
    Remove-Item Env:TWSA_TEST_CP
    $env:TWSA_TEST_SUB_ID = '739153'
    Assert-ReadyRejected $ready
    Remove-Item Env:TWSA_TEST_SUB_ID
    $env:TWSA_TEST_MI02 = 'COM93'
    Assert-ReadyRejected $ready
} finally { Remove-Item Env:TWSA_TEST_CP,Env:TWSA_TEST_SUB_ID,Env:TWSA_TEST_MI02 -ErrorAction SilentlyContinue }
try {
    [IO.File]::WriteAllBytes($loaderPath,$expected['policies.xml'])
    Assert-ReadyRejected $ready
} finally { [IO.File]::WriteAllBytes($loaderPath,$before['policies.xml']) }

# 即使傳入有效的 MI_03 預覽碼，也不能用免碼參數代替手動確認。
$mi03Preview = Invoke-PreviewCase ($apply + '-WhatIf') -MI03 COM92
if ($mi03Preview -cnotmatch '-PreviewId ([A-F0-9]{16})') { throw 'No MI_03 preview code' }
Assert-ReadyRejected ($ready -replace $readyId,$Matches[1]) -MI03 COM92
Assert-ReadyRejected ($apply + @('-MenuReadyId',$readyId))
Assert-ReadyRejected ($ready + '-WhatIf')
Assert-ReadyRejected ($ready + @('-PreviewId',$readyId))
Assert-ReadyRejected ($ready -replace '^Apply$','Check')
$out = Invoke-PreviewCase $ready ''
if ($out -notmatch '已取消' -or $out.Contains($readyId) -or @(Get-ChildItem -LiteralPath $backup -Directory).Count -ne $count) {
    throw 'Cancelled or rejected menu writes must not create backups or display the binding'
}
Assert-TwEqual $before (Read-TwFolder $src -PairOnly) -AllowMissing
$out = Invoke-PreviewCase $ready 'Y'
if ($out -notmatch '檔案已驗證' -or $out.Contains($readyId)) { throw 'Bound menu write failed or displayed the binding' }
Assert-TwEqual $expected (Read-TwFolder $src -PairOnly) -AllowMissing
'PASS hidden menu preview binding, device, firmware, subscription, scope, policies, port and interface changes.'

# 若有既有 S23 原廠樣本，另驗證免預覽碼的真正主腳本分支。只讀兩份樣本，測試使用隔離副本。
$stockPath = Join-Path $base 'outputs/s23u-round2-sim-reinsert-20261218/original'
if (Test-Path -LiteralPath $stockPath -PathType Container) {
    $stock = Read-TwFolder $stockPath -PairOnly
    foreach ($name in $TwTargets) { [IO.File]::WriteAllBytes((Join-Path $src $name),$stock[$name]) }
    $count = @(Get-ChildItem -LiteralPath $backup -Directory).Count
    $null = Assert-MenuPreview 'Ready'
    $out = Invoke-PreviewCase ($apply + '-Confirm:$false') ''
    if ($out -notmatch '已取消' -or @(Get-ChildItem -LiteralPath $backup -Directory).Count -ne $count) {
        throw 'Known combination requires explicit consent too'
    }
    # 已知組合經 MI_03 寫入時，即使已確認也不可略過預覽碼。
    $out = Invoke-PreviewCase ($apply + '-WhatIf') -MI03 COM92
    if ($out -cnotmatch '-PreviewId [A-F0-9]{16}') { throw "MI_03 preview must show a code $out" }
    $out = Invoke-PreviewCase ($apply + '-Confirm:$false') 'Y' -MI03 COM92 -Reject
    if ($out -notmatch '請先加上 -WhatIf 預覽' -or @(Get-ChildItem -LiteralPath $backup -Directory).Count -ne $count) {
        throw "MI_03 write must require a preview code $out"
    }
    Assert-TwEqual $stock (Read-TwFolder $src -PairOnly) -AllowMissing
    'PASS known policy preview, no-code handoff and default cancellation.'
}
