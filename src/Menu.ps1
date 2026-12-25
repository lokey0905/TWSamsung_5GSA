# 由 Start.ps1 載入（Windows PowerShell 5.1）。須保留 UTF-8 BOM，且不可使用 PowerShell 7 語法。
# 只負責選單與組合參數。讀寫、核對、備份及最後確認都由主腳本處理。
. (Join-Path $PSScriptRoot 'Console.ps1')
. (Join-Path $PSScriptRoot 'Adb.ps1')
$TwBackupRoot = Join-Path (Split-Path $PSScriptRoot -Parent) 'backups'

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

# 單機也固定序號，避免預覽和正式執行之間換接到另一台手機。
function Select-TwSerial {
    $script:serialArgs = @()
    try { $ids = @(Get-TwAdbSerial $adb) } catch {
        Write-Host 'adb devices 執行失敗，已停止本次操作。請檢查 adb 與 USB 連線後再試。' -ForegroundColor Red
        return $false
    }
    if (!$ids.Count) {
        Write-Host '找不到已授權的手機。請檢查 USB 連線，解鎖手機並允許 USB 偵錯。' -ForegroundColor Yellow
        return $false
    }
    if ($ids.Count -eq 1) {
        $script:serialArgs = @('-Serial',$ids[0])
        return $true
    }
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

# 清單只顯示可辨識的欄位。是否能還原，由主腳本核對檔案及手機後決定。
function Get-TwMenuBackup([IO.DirectoryInfo]$Folder) {
    $source = switch ($Folder.Name) {
        'before' { 'before' }
        'after' { 'after' }
        'original' { 'original' }
        default { 'Backup' }
    }
    $time = $Folder.LastWriteTime
    $model = $ap = $cp = $kind = $sa = $refresh = '未知'
    $json = Join-Path $Folder.FullName 'backup.json'
    $csv = Join-Path $Folder.FullName 'SHA256.csv'
    try {
        if ((Test-Path -LiteralPath $json -PathType Leaf) -and (Get-Item -LiteralPath $json).Length -le 65536) {
            $info = Get-Content -LiteralPath $json -Raw -Encoding UTF8 -ErrorAction Stop |
                ConvertFrom-Json -ErrorAction Stop | Select-Object Model,AP,CP,Kind,SA,Refresh,CreatedUtc
            if ($info.Model -is [string] -and $info.Model -cmatch '\ASM-[A-Z][A-Z0-9]{3,7}\z') {
                $model = $info.Model
                $prefix = $model.Substring(3)
                if ($info.AP -is [string] -and $info.AP -cmatch "\A$prefix[A-Z0-9]{5,15}\z") { $ap = $info.AP }
                if ($info.CP -is [string] -and $info.CP -cmatch "\A$prefix[A-Z0-9]{5,15}\z") { $cp = $info.CP }
            }
            if ($info.Kind -is [string] -and $info.Kind -cin 'A','B','C') { $kind = $info.Kind }
            if ($info.SA -is [string] -and $info.SA -cin 'hardware','none') { $sa = $info.SA }
            if ($info.Refresh -is [string] -and $info.Refresh -cin 'true','false') { $refresh = $info.Refresh }
            if ($info.CreatedUtc) { $time = ([DateTimeOffset]$info.CreatedUtc).LocalDateTime }
        } elseif ((Test-Path -LiteralPath $csv -PathType Leaf) -and (Get-Item -LiteralPath $csv).Length -le 65536) {
            $rows = Import-Csv -LiteralPath $csv -Encoding UTF8 -ErrorAction Stop
            foreach ($row in $rows) {
                if ($row.File -eq 'carrier_policy.xml') {
                    if ($row.Value -cin 'hardware','hardware (舊版)','none') { $sa = $row.Value }
                } elseif ($row.File -eq 'policies.xml' -and $row.Value -cin 'true','false') { $refresh = $row.Value }
            }
        }
    } catch {
        # 舊版或損壞的摘要不應阻礙使用者選擇其他備份。
    }
    [pscustomobject]@{
        Path=$Folder.FullName; Time=$time
        Label="$($time.ToString('yyyy-MM-dd HH:mm:ss'))  $source  $model  AP $ap  CP $cp"
        Settings="類別 $kind  SA $sa  換卡刷新 $refresh"
    }
}

function Get-TwMenuBackups([switch]$BeforeApply,[switch]$Offline) {
    if (!(Test-Path -LiteralPath $TwBackupRoot -PathType Container)) { return }
    $names = 'carrier_policy.xml','policies.xml'
    if ($Offline) { $names += 'disable_sa_ndds.xml','generic_band_restrictions.xml','lte_feature_restrictions.xml','pre.xml' }
    # 部分舊版在機型資料夾下另建一次操作的子目錄。
    Get-ChildItem -LiteralPath $TwBackupRoot -Recurse -Depth 4 -File -Filter '*.xml' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -in $names } | Group-Object DirectoryName | ForEach-Object {
            $folder = $_.Group[0].Directory
            if (!$Offline -and $_.Count -ne 2) { return }
            if ($BeforeApply -and ($folder.Name -ne 'before' -or $folder.Parent.Name -notmatch '-(Apply|RestoreBackup)-')) { return }
            Get-TwMenuBackup $folder
        } | Sort-Object Time -Descending
}

