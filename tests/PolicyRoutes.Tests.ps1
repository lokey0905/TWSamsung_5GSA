#requires -Version 7.4
# 預設只使用合成政策。可選擇提供已知 B 類資料夾，測試情境模擬及檔案不變。
param([string]$BDirectory)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'src/Policy.ps1')

function Assert-SampleRoute([string]$Label, [string]$Xml, [string]$Kind, [string]$SaBase='unknown', [int]$Case=-1) {
    $files = @{}
    if ($Xml) { $files['carrier_policy.xml'] = [Text.Encoding]::UTF8.GetBytes($Xml) }
    $route = Get-TwPolicyRoute -Files $files
    if ($route.Kind -cne $Kind -or $route.SaBase -cne $SaBase -or $route.KnownSample -ne $false -or
        ($Case -ge 0 -and $route.CaseNumber -ne $Case)) {
        throw "FAIL $Label (kind=$($route.Kind), base=$($route.SaBase), case=$($route.CaseNumber), known=$($route.KnownSample))"
    }
}

$tw = '<mcc_list name="tw_mccs"> 466 </mcc_list>'
$sa = '<nr5g_sa_bands base="none" />'
$local = "<rf_band_list name='rf_bands_tw_no_SA'>$sa</rf_band_list>"
$shared = "<rf_band_list name='rf_bands_no_SA_roam'>$sa</rf_band_list>"
$rat = '<rat_capability base="none"><include> G W L 5G </include></rat_capability>'
$location = '<location_mcc_in list="tw_mccs" />'
$sim = '<imsi_mcc_in list="tw_mccs" />'
$fallback = "<case><true/><then><rf_bands list='rf_bands_no_SA_roam'/>$rat</then></case>"
$taiwan = "<case>$location<then><rf_bands list='rf_bands_tw_no_SA'/>$rat</then></case>"
$allow = "<case><all_of>$sim$location</all_of><then><rf_bands base='hardware'/>$rat</then></case>"

# A 與 C 都含共用清單。先命中的台灣條件決定結果。
$a = "<policy><initial>$tw$local$shared</initial><select>$taiwan$fallback</select></policy>"
$trial = $a.Replace($local, $local.Replace($sa, '<nr5g_sa_bands base="hardware" />'))
$c = "<policy><initial>$tw$shared</initial><select>$allow$fallback</select></policy>"
$row = '<policy><initial><rf_bands base="hardware"/><rat_capability base="hardware"/></initial></policy>'
Assert-SampleRoute 'TW restricted' $a A none 1
Assert-SampleRoute 'TW changed, fallback unchanged' $trial A hardware 1
Assert-SampleRoute 'TW SIM and location before fallback' $c C hardware 1
Assert-SampleRoute 'ROW hardware without select' $row C hardware 0

# 有列出 466，卻沒有台灣優先分支。第一個條件僅適用 460。
$homeList = '<mcc_list name="home_mccs">460</mcc_list>'
$other = $allow.Replace('tw_mccs','home_mccs')
$b = "<policy><initial>$tw$homeList$shared</initial><select>$other$fallback</select></policy>"
Assert-SampleRoute 'TW reaches shared fallback' $b B none 2
Assert-SampleRoute 'unsupported earlier condition' ($b.Replace($other, $other.Replace('all_of','unknown_gate'))) Unknown
Assert-SampleRoute 'MCC list includes another location' ($a.Replace(' 466 ', ' 454 466 ')) Unknown
Assert-SampleRoute 'none with included bands' ($a.Replace($sa, '<nr5g_sa_bands base="none"><include>77</include></nr5g_sa_bands>')) Unknown
Assert-SampleRoute 'duplicate RF list' ($a.Replace($local, "$local$local")) Unknown
Assert-SampleRoute 'duplicate MCC list' ($a.Replace($tw, "$tw$tw")) Unknown
Assert-SampleRoute 'empty MCC list' ($b.Replace('>460<','> <')) Unknown
Assert-SampleRoute 'unsupported initial condition' ($b.Replace('<initial>', '<initial><gating/>')) Unknown
Assert-SampleRoute 'no 5G in RAT' ($b.Replace('G W L 5G', 'G W L')) Unknown
Assert-SampleRoute 'unexpected guard' ($b.Replace('<select>','<if><true/><then><stop/></then></if><select>')) Unknown
Assert-SampleRoute 'missing carrier file' '' Unknown

# 補齊所有檔名，確認結構判讀成功仍不會授權未知雜湊寫入。
$fixture = @{}
foreach ($name in $TwFiles) { $fixture[$name] = [Text.Encoding]::UTF8.GetBytes('<policy/>') }
foreach ($sample in @($a, $trial, $b, $c, $row)) {
    $fixture['carrier_policy.xml'] = [Text.Encoding]::UTF8.GetBytes($sample)
    foreach ($verb in 'Apply','Restore') {
        try { $null = Get-TwPlan -Files $fixture -Action $verb -Scope SA }
        catch {
            if ($_.Exception.Message -notmatch '未驗證') { throw }
            continue
        }
        throw "Unexpected $verb for an unverified sample"
    }
}
'PASS synthetic routes A/B/C, ambiguous or missing XML, and strict write checks.'

# 不指定離線來源時，入口必須在載入 ADB 前拒絕。測試使用不存在的 ADB 執行檔。
$entry = Join-Path (Split-Path $PSScriptRoot -Parent) 'TWSamsung_5GSA.ps1'
try {
    & $entry -Action SimulateB -Adb 'test-no-adb.exe' *> $null
    throw 'SimulateB accepted phone mode'
} catch { if ($_.Exception.Message -notmatch '僅限離線') { throw } }
$fixture['carrier_policy.xml'] = [Text.Encoding]::UTF8.GetBytes($b)
try {
    $null = Get-TwBPreview $fixture
    throw 'SimulateB accepted an unverified carrier file'
} catch { if ($_.Exception.Message -notmatch '已核對的 B 類') { throw } }

if ($BDirectory) {
    $original = Read-TwFolder $BDirectory -AllowMissing
    $report = @(Get-TwBPreview $original)
    if ($report.Count -ne 9 -or @($report | Where-Object Changed).Count -ne 2) { throw 'Invalid scenario count' }
    foreach ($sample in $report) {
        $local = $sample.SimPLMN -in '466-92','466-01' -and $sample.LocationMCC -eq '466'
        if ($local -ne $sample.Changed) { throw 'Unexpected scope for Taiwan exception' }
        if ($local -and ($sample.CurrentSA -ne 'none' -or $sample.SimulatedSA -ne 'hardware')) { throw 'Invalid local result' }
        if (!$local -and $sample.CurrentSA -ne $sample.SimulatedSA) { throw 'Other regions must be unchanged' }
    }
    $result = (& $entry -Action SimulateB -InputDirectory $BDirectory *>&1 | Out-String)
    if ($result -notmatch 'B 類離線模擬' -or $result -notmatch '466-92\s+466\s+\d+\s+none\s+hardware') { throw 'Preview CLI failed' }
    Assert-TwEqual $original (Read-TwFolder $BDirectory -AllowMissing) -AllowMissing
    foreach ($verb in 'Apply','Restore') {
        try { $null = Get-TwPlan $original $verb Both; throw "B allowed $verb" }
        catch { if ($_.Exception.Message -notmatch 'B 類只提供離線模擬') { throw } }
    }
    'PASS B preview, 9 scenarios, original bytes preserved and writes blocked.'
}
