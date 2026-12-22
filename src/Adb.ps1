# Start.ps1（Windows PowerShell 5.1）與 Device.ps1 共用。須保留 UTF-8 BOM，且不可使用 PowerShell 7 語法。
# 優先使用 -Adb 或 PATH。只有預設名稱找不到時，才查常見安裝位置。
function Find-TwAdb([string]$Adb = 'adb.exe') {
    $found = Get-Command -Name $Adb -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { return $found.Source }
    if ($Adb -ne 'adb.exe') { throw "找不到 -Adb 指定的程式：$Adb" }
    $files = @(
        (Join-Path (Split-Path $PSScriptRoot -Parent) 'platform-tools\adb.exe')
        foreach ($sdk in $env:ANDROID_HOME,$env:ANDROID_SDK_ROOT) { if ($sdk) { "$sdk\platform-tools\adb.exe" } }
        if ($env:LOCALAPPDATA) {
            "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
            "$env:LOCALAPPDATA\Microsoft\WinGet\Links\adb.exe"
            # 無法建立符號連結時，winget 只會留下套件資料夾。
            "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Google.PlatformTools_*\platform-tools\adb.exe"
        }
    )
    foreach ($file in $files) {
        $item = Get-Item -Path $file -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($item) { return $item.FullName }
    }
    throw '找不到 adb.exe。請執行 Start.cmd 安裝，或將 platform-tools 資料夾解壓縮到專案內，也可用 -Adb 指定完整路徑。'
}