# 傳回選到的資料夾，取消時傳回空字串。
function Select-TwFolder([switch]$BeforeApply,[switch]$Offline) {
    $folders = @(Get-TwMenuBackups -BeforeApply:$BeforeApply -Offline:$Offline)
    $start = 0
    while ($true) {
        Write-Host ''
        Write-Host '選擇備份資料夾（新的在前，缺少備份時間時採用資料夾時間）'
        $count = [Math]::Min(8, $folders.Count - $start)
        for ($i=0; $i -lt $count; $i++) {
            Write-Host "  $($i+1). $($folders[$start+$i].Label)"
            Write-Host "     $($folders[$start+$i].Settings)"
        }
        $valid = @(0..$count) + 9
        if ($start -gt 0) { Write-Host '  P. 上一頁'; $valid += 'P' }
        if ($start+$count -lt $folders.Count) { Write-Host '  N. 下一頁'; $valid += 'N' }
        Write-Host '  9. 自行輸入路徑'
        Write-Host '  0. 返回'
        $pick = Read-TwChoice $valid
        if ($pick -eq 'P') { $start -= 8; continue }
        if ($pick -eq 'N') { $start += 8; continue }
        if ($pick -eq '0') { return '' }
        if ($pick -eq '9') { break }
        return $folders[$start + [int]$pick - 1].Path
    }
    # 路徑保留原字元，不轉換全形字。
    $path = "$(Read-Host '資料夾路徑')".Trim().Trim('"')
    if ($path -and (Test-Path -LiteralPath $path -PathType Container)) { return (Get-Item -LiteralPath $path).FullName }
    Write-Host '找不到這個資料夾。' -ForegroundColor Yellow
    return ''
}

function Wait-TwMenu {
    Write-Host ''
    $null = Read-Host '按 Enter 返回選單'
}

