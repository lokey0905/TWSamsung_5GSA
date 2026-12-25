#requires -Version 7.4
<#
.SYNOPSIS
檢查與備份 Samsung 高通機型的 SA 政策，依 carrier_policy.xml 與 policies.xml 的台灣分支及載入條件套用或還原。
.DESCRIPTION
預設 Check 僅讀取。Backup 會把實際讀到的政策存到電腦。A、B 類的 Apply / Restore 預設同時處理 SA 與換卡刷新。只改一項可指定 -Scope SA 或 -Scope Refresh。實機操作請先用 -WhatIf。
新組合寫入手機須先用 -WhatIf 預覽，再以 -PreviewId 指定預覽碼並確認。還原新組合請指定 -OriginalDirectory 指向套用前的兩份原始檔。
預覽不建立備份。最後確認須輸入 Y，直接按 Enter 取消。確認寫入後，會先自動備份再修改。
診斷介面預設先以唯讀方式配對。指定 -Port 時只使用該埠。使用 MI_03 寫入須先取得預覽碼。
RestoreBackup 會依 -BackupDirectory 內的兩份政策還原指定設定。實機須使用預覽碼，重新啟用任一設定時也會檢查 SIM 與網路。
指定 -InputDirectory 後只處理本機 XML，不會存取 ADB 或 COM 埠。SimulateB 只做離線情境模擬。
.EXAMPLE
.\TWSamsung_5GSA.ps1 -Action Apply -WhatIf
.EXAMPLE
.\TWSamsung_5GSA.ps1 -Action Restore -Scope Refresh
.EXAMPLE
.\TWSamsung_5GSA.ps1 -Action RestoreBackup -BackupDirectory .\backups\example\after -WhatIf
#>
[CmdletBinding(DefaultParameterSetName='Phone', SupportsShouldProcess, ConfirmImpact='High')]
param(
    [ValidateSet('Check','Backup','Apply','Restore','RestoreBackup','SimulateB')][string]$Action = 'Check',
    [ValidateSet('Both','SA','Refresh')][string]$Scope = 'Both',
    [ValidateNotNullOrEmpty()][string]$OriginalDirectory,
    [ValidateNotNullOrEmpty()][string]$BackupDirectory,
    [Parameter(ParameterSetName='Phone')][ValidatePattern('^[A-Fa-f0-9]{16}$')][string]$PreviewId,
    [Parameter(ParameterSetName='Phone',DontShow)][ValidatePattern('\A[0-9a-f]{32}\z')][string]$MenuPreview,
    [Parameter(ParameterSetName='Phone',DontShow)][ValidatePattern('\A[0-9A-F]{16}\z')][string]$MenuReadyId,
    [Parameter(ParameterSetName='Phone')][ValidateNotNullOrEmpty()][string]$Adb = 'adb.exe',
    [Parameter(ParameterSetName='Phone')][ValidateNotNullOrEmpty()][string]$Serial,
    [Parameter(ParameterSetName='Phone')][ValidatePattern('^COM[1-9][0-9]*$')][string]$Port,
    [Parameter(Mandatory,ParameterSetName='Local')][ValidateNotNullOrEmpty()][string]$InputDirectory,
    [ValidateNotNullOrEmpty()][string]$BackupRoot = (Join-Path $PSScriptRoot 'backups')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'src/Console.ps1')
trap {
    # 讓呼叫端腳本仍可捕捉例外。終端機只顯示訊息，不印出指令與堆疊中的本機路徑。
    if ($MyInvocation.ScriptName) { break }
    Write-Host "錯誤　$(Get-TwConsoleMessage $_.Exception.Message)" -ForegroundColor Red
    exit 1
}
. (Join-Path $PSScriptRoot 'src/Policy.ps1')

