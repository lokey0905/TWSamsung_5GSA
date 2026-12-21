#requires -Version 7.4
<#
.SYNOPSIS
檢查與備份 Samsung 高通機型的 SA 政策，在指定的台版 S23 Ultra / S23+ 上套用或還原。
.DESCRIPTION
預設 Check 僅讀取。Backup 會把實際讀到的政策存到電腦。Apply / Restore 預設處理兩項，實機操作請先用 -WhatIf。
指定 -InputDirectory 後只處理本機 XML，不會存取 ADB 或 COM 埠。SimulateB 只做離線情境模擬。
.EXAMPLE
.\TWSamsung_5GSA.ps1 -Action Apply -WhatIf
.EXAMPLE
.\TWSamsung_5GSA.ps1 -Action Restore -Scope Refresh
#>
[CmdletBinding(DefaultParameterSetName='Phone', SupportsShouldProcess, ConfirmImpact='High')]
param(
    [ValidateSet('Check','Backup','Apply','Restore','SimulateB')][string]$Action = 'Check',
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

$readOnly = $Action -in 'Check','Backup','SimulateB'
$localOnly = $PSCmdlet.ParameterSetName -eq 'Local'
if ($Action -eq 'SimulateB' -and !$localOnly) { throw 'SimulateB 僅限離線，請指定 -InputDirectory。' }
if ($localOnly) {
    $files = Read-TwFolder $InputDirectory -AllowMissing:$readOnly
    $target = '離線副本'
    Write-Host '離線模式，僅處理電腦上的副本。'
} else {
    if (-not $IsWindows) { throw '手機連線模式需要 Windows。' }
    . (Join-Path $PSScriptRoot 'src/Device.ps1')
    $device = Resolve-TwAdb $Adb $Serial
    $state = Get-TwDeviceState $device -AllowNoDiag:($Action -eq 'Check') -ForApply:($Action -eq 'Apply')
    $target = "$($state.Model) / $($state.CSC) / $($state.CP)"
    Write-Host "裝置 $target"
    Write-Host "AP $($state.AP)   Android $($state.Android)   One UI $($state.OneUI)"
    Write-Host "SIM $($state.SIM)   網路 $($state.Network)   Knox $($state.Knox)   Verified Boot $($state.Verified)"
    if ($readOnly) {
        . (Join-Path $PSScriptRoot 'src/Registration.ps1')
        Write-Host (Get-TwRegistration $device)
        if (($state.USB -split ',') -notcontains 'diag') {
            Write-Warning '僅完成 ADB 狀態檢查，未讀取 EFS。讀取政策需啟用 DM + MODEM + ADB。'
            return
        }
    } else {
        # 在開啟診斷連線前先排除未支援的寫入目標。
        Assert-TwWriteState $state $state $Action
    }
    $com = Resolve-TwPort $device.Serial $Port
    $target += " / $com"
    Write-Host "已配對診斷埠 $com"
    Initialize-TwPort
    $files = Get-TwSnapshot $com -AllowMissing:$readOnly
}

$states = @(Get-TwStates $files)
$states | Format-Table File,State,Value,Bytes -AutoSize | Out-String | Write-Host
if ($readOnly) {
    Write-Host "台灣 SA（模擬 466-92 在 MCC 466，僅分析 carrier_policy.xml）：$(Get-TwCarrierSummary $files)"
    Write-Host "換卡刷新：$(Get-TwRefreshSummary $files)"
    if ($files.Count -ne $TwFiles.Count) {
        Write-Warning "讀到 $($files.Count) / $($TwFiles.Count) 份政策。Missing 表示查無檔案，缺檔時不允許套用或還原。"
    }
    if (@($states | Where-Object State -eq 'Unknown').Count) {
        Write-Warning 'Unknown 表示雜湊不在 S23 Ultra / S23+ 寫入清單。不可套用或還原。'
    }
    Write-Host '政策檔的狀態無法單獨證明已註冊 5G SA。'
    if ($Action -eq 'Check') { return }
    if ($Action -eq 'SimulateB') {
        $preview = Get-TwBPreview $files
        Write-Host 'B 類離線模擬。僅假設台灣 SIM 在台灣時開放 SA，保留其他地區的結果。未產生修改檔。'
        $preview | Format-Table SimPLMN,LocationMCC,CaseNumber,CurrentSA,SimulatedSA,Changed -AutoSize | Out-String | Write-Host
        return
    }
}

$root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BackupRoot)
$run = Join-Path $root ("{0}-{1}-{2}" -f (Get-Date -Format 'yyyyMMdd-HHmmssfff'),$Action,([guid]::NewGuid().ToString('N').Substring(0,8)))
if ($Action -eq 'Backup') {
    if (-not $PSBoundParameters.ContainsKey('Confirm')) { $ConfirmPreference = 'None' }
    if (-not $files.Count) { throw '未讀到任何政策檔，不建立空備份。' }
    if ($PSCmdlet.ShouldProcess($run,"將讀到的 $($files.Count) 份政策存至電腦")) {
        $ConfirmPreference = 'None'
        Save-TwFolder $run $files -AllowMissing
        Write-Host "已核對 $($files.Count) / $($TwFiles.Count) 份政策備份 $run"
    }
    return
}

$plan = Get-TwPlan $files $Action $Scope
if (-not $plan.Changes.Count) {
    Write-Host '指定項目已符合目標狀態，未寫入。'
    return
}
$plan.Changes | Format-Table File,Attribute,From,To,Offset,Width -AutoSize | Out-String | Write-Host
if (-not $localOnly) {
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
