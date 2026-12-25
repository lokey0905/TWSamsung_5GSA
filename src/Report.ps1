# 唯讀結果只描述讀到的政策。實際註冊由 Get-TwRegistration 另行核對。
function Show-TwPolicyReport {
    param(
        [hashtable]$Files,
        [string]$Action,
        [switch]$Offline,
        [string]$SimState,
        [string]$SimPlmn = '466-92'
    )
    $route = Get-TwPolicyRoute $Files $SimPlmn
    $conflict = Get-TwSimRouteConflict $Files $SimPlmn $route
    $refresh = Get-TwRefreshSummary $Files
    $profile = Get-TwProfileName $Files
    $missing = @($TwFiles | Where-Object { !$Files.ContainsKey($_) })
    $required = @($missing | Where-Object { $_ -cin $TwTargets })
    $extra = @($missing | Where-Object { $_ -cnotin $TwTargets })

    Write-Host ''
    $carrier = switch ($SimPlmn) {
        '466-92' { '中華電信' }
        '466-01' { '遠傳電信' }
        '466-97' { '台灣大哥大' }
        default { '台灣' }
    }
    Write-Host "【5G SA 政策】模擬$carrier SIM（$SimPlmn）在台灣（MCC 466）" -ForegroundColor Cyan
    $kind = switch ($route.Kind) {
        'A' { 'A 類，台灣專用' }
        'B' { 'B 類，跨區共用' }
        'C' { 'C 類，無需修改' }
    }
    if ($route.Kind -ceq 'Unknown') {
        Write-Host "  頻段政策  $($route.Summary)" -ForegroundColor Yellow
    } elseif ($route.SaBase -ceq 'none') {
        Write-Host "  頻段政策  受限（$kind）" -ForegroundColor Yellow
    } else {
        Write-Host "  頻段政策  已允許 SA（$kind）" -ForegroundColor Green
    }
    $refreshText = switch ($refresh) {
        'true'  { '已開啟（true），換卡時要求重新載入電信商政策' }
        'false' { '已關閉（false），換卡時不要求重新載入電信商政策' }
        default { $refresh }
    }
    Write-Host "  換卡刷新  $refreshText"

    $count = "$($Files.Count) / $($TwFiles.Count) 份"
    if ($extra.Count) {
        $count += if ($extra.Count -eq 1) { "，缺少輔助檔 $($extra[0])" }
            else { "，缺少 $($extra.Count) 份輔助檔，見下表 Missing" }
        if (!$required.Count) { $count += '（不影響目標檔比對）' }
    }
    Write-Host "  已讀檔案  $count"
    if ($required.Count) {
        Write-Host "  目標檔案  缺少 $($required -join '、')，無法核對修改組合" -ForegroundColor Yellow
    }
    if ($conflict) {
        Write-Host "  可用功能  $conflict，無法啟用。可檢查與備份" -ForegroundColor Yellow
    } elseif ($required.Count -or $route.Kind -cin 'C','Unknown') {
        Write-Host '  可用功能  僅提供檢查與備份'
    } elseif ($profile) {
        Write-Host "  目標檔案  兩份均符合 $profile 已知樣本"
    } elseif ($route.Kind -cin 'A','B') {
        try {
            $plan = Get-TwPlan $Files Apply Both
            $hint = if ($plan.Changes.Count) { '修改前須先預覽（-WhatIf）取得預覽碼' }
                else { '兩項均已符合啟用設定' }
            Write-Host "  目標檔案  新 XML 組合，已通過結構檢查。$hint"
        } catch {
            Write-Host "  目標檔案  無法產生雙項預覽。$(Get-TwConsoleMessage $_.Exception.Message)" -ForegroundColor Yellow
        }
    }
    if (!$conflict -and $route.Kind -ceq 'B') {
        Write-Host '  修改影響  變更共用清單可能影響其他地區的漫遊' -ForegroundColor Yellow
    }
    if (!$conflict -and $Action -eq 'Check' -and $route.Kind -cin 'A','B' -and $profile -and $route.SaBase -ceq 'none') {
        if ($Offline) {
            Write-Host '  下一步    可用「離線預覽備份」查看變更，不會寫入手機'
        } elseif ($SimState -match '^ABSENT(,ABSENT)*$') {
            Write-Host '  下一步    請將台灣電信商的 SIM 插入卡槽 1，等網路註冊後重新檢查'
        } else {
            Write-Host '  下一步    如需變更，先備份再預覽。保留換卡刷新請選「只處理 5G SA」'
        }
    }
    if ($route.Kind -cne 'Unknown') {
        $case = if ($route.CaseNumber) { "case $($route.CaseNumber)" } else { 'initial' }
        $list = if ($route.BandList) { $route.BandList } else { 'rf_bands' }
        $source = if ($route.KnownSample) { 'carrier_policy.xml' } else { 'carrier_policy.xml（依結構推算）' }
        Write-Host "  判讀依據  $source / $case / $list / base=$($route.SaBase)"
    }
}
