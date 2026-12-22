#requires -Version 7.4
<#
.SYNOPSIS
檢查與備份 Samsung 高通機型的 SA 政策，依 carrier_policy.xml 與 policies.xml 的台灣分支及載入條件套用或還原。
.DESCRIPTION
預設 Check 僅讀取。Backup 會把實際讀到的政策存到電腦。A、B 類的 Apply / Restore 預設同時處理 SA 與換卡刷新。只改一項可指定 -Scope SA 或 -Scope Refresh。實機操作請先用 -WhatIf。
新組合寫入手機須先用 -WhatIf 預覽，再以 -PreviewId 指定預覽碼並確認。還原新組合請指定 -OriginalDirectory 指向套用前的兩份原始檔。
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
    [ValidateNotNullOrEmpty()][string]$OriginalDirectory,
    [Parameter(ParameterSetName='Phone')][ValidatePattern('^[A-Fa-f0-9]{16}$')][string]$PreviewId,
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
if ($OriginalDirectory -and $Action -ne 'Restore') { throw '-OriginalDirectory 僅用於 Restore。' }
if ($PreviewId -and $readOnly) { throw '-PreviewId 僅用於 Apply 或 Restore。' }
if ($Action -eq 'SimulateB' -and !$localOnly) { throw 'SimulateB 僅限離線，請指定 -InputDirectory。' }
if ($localOnly) {
    $files = Read-TwFolder $InputDirectory -AllowMissing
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
        # 取得政策前先檢查開機及 SIM 狀態。
        Assert-TwWriteState $state $state $Action
    }
    $com = Resolve-TwPort $device.Serial $Port
    $target += " / $com"
    Write-Host "已配對診斷埠 $com"
    Initialize-TwPort
    $files = Get-TwSnapshot $com -AllowMissing:$readOnly -PairOnly:(!$readOnly)
}

