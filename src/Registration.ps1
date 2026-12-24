# 只在記憶體中核對數據訂閱。分開處理「沒有足夠欄位」與「讀到不同 ID」。
function Get-TwDataSubscription([string[]]$Subs,[string[]]$Rows) {
    $defaults = @($Subs -match '^\s*m?defaultDataSubId\s*=')
    $active = @($Rows -cmatch '^\s*mActiveDataSubId\s*=')
    $result = [pscustomobject]@{ Id=''; Complete=($defaults.Count -eq 1 -and $active.Count -eq 1); Conflict=$false }
    foreach ($line in ($defaults + $active)) {
        if ($line -notmatch '^\s*(?:m?defaultDataSubId|mActiveDataSubId)\s*=\s*(\d+)\s*$' -or $Matches[1] -eq '2147483647') {
            $result.Complete = $false
            continue
        }
        if ($result.Id -and $result.Id -cne $Matches[1]) {
            $result.Conflict = $true
            break
        }
        $result.Id = $Matches[1]
    }
    return $result
}

# 同槽同一筆 PS/WWAN 才能判讀。先看註冊狀態，遭拒時可能沒有可辨識的 RAT。
function Get-TwPacketRegistration([string[]]$Rows,[int]$Slot) {
    $result = [pscustomobject]@{ State='UNKNOWN'; Rat='' }
    $phone = $null
    $services = 0
    $packets = [Collections.Generic.List[string]]::new()
    foreach ($row in $Rows) {
        if ($row -cmatch '^\s*Phone Id=(\d+)\b') { $phone = [int]$Matches[1] }
        if ($phone -eq $Slot -and $row -cmatch '^\s*mServiceState=') {
            $services++
            foreach ($entry in [regex]::Matches($row, '\bdomain=PS\s+transportType=WWAN\b.*?(?=\bdomain=|}|$)')) {
                $packets.Add($entry.Value)
            }
        }
    }
    # 同槽多筆資料不能證明已註冊，但不能漏掉其中明確的拒絕或緊急通話狀態。
    $fields = '\b(?:registrationState|networkRegistrationState)='
    if ($packets -cmatch ($fields + 'DENIED\b')) {
        $result.State = 'DENIED'
    } elseif ($packets -cmatch ($fields + 'EMERGENCY(?:_ONLY)?\b') -or
              $packets -cmatch '\b(?:emergencyEnabled|mEmergencyOnly|mIsEmergencyOnly|isEmergencyOnly|emergencyOnly)=(?:true|1)\b') {
        # 只認同槽 PS/WWAN 的狀態欄位，availableServices 含 EMERGENCY 也可能是正常服務。
        $result.State = 'EMERGENCY'
    } elseif ($packets -cmatch ($fields + '(?:NOT_REG(?:ISTERED)?(?:_OR)?_SEARCHING|NOT_REGISTERED)\b')) {
        $result.State = 'UNREGISTERED'
    }
    if ($result.State -ne 'UNKNOWN' -or $services -ne 1 -or $packets.Count -ne 1) { return $result }
    $reg = $packets[0]
    if ([regex]::Matches($reg,'\bregistrationState=').Count -eq 1 -and
        $reg -cmatch '\bregistrationState=(HOME|ROAMING)\b') {
        $state = $Matches[1]
        if ($reg -cmatch "\bnetworkRegistrationState=(?!$state\b)") { return $result }
        $result.State = $state
        if ($reg -cmatch '\baccessNetworkTechnology=(NR|LTE|LTE_CA|UMTS|GSM|HSPA|HSPAP|HSDPA|HSUPA|EDGE|GPRS)\b') {
            $result.Rat = $Matches[1]
        }
    }
    return $result
}

# 檢查與備份只顯示已核對的預設數據卡，不輸出訂閱 ID 或 dumpsys 原文。
function Get-TwRegistration($Device) {
    $unknown = '行動數據註冊待確認（無法核對預設數據卡或 PS/WWAN 狀態）。'
    try {
        $subs = @(Read-TwAdb $Device @('dumpsys','isub'))
        $rows = @(Read-TwAdb $Device @('dumpsys','telephony.registry'))
        $data = Get-TwDataSubscription $subs $rows
        if ($data.Conflict -or !$data.Id) { return $unknown }
        # 僅限緊急通話或遭拒時，使用中數據卡可能為 -1。仍須唯一對應到預設卡，且不能據此宣稱已註冊。
        if (!$data.Complete) {
            $active = @($rows -cmatch '^\s*mActiveDataSubId\s*=')
            if ($active.Count -ne 1 -or $active[0] -cnotmatch '^\s*mActiveDataSubId\s*=\s*-1\s*$' -or
                @($subs -match '^\s*m?defaultDataSubId\s*=').Count -ne 1) { return $unknown }
        }
        $id = $data.Id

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

        $packet = Get-TwPacketRegistration $rows $slot
        if ($packet.State -eq 'DENIED') { return "SIM $($slot + 1)　PS/WWAN DENIED（行動數據註冊遭拒）" }
        if ($packet.State -eq 'EMERGENCY') { return "SIM $($slot + 1)　PS/WWAN EMERGENCY（僅限緊急通話）" }
        if ($packet.State -eq 'UNREGISTERED') { return "SIM $($slot + 1)　PS/WWAN 尚未註冊" }
        if (!$data.Complete -or !$packet.Rat) { return $unknown }
        $state = $packet.State
        $rat = $packet.Rat
        $result = if ($rat -ceq 'NR') { '已註冊 5G SA' } else { '本次未見 SA 註冊' }
        return "SIM $($slot + 1)　PS/WWAN $state / $rat（$result）"
    } catch {
        return $unknown
    }
}
