#requires -Version 7.4
<#
.SYNOPSIS
檢查、套用或還原台版 S23 Ultra 的台灣 SA 及換卡刷新設定。
.DESCRIPTION
預設 Check 僅讀取。Backup 會把六份檔案存到電腦。Apply / Restore 預設處理兩項，實機操作請先用 -WhatIf。
指定 -InputDirectory 後只處理本機六份 XML，不會存取 ADB 或 COM 埠。
.EXAMPLE
.\TWSamsung_5GSA.ps1 -Action Apply -WhatIf
.EXAMPLE
.\TWSamsung_5GSA.ps1 -Action Restore -Scope Refresh
#>
[CmdletBinding(DefaultParameterSetName='Phone', SupportsShouldProcess, ConfirmImpact='High')]
param(
    [ValidateSet('Check','Backup','Apply','Restore')][string]$Action = 'Check',
    [ValidateSet('Both','SA','Refresh')][string]$Scope = 'Both',
    [Parameter(ParameterSetName='Phone')][ValidateNotNullOrEmpty()][string]$Adb = 'adb.exe',
    [Parameter(ParameterSetName='Phone')][ValidateNotNullOrEmpty()][string]$Serial,
    [Parameter(ParameterSetName='Phone')][ValidatePattern('^COM[1-9][0-9]*$')][string]$Port,
    [Parameter(Mandatory,ParameterSetName='Local')][ValidateNotNullOrEmpty()][string]$InputDirectory,
    [ValidateNotNullOrEmpty()][string]$BackupRoot = (Join-Path $PSScriptRoot 'backups')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'src/Policy.ps1')

$localOnly = $PSCmdlet.ParameterSetName -eq 'Local'
if ($localOnly) {
    $files = Read-TwFolder $InputDirectory
    $target = '離線副本'
    Write-Host '離線模式，僅處理電腦上的副本。'
} else {
    if (-not $IsWindows) { throw '手機連線模式需要 Windows。' }
    . (Join-Path $PSScriptRoot 'src/Device.ps1')
    Initialize-TwPort
    $device = Resolve-TwAdb $Adb $Serial
    $state = Get-TwDeviceState $device
    $com = Resolve-TwPort $device.Serial $Port
    $target = "$($state.Model) / $($state.CSC) / $($state.CP) / $com"
    Write-Host "裝置 $target"
    Write-Host "AP $($state.AP)   Android $($state.Android)   One UI $($state.OneUI)"
    Write-Host "SIM $($state.SIM)   網路 $($state.Network)   Knox $($state.Knox)   Verified Boot $($state.Verified)"
    $files = Get-TwSnapshot $com
}

$states = @(Get-TwStates $files)
$states | Format-Table File,State,Value,Bytes -AutoSize | Out-Host
if ($Action -eq 'Check') {
    if (@($states | Where-Object State -eq 'Unknown').Count) {
        Write-Warning 'Unknown 表示檔案雜湊不在此版 S23 Ultra 實測清單中，無法據此判定 SA 是否可用。'
    }
    Write-Host '唯讀檢查結束。Trial 表示檔案符合修改版，連線制式仍需另行驗證。'
    return
}

$root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BackupRoot)
$run = Join-Path $root ("{0}-{1}-{2}" -f (Get-Date -Format 'yyyyMMdd-HHmmssfff'),$Action,([guid]::NewGuid().ToString('N').Substring(0,8)))
if ($Action -eq 'Backup') {
    if (-not $PSBoundParameters.ContainsKey('Confirm')) { $ConfirmPreference = 'None' }
    if ($PSCmdlet.ShouldProcess($run,'只將六份政策存至電腦')) {
        $ConfirmPreference = 'None'
        Save-TwFolder $run $files
        Write-Host "已驗證備份 $run"
    }
    return
}

$plan = Get-TwPlan $files $Action $Scope
if (-not $plan.Changes.Count) {
    Write-Host '指定項目已符合目標狀態，未寫入。'
    return
}
$plan.Changes | Format-Table File,Attribute,From,To,Offset,Width -AutoSize | Out-Host
if (-not $localOnly) {
    Assert-TwWriteState $state $state $Action
    if (-not (Test-TwCallIdle $device)) { throw '無法確認通話閒置，停止操作。' }
    Write-Warning '將寫入基頻 EFS，可能中斷行動網路。請保持 USB 連線並避免換卡。'
    if ('policies.xml' -in $plan.Changes.File) {
        Write-Warning '換卡刷新選項影響整份電信商政策，範圍包含其他 SIM 和漫遊。'
    }
}

if ($localOnly) {
    $target = "僅建立本機副本 $run"
    if (-not $PSBoundParameters.ContainsKey('Confirm')) { $ConfirmPreference = 'None' }
}
if (-not $PSCmdlet.ShouldProcess($target,"$Action / $Scope")) { return }
$ConfirmPreference = 'None'
$null = New-Item -ItemType Directory -Path $run
Write-Host "本次備份 $run"
Save-TwFolder (Join-Path $run 'before') $files
$plan.Changes | ConvertTo-Json -AsArray | Set-Content -LiteralPath (Join-Path $run 'plan.json') -Encoding utf8
if ($localOnly) {
    Save-TwFolder (Join-Path $run 'after') $plan.After
    Write-Host '離線處理完成，來源未修改。'
    return
}

try {
    $final = Invoke-TwChanges $device $state $com $files $plan $Action $run
} catch {
    Write-Warning "未完成所有驗證，可能已有部分變更。保留 $run 並先以 Check 重讀，請勿直接重試。"
    throw
}
Write-Host "已重新連線比對六份檔案。Knox $($final.Knox)   Verified Boot $($final.Verified)"
Write-Host '檔案已驗證。是否成功註冊 5G SA 需另行確認。'