$readOnly = $Action -in 'Check','Backup','SimulateB'
$localOnly = $PSCmdlet.ParameterSetName -eq 'Local'
$simState = ''
$simPlmn = '466-92'
$state = $null
$writeAction = if ($Action -eq 'Apply') { 'Apply' } else { 'Restore' }
if ($OriginalDirectory -and $Action -ne 'Restore') { throw '-OriginalDirectory 僅用於 Restore。' }
if (($Action -eq 'RestoreBackup') -ne [bool]$BackupDirectory) { throw 'RestoreBackup 和 -BackupDirectory 必須一起使用。' }
if ($PreviewId -and $readOnly) { throw '-PreviewId 僅用於 Apply、Restore 或 RestoreBackup。' }
if ($MenuPreview -and ($readOnly -or !$WhatIfPreference -or !$Serial -or $PreviewId)) {
    throw '選單預覽僅限對指定手機執行寫入前的 -WhatIf。'
}
if ($MenuReadyId -and ($readOnly -or $WhatIfPreference -or !$Serial -or $PreviewId -or $MenuPreview)) {
    throw '選單確認參數不符，請重新預覽。'
}
if ($Action -eq 'SimulateB' -and !$localOnly) { throw 'SimulateB 僅限離線，請指定 -InputDirectory。' }
if ($localOnly) {
    $files = Read-TwFolder $InputDirectory -AllowMissing
    $target = '離線副本'
    Write-Host '離線模式　僅處理電腦上的副本，未查詢手機的網路註冊。'
} else {
    if (-not $IsWindows) { throw '手機連線模式需要 Windows。' }
    . (Join-Path $PSScriptRoot 'src/Device.ps1')
    $device = Resolve-TwAdb $Adb $Serial
    $state = Get-TwDeviceState $device -AllowNoDiag:($Action -eq 'Check') -ForApply:($Action -eq 'Apply')
    $target = "$($state.Model) / $($state.CSC) / $($state.CP)"
    Write-Host "裝置 $target"
    Write-Host "AP $($state.AP)   Android $($state.Android)   One UI $($state.OneUI)"
    Write-Host "SIM $($state.SIM)   網路 $($state.Network)   Knox $($state.Knox)   Verified Boot $($state.Verified)"
    if ($readOnly -or $Action -eq 'Apply') {
        $sim = Get-TwSingleSim $state
        if ($sim) { $simPlmn = $sim.Plmn }
    }
    if ($readOnly) {
        $simState = $state.SIM
        Write-Host "【即時註冊】$(Get-TwRegistration $device)" -ForegroundColor Cyan
        if (($state.USB -split ',') -notcontains 'diag') {
            Write-Warning '僅完成 ADB 狀態檢查，未讀取 EFS。讀取政策需啟用 DM + MODEM + ADB。'
            return
        }
    } else {
        # 取得政策前先檢查開機及 SIM 狀態。
        Assert-TwWriteState $state $state $writeAction
    }
    Initialize-TwPort
    $snapshot = Get-TwInitialSnapshot $device $state $Action $Port
    $com = $snapshot.Name
    $diagInterface = $snapshot.Interface
    $files = $snapshot.Files
    $target += " / $com（$diagInterface）"
    Write-Host "已配對診斷埠 $com（$diagInterface）"
}

if ($Action -eq 'RestoreBackup') {
    $saved = Read-TwBackup $BackupDirectory $state
    $plan = Get-TwPlan $files RestoreBackup $Scope -OriginalFiles $saved
    # 還原可能同時撤銷一項並啟用另一項。只要有啟用方向的變更，全程套用啟用條件。
    if ($plan.Changes | Where-Object { $_.To -cin 'hardware','false' }) {
        $writeAction = 'Apply'
        Write-Host '備份會啟用 SA 或關閉換卡刷新，須符合啟用條件。'
        if (!$localOnly) {
            $checked = Get-TwDeviceState $device -ForApply
            Assert-TwWriteState $checked $state Restore
            Assert-TwWriteState $checked $checked Apply
            $state = $checked
            $sim = Get-TwSingleSim $state
            $simPlmn = $sim.Plmn
        }
    }
    Write-Host "備份設定　SA $((Get-TwPolicyRoute $saved).SaBase)　換卡刷新 $(Get-TwRefreshSummary $saved)"
}

