#requires -Version 7.4
# 使用獨立 PowerShell 處理互動確認。測試副本不啟用真正的 ADB、PnP 或序列埠。
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (!$IsWindows) { 'SKIP Windows phone CLI'; return }
$base = Split-Path $PSScriptRoot -Parent
. (Join-Path $base 'src/Policy.ps1')
$root = Join-Path $base ('work/tests/pair-' + [guid]::NewGuid().ToString('N'))
$src = Join-Path $root 'src'
$entry = Join-Path $root 'TWSamsung_5GSA.ps1'
$backup = Join-Path $root 'backups'
$null = New-Item -ItemType Directory -Path $src
Copy-Item -LiteralPath (Join-Path $base 'TWSamsung_5GSA.ps1') -Destination $entry
foreach ($file in 'Policy.ps1','PolicyRoutes.ps1','PolicyXml.cs','SamsungPolicyPort.cs','Adb.ps1','Device.ps1','Registration.ps1','Report.ps1') {
    Copy-Item -LiteralPath (Join-Path $base "src/$file") -Destination $src
}
$mock = @'
function Resolve-TwAdb { [pscustomobject]@{ Serial='test-device' } }
function Read-TwAdb($Device,[string[]]$Arguments) {
    switch ($Arguments -join ' ') {
        'dumpsys isub' { 'defaultDataSubId=5'; '{id=5 simSlotIndex=0 areUiccApplicationsEnabled=1}' }
        'dumpsys telephony.registry' {
            'mActiveDataSubId=5'
            'Phone Id=0'
            'mServiceState=domain=PS transportType=WWAN registrationState=HOME accessNetworkTechnology=LTE'
        }
        default { throw 'Unexpected simulated query' }
    }
}
function Get-TwDeviceState {
    [pscustomobject]@{
        Model='SM-S9990'; AP='S9990ZHS1TEST'; CP='S9990ZCS1TEST'; Android='17'; OneUI='90000'
        Manufacturer='samsung'; Hardware='qcom'; BootHardware='qcom'; SocManufacturer='Qualcomm'
        BoardPlatform='qcom'; SocModel=''; KernelEmulator=''; BootEmulator=''
        CSC='BRI'; USB='acm,diag,adb'; UID='2000'; Knox='0'; Locked='1'; Verified='green'
        Boot='00000000-0000-4000-8000-000000000000'; SIM='LOADED,ABSENT'; SimOperator='46692,'
        Operator='46692,'; DisabledSlotProof=$null; Network='LTE'
    }
}
function Test-TwCallIdle { $true }
function Resolve-TwPort { 'COM91' }
function Open-TwPort([string]$Name,[bool]$Writable) {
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
        [IO.File]::WriteAllBytes((Join-Path $this.Source $leaf),$new)
    }
    $port
}
'@
Add-Content -LiteralPath (Join-Path $src 'Device.ps1') -Value ([Environment]::NewLine + $mock)

function Invoke-PreviewCase([string[]]$Options,[string]$Answer='N',[switch]$Reject) {
    $messages = $Answer | & pwsh -NoProfile -File $entry -Adb 'test-no-adb.exe' @Options 2>&1
    $out = $messages | Out-String
    if (($LASTEXITCODE -ne 0) -ne [bool]$Reject) { throw "Unexpected result $Options $out" }
    return $out
}
function Get-Preview([string[]]$Options) {
    $out = Invoke-PreviewCase ($Options + '-WhatIf')
    if ($out -cnotmatch '-PreviewId ([A-F0-9]{16})' -or $out -notmatch 'refresh_on_sim_change' -or $out -notmatch 'rf_bands_no_SA_roam') {
        throw "No preview $out"
    }
    [regex]::Match($out,'-PreviewId ([A-F0-9]{16})').Groups[1].Value
}

$carrier = @'
<policy><initial><rf_band_list name="rf_bands_no_SA_roam">
    <nr5g_sa_bands base="none" />
    <nr5g_nsa_bands base="hardware" />
</rf_band_list></initial>
<select><case><true/><then><rf_bands list="rf_bands_no_SA_roam"/><rat_capability base="hardware"/></then></case></select></policy>
'@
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
$apply = @('-Action','Apply')
$id = Get-Preview $apply
$confirmed = $apply + @('-PreviewId',$id,'-Confirm:$false')
$null = Invoke-PreviewCase ($apply + '-Confirm:$false') -Reject
$null = Invoke-PreviewCase ($confirmed + @('-Scope','SA')) -Reject
[IO.File]::WriteAllText($loaderPath,"<!-- drift -->$loader")
$null = Invoke-PreviewCase $confirmed -Reject
[IO.File]::WriteAllText($loaderPath,$loader)
$null = Invoke-PreviewCase $confirmed 'N'
if (Test-Path -LiteralPath $backup) { throw 'Preview, cancellation or stale ID created backups' }
Assert-TwEqual $before (Read-TwFolder $src -PairOnly) -AllowMissing
$null = Invoke-PreviewCase $confirmed 'Y'
$check = Invoke-PreviewCase @('-Action','Check')
if ($check -notmatch '即時註冊.*PS/WWAN HOME / LTE' -or $check -notmatch '已允許 SA（B 類' -or
    $check -notmatch '兩項均已符合啟用設定' -or $check -match '已註冊 5G SA|預覽碼') {
    throw "Unexpected simulated changed report $check"
}
Assert-TwEqual $expected (Read-TwFolder $src -PairOnly) -AllowMissing
$session = @(Get-ChildItem -LiteralPath $backup -Directory)
if ($session.Count -ne 1) { throw 'Expected one confirmed run' }
$original = Join-Path $session[0].FullName 'before'
Assert-TwEqual $before (Read-TwFolder $original -PairOnly) -AllowMissing
$manifest = @(Import-Csv -LiteralPath (Join-Path $original 'SHA256.csv'))
if ($manifest.Count -ne 2 -or ($manifest.File -join ',') -cne ($TwTargets -join ',')) { throw 'Unexpected backup manifest' }
Assert-TwEqual $expected (Read-TwFolder (Join-Path $session[0].FullName 'after') -PairOnly) -AllowMissing
$null = Invoke-PreviewCase @('-Action','Restore','-WhatIf') -Reject
$restore = @('-Action','Restore','-OriginalDirectory',$original)
$restoreId = Get-Preview $restore
if ($id -ceq $restoreId) { throw 'Reused preview' }
$null = Invoke-PreviewCase ($restore + @('-PreviewId',$restoreId)) 'Y'
Assert-TwEqual $before (Read-TwFolder $src -PairOnly) -AllowMissing
'PASS two-file phone simulation, preview, scope/contents drift, explicit confirmation, backups and restore.'
