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
$trial = Read-TwFolder $TrialDirectory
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
Assert-TwEqual $trial $full.After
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
foreach ($leaf in $TwFiles) {
    $bad = $stock.Clone()
    $bad[$leaf] = $stock[$leaf].Clone()
    $bad[$leaf][7] = $bad[$leaf][7] -bxor 1
    Assert-Fails { Get-TwPlan $bad Apply Both } $leaf
    Assert-Fails { Get-TwPlan $bad Restore Both } $leaf
}
Assert-TwEqual $stock (Read-TwFolder $OriginalDirectory)
Write-Host 'PASS 策略比對、兩種順序、各範圍、重複執行與六份異常檔案'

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
Assert-TwEqual $trial (Read-TwFolder $TrialDirectory)
Write-Host 'PASS 離線入口 Check、WhatIf、Backup、Apply、Restore 及來源檔不變'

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
    CSC='BRI'; USB='acm,diag,adb'; UID='2000'; Knox='0'; Locked='1'; Verified='green'
    Boot=[guid]::NewGuid().ToString(); SIM='LOADED,ABSENT'; SimOperator='46692,'; Operator='46692,'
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
function Get-TwDeviceState { return $testState }
function Test-TwCallIdle { return $sim.Idle }
function Open-TwPort([string]$Name,[bool]$Writable) {
    $sim.Opened++
    $port = [pscustomobject]@{ Memory=$sim; Writable=$Writable }
    $port | Add-Member ScriptMethod Dispose { $this.Memory.Closed++ }
    $port | Add-Member ScriptMethod Read {
        param($Leaf)
        return ,$this.Memory.Files[$Leaf]
    }
    $port | Add-Member ScriptMethod Replace {
        param($Leaf,$Source,$Dest)
        if (-not $this.Writable) { throw 'read-only' }
        $this.Memory.Calls++
        if ($this.Memory.Fault -eq 'second' -and $this.Memory.Calls -eq 2) { throw 'simulated timeout' }
        if ($this.Memory.Fault -eq 'dropped') { return }
        $this.Memory.Files[$Leaf] = $Dest
    }
    return $port
}
$stub = [pscustomobject]@{ Serial='TEST-DEVICE' }
function Invoke-TestChange {
    Invoke-TwChanges $stub $testState 'COM91' $stock $full Apply (New-TestFolder)
}
foreach ($fault in @('none','drift','second','dropped','call')) {
    $sim = @{ Files=$stock.Clone(); Opened=0; Closed=0; Calls=0; Fault=$fault; Idle=($fault -ne 'call') }
    switch ($fault) {
        'none' {
            $null = Invoke-TestChange
            Assert-TwEqual $trial $sim.Files
            Assert-True ($sim.Calls -eq 2 -and $sim.Opened -eq 3) 'one write per file, separate final read'
        }
        'drift' {
            $sim.Files['carrier_policy.xml'] = $trial['carrier_policy.xml']
            Assert-Fails { Invoke-TestChange } '完整檔案比對失敗'
            Assert-True ($sim.Calls -eq 0) 'changed since confirmation'
        }
        'second' {
            Assert-Fails { Invoke-TestChange } 'simulated timeout'
            Assert-True ($sim.Calls -eq 2) 'no retry'
            Assert-TwEqual $stock (Get-TwPlan $sim.Files Restore Both).After
        }
        'dropped' {
            Assert-Fails { Invoke-TestChange } '完整檔案比對失敗'
            Assert-True ($sim.Calls -eq 1) 'bad readback stops next write'
        }
        'call' {
            Assert-Fails { Invoke-TestChange } '通話閒置'
            Assert-True ($sim.Opened -eq 0) 'no connection during call'
        }
    }
    Assert-True ($sim.Opened -eq $sim.Closed) "dispose on $fault"
}
Write-Host 'PASS 模擬連線、寫前漂移、第二項中斷、寫後比對及無重試'

# S23+ 使用相同的六檔，但裝置、韌體與卡槽狀態獨立核對。
$testState.Model = 'SM-S9160'
$testState.AP = 'S9160ZHS6EZA1'
$testState.CP = 'S9160ZCS6EZA1'
$testState.SIM = 'LOADED,UNKNOWN'
$testState | Add-Member -NotePropertyName DisabledSlotProof -NotePropertyValue ('B' * 64)
$sim = @{ Files=$stock.Clone(); Opened=0; Closed=0; Calls=0; Fault='none'; Idle=$true }
foreach ($step in 'Apply SA','Apply Refresh','Restore Refresh','Restore SA','Apply Both','Restore Both') {
    $verb,$scope = $step.Split(' ')
    $source = $sim.Files.Clone()
    $plan = Get-TwPlan $source $verb $scope
    $prior = $sim.Calls
    $null = Invoke-TwChanges $stub $testState 'COM91' $source $plan $verb (New-TestFolder)
    Assert-TwEqual $plan.After $sim.Files
    Assert-True (($sim.Calls - $prior) -eq $plan.Changes.Count -and $sim.Opened -eq $sim.Closed) "S23+ $step"
    if ($step -in 'Apply Refresh','Apply Both') { Assert-TwEqual $trial $sim.Files }
    if ($step -in 'Restore SA','Restore Both') { Assert-TwEqual $stock $sim.Files }
}
$changedSlot = $testState.PSObject.Copy()
$changedSlot.DisabledSlotProof = 'A' * 64
$opens = $sim.Opened
Assert-Fails { Invoke-TwChanges $stub $changedSlot 'COM91' $stock $full Apply (New-TestFolder) } ''
Assert-True ($sim.Opened -eq $opens) 'changed S23+ SIM proof blocked before write'
Write-Host 'PASS S23+ 模擬分項與雙項寫入、還原及卡槽證據變動'
