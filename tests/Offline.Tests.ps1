#requires -Version 7.4
# 不使用手機、ADB、Pester 或實體連接埠。只接受本機測試資料。
param(
    [string]$OriginalDirectory = (Join-Path $PSScriptRoot '../outputs/s23u-round2-sim-reinsert-20261218/original'),
    [string]$TrialDirectory = (Join-Path $PSScriptRoot '../outputs/s23u-round2-sim-reinsert-20261218/after-insert-2')
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$base = Split-Path -Parent $PSScriptRoot
$entry = Join-Path $base 'TWSamsung_5GSA.ps1'
. (Join-Path $base 'src/Policy.ps1')
. (Join-Path $base 'src/Device.ps1')
$stock = Read-TwFolder $OriginalDirectory
$legacy = Read-TwFolder $TrialDirectory
$scratch = Join-Path $base ('work/tests/' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $scratch
function Assert-True([bool]$Condition,[string]$Why) {
    if (-not $Condition) { throw "FAIL $Why" }
}
function Assert-Fails([scriptblock]$Body,[string]$Message) {
    try { $null = & $Body } catch {
        if ($_.Exception.Message -notlike "*$Message*") { throw }
        return
    }
    throw "Expected failure missing: $Message"
}
function New-TestFolder {
    $dir = Join-Path $scratch ([guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $dir
    return $dir
}

$full = Get-TwPlan $stock Apply Both
$trial = $full.After
# 新版只挪動下一行縮排，舊版改同一行的縮排。解析後必須和已連上 SA 的實機備份一致。
$carrier = 'carrier_policy.xml'
Assert-True ((Get-TwHash $legacy[$carrier]) -ceq $TwLegacy.TrialHash) 'requires legacy S23 fixture'
Assert-True ((Get-TwXml $trial[$carrier]).OuterXml -ceq (Get-TwXml $legacy[$carrier]).OuterXml) 'same XML as legacy'
Assert-True ($full.Changes[0].List -ceq 'rf_bands_tw_no_SA' -and $full.Changes[0].Width -eq 13) 'Taiwan only'
$delta = @(for ($i=0; $i -lt $stock[$carrier].Length; $i++) { if ($stock[$carrier][$i] -ne $trial[$carrier][$i]) { $i } })
Assert-True ($delta.Count -eq 12 -and $delta[0] -eq 3015 -and $delta[-1] -eq 3027) 'minimal SA diff'
Assert-True ((Get-TwPlan $legacy Apply Both).Changes.Count -eq 0) 'no legacy rewrite'
Assert-TwEqual $stock (Get-TwPlan $legacy Restore Both).After
Assert-TwEqual $stock (Get-TwPlan $legacy Restore Both -OriginalFiles $stock).After
Assert-TwEqual $stock (Get-TwPlan $legacy RestoreBackup Both -OriginalFiles $stock).After
Assert-TwEqual $trial (Get-TwPlan $stock RestoreBackup Both -OriginalFiles $legacy).After
Assert-TwEqual $legacy (Get-TwPlan $legacy RestoreBackup Both -OriginalFiles $trial).After
Assert-Fails { Get-TwPlan $stock Restore Both -OriginalFiles $trial } '含啟用設定'
# 另一個空白配置也能產生相同的已知啟用檔。指定備份時須精確還原該配置。
$alternate = $stock.Clone()
$alternate[$carrier] = $trial[$carrier].Clone()
[Text.Encoding]::ASCII.GetBytes('none"     />').CopyTo($alternate[$carrier],$TwCarrierRules.S23.Offset)
Assert-True (!(Get-TwProfileName $alternate)) 'unknown spacing fixture'
Assert-TwEqual $trial (Get-TwPlan $alternate Apply Both).After
foreach ($mode in 'Restore','RestoreBackup') {
    $reverse = Get-TwPlan $trial $mode Both -OriginalFiles $alternate
    Assert-True $reverse.Structural 'known result with unknown original must verify exact XML changes'
    Assert-TwEqual $alternate $reverse.After
}
Assert-TwEqual $trial (Get-TwPlan $alternate RestoreBackup Both -OriginalFiles $trial).After
$legacySA = (Get-TwPlan $legacy Restore Refresh).After
Assert-True ((Get-TwPlan $legacySA Apply SA).Changes.Count -eq 0) 'legacy SA already enabled'
Assert-TwEqual $legacy (Get-TwPlan $legacySA Apply Both).After
Assert-TwEqual $stock (Get-TwPlan $legacySA Restore SA).After
Assert-TwEqual $stock (Get-TwPlan $trial Restore Both).After
Assert-True (($full.Changes.File -join ',') -ceq 'carrier_policy.xml,policies.xml') 'Apply order'
Assert-True (((Get-TwPlan $trial Restore Both).Changes.File -join ',') -ceq 'policies.xml,carrier_policy.xml') 'Restore order'
foreach ($scope in @('SA','Refresh','Both')) {
    $first = Get-TwPlan $stock Apply $scope
    $count = if ($scope -eq 'Both') { 2 } else { 1 }
    Assert-True ($first.Changes.Count -eq $count) "scope $scope"
    Assert-True ((Get-TwPlan $first.After Apply $scope).Changes.Count -eq 0) "idempotent $scope"
    Assert-TwEqual $trial (Get-TwPlan $first.After Apply Both).After
    Assert-TwEqual $stock (Get-TwPlan $first.After Restore $scope).After
}
# 僅兩檔決定修補計畫。相同目標檔搭配不同附加檔案，仍應保留各份原始內容。
$targets = 'carrier_policy.xml','policies.xml'
foreach ($leaf in $TwFiles) {
    $source = $stock.Clone()
    $source.Remove($leaf)
    if ($leaf -cin $targets) {
        foreach ($verb in 'Apply','Restore') {
            Assert-Fails { Get-TwPlan $source $verb Both } ''
        }
        $source[$leaf] = $stock[$leaf].Clone()
        $source[$leaf][0] = 0
        foreach ($verb in 'Apply','Restore') {
            Assert-Fails { Get-TwPlan $source $verb Both } ''
        }
        continue
    }
    $expected = $trial.Clone()
    $expected.Remove($leaf)
    Assert-TwEqual $expected (Get-TwPlan $source Apply Both).After -AllowMissing
    Assert-TwEqual $source (Get-TwPlan $expected Restore Both).After -AllowMissing
    $source[$leaf] = [Text.Encoding]::UTF8.GetBytes('<policy name="unchanged"/>')
    $expected[$leaf] = $source[$leaf].Clone()
    Assert-TwEqual $expected (Get-TwPlan $source Apply Both).After
    Assert-TwEqual $source (Get-TwPlan $expected Restore Both).After
}
Assert-TwEqual $stock (Read-TwFolder $OriginalDirectory)
Write-Host 'PASS 策略比對、兩種順序、各範圍、重複執行、目標檔異常及保留其他檔案'

$localArgs = @{ InputDirectory=$OriginalDirectory; BackupRoot=(Join-Path $scratch 'copies') }
& $entry @localArgs *> $null
& $entry @localArgs -Action Apply -WhatIf *> $null
Assert-True (-not (Test-Path -LiteralPath $localArgs.BackupRoot)) 'Check and WhatIf did not create files'
$backupRoot = Join-Path $scratch 'snapshots'
& $entry -InputDirectory $OriginalDirectory -BackupRoot $backupRoot -Action Backup *> $null
$backup = Get-ChildItem -LiteralPath $backupRoot -Directory
Assert-TwEqual $stock (Read-TwFolder $backup.FullName)
& $entry @localArgs -Action Apply *> $null
$run = @(Get-ChildItem -LiteralPath $localArgs.BackupRoot -Directory)
Assert-True ($run.Count -eq 1) 'one output directory'
Assert-TwEqual $stock (Read-TwFolder (Join-Path $run[0].FullName 'before'))
Assert-TwEqual $trial (Read-TwFolder (Join-Path $run[0].FullName 'after'))
$restore = Join-Path $scratch 'restored'
& $entry -InputDirectory $TrialDirectory -Action Restore -BackupRoot $restore *> $null
$undo = Get-ChildItem -LiteralPath $restore -Directory
Assert-TwEqual $stock (Read-TwFolder (Join-Path $undo.FullName 'after'))
Assert-TwEqual $legacy (Read-TwFolder $TrialDirectory)
Write-Host 'PASS 離線入口 Check、WhatIf、Backup、Apply、Restore 及來源檔不變'

# 使用真正的舊版 S23 格式，檢查預覽不落檔、只恢復設定、來源和輔助檔不變。
$snapshotRoot = Join-Path $scratch 'snapshot-restore'
$restoreArgs = @{
    InputDirectory = $OriginalDirectory; BackupDirectory = $TrialDirectory
    Action = 'RestoreBackup'; Scope = 'SA'; BackupRoot = $snapshotRoot
}
& $entry @restoreArgs -WhatIf *> $null
Assert-True (!(Test-Path -LiteralPath $snapshotRoot)) 'snapshot preview touched disk'
& $entry @restoreArgs *> $null
$session = Get-ChildItem -LiteralPath $snapshotRoot -Directory
Assert-TwEqual $stock (Read-TwFolder (Join-Path $session.FullName 'before'))
Assert-TwEqual (Get-TwPlan $stock Apply SA).After (Read-TwFolder (Join-Path $session.FullName 'after'))
Assert-TwEqual $legacy (Read-TwFolder $TrialDirectory)
Assert-Fails { & $entry -InputDirectory $OriginalDirectory -Action RestoreBackup -WhatIf } 'BackupDirectory'
Assert-Fails { & $entry -InputDirectory $OriginalDirectory -Action Restore -BackupDirectory $TrialDirectory -WhatIf } 'BackupDirectory'

$phone = [pscustomobject]@{ Model='SM-S9180'; AP='S9180ZHS6EZA1'; CP='S9180ZCS6EZA1' }
$sample = Join-Path $scratch 'check-integrity'
Save-TwFolder $sample $stock -DeviceState $phone
$pair = Read-TwFolder $OriginalDirectory -PairOnly
Assert-TwEqual $pair (Read-TwBackup $sample $phone) -AllowMissing
foreach ($field in 'Model','AP','CP') {
    $other = $phone.PSObject.Copy()
    $other.$field += 'X'
    Assert-Fails { Read-TwBackup $sample $other } '機型或韌體不符'
}
$hashFile = Join-Path $sample 'SHA256.csv'
$metaFile = Join-Path $sample 'backup.json'
$csv = Get-Content -LiteralPath $hashFile -Raw
$meta = Get-Content -LiteralPath $metaFile -Raw
$digest = Get-TwHash $stock[$carrier]
Set-Content -LiteralPath $hashFile -Value $csv.Replace($digest,('0' * 64))
Assert-Fails { Read-TwBackup $sample $phone } 'SHA256.csv'
Set-Content -LiteralPath $hashFile -Value $csv -NoNewline
Set-Content -LiteralPath $metaFile -Value $meta.Replace($digest,('0' * 64))
Assert-Fails { Read-TwBackup $sample $phone } '雜湊不符'
Set-Content -LiteralPath $metaFile -Value $meta.Replace('"' + $digest + '"','[]')
Assert-Fails { Read-TwBackup $sample $phone } '雜湊不符'
Set-Content -LiteralPath $metaFile -Value '{'
Assert-Fails { Read-TwBackup $sample $phone } 'backup.json'
Set-Content -LiteralPath $metaFile -Value $meta -NoNewline
[IO.File]::WriteAllBytes((Join-Path $sample $carrier),$trial[$carrier])
Assert-Fails { Read-TwBackup $sample $phone } 'SHA256.csv'
Write-Host 'PASS S23 legacy and current backup settings, offline preview, firmware and damaged manifests'

# 這些函式在測試範圍內取代 PnP 和 ADB。沒有真實序號。
function Get-PnpDevice {
    param([switch]$PresentOnly,[string]$Class)
    [pscustomobject]@{ Status='OK'; FriendlyName='SAMSUNG test (COM91)'; InstanceId='USB\TEST&MI_02\stub' }
    [pscustomobject]@{ Status='OK'; FriendlyName='SAMSUNG test (COM92)'; InstanceId='USB\TEST&MI_03\stub' }
}
function Get-PnpDeviceProperty($InstanceId,$KeyName) {
    if ($KeyName -eq 'DEVPKEY_Device_HardwareIds') { return [pscustomobject]@{Data=@('DiagSerd')} }
    if ($InstanceId -like '*MI_0*') { return [pscustomobject]@{Data='USB\VID_TEST\TEST-DEVICE'} }
    return $null
}
Assert-True ((Resolve-TwPort 'TEST-DEVICE' '') -eq 'COM91') 'unique COM'
Assert-Fails { Resolve-TwPort 'TEST' '' } '唯一配對'
Assert-Fails { Resolve-TwPort 'TEST-DEVICE' COM92 } '唯一配對'

$testState = [pscustomobject]@{
    Model='SM-S9180'; AP='S9180ZHS6EZA1'; CP='S9180ZCS6EZA1'; Android='16'; OneUI='80000'
    Manufacturer='samsung'; SocManufacturer='Qualcomm'; Hardware='qcom'; BootHardware='qcom'
    BoardPlatform='kalama'; SocModel='SM8550'; KernelEmulator=''; BootEmulator=''
    CSC='BRI'; USB='acm,diag,adb'; UID='2000'; Knox='0'; Locked='1'; Verified='green'
    Boot=[guid]::NewGuid().ToString(); SIM='LOADED,ABSENT'; SimOperator='46692,'; Operator='46692,'
    ApplyEvidence=[pscustomobject]@{ Proof='F' * 64; SimState='LOADED,ABSENT'; Plmn='466-92'; Verified=$true; Registration='HOME' }
}
Assert-TwWriteState $testState $testState Apply
foreach ($key in @('Model','AP','CP','CSC','Android','OneUI','USB','UID','Knox','Locked','Verified','Boot','SIM','SimOperator','Operator')) {
    $different = $testState.PSObject.Copy()
    $different.$key = 'unexpected'
    Assert-Fails { Assert-TwWriteState $different $testState Apply } ''
}
$noSim = $testState.PSObject.Copy()
$noSim.SIM = 'ABSENT,ABSENT'
$noSim.SimOperator = ','
Assert-Fails { Assert-TwWriteState $noSim $noSim Apply } '單卡'
Assert-TwWriteState $noSim $noSim Restore
Write-Host 'PASS USB 父裝置、介面、韌體、SIM、開機與通話防護條件'

# 模擬已經核對過的診斷連線。每一個連線物件都要關閉。
$originalPair = @{}
$trialPair = @{}
foreach ($name in $targets) {
    $originalPair[$name] = $stock[$name]
    $trialPair[$name] = $trial[$name]
}
$pairPlan = Get-TwPlan $originalPair Apply Both
Assert-TwEqual $trialPair $pairPlan.After -AllowMissing
Assert-TwEqual $originalPair (Get-TwPlan $trialPair Restore Both).After -AllowMissing
function Get-TwDeviceState {
    $next = $testState.PSObject.Copy()
    $next.ApplyEvidence = $testState.ApplyEvidence.PSObject.Copy()
    if ($sim.Calls -eq 1) {
        switch ($sim.Fault) {
            'denied' { $next.ApplyEvidence.Registration = 'DENIED' }
            'emergency' { $next.ApplyEvidence.Registration = 'EMERGENCY' }
            'foreign' { $next.Operator = '44010,' }
            'swapped' { $next.ApplyEvidence.Proof = 'D' * 64 }
            'searching' { $next.ApplyEvidence.Registration = 'UNREGISTERED' }
            'lostRegistration' { $next.ApplyEvidence.Registration = 'UNKNOWN' }
            'recover' {
                if (!$sim.Waits) { $next.Operator = ',' }
                elseif ($sim.Waits -eq 1) { $next.ApplyEvidence.Registration = 'UNREGISTERED' }
            }
        }
    }
    if ($sim.Calls -eq 2 -and $sim.Fault -like 'after-*') {
        $next.Operator = ','
        $next.ApplyEvidence.Verified = $false
        $next.ApplyEvidence.Registration = $sim.Fault.Substring(6)
        if ($sim.Fault -eq 'after-swapped') { $next.ApplyEvidence.Proof = 'D' * 64 }
    }
    return $next
}
function Start-Sleep([int]$Seconds) {
    if ($Seconds -ne 2 -or $sim.Waits -ge 2) { throw 'Unexpected registration retry' }
    $sim.Waits++
}
function Test-TwCallIdle { return $sim.Idle }
function Open-TwPort([string]$Name,[bool]$Writable) {
    $sim.Opened++
    $port = [pscustomobject]@{ Memory=$sim; Writable=$Writable }
    $port | Add-Member ScriptMethod Dispose { $this.Memory.Closed++ }
    $port | Add-Member ScriptMethod Read {
        param($Leaf)
        if ($Leaf -cnotin 'carrier_policy.xml','policies.xml') { throw "Unexpected read $Leaf" }
        if (!$this.Writable -and $this.Memory.Fault -eq 'after-drift') { return ,([byte[]]@(0)) }
        return ,$this.Memory.Files[$Leaf]
    }
    $port | Add-Member ScriptMethod Replace {
        param($Leaf,$Source,$Dest)
        if (-not $this.Writable) { throw 'read-only' }
        if ($Leaf -cnotin 'carrier_policy.xml','policies.xml') { throw "Unexpected write $Leaf" }
        if (![Linq.Enumerable]::SequenceEqual[byte]($Source,$this.Memory.Files[$Leaf])) { throw 'unexpected source' }
        $this.Memory.Calls++
        if ($this.Memory.Fault -eq 'second' -and $this.Memory.Calls -eq 2) { throw 'simulated timeout' }
        if ($this.Memory.Fault -eq 'dropped') { return }
        $this.Memory.Files[$Leaf] = $Dest
    }
    return $port
}
$stub = [pscustomobject]@{ Serial='TEST-DEVICE' }
function Invoke-TestChange {
    Invoke-TwChanges $stub $testState 'COM91' $originalPair $pairPlan Apply (New-TestFolder)
}
foreach ($fault in @('none','drift','loaderDrift','second','dropped','call','denied')) {
    $sim = @{ Files=$originalPair.Clone(); Opened=0; Closed=0; Calls=0; Fault=$fault; Idle=($fault -ne 'call') }
    switch ($fault) {
        'none' {
            $null = Invoke-TestChange
            Assert-TwEqual $trialPair $sim.Files -AllowMissing
            Assert-True ($sim.Calls -eq 2 -and $sim.Opened -eq 3) 'one write per file, separate final read'
        }
        'drift' {
            $sim.Files['carrier_policy.xml'] = $trial['carrier_policy.xml']
            Assert-Fails { Invoke-TestChange } '完整檔案比對失敗'
            Assert-True ($sim.Calls -eq 0) 'changed since confirmation'
        }
        'loaderDrift' {
            $sim.Files['policies.xml'] = $trial['policies.xml']
            Assert-Fails { Invoke-TestChange } '完整檔案比對失敗'
            Assert-True ($sim.Calls -eq 0) 'loader changed before the first write'
        }
        'second' {
            Assert-Fails { Invoke-TestChange } 'simulated timeout'
            Assert-True ($sim.Calls -eq 2) 'no retry'
            Assert-TwEqual $originalPair (Get-TwPlan $sim.Files Restore Both).After -AllowMissing
        }
        'dropped' {
            Assert-Fails { Invoke-TestChange } '完整檔案比對失敗'
            Assert-True ($sim.Calls -eq 1) 'bad readback stops next write'
        }
        'call' {
            Assert-Fails { Invoke-TestChange } '通話閒置'
            Assert-True ($sim.Opened -eq 0) 'no connection during call'
        }
        'denied' {
            Assert-Fails { Invoke-TestChange } 'PS/WWAN DENIED'
            Assert-True ($sim.Calls -eq 1 -and $sim.Opened -eq 1) 'registration lost before second file'
        }
    }
    Assert-True ($sim.Opened -eq $sim.Closed) "dispose on $fault"
}
Write-Host 'PASS 模擬連線、寫前漂移、第二項中斷、寫後比對及無重試'

foreach ($fault in 'recover','searching','lostRegistration','denied','emergency','foreign','swapped') {
    $sim = @{ Files=$originalPair.Clone(); Opened=0; Closed=0; Calls=0; Fault=$fault; Idle=$true; Waits=0 }
    if ($fault -eq 'recover') {
        $null = Invoke-TestChange 3>$null
        Assert-TwEqual $trialPair $sim.Files -AllowMissing
        Assert-True ($sim.Waits -eq 2 -and $sim.Calls -eq 2 -and $sim.Opened -eq 3) 'registration recovered without duplicate write'
    } else {
        $transient = $fault -in 'searching','lostRegistration'
        $reason = if ($transient) { '停止寫入下一份檔案' } else { '單卡' }
        Assert-Fails { Invoke-TestChange 3>$null } $reason
        Assert-True ($sim.Waits -eq (2 * [int]$transient) -and $sim.Calls -eq 1 -and $sim.Opened -eq 1) "pause only for transient loss $fault"
    }
    Assert-True ($sim.Opened -eq $sim.Closed) "dispose on $fault"
}
foreach ($fault in 'after-UNREGISTERED','after-DENIED','after-EMERGENCY','after-UNKNOWN','after-swapped','after-drift') {
    $sim = @{ Files=$originalPair.Clone(); Opened=0; Closed=0; Calls=0; Fault=$fault; Idle=$true; Waits=0 }
    $run = New-TestFolder
    $after = Join-Path $run 'after'
    if ($fault -in 'after-swapped','after-drift') {
        $reason = if ($fault -eq 'after-swapped') { '單卡' } else { '完整檔案比對失敗' }
        Assert-Fails { Invoke-TwChanges $stub $testState 'COM91' $originalPair $pairPlan Apply $run 3>$null } $reason
        Assert-True (!(Test-Path -LiteralPath $after)) "no verified backup after $fault"
    } else {
        $messages = Invoke-TwChanges $stub $testState 'COM91' $originalPair $pairPlan Apply $run 3>&1 | Out-String
        Assert-True ($messages -match '繼續讀回驗證' -and $sim.Opened -eq 3) "warn and reconnect on $fault"
        Assert-TwEqual $trialPair (Read-TwFolder $after -PairOnly) -AllowMissing
        Assert-True ((Get-Content -LiteralPath (Join-Path $run 'events.log') -Raw) -match 'ALL VERIFIED') "journal after $fault"
    }
    Assert-True ($sim.Waits -eq 0 -and $sim.Calls -eq 2 -and $sim.Opened -eq $sim.Closed) "no re-write on $fault"
}
Write-Host 'PASS 分段核對、暫時斷訊、拒絕與緊急通話、完成後獨立讀回與備份'

# 預覽時已選好介面和 COM。另一路仍在同一支手機上，寫入及最後讀回都不可改走另一路。
function Test-PinnedPort([string]$Verb,[string]$Interface,[string]$Fault='none',[int]$AfterWrites=0) {
    $com = if ($Interface -eq 'MI_03') { 'COM92' } else { 'COM91' }
    $source = if ($Verb -eq 'Apply') { $originalPair } else { $trialPair }
    $plan = Get-TwPlan $source $Verb Both
    $sim = @{ Files=$source.Clone(); Opened=0; Closed=0; Calls=0; Fault=$Fault; Idle=$true }
    $attempts = [Collections.Generic.List[string]]::new()
    $run = New-TestFolder
    $after = Join-Path $run 'after'
    function Get-PnpDevice {
        param([switch]$PresentOnly,[string]$Class)
        $ports = @{ COM91='MI_02'; COM92='MI_03' }
        if ($sim.Calls -eq $AfterWrites) {
            if ($sim.Fault -eq 'renumber') { $ports.Remove('COM92'); $ports.COM93 = 'MI_03' }
            if ($sim.Fault -eq 'swap') { $ports.COM91 = 'MI_03'; $ports.COM92 = 'MI_02' }
        }
        foreach ($number in $ports.Keys) {
            [pscustomobject]@{ Status='OK'; FriendlyName="SAMSUNG test ($number)"; InstanceId="USB\TEST&$($ports[$number])\stub" }
        }
    }
    $openMock = (Get-Command Open-TwPort -CommandType Function).ScriptBlock
    function Open-TwPort([string]$Name,[bool]$Writable) {
        $attempts.Add("$Name/$Writable")
        if ($sim.Fault -eq 'hello' -and $sim.Calls -eq $AfterWrites) {
            throw [InvalidOperationException]::new('Device rejected Hello (0x13).')
        }
        & $openMock $Name $Writable
    }
    $invoke = { Invoke-TwChanges $stub $testState $com $source $plan $Verb $run -Interface $Interface }
    $label = "$Verb $Interface $Fault after $AfterWrites"
    if ($Fault -eq 'none') {
        $null = & $invoke
        Assert-TwEqual $plan.After (Read-TwFolder $after -PairOnly) -AllowMissing
        $writes = 2
        $opens = 3
    } else {
        $reason = if ($Fault -eq 'hello') { '0x13' } else { '唯一配對' }
        Assert-Fails $invoke $reason
        Assert-True (!(Test-Path -LiteralPath $after)) "no verified backup on $label"
        $writes = $AfterWrites
        $opens = $writes + [int]($Fault -eq 'hello')
    }
    $expected = @("$com/True","$com/True","$com/False") | Select-Object -First $opens
    Assert-True (($attempts -join ',') -ceq ($expected -join ',')) "single port, no retry on $label"
    Assert-True ($sim.Calls -eq $writes -and $sim.Opened -eq $sim.Closed) "write count and disposal on $label"
}
foreach ($verb in 'Apply','Restore') {
    Test-PinnedPort $verb MI_03
    foreach ($completed in 1,2) {
        Test-PinnedPort $verb MI_03 renumber $completed
        Test-PinnedPort $verb MI_03 swap $completed
    }
    foreach ($completed in 0,1,2) {
        Test-PinnedPort $verb MI_02 hello $completed
        Test-PinnedPort $verb MI_03 hello $completed
    }
}
Write-Host 'PASS 啟用與還原固定診斷介面及 COM，換埠或交握失敗均停止，無寫入重試'

# S23+ 共用兩份目標檔，裝置、韌體與卡槽狀態獨立核對。
$testState.Model = 'SM-S9160'
$testState.AP = 'S9160ZHS6EZA1'
$testState.CP = 'S9160ZCS6EZA1'
$testState.SIM = 'LOADED,UNKNOWN'
$testState.ApplyEvidence.SimState = $testState.SIM
$testState.ApplyEvidence.Proof = 'B' * 64
$sim = @{ Files=$originalPair.Clone(); Opened=0; Closed=0; Calls=0; Fault='none'; Idle=$true }
foreach ($step in 'Apply SA','Apply Refresh','Restore Refresh','Restore SA','Apply Both','Restore Both') {
    $verb,$scope = $step.Split(' ')
    $source = $sim.Files.Clone()
    $plan = Get-TwPlan $source $verb $scope
    $prior = $sim.Calls
    $null = Invoke-TwChanges $stub $testState 'COM91' $source $plan $verb (New-TestFolder)
    Assert-TwEqual $plan.After $sim.Files -AllowMissing
    Assert-True (($sim.Calls - $prior) -eq $plan.Changes.Count -and $sim.Opened -eq $sim.Closed) "S23+ $step"
    if ($step -in 'Apply Refresh','Apply Both') { Assert-TwEqual $trialPair $sim.Files -AllowMissing }
    if ($step -in 'Restore SA','Restore Both') { Assert-TwEqual $originalPair $sim.Files -AllowMissing }
}
$changedSlot = $testState.PSObject.Copy()
$changedSlot.ApplyEvidence = $testState.ApplyEvidence.PSObject.Copy()
$changedSlot.ApplyEvidence.Proof = 'A' * 64
$opens = $sim.Opened
Assert-Fails { Invoke-TwChanges $stub $changedSlot 'COM91' $originalPair $pairPlan Apply (New-TestFolder) } ''
Assert-True ($sim.Opened -eq $opens) 'changed S23+ SIM proof blocked before write'
Write-Host 'PASS S23+ 模擬分項與雙項寫入、還原及卡槽證據變動'
