# 由 Start.ps1 載入（Windows PowerShell 5.1）。須保留 UTF-8 BOM，且不可使用 PowerShell 7 語法。
# 只負責選單與組合參數。讀寫、核對、備份及最後確認都由主腳本處理。
$TwBackupRoot = Join-Path (Split-Path $PSScriptRoot -Parent) 'backups'

function Read-TwText([string]$Prompt) {
    # 接受中文輸入法的全形數字與字母。
    "$(Read-Host $Prompt)".Normalize([Text.NormalizationForm]::FormKC).Trim()
}

function Read-TwChoice([string[]]$Valid,[string]$Prompt='請輸入數字') {
    while ($true) {
        $value = Read-TwText $Prompt
        if ($value -in $Valid) { return $value }
        # 輸入來源已結束時離開，避免無限重問。
        if (!$value -and [Console]::IsInputRedirected) { exit 0 }
        Write-Host "  沒有這個選項，可輸入：$($Valid -join '、')" -ForegroundColor Yellow
    }
}

function Invoke-TwMain([string[]]$Options) {
    Write-Host ''
    & $pwsh.Path -NoProfile -ExecutionPolicy Bypass -File $entry @Options
    $script:mainCode = $LASTEXITCODE
}

# 只接一台時由主腳本處理。接多台時才需要選擇。
function Select-TwSerial {
    $script:serialArgs = @()
    $ids = @(& $adb devices | ForEach-Object { if ($_ -match '^(\S+)\s+device\s*$') { $Matches[1] } })
    if ($ids.Count -lt 2) { return $true }
    Write-Host ''
    Write-Host '偵測到多台手機，請選擇：'
    for ($i=0; $i -lt $ids.Count; $i++) { Write-Host "  $($i+1). $($ids[$i])" }
    Write-Host '  0. 返回'
    $pick = [int](Read-TwChoice (0..$ids.Count))
    if ($pick -eq 0) { return $false }
    $script:serialArgs = @('-Serial',$ids[$pick-1])
    return $true
}

function Select-TwScope([string]$Verb) {
    Write-Host ''
    Write-Host "要${Verb}哪些項目？"
    Write-Host '  1. 兩項都處理（一般選這個）'
    Write-Host '  2. 只處理 5G SA'
    Write-Host '  3. 只處理換卡刷新'
    Write-Host '  0. 返回'
    switch (Read-TwChoice '1','2','3','0') { '1' { 'Both' } '2' { 'SA' } '3' { 'Refresh' } '0' { '' } }
}

