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

# 使用替身跑真正的選機流程，包含冷啟動訊息與輸出部分清單後才失敗的情況。
$adb = Join-Path $TwBackupRoot 'fake adb.cmd'
function Set-MenuDevices([string[]]$Rows,[int]$ExitCode=0) {
    $lines = @('@echo off','if not "%1"=="devices" exit /b 2',
        '>&2 echo * daemon not running; starting now at tcp:5037',
        '>&2 echo * daemon started successfully','echo List of devices attached')
    foreach ($row in $Rows) { $lines += "echo $row" }
    $lines += "exit /b $ExitCode"
    [IO.File]::WriteAllLines($adb,[string[]]$lines,[Text.Encoding]::ASCII)
}

$calls = [Collections.Generic.List[string]]::new()
$answers = [Collections.Generic.Queue[string]]::new()
$prompts = [Collections.Generic.List[string]]::new()
$messages = [Collections.Generic.List[string]]::new()
$paths = [Collections.Generic.HashSet[string]]::new()
$previewExit = 0
function Read-Host([string]$Prompt) {
    $prompts.Add($Prompt)
    $answers.Dequeue()
}
function Write-Host([string]$Object,[string]$ForegroundColor) {
    Assert-Menu ($Object -notmatch 'private-marker') 'no folder names or arbitrary metadata in menu'
    $messages.Add($Object)
}
function Invoke-TwMain([string[]]$Options) {
    $index = [array]::IndexOf($Options,'-MenuPreview')
    if ($index -ge 0) {
        Assert-Menu ($Options[-1] -eq '-WhatIf' -and $index -eq $Options.Count-3) 'only preview gets a token'
        $token = $Options[$index+1]
        $path = Get-TwMenuPreviewPath $token
        Assert-Menu ($paths.Add($path) -and !(Test-Path -LiteralPath $path)) 'fresh token'
        $Options = $Options[0..($index-1)] + '-WhatIf'
        if ($previewResult) {
            $WhatIfPreference = $true
            Save-TwMenuPreview $token $previewResult
            Assert-Menu ([IO.File]::ReadAllText($path) -ceq $previewResult) 'status file survives WhatIf'
        }
    }
    $calls.Add(($Options -join '|'))
    $script:mainCode = $previewExit
}
function Test-MenuInput([string[]]$Inputs) {
    $calls.Clear()
    $prompts.Clear()
    $messages.Clear()
    foreach ($item in $Inputs) { $answers.Enqueue($item) }
    Show-TwMenu
    Assert-Menu ($answers.Count -eq 0) 'consume expected answers'
    foreach ($path in $paths) { Assert-Menu (![IO.File]::Exists($path)) 'no preview status file left' }
}
$id = '0123456789ABCDEF'
$previewResult = "Ready:$id"
Set-MenuDevices @("test-1`tdevice","private-marker`toffline","test-2`tdevice")
Test-MenuInput '3','1','2','Y','','0'
Assert-Menu ($calls.Count -eq 2 -and $calls[0] -ceq '-Action|Apply|-Scope|Both|-Serial|test-2|-WhatIf' -and
    $calls[1] -ceq "-Action|Apply|-Scope|Both|-Serial|test-2|-MenuReadyId|$id" -and
    $ErrorActionPreference -eq 'Stop') 'cold startup and multiple devices keep the same selection'
Set-MenuDevices @("private-marker`tdevice") 1
Test-MenuInput '1','','2','','3','1','0'
Assert-Menu (!$calls.Count -and !$serialArgs.Count -and @($messages -match 'adb devices.*失敗').Count -eq 3) 'discard failed partial list and previous selection'
Set-MenuDevices @() 1
Test-MenuInput '3','1','0'
Assert-Menu (!$calls.Count -and @($messages -match 'adb devices.*失敗').Count -eq 1) 'failed enumeration without stdout'
foreach ($row in 'private-marker unauthorized','private-marker offline','') {
    Set-MenuDevices @($row)
    Test-MenuInput '3','1','0'
    Assert-Menu (!$calls.Count -and !$serialArgs.Count -and @($messages -match '已授權').Count -eq 1) 'no authorized device'
}
Set-MenuDevices @("test`tdevice")
Test-MenuInput '1','','2','','0'
Assert-Menu ($calls.Count -eq 2 -and $calls[0] -ceq '-Action|Check|-Serial|test' -and
    $calls[1] -ceq '-Action|Backup|-Serial|test' -and $ErrorActionPreference -eq 'Stop') 'pin single device for read-only operations'