$states = @(Get-TwStates $files -PairOnly:(!$readOnly) -SimPlmn $simPlmn)
if ($readOnly) {
    . (Join-Path $PSScriptRoot 'src/Report.ps1')
    if (!$localOnly -and !$sim) { Write-Warning '無法辨識唯一的台灣 SIM，以下政策以中華電信（466-92）模擬。' }
    Show-TwPolicyReport -Files $files -Action $Action -Offline:$localOnly -SimState $simState -SimPlmn $simPlmn
} elseif ($writeAction -eq 'Restore') {
    Write-Host '還原依 466-92 基準分支核對政策檔，不要求目前的 SIM 已註冊網路。'
}
$states | Format-Table File,State,Value,Bytes -AutoSize | Out-String | Write-Host
if ($readOnly) {
    if ($Action -eq 'Check') { return }
    if ($Action -eq 'SimulateB') {
        $preview = Get-TwBPreview $files
        Write-Host 'B 類離線模擬。比較開放跨區共用清單的影響，包含在台外國卡與海外漫遊。未產生修改檔。'
        $preview | Format-Table SimPLMN,LocationMCC,CaseNumber,CurrentSA,SimulatedSA,Changed -AutoSize | Out-String | Write-Host
        return
    }
}

$root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BackupRoot)
$runName = "{0}-{1}-{2}" -f (Get-Date -Format 'yyyyMMdd-HHmmssfff'),$Action,([guid]::NewGuid().ToString('N').Substring(0,8))
$run = Join-Path $root $runName
$runLabel = if ($PSBoundParameters.ContainsKey('BackupRoot')) { "自訂備份目錄\$runName" } else { "backups\$runName" }
if ($Action -eq 'Backup') {
    if (-not $PSBoundParameters.ContainsKey('Confirm')) { $ConfirmPreference = 'None' }
    if (-not $files.Count) { throw '未讀到任何政策檔，不建立空備份。' }
    if ($PSCmdlet.ShouldProcess($runLabel,"將讀到的 $($files.Count) 份政策存至電腦")) {
        $ConfirmPreference = 'None'
        Save-TwFolder $run $files -AllowMissing -SimPlmn $simPlmn -DeviceState $state
        Write-Host "已核對 $($files.Count) / $($TwFiles.Count) 份政策備份 $runLabel"
    }
    return
}

if (!$localOnly -and $writeAction -eq 'Apply') {
    # 確認目前 SIM 業者適用同一分支後，才可沿用 466-92 的修改計畫。
    Assert-TwSimRoute $files $simPlmn
}
if ($Action -ne 'RestoreBackup') {
    $originals = if ($OriginalDirectory) { Read-TwBackup $OriginalDirectory $state -Original }
    $plan = Get-TwPlan $files $Action $Scope -OriginalFiles $originals
}
$partial = $files.Count -lt $TwFiles.Count
Write-Host "政策組合 $($plan.Profile) / $($plan.Kind) 類，範圍 $Scope"
if (-not $plan.Changes.Count) {
    if ($MenuReadyId) { throw '預覽後狀態已改變，指定項目已符合目標狀態，未寫入。如需繼續，請重新預覽。' }
    Write-Host '指定項目已符合目標狀態，未寫入。'
    Save-TwMenuPreview $MenuPreview 'Unchanged'
    return
}
if ($plan.Structural) {
    Write-Warning '依 XML 結構處理，請核對台灣分支與下列差異。還原須保留套用前的 before 資料夾。'
    Write-Host (Get-TwCarrierSummary $files -SimPlmn $simPlmn)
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
    if ($writeAction -eq 'Apply' -and $sim.Plmn -cne '466-92') {
        Write-Warning "目前僅以中華電信實測接入 SA。SIM 業者（$($sim.Plmn)）的 SA 接入結果尚未驗證。"
    }
    if ($writeAction -eq 'Apply' -and $sim.Slot -eq 1) {
        Write-Warning '尚未實測單獨使用卡槽 2 的效果。若啟用後未接入 SA，請改插卡槽 1 再檢查。'
    }
    if ($diagInterface -ceq 'MI_03') {
        Write-Warning 'MI_03 僅有實機讀取紀錄，寫入與還原尚未經實機驗證。請核對診斷埠及預覽碼。'
    }
    Write-Warning '寫入基頻 EFS 可能中斷行動網路，期間請勿拔線、換卡或關機。'
}