$states = @(Get-TwStates $files -PairOnly:(!$readOnly))
$states | Format-Table File,State,Value,Bytes -AutoSize | Out-String | Write-Host
if ($readOnly) {
    Write-Host "台灣 SA（模擬 466-92 在 MCC 466，僅分析 carrier_policy.xml）：$(Get-TwCarrierSummary $files)"
    Write-Host "換卡刷新：$(Get-TwRefreshSummary $files)"
    $profile = Get-TwProfileName $files
    if ($profile) {
        Write-Host "兩份目標檔符合已驗證組合 $profile，讀到 $($files.Count) / $($TwFiles.Count) 份政策。"
    } elseif ((Get-TwPolicyRoute $files).Kind -ceq 'C') {
        Write-Host 'C 類無需修改，僅提供檢查與備份。'
    } else {
        try {
            $candidate = Get-TwPlan $files Apply Both
            Write-Host "新 XML 組合，$($candidate.Kind) 類。實機寫入前請先用 -WhatIf 預覽並核對變更。"
        } catch { Write-Warning "無法產生雙項套用計畫。$($_.Exception.Message)" }
    }
    Write-Host '政策檔的狀態無法單獨證明已註冊 5G SA。'
    if ($Action -eq 'Check') { return }
    if ($Action -eq 'SimulateB') {
        $preview = Get-TwBPreview $files
        Write-Host 'B 類離線模擬。比較開放跨區共用清單的影響，包含在台外國卡與海外漫遊。未產生修改檔。'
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

$originals = if ($OriginalDirectory) { Read-TwFolder $OriginalDirectory -PairOnly }
$plan = Get-TwPlan $files $Action $Scope -OriginalFiles $originals
$partial = $files.Count -lt $TwFiles.Count
Write-Host "政策組合 $($plan.Profile) / $($plan.Kind) 類，範圍 $Scope"
if (-not $plan.Changes.Count) {
    Write-Host '指定項目已符合目標狀態，未寫入。'
    return
}
if ($plan.Structural) {
    Write-Warning '依 XML 結構處理，請核對台灣分支與下列差異。還原須保留套用前的 before 資料夾。'
    Write-Host (Get-TwCarrierSummary $files)
    Write-Host "換卡刷新：$(Get-TwRefreshSummary $files)"
    foreach ($name in $TwTargets) {
        Write-Host "$name SHA-256 $(Get-TwHash $files[$name]) → $(Get-TwHash $plan.After[$name])"
    }
}
$plan.Changes | Format-Table File,List,Attribute,From,To,Offset,Width -AutoSize | Out-String -Width 150 | Write-Host
if ($plan.Kind -ceq 'B' -and 'carrier_policy.xml' -in $plan.Changes.File) {
    Write-Warning 'B 類調整 rf_bands_no_SA_roam，會影響使用此清單的其他地區與漫遊。'
    $target += ' / B 類跨區共用 SA'
}
if ('policies.xml' -in $plan.Changes.File) {
    $refreshTarget = Get-TwRefreshSummary $plan.After
    Write-Warning "換卡刷新將改為 $refreshTarget，影響整份電信商政策，包含其他 SIM 和漫遊。"
    $target += " / refresh_on_sim_change=$refreshTarget"
}
if (-not $localOnly) {
    if (-not (Test-TwCallIdle $device)) { throw '無法確認通話閒置，停止操作。' }
    if ($plan.Kind -ceq 'B') { Write-Warning 'B 類主腳本的實機寫入與還原流程尚未完整驗證。' }
    Write-Warning '寫入基頻 EFS 可能中斷行動網路。請保持 USB 連線並避免換卡。'
}

if ($localOnly) {
    $target = "僅建立本機副本 $run"
    if (-not $PSBoundParameters.ContainsKey('Confirm')) { $ConfirmPreference = 'None' }
}
$requirePreview = !$localOnly -and ($plan.Structural -or $PreviewId)
if ($requirePreview) {
    $id = Get-TwPreviewId $device $state $files $plan $Action $Scope
    if ($WhatIfPreference) {
        Write-Host "實機確認時沿用相同參數，將 -WhatIf 換成 -PreviewId $id。"
    } elseif (!$PreviewId -or $PreviewId -ne $id) {
        throw '新組合須先加上 -WhatIf 預覽。未提供預覽碼或預覽內容已變更，請重新預覽。'
    }
    # 使用不可被 -Confirm:$false 略過的互動確認。WhatIf 仍須先由 ShouldProcess 攔下。
    $ConfirmPreference = 'None'
}
if (-not $PSCmdlet.ShouldProcess($target,"$Action / $Scope")) { return }
if ($requirePreview -and !$PSCmdlet.ShouldContinue("確定對 $target 執行 $Action / $Scope？","已核對預覽碼 $id，將寫入基頻政策")) { return }
$ConfirmPreference = 'None'
$null = New-Item -ItemType Directory -Path $run
Write-Host "本次備份 $run"
Save-TwFolder (Join-Path $run 'before') $files -AllowMissing:$partial -PairOnly:(!$localOnly)
$plan.Changes | ConvertTo-Json -AsArray | Set-Content -LiteralPath (Join-Path $run 'plan.json') -Encoding utf8
if ($localOnly) {
    Save-TwFolder (Join-Path $run 'after') $plan.After -AllowMissing:$partial
    Write-Host '離線處理完成，來源未修改。'
    return
}

try {
    $final = Invoke-TwChanges $device $state $com $files $plan $Action $run
} catch {
    Write-Warning "未完成所有驗證，可能已有部分變更。保留 $run 並先以 Check 重讀，請勿直接重試。"
    throw
}
Write-Host "已重新連線並逐位元組比對兩份目標檔。Knox $($final.Knox)   Verified Boot $($final.Verified)"
Write-Host '檔案已驗證。是否成功註冊 5G SA 需另行確認。'
