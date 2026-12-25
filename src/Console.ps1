# 由 Windows PowerShell 5.1 選單及 PowerShell 7 主腳本共用。保留 UTF-8 BOM。
function Get-TwConsoleMessage([string]$Message) {
    # 原生例外可能包含使用者目錄、UNC 路徑或多行的原始命令。
    if ($Message -match '[a-z]:[\\/]|\\\\|//[^/]|[\r\n]') {
        return '操作失敗，已隱藏含路徑或多行的錯誤細節。請檢查指定的檔案、資料夾及存取權限。'
    }
    $Message
}

function Read-TwText([string]$Prompt) {
    # 接受中文輸入法的全形數字與字母。
    "$(Read-Host $Prompt)".Normalize([Text.NormalizationForm]::FormKC).Trim()
}

# 選單和主腳本為不同程序。只傳一次性的識別碼，不接受外部指定暫存檔路徑。
function Get-TwMenuPreviewPath([ValidatePattern('\A[0-9a-f]{32}\z')][string]$Token) {
    Join-Path ([IO.Path]::GetTempPath()) "TwSa-preview-$Token.tmp"
}

function Save-TwMenuPreview([string]$Token,[string]$Result) {
    if (!$Token) { return }
    # 僅選單狀態檔不受 -WhatIf 影響。不可覆寫既有檔案。
    $path = Get-TwMenuPreviewPath $Token
    $null = New-Item -Path $path -ItemType File -Value $Result -WhatIf:$false -Confirm:$false -ErrorAction Stop
}

function Format-TwPreviewChange([string]$From,[string]$To) {
    if ($From -ceq $To) { return "$From（維持不變）" }
    "$From → $To"
}

function Show-TwPhonePreview($Model,$Action,$Scope,$Files,$After,$SimPlmn,[string]$Code,[switch]$Menu) {
    $verb = switch ($Action) { 'Apply' { '啟用' } 'Restore' { '還原原廠政策' } 'RestoreBackup' { '從備份還原' } }
    $items = switch ($Scope) { 'Both' { '兩項都處理' } 'SA' { '只處理 5G SA' } 'Refresh' { '只處理換卡刷新' } }
    $sa = Format-TwPreviewChange (Get-TwPolicyRoute $Files $SimPlmn).SaBase (Get-TwPolicyRoute $After $SimPlmn).SaBase
    $refresh = Format-TwPreviewChange (Get-TwRefreshSummary $Files) (Get-TwRefreshSummary $After)
    Write-Host ''
    Write-Host '============================================'
    Write-Host '  【預覽完成】尚未修改手機' -ForegroundColor Cyan
    Write-Host '============================================'
    Write-Host "  裝置型號    $Model"
    Write-Host "  修改項目    $verb / $items"
    Write-Host "  SA 政策     $sa"
    Write-Host "  換卡刷新    $refresh"
    Write-Host ''
    Write-Host '確認寫入後，會先自動備份再修改。'
    if ($Code) {
        Write-Host '重新開機、換 SIM 或重接 USB 後，請重新預覽。'
        Write-Host '診斷埠、介面、政策檔、來源備份或修改項目變更時，也請重新預覽。'
        if (!$Menu) { Write-Host "沿用相同參數，將 -WhatIf 換成 -PreviewId $Code。" }
        Write-Host '本次預覽碼（16 碼）'
        Write-Host "  $Code  " -ForegroundColor Black -BackgroundColor Yellow
    } else {
        Write-Host '本次無需預覽碼。'
    }
}
