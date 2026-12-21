# 僅供 Check / Backup 顯示，不作為修改授權。只回傳卡槽及已知狀態，不輸出 dumpsys 原文。
function Get-TwRegistration($Device) {
    $unknown = '行動數據註冊待確認（無法核對預設數據卡或 PS/WWAN 狀態）。'
    try {
        $subs = @(Read-TwAdb $Device @('dumpsys','isub'))
        $rows = @(Read-TwAdb $Device @('dumpsys','telephony.registry'))
        $active = @($rows -cmatch '^\s*mActiveDataSubId\s*=')
        $default = @($subs -match '^\s*m?defaultDataSubId\s*=')
        if ($active.Count -ne 1 -or $default.Count -ne 1 -or
            $active[0] -cnotmatch '^\s*mActiveDataSubId\s*=\s*(\d+)\s*$') { return $unknown }
        $id = $Matches[1]
        if ([int]$id -eq [int]::MaxValue -or $default[0] -notmatch "=\s*$id\s*$") { return $unknown }

        # isub 可能重複列出同一訂閱。停用、無卡或對應多個卡槽時保留待確認。
        $slot = $null
        foreach ($row in $subs -cmatch "\bid=$id\b") {
            # 同列若同時列出多個訂閱，不能把第一組卡槽欄位配給另一訂閱。
            if ([regex]::Matches($row, '\bid=-?\d+\b').Count -ne 1) { continue }
            if ($row -cnotmatch '\bsimSlotIndex=(-?\d+)\b') { continue }
            $index = [int]$Matches[1]
            if ($index -lt 0 -or $index -gt 9 -or ($null -ne $slot -and $slot -ne $index) -or
                $row -cnotmatch '\bareUiccApplicationsEnabled=(1|true)\b') { return $unknown }
            $slot = $index
        }
        if ($null -eq $slot) { return $unknown }

        $phone = $null
        $service = $null
        foreach ($row in $rows) {
            if ($row -cmatch '^\s*Phone Id=(\d+)\b') { $phone = [int]$Matches[1] }
            if ($phone -eq $slot -and $row -cmatch '^\s*mServiceState=') {
                if ($null -ne $service) { return $unknown }
                $service = $row
            }
        }

        # 僅讀同一筆 PS/WWAN，避免誤取其他卡、語音、Wi-Fi 或 5G 顯示圖示。
        $ps = [regex]::Matches([string]$service, '\bdomain=PS\s+transportType=WWAN\b.*?(?=\bdomain=|}|$)')
        if ($ps.Count -ne 1 -or $ps[0].Value -cnotmatch '\bregistrationState=(HOME|ROAMING)\b') { return $unknown }
        $state = $Matches[1]
        if ($ps[0].Value -cmatch '\bnetworkRegistrationState=' -and
            $ps[0].Value -cnotmatch "\bnetworkRegistrationState=$state\b") { return $unknown }
        if ($ps[0].Value -cnotmatch '\baccessNetworkTechnology=(NR|LTE|LTE_CA|UMTS|GSM|HSPA|HSPAP|HSDPA|HSUPA|EDGE|GPRS)\b') {
            return $unknown
        }
        $rat = $Matches[1]
        $result = if ($rat -ceq 'NR') { '已註冊 5G SA' } else { '本次未見 SA 註冊' }
        return "SIM $($slot + 1)　PS/WWAN $state / $rat（$result）"
    } catch {
        return $unknown
    }
}
