# 由 Start.cmd 以 Windows PowerShell 5.1 執行。本檔須保留 UTF-8 BOM，且不可使用 PowerShell 7 語法。
# 偵測執行環境，經使用者同意後以 winget 安裝缺少的軟體，再把參數轉交主腳本。本檔不連接手機。
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Console.ps1')
trap {
    Write-Host "錯誤　$(Get-TwConsoleMessage $_.Exception.Message)" -ForegroundColor Red
    exit 1
}
$entry = Join-Path (Split-Path $PSScriptRoot -Parent) 'TWSamsung_5GSA.ps1'
. (Join-Path $PSScriptRoot 'Adb.ps1')

function Find-TwPwsh {
    $paths = @(Get-Command pwsh.exe -CommandType Application -All -ErrorAction SilentlyContinue | ForEach-Object { $_.Source })
    $paths += "$env:ProgramFiles\PowerShell\7\pwsh.exe","$env:LOCALAPPDATA\Microsoft\WindowsApps\pwsh.exe"
    foreach ($path in ($paths | Select-Object -Unique)) {
        try {
            $text = & $path -NoProfile -NonInteractive -Command '$v=$PSVersionTable.PSVersion; [string]$v.Major + [char]46 + $v.Minor'
            if ([version]"$text" -ge [version]'7.4') { return [pscustomobject]@{ Path=$path; Version="$text" } }
        } catch { continue }
    }
}

function Get-TwMissing {
    $script:pwsh = Find-TwPwsh
    $script:adb = $null
    if ($needAdb) { try { $script:adb = Find-TwAdb } catch { $script:adb = $null } }
    if (-not $script:pwsh) {
        [pscustomobject]@{ Name='PowerShell 7.4 以上'; Id='Microsoft.PowerShell'; Size='約 350 MB'; Url='https://aka.ms/powershell' }
    }
    if ($needAdb -and -not $script:adb) {
        [pscustomobject]@{ Name='Android Platform Tools (adb)'; Id='Google.PlatformTools'; Size='約 8 MB'
            Url='https://developer.android.com/tools/releases/platform-tools' }
    }
}

function Show-TwManual($Items) {
    Write-Host '請自行安裝下列項目，再重新執行 Start.cmd：'
    foreach ($item in $Items) {
        Write-Host "  $($item.Name)"
        Write-Host "    winget install --id $($item.Id) -e --source winget"
        Write-Host "    或從 $($item.Url) 下載"
    }
}

# 離線模式不需要 adb。已指定 -Adb 時，由主腳本檢查該路徑。
$offline = @($args | Where-Object { $_ -match '^-inp' }).Count -gt 0
$needAdb = -not $offline -and @($args | Where-Object { $_ -match '^-ad' }).Count -eq 0

Write-Host '檢查執行環境'
$missing = @(Get-TwMissing)
if ($pwsh) { Write-Host "  [OK]   PowerShell $($pwsh.Version)" }
if ($adb) { Write-Host '  [OK]   adb' }
foreach ($item in $missing) { Write-Host "  [缺少] $($item.Name)，$($item.Size)" -ForegroundColor Yellow }

if ($missing.Count) {
    $winget = Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $winget) {
        Write-Host '這台電腦沒有 winget，無法自動安裝。' -ForegroundColor Yellow
        Show-TwManual $missing
        exit 1
    }
    Write-Host ''
    Write-Host '可用 winget 從 Microsoft 與 Google 官方來源下載安裝。輸入 Y 代表同意安裝，並接受 winget 來源與上列軟體的授權條款。'
    if ("$(Read-Host '是否立即安裝？(Y/N)')".Trim() -ne 'Y') {
        Show-TwManual $missing
        exit 1
    }
    foreach ($item in $missing) {
        Write-Host ''
        Write-Host "安裝 $($item.Name)" -ForegroundColor Cyan
        & $winget.Source install --id $item.Id -e --source winget --accept-source-agreements --accept-package-agreements
        if ($LASTEXITCODE -ne 0) { Write-Host ('winget 回報代碼 0x{0:X8}，將重新檢查。' -f $LASTEXITCODE) -ForegroundColor Yellow }
    }
    # 目前視窗不會自動取得安裝程式新增的 PATH。
    $env:PATH = @($env:PATH,[Environment]::GetEnvironmentVariable('PATH','Machine'),
        [Environment]::GetEnvironmentVariable('PATH','User')) -join ';'
    # 以實際偵測結果為準，不以 winget 代碼判斷。
    $missing = @(Get-TwMissing)
    Write-Host ''
    if ($missing.Count) {
        Write-Host '安裝後仍找不到必要軟體，請查看上方 winget 訊息。' -ForegroundColor Yellow
        Show-TwManual $missing
        exit 1
    }
    Write-Host '必要軟體已就緒。' -ForegroundColor Green
}

# winget 沒有 Samsung USB 驅動。只查註冊也可能不需要它，所以僅提醒。
if (-not $offline) {
    try { $driver = @(& "$env:SystemRoot\System32\pnputil.exe" /enum-drivers) -match 'ssud' } catch { $driver = $null }
    if ($driver) { Write-Host '  [OK]   Samsung USB 驅動' }
    else {
        Write-Host '  [提醒] 未偵測到 Samsung USB 驅動。讀取或備份基頻政策前，請從下列網址安裝：' -ForegroundColor Yellow
        Write-Host '         https://developer.samsung.com/android-usb-driver'
    }
}

# 沒有參數時顯示數字選單，有參數時直接轉交主腳本。
if (-not $args.Count) {
    . (Join-Path $PSScriptRoot 'Menu.ps1')
    Show-TwMenu
    exit 0
}
Write-Host ''
& $pwsh.Path -NoProfile -ExecutionPolicy Bypass -File $entry @args
exit $LASTEXITCODE