if ($localOnly) {
    $target = "僅建立本機副本 $runLabel"
    if (-not $PSBoundParameters.ContainsKey('Confirm')) { $ConfirmPreference = 'None' }
} else {
    # 手機一律使用下方預設取消的明確確認，避免內建確認預設為「是」。
    $ConfirmPreference = 'None'
}
$requirePreview = !$localOnly -and ($plan.Structural -or $Action -eq 'RestoreBackup' -or $diagInterface -ceq 'MI_03' -or $PreviewId)
# 免輸入預覽碼的選單操作也核對同一組裝置、SIM、診斷介面、操作及檔案資訊。
# 背景比對不能代替新 XML、MI_03 或從備份還原所需的手動確認。
if ($requirePreview -or $MenuPreview -or $MenuReadyId) {
    $id = Get-TwPreviewId $device $state $files $plan $Action $Scope $com $diagInterface
    if ($MenuReadyId -and ($requirePreview -or $MenuReadyId -cne $id)) {
        throw '手機、診斷連線或預覽內容已改變，尚未寫入手機，請重新預覽。'
    }
    if ($requirePreview -and !$WhatIfPreference) {
        if (!$PreviewId) { throw '請先加上 -WhatIf 預覽，再用 -PreviewId 指定本次的 16 碼預覽碼。' }
        if ($PreviewId -ne $id) { throw '預覽碼已失效或與本次操作不符，請重新預覽。' }
    }
}
if (-not $PSCmdlet.ShouldProcess($target,"$Action / $Scope")) {
    if ($WhatIfPreference -and !$localOnly) {
        $visibleCode = if ($requirePreview) { $id } else { '' }
        Show-TwPhonePreview $state.Model $Action $Scope $files $plan.After $simPlmn $visibleCode -Menu:([bool]$MenuPreview)
        if ($MenuPreview) {
            $result = if ($requirePreview) { "Code:$id" } else { "Ready:$id" }
            Save-TwMenuPreview $MenuPreview $result
        }
    }
    return
}
if (!$localOnly) {
    if ($requirePreview) { Write-Host '已核對本次預覽碼。' }
    $answer = Read-TwText "最後確認　確定對 $target 執行 $Action / $Scope 並寫入手機？[y/N]（按 Enter 取消）"
    if ($answer -ne 'Y') {
        Write-Host '已取消，未建立備份，也未修改手機。'
        return
    }
}
$ConfirmPreference = 'None'
try {
    $null = New-Item -ItemType Directory -Path $run
    Save-TwFolder (Join-Path $run 'before') $files -AllowMissing:$partial -PairOnly:(!$localOnly) -SimPlmn $simPlmn -DeviceState $state
    Write-Host "本次備份 $runLabel"
    $plan.Changes | ConvertTo-Json -AsArray | Set-Content -LiteralPath (Join-Path $run 'plan.json') -Encoding utf8
} catch {
    Write-Warning "備份未完成，已停止。$(if ($localOnly) { '來源未修改。' } else { '尚未寫入手機。' })"
    throw
}
if ($localOnly) {
    Save-TwFolder (Join-Path $run 'after') $plan.After -AllowMissing:$partial
    Write-Host '離線處理完成，來源未修改。'
    return
}

try {
    $final = Invoke-TwChanges $device $state $com $files $plan $writeAction $run -Interface $diagInterface
} catch {
    Write-Warning "未完成所有驗證，可能已有部分變更。保留 $runLabel 並先以 Check 重讀，請勿直接重試。"
    throw
}
Write-Host "已重新連線並逐位元組比對兩份目標檔。Knox $($final.Knox)   Verified Boot $($final.Verified)"
Write-Host '檔案已驗證。是否成功註冊 5G SA 需另行確認。'
if ($Action -eq 'Apply' -and 'carrier_policy.xml' -in $plan.Changes.File) {
    Write-Host '若尚未連上 SA，可到「開發人員選項 → 5G network mode」選擇 SA mode，等幾分鐘後再執行「檢查手機」。'
}