# 先執行 -WhatIf。通過並由使用者核對後，才以相同參數正式執行。
function Invoke-TwWrite([string]$Action,[string]$Verb) {
    $scope = Select-TwScope $Verb
    if (!$scope) { return }
    $options = @('-Action',$Action,'-Scope',$scope)
    if ($Action -eq 'Restore') {
        Write-Host ''
        Write-Host '要指定啟用前的原廠政策備份嗎？新 XML 組合請選 2。'
        Write-Host '  1. 不指定，使用已知的原廠政策'
        Write-Host '  2. 選擇首次啟用前、仍為原廠設定的 before 備份'
        Write-Host '  0. 返回'
        $source = Read-TwChoice '1','2','0'
        if ($source -eq '0') { return }
        if ($source -eq '2') {
            $folder = Select-TwFolder -BeforeApply
            if (!$folder) { return }
            $options += '-OriginalDirectory',$folder
        }
    } elseif ($Action -eq 'RestoreBackup') {
        Write-Host '請選擇同一支手機、同一版韌體的備份。只還原選取的設定，不覆蓋整份檔案。'
        Write-Host '若會開啟 SA 或關閉換卡刷新，須符合「啟用 5G SA」的 SIM 與網路條件。'
        $folder = Select-TwFolder
        if (!$folder) { return }
        $options += '-BackupDirectory',$folder
    }
    if (!(Select-TwSerial)) { return }
    $options += $serialArgs

    Write-Host ''
    Write-Host "步驟 1/2　預覽$Verb，不會修改手機" -ForegroundColor Cyan
    $token = [guid]::NewGuid().ToString('N')
    $path = Get-TwMenuPreviewPath $token
    $result = ''
    try {
        Invoke-TwMain ($options + @('-MenuPreview',$token,'-WhatIf'))
        if ($mainCode -eq 0 -and [IO.File]::Exists($path)) {
            $result = [IO.File]::ReadAllText($path)
        }
    } finally {
        if ([IO.File]::Exists($path)) { Remove-Item -LiteralPath $path -ErrorAction Stop }
    }
    if ($mainCode -ne 0) {
        Write-Host '預覽未通過，已停止，沒有修改手機。' -ForegroundColor Yellow
        Wait-TwMenu
        return
    }
    if ($result -ceq 'Unchanged') { return }
    if ($result -cmatch '\ACode:([A-F0-9]{16})\z') {
        $expected = $Matches[1]
        while ($true) {
            $code = Read-TwText '輸入上方的 16 碼預覽碼繼續，直接按 Enter 取消'
            if (!$code) { Write-Host '已取消，沒有修改手機。'; return }
            if ($code -match '\A[A-Fa-f0-9]{16}\z' -and $code -eq $expected) { break }
            Write-Host '預覽碼輸入錯誤，請對照上方的 16 碼重新輸入。' -ForegroundColor Yellow
        }
        $options += '-PreviewId',$expected
    } elseif ($Action -ne 'RestoreBackup' -and $result -cmatch '\AReady:([A-F0-9]{16})\z') {
        $readyId = $Matches[1]
        if ((Read-TwText '確定要繼續嗎？(Y/N)') -ne 'Y') {
            Write-Host '已取消，沒有修改手機。'
            return
        }
        $options += '-MenuReadyId',$readyId
    } else {
        Write-Host '預覽結果不完整，沒有修改手機。請重新預覽。' -ForegroundColor Red
        Wait-TwMenu
        return
    }
    Write-Host ''
    Write-Host "步驟 2/2　核對設定並做最後確認（$Verb）" -ForegroundColor Cyan
    Invoke-TwMain $options
    Wait-TwMenu
}

function Show-TwOffline {
    $folder = Select-TwFolder -Offline
    if (!$folder) { return }
    while ($true) {
        Write-Host ''
        Write-Host '離線預覽' -ForegroundColor Cyan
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
        Write-Host '  4. 還原原廠政策（先預覽再確認）'
        Write-Host '  5. 從備份還原設定（先預覽再確認）'
        Write-Host '  6. 離線預覽備份（不連接手機）'
        Write-Host '  0. 離開'
        $choice = Read-TwChoice '1','2','3','4','5','6','0'
        if ($choice -eq '0') { return }
        if ($choice -eq '1') { if (Select-TwSerial) { Invoke-TwMain (@('-Action','Check') + $serialArgs) } }
        if ($choice -eq '2') { if (Select-TwSerial) { Invoke-TwMain (@('-Action','Backup') + $serialArgs) } }
        if ($choice -eq '3') { Invoke-TwWrite 'Apply' '啟用' }
        if ($choice -eq '4') { Invoke-TwWrite 'Restore' '還原' }
        if ($choice -eq '5') { Invoke-TwWrite 'RestoreBackup' '從備份還原' }
        if ($choice -eq '6') { Show-TwOffline }
        if ($choice -in '1','2') { Wait-TwMenu }
    }
}
