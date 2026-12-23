#requires -Version 7.4
# 全部都是合成 XML，不存取手機、序列埠或使用者樣本。
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$base = Split-Path $PSScriptRoot -Parent
. (Join-Path $base 'src/Policy.ps1')
$entry = Join-Path $base 'TWSamsung_5GSA.ps1'
$scratch = Join-Path $base ('work/tests/' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $scratch

function Assert-ReadOnlyResult([bool]$Result,[string]$Label) {
    if (-not $Result) { throw "FAIL $Label" }
}
function Assert-ReadOnlyFailure([scriptblock]$Code,[string]$Pattern) {
    try { & $Code *> $null }
    catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        return
    }
    throw "Unexpected success: $Pattern"
}
function Get-SampleBytes([string]$Text) {
    return ,([Text.Encoding]::UTF8.GetBytes($Text))
}
$fixture = @{}
foreach ($f in $TwFiles) { $fixture[$f] = Get-SampleBytes '<policy/>' }
$fixture['policies.xml'] = Get-SampleBytes '<policy_list><policy file="/policyman/carrier_policy.xml" refresh_on_sim_change="false"/></policy_list>'
$fixture['carrier_policy.xml'] = Get-SampleBytes '<policy><initial><rf_band_list name="rf_bands_tw_no_SA"><nr5g_sa_bands base="none"/></rf_band_list></initial></policy>'
Assert-ReadOnlyResult ((Get-TwRefreshSummary $fixture) -ceq 'false') 'read unknown refresh field'
Assert-ReadOnlyResult ((Get-TwCarrierSummary $fixture) -match '待確認.*base=none') 'never authorize by matching node'
foreach ($verb in 'Apply','Restore') {
    Assert-ReadOnlyFailure { Get-TwPlan $fixture $verb SA } '未驗證'
}

foreach ($name in $TwFiles) {
    $partial = $fixture.Clone()
    $partial.Remove($name)
    $dir = Join-Path $scratch $name
    Save-TwFolder $dir $partial -AllowMissing
    $copy = Read-TwFolder $dir -AllowMissing
    Assert-TwEqual $partial $copy -AllowMissing
    Assert-ReadOnlyResult ($copy.Count -eq 5) 'five files only'
    Assert-ReadOnlyResult (-not (Test-Path -LiteralPath (Join-Path $dir $name))) 'no placeholder XML'
    $rows = @(Import-Csv -LiteralPath (Join-Path $dir 'SHA256.csv'))
    $missing = @($rows | Where-Object State -eq 'Missing')
    Assert-ReadOnlyResult ($rows.Count -eq 6 -and $missing.Count -eq 1 -and
        $missing[0].File -eq $name -and -not $missing[0].SHA256 -and -not $missing[0].Bytes) 'missing manifest row'
    Assert-ReadOnlyFailure { Read-TwFolder $dir } '缺少必要檔案'
    if ($name -cin $TwTargets) {
        Assert-ReadOnlyFailure { Read-TwFolder $dir -AllowMissing -PairOnly } '缺少必要檔案'
    }
    $reason = if ($name -cin $TwTargets) { '缺少必要檔案' } else { '未驗證' }
    Assert-ReadOnlyFailure { Get-TwPlan $copy Apply Both } $reason
    Assert-ReadOnlyFailure { Save-TwFolder ($dir + '-strict') $copy } '必須備齊'
    Assert-ReadOnlyFailure { Assert-TwEqual $copy $fixture -AllowMissing } '比對失敗'
    if ($name -eq 'carrier_policy.xml') {
        Assert-ReadOnlyResult ((Get-TwCarrierSummary $copy) -match '插卡') 'SIM hint'
    }
}

$source = Join-Path $scratch 'pre.xml'
$backup = Join-Path $scratch 'backup'
$argsLocal = @{InputDirectory=$source;BackupRoot=$backup}
$summary = & $entry @argsLocal -Action Check *>&1 | Out-String
Assert-ReadOnlyResult ($summary -match '未查詢手機的網路註冊' -and $summary -notmatch '已註冊 5G SA|即時註冊') 'offline status'
Assert-ReadOnlyResult ($summary -match '頻段政策\s+待確認' -and $summary -notmatch '頻段政策\s+(受限|已允許)') 'unknown route despite a matching node'
Assert-ReadOnlyResult ($summary -match '5 / 6 份，缺少輔助檔 pre.xml' -and $summary -match '換卡刷新\s+已關閉（false）') 'auxiliary file and refresh'
foreach ($target in $TwTargets) {
    $summary = & $entry -InputDirectory (Join-Path $scratch $target) *>&1 | Out-String
    Assert-ReadOnlyResult ($summary.Contains("缺少 $target，無法核對修改組合") -and
        $summary -notmatch '不影響目標檔比對|已知樣本|只處理 5G SA') "missing target $target"
}
& $entry @argsLocal -Action Backup -WhatIf *> $null
foreach ($verb in 'Apply','Restore') {
    Assert-ReadOnlyFailure { & $entry @argsLocal -Action $verb -WhatIf } '未驗證'
}
Assert-ReadOnlyResult (-not (Test-Path -LiteralPath $backup)) 'no output for check, preview or failed plan'
& $entry @argsLocal -Action Backup *> $null
$result = @(Get-ChildItem -LiteralPath $backup -Directory)
Assert-ReadOnlyResult ($result.Count -eq 1) 'one backup'
Assert-TwEqual $partial (Read-TwFolder $result[0].FullName -AllowMissing) -AllowMissing

$empty = Join-Path $scratch 'empty'
$null = New-Item -ItemType Directory -Path $empty
$blank = Join-Path $scratch 'blank-output'
& $entry -InputDirectory $empty *> $null
Assert-ReadOnlyFailure { & $entry -InputDirectory $empty -Action Backup -BackupRoot $blank } '不建立空備份'
Assert-ReadOnlyResult (-not (Test-Path -LiteralPath $blank)) 'empty backup refused'
$xmlFile = Join-Path $empty 'pre.xml'
[IO.File]::WriteAllBytes($xmlFile, [byte[]]@())
Assert-ReadOnlyFailure { Read-TwFolder $empty -AllowMissing } '大小不符'
[IO.File]::WriteAllBytes($xmlFile, [byte[]]::new(131073))
Assert-ReadOnlyFailure { Read-TwFolder $empty -AllowMissing } '大小不符'

foreach ($invalid in '<x>', '<!DOCTYPE a [<!ENTITY b "test">]><a>&b;</a>') {
    $bad = Get-SampleBytes $invalid
    Assert-ReadOnlyResult ((Get-TwCarrierSummary @{'carrier_policy.xml'=$bad}) -match '待確認') 'unreadable XML'
    Assert-ReadOnlyResult ((Get-TwRefreshSummary @{'policies.xml'=$bad}) -eq '無法確認') 'unreadable refresh'
}
'PASS read-only policy: missing, unknown, empty, manifest, safe XML, exact offline backup and strict writes.'
