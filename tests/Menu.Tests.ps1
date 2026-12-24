#requires -Version 5.1
# 以模擬輸入與參數記錄測試 Windows PowerShell 選單，不呼叫 adb 或主腳本。
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$base = Split-Path $PSScriptRoot -Parent
. (Join-Path $base 'src/Menu.ps1')
$TwBackupRoot = Join-Path $base ('work/tests/' + [guid]::NewGuid().ToString('N'))

function Assert-Menu([bool]$Condition,[string]$Why) {
    if (!$Condition) { throw "FAIL $Why" }
}
function New-MenuFixture([string]$Relative,[switch]$Partial) {
    $dir = [IO.Directory]::CreateDirectory((Join-Path $TwBackupRoot $Relative)).FullName
    Set-Content -LiteralPath (Join-Path $dir 'policies.xml') -Value '<policy_list/>'
    if (!$Partial) { Set-Content -LiteralPath (Join-Path $dir 'carrier_policy.xml') -Value '<policy/>' }
    $dir
}
$before = New-MenuFixture 'test-Apply-a/before'
$after = New-MenuFixture 'test-Apply-a/after'
$backup = New-MenuFixture 'test-Backup-b'
$partial = New-MenuFixture 'partial' -Partial
$legacy = New-MenuFixture 'legacy/private-marker/Ａ Ｂ[1]/original'
@{
    Model='SM-S9160'; AP='S9160ZHS6EZA1'; CP='S9160ZHS6EZA2'; Kind='A'
    CreatedUtc='2099-01-01T02:03:04Z'; SA='hardware'; Refresh='false'; Extra='private-marker'
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $after 'backup.json') -Encoding UTF8
@('File,Value','carrier_policy.xml,none','policies.xml,true') |
    Set-Content -LiteralPath (Join-Path $legacy 'SHA256.csv') -Encoding UTF8
Set-Content -LiteralPath (Join-Path $before 'backup.json') -Value '{' -Encoding UTF8
@{ Model='private-marker'; AP='private-marker'; SA='private-marker' } |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $backup 'backup.json') -Encoding UTF8

$records = @(Get-TwMenuBackups)
Assert-Menu ($records.Count -eq 4 -and $records[0].Path -eq $after) 'sort new metadata, skip partial pairs'
Assert-Menu ($records[0].Label -match 'after.*SM-S9160.*AP S9160ZHS6EZA1.*CP S9160ZHS6EZA2' -and
    $records[0].Settings -match '類別 A.*SA hardware.*換卡刷新 false') 'metadata fields'
Assert-Menu (($records | Where-Object Path -eq $legacy).Settings -match 'SA none.*換卡刷新 true') 'legacy CSV'
Assert-Menu (($records | Where-Object Path -eq $backup).Label -match 'Backup.*未知' -and
    ($records | Where-Object Path -eq $before).Settings -match 'SA 未知') 'bad metadata'
Assert-Menu ((Get-TwMenuBackups -BeforeApply).Path -eq $before) 'original selection'
Assert-Menu ($partial -in (Get-TwMenuBackups -Offline).Path) 'partial backup in offline mode'

$calls = [Collections.Generic.List[string]]::new()
$answers = [Collections.Generic.Queue[string]]::new()
$previewExit = 0
function Read-Host([string]$Prompt) { $answers.Dequeue() }
function Write-Host([string]$Object,[string]$ForegroundColor) {
    Assert-Menu ($Object -notmatch 'private-marker') 'no folder names or arbitrary metadata in menu'
}
function Select-TwSerial { $script:serialArgs = @('-Serial','test'); return $true }
function Invoke-TwMain([string[]]$Options) {
    $calls.Add(($Options -join '|'))
    $script:mainCode = $previewExit
}
function Test-MenuInput([string[]]$Inputs) {
    $calls.Clear()
    foreach ($item in $Inputs) { $answers.Enqueue($item) }
    Show-TwMenu
    Assert-Menu ($answers.Count -eq 0) 'consume expected answers'
}
$id = '0123456789ABCDEf'
Test-MenuInput '５','1','1','Y','invalid',$id,'','0'
$plan = "-Action|RestoreBackup|-Scope|Both|-BackupDirectory|$after|-Serial|test"
Assert-Menu ($calls.Count -eq 2 -and $calls[0] -ceq "$plan|-WhatIf" -and
    $calls[1] -ceq "$plan|-PreviewId|$id") 'preview before matching backup restore'
Test-MenuInput '5','2','9',('"' + $legacy + '"'),'Y','','','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0] -ceq
    "-Action|RestoreBackup|-Scope|SA|-BackupDirectory|$legacy|-Serial|test|-WhatIf") 'manual path and blank ID cancel'
Test-MenuInput '5','3','1','N','','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0].Contains('|Refresh|')) 'decline refresh-only preview'
$previewExit = 1
Test-MenuInput '5','1','1','','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0].EndsWith('|-WhatIf')) 'failed preview'
$previewExit = 0
Test-MenuInput '5','1','0','','0'
Assert-Menu ($calls.Count -eq 0) 'cancel folder selection'
Test-MenuInput '4','1','2','1','N','','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0] -ceq
    "-Action|Restore|-Scope|Both|-OriginalDirectory|$before|-Serial|test|-WhatIf") 'original restore'
Test-MenuInput '6','1','1','0','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0] -ceq "-InputDirectory|$after|-Action|Check") 'offline menu'
foreach ($n in 1..6) { $null = New-MenuFixture "older-$n" }
Test-MenuInput '5','1','N','P','1','N','','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0] -ceq "$plan|-WhatIf") 'backup pages'
'PASS menu: safe backup list, manual path, paging, restore scopes, confirmation and offline routing.'