if ($PSVersionTable.PSVersion.Major -ge 7) {
    # 使用主腳本實際的序號核對，僅以替身列舉。換機後不可自動選取新上線的唯一裝置。
    . (Join-Path $base 'src/Device.ps1')
    $pinned = $serialArgs[1]
    Assert-Menu ((Resolve-TwAdb $adb $pinned).Serial -ceq 'test') 'resolve selected device'
    Set-MenuDevices @("other`tdevice","test`toffline")
    $rejected = $false
    try { $null = Resolve-TwAdb $adb $pinned } catch { $rejected = $_.Exception.Message -match '重新預覽' }
    Assert-Menu $rejected 'reject substitution after selection'
    Set-MenuDevices @("test`tdevice") 1
    $rejected = $false
    try { $null = Resolve-TwAdb $adb $pinned } catch { $rejected = $_.Exception.Message -match 'adb devices 失敗' }
    Assert-Menu $rejected 'reject partial output during recheck'
    Set-MenuDevices @("test`tdevice")
}
'PASS menu device selection, daemon startup, nonzero exits, no authorized device and pinned serial.'

$previewResult = "Code:$id"
Test-MenuInput '５','1','1','invalid','0123456789ABCDE0',($id.ToLowerInvariant()),'','0'
$plan = "-Action|RestoreBackup|-Scope|Both|-BackupDirectory|$after|-Serial|test"
Assert-Menu ($calls.Count -eq 2 -and $calls[0] -ceq "$plan|-WhatIf" -and
    $calls[1] -ceq "$plan|-PreviewId|$id") 'preview before matching backup restore'
Assert-Menu (!($prompts -match 'Y/N') -and @($prompts -match '16 碼').Count -eq 3 -and
    @($messages -match '預覽碼輸入錯誤').Count -eq 2) 'retry typos in place without Y/N or another preview'
Test-MenuInput '5','2','9',('"' + $legacy + '"'),'','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0] -ceq
    "-Action|RestoreBackup|-Scope|SA|-BackupDirectory|$legacy|-Serial|test|-WhatIf") 'manual path and blank ID cancel'
Test-MenuInput '3','3',$id,'','0'
Assert-Menu ($calls.Count -eq 2 -and $calls[1] -ceq "-Action|Apply|-Scope|Refresh|-Serial|test|-PreviewId|$id") 'apply with preview code'
Test-MenuInput '4','1','2','1','','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0] -ceq
    "-Action|Restore|-Scope|Both|-OriginalDirectory|$before|-Serial|test|-WhatIf") 'original restore'
$previewExit = 1
Test-MenuInput '5','1','1','','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0].EndsWith('|-WhatIf')) 'failed preview'
$previewExit = 0
Test-MenuInput '5','1','0','0'
Assert-Menu ($calls.Count -eq 0) 'cancel folder selection'
$previewResult = "Ready:$id"
Test-MenuInput '3','1','Y','','0'
Assert-Menu ($calls.Count -eq 2 -and $calls[0] -ceq '-Action|Apply|-Scope|Both|-Serial|test|-WhatIf' -and
    $calls[1] -ceq "-Action|Apply|-Scope|Both|-Serial|test|-MenuReadyId|$id" -and
    @($prompts -match 'Y/N').Count -eq 1 -and !($prompts -match '預覽碼') -and
    !($messages -match $id)) 'known pair bound without showing the ID'
Test-MenuInput '4','3','1','Y','','0'
Assert-Menu ($calls.Count -eq 2 -and $calls[1] -ceq "-Action|Restore|-Scope|Refresh|-Serial|test|-MenuReadyId|$id") 'known restore uses the binding too'
foreach ($answer in 'N','') {
    Test-MenuInput '4','3','1',$answer,'0'
    Assert-Menu ($calls.Count -eq 1 -and $calls[0].Contains('|Refresh|')) 'cancel with N or Enter'
}
Test-MenuInput '5','1','1','','0'
Assert-Menu ($calls.Count -eq 1 -and !($prompts -match 'Y/N')) 'restore backup always needs code'
$previewResult = 'Unchanged'
Test-MenuInput '3','2','0'
Assert-Menu ($calls.Count -eq 1 -and !($prompts -match 'Y/N|預覽碼|Enter')) 'return without confirmation for no changes'
foreach ($previewResult in '','Code:invalid','Ready','Ready:1234',"Ready:$id-extra",'Unexpected') {
    Test-MenuInput '3','1','','0'
    Assert-Menu ($calls.Count -eq 1 -and !($prompts -match 'Y/N|預覽碼') -and
        @($messages -match '請重新預覽').Count -eq 1) 'missing or invalid result stops'
}
Test-MenuInput '6','1','1','0','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0] -ceq "-InputDirectory|$after|-Action|Check") 'offline menu'
foreach ($n in 1..6) { $null = New-MenuFixture "older-$n" }
$previewResult = "Code:$id"
Test-MenuInput '5','1','N','P','1','','0'
Assert-Menu ($calls.Count -eq 1 -and $calls[0] -ceq "$plan|-WhatIf") 'backup pages'
'PASS menu: private backup list, paging, preview handoff, retry, cancellation, cleanup and offline routing.'