# 傳回選到的資料夾，取消時傳回空字串。
function Select-TwFolder([switch]$BeforeApply) {
    $folders = @()
    if (Test-Path -LiteralPath $TwBackupRoot) {
        $folders = @(Get-ChildItem -LiteralPath $TwBackupRoot -Directory | Sort-Object Name -Descending | ForEach-Object {
            $before = Join-Path $_.FullName 'before'
            if (Test-Path -LiteralPath $before) {
                if (!$BeforeApply -or $_.Name -match '-Apply-') { $before }
            } elseif (!$BeforeApply) { $_.FullName }
        } | Select-Object -First 8)
    }
    Write-Host ''
    Write-Host '選擇備份資料夾（新的在前）：'
    for ($i=0; $i -lt $folders.Count; $i++) { Write-Host "  $($i+1). $($folders[$i].Substring($TwBackupRoot.Length+1))" }
    Write-Host '  9. 自行輸入路徑'
    Write-Host '  0. 返回'
    $pick = [int](Read-TwChoice (@(0..$folders.Count) + 9))
    if ($pick -eq 0) { return '' }
    if ($pick -ne 9) { return $folders[$pick-1] }
    # 路徑保留原字元，不轉換全形字。
    $path = "$(Read-Host '資料夾路徑')".Trim().Trim('"').TrimEnd('\')
    if ($path -and (Test-Path -LiteralPath $path -PathType Container)) { return $path }
    Write-Host '找不到這個資料夾。' -ForegroundColor Yellow
    return ''
}

# 先執行 -WhatIf。通過並由使用者核對後，才以相同參數正式執行。
function Invoke-TwWrite([string]$Action,[string]$Verb) {
    $scope = Select-TwScope $Verb
    if (!$scope) { return }
    $options = @('-Action',$Action,'-Scope',$scope)
    if ($Action -eq 'Restore') {
        Write-Host ''
        Write-Host '啟用時有沒有用過 16 碼預覽碼？'
        Write-Host '  1. 沒有，或不確定'
        Write-Host '  2. 有，選擇啟用前的備份'
        Write-Host '  0. 返回'
        $source = Read-TwChoice '1','2','0'
        if ($source -eq '0') { return }
        if ($source -eq '2') {
            $folder = Select-TwFolder -BeforeApply
            if (!$folder) { return }
            $options += '-OriginalDirectory',$folder
        }
    }
    if (!(Select-TwSerial)) { return }
    $options += $serialArgs

    Write-Host ''
    Write-Host "步驟 1/2　預覽$Verb，不會修改手機" -ForegroundColor Cyan
    Invoke-TwMain ($options + '-WhatIf')
    if ($mainCode -ne 0) {
        Write-Host '預覽未通過，已停止，沒有修改手機。' -ForegroundColor Yellow
        return
    }
    Write-Host ''
    Write-Host "步驟 2/2　正式$Verb" -ForegroundColor Cyan
    Write-Host '若上方顯示「指定項目已符合目標狀態」，不必繼續，請輸入 N。'
    Write-Host '繼續會修改基頻設定，可能中斷行動網路。目前版本的寫入流程尚未在實機完整驗證。' -ForegroundColor Yellow
    Write-Host '過程中請勿拔線、換卡或關機。'
    if ((Read-TwText '預覽內容正確，要繼續嗎？(Y/N)') -ne 'Y') {
        Write-Host '已取消，沒有修改手機。'
        return
    }
    while ($true) {
        $code = Read-TwText '輸入上方的 16 碼預覽碼（沒有顯示就直接按 Enter）'
        if (!$code) { break }
        if ($code -match '^[A-Fa-f0-9]{16}$') { $options += '-PreviewId',$code; break }
        Write-Host '  預覽碼是 16 個英數字，請重新輸入。' -ForegroundColor Yellow
    }
    Invoke-TwMain $options
    Write-Host ''
    if ($mainCode -ne 0) {
        Write-Host '未完成。請勿直接重試，也不要刪除 backups，先回選單執行「檢查手機」。' -ForegroundColor Yellow
    } elseif ($Action -eq 'Apply') {
        Write-Host '看到「檔案已驗證」才代表寫入完成。接著請到手機的「開發人員選項 → 5G network mode」選擇 SA mode，等幾分鐘後再執行「檢查手機」。'
    }
}

function Show-TwOffline {
    $folder = Select-TwFolder
    if (!$folder) { return }
    while ($true) {
        Write-Host ''
        Write-Host "離線預覽　$folder" -ForegroundColor Cyan
        Write-Host '  1. 檢查政策內容'
        Write-Host '  2. 預覽啟用兩項'
        Write-Host '  3. 預覽還原兩項'
        Write-Host '  4. 模擬 B 類對各地區的影響'
        Write-Host '  0. 返回'
        $options = switch (Read-TwChoice '1','2','3','4','0') {
            '1' { '-Action','Check' }
            '2' { '-Action','Apply','-WhatIf' }
            '3' { '-Action','Restore','-WhatIf' }
            '4' { '-Action','SimulateB' }
            '0' { $null }
        }
        if (!$options) { return }
        Invoke-TwMain (@('-InputDirectory',$folder) + $options)
    }
}

function Show-TwMenu {
    while ($true) {
        Write-Host ''
        Write-Host '===== TWSamsung 5G SA ====='
        Write-Host '  1. 檢查手機（只讀取）'
        Write-Host '  2. 備份政策檔到電腦（只讀取手機）'
        Write-Host '  3. 啟用 5G SA（先預覽再確認）'
        Write-Host '  4. 還原原廠設定（先預覽再確認）'
        Write-Host '  5. 離線預覽備份（不連接手機）'
        Write-Host '  0. 離開'
        $choice = Read-TwChoice '1','2','3','4','5','0'
        if ($choice -eq '0') { return }
        if ($choice -eq '1') { if (Select-TwSerial) { Invoke-TwMain (@('-Action','Check') + $serialArgs) } }
        if ($choice -eq '2') { if (Select-TwSerial) { Invoke-TwMain (@('-Action','Backup') + $serialArgs) } }
        if ($choice -eq '3') { Invoke-TwWrite 'Apply' '啟用' }
        if ($choice -eq '4') { Invoke-TwWrite 'Restore' '還原' }
        if ($choice -eq '5') { Show-TwOffline }
        else {
            Write-Host ''
            $null = Read-Host '按 Enter 返回選單'
        }
    }
}
