# 僅在連線模式載入。所有 ADB 呼叫都指定同一台裝置，序號不寫進備份。
function Initialize-TwPort {
    if (!(Get-Command Initialize-TwPolicyTypes -CommandType Function -ErrorAction SilentlyContinue)) {
        . (Join-Path $PSScriptRoot 'Policy.ps1')
    }
    Initialize-TwPolicyTypes
    if ([TwSa.PolicyPort]::Crc([Text.Encoding]::ASCII.GetBytes('123456789')) -ne 0x906E -or
        [BitConverter]::ToString([TwSa.PolicyPort]::Frame([byte[]]@(0))) -cne '00-78-F0-7E') {
        throw 'DIAG CRC / HDLC 自我檢查失敗。'
    }
}

. (Join-Path $PSScriptRoot 'Adb.ps1')

function Resolve-TwAdb([string]$Adb,[string]$Serial) {
    $exe = Find-TwAdb $Adb
    $lines = @(& $exe devices)
    if ($LASTEXITCODE -ne 0) { throw 'adb devices 失敗。' }
    $ids = @(foreach ($line in $lines) {
        if ($line -match '^(\S+)\s+device\s*$') { $Matches[1] }
    })
    if ($Serial) { $ids = @($ids | Where-Object { $_ -ceq $Serial }) }
    if ($ids.Count -ne 1) { throw '請確認 USB 偵錯已授權。若有多台裝置，請使用 -Serial 指定。' }
    [pscustomobject]@{ Exe=$exe; Serial=$ids[0] }
}

# 台版 S20 FE 的兩個 DiagSerd 介面中，僅 MI_03 已實測可讀 EFS。
# 依型號與操作選定介面，不按 COM 編號猜測，也不在失敗後輪詢其他埠。
function Get-TwDiagInterface($State,[string]$Action) {
    if ($Action -in 'Check','Backup' -and $State.Model -ceq 'SM-G781B' -and $State.CSC -ceq 'BRI') {
        return 'MI_03'
    }
    return 'MI_02'
}

function Resolve-TwPort([string]$Serial,[string]$Port,[ValidateSet('MI_02','MI_03')][string]$Interface='MI_02') {
    # Get-PnpDeviceProperty 只讀取，但支援 ShouldProcess。避免主腳本的 -WhatIf 讓查詢傳回空值。
    $query = @{ WhatIf=$false; Confirm=$false }
    $ports = @(Get-PnpDevice -PresentOnly -Class Ports | Where-Object {
        $_.Status -eq 'OK' -and $_.FriendlyName -match 'SAMSUNG'
    })
    $matching = @(foreach ($dev in $ports) {
        $number = [regex]::Match($dev.FriendlyName,'(?i)\bCOM[0-9]+\b').Value.ToUpperInvariant()
        if (-not $number -or ($Port -and $number -ne $Port)) { continue }
        $hw = (Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName DEVPKEY_Device_HardwareIds @query).Data
        if (($hw -join ' ') -notmatch 'DiagSerd') { continue }
        $interfaces = @([regex]::Matches(($dev.InstanceId+' '+($hw -join ' ')), '(?i)\bMI_[0-9a-f]{2}\b') |
            ForEach-Object { $_.Value } | Sort-Object -Unique)
        if ($interfaces.Count -ne 1 -or $interfaces[0] -ne $Interface) { continue }
        $id = $dev.InstanceId
        for ($i=0; $i -lt 5; $i++) {
            $parent = Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_Parent -ErrorAction SilentlyContinue @query
            if (-not $parent -or -not $parent.Data) { break }
            $id = $parent.Data
            if ($id -match '^USB\\' -and ($id -split '\\')[-1] -eq $Serial) {
                $number
                break
            }
        }
    })
    if ($matching.Count -ne 1) {
        throw "無法唯一配對 USB 裝置和 Samsung DiagSerd $Interface。請確認驅動、DM + MODEM + ADB 及 COM 埠。"
    }
    return $matching[0]
}

function Read-TwAdb($Device,[string[]]$Arguments) {
    $result = @(& $Device.Exe -s $Device.Serial shell @Arguments 2>$null)
    if ($LASTEXITCODE -ne 0) { throw "ADB 讀取失敗：$($Arguments[0])" }
    $result
}

function Test-TwQualcommPhone($State) {
    if ($State.Manufacturer -ne 'samsung' -or $State.Model -notmatch '^SM-[A-Z0-9]+$' -or
        $State.KernelEmulator -in '1','true' -or $State.BootEmulator -in '1','true') { return $false }

    # MI_02 也可能是聯發科介面。廠商與平台訊號衝突時不送診斷指令。
    $platforms = @($State.Hardware,$State.BootHardware,$State.BoardPlatform,$State.SocModel)
    if ($platforms -match 'mediatek|mtk|mt\d{4}|exynos|s5e\d+|unisoc|sprd|ums\d+|kirin|goldfish|ranchu') {
        return $false
    }
    if ($State.SocManufacturer -notin '','unknown','n/a') {
        return $State.SocManufacturer -match '^(?:qti|qcom|qualcomm(?: technologies(?:,? inc\.?)?)?)$'
    }
    # 舊版 Android 可能沒有 ro.soc.manufacturer。
    return [bool]($platforms -match '^(?:qcom|qualcomm|(?:sm|msm|sdm|apq)\d{3,4}|lito|lahaina|taro|kalama|holi|shima)$')
}

function Get-TwDeviceState($Device,[switch]$AllowNoDiag,[switch]$ForApply) {
    $keys = [ordered]@{
        Model='ro.product.model'; CSC='ro.boot.sales_code'; AP='ro.build.PDA'; CP='gsm.version.baseband'
        Android='ro.build.version.release'; OneUI='ro.build.version.oneui'; Knox='ro.boot.warranty_bit'
        Locked='ro.boot.flash.locked'; Verified='ro.boot.verifiedbootstate'; USB='sys.usb.state'
        SIM='gsm.sim.state'; SimOperator='gsm.sim.operator.numeric'; Operator='gsm.operator.numeric'
        Network='gsm.network.type'; Manufacturer='ro.product.manufacturer'; SocManufacturer='ro.soc.manufacturer'
        Hardware='ro.hardware'; BootHardware='ro.boot.hardware'; BoardPlatform='ro.board.platform'
        SocModel='ro.soc.model'; KernelEmulator='ro.kernel.qemu'; BootEmulator='ro.boot.qemu'
    }
    $state = [ordered]@{}
    foreach ($key in $keys.Keys) {
        $state[$key] = ((Read-TwAdb $Device @('getprop',$keys[$key])) -join '').Trim()
    }
    # 同一版基頻可能依卡槽回報兩次。若兩個版本不同，保留整串讓寫入配對失敗。
    $cp = $state.CP.TrimEnd(',') -split ','
    if (@($cp -cne $cp[0]).Count -eq 0) { $state.CP = $cp[0] }
    $state.UID = ((Read-TwAdb $Device @('id','-u')) -join '').Trim()
    $state.Boot = ((Read-TwAdb $Device @('cat','/proc/sys/kernel/random/boot_id')) -join '').Trim()
    if (-not (Test-TwQualcommPhone $state)) {
        throw '無法確認 Samsung Qualcomm 實機，停止檢查。'
    }
    if ($state.UID -ne '2000') { throw '需要一般 ADB shell。' }
    if (($ForApply -or -not $AllowNoDiag) -and ($state.USB -split ',') -notcontains 'diag') {
        throw '需要已啟用的 DIAG 介面。'
    }
    $state.DisabledSlotProof = $null
    if ($ForApply -and $state.Model -ceq 'SM-S9160' -and $state.SIM -ceq 'LOADED,UNKNOWN') {
        $state.DisabledSlotProof = Get-TwDisabledSlotProof $Device $state.Boot
    }
    [pscustomobject]$state
}

function Test-TwCallIdle($Device) {
    $calls = @(Read-TwAdb $Device @('dumpsys','telephony.registry') |
        Where-Object { $_ -match '^\s*mCallState=' })
    return ($calls.Count -gt 0 -and @($calls | Where-Object { $_ -notmatch '^\s*mCallState=0\s*$' }).Count -eq 0)
}

# S23+ 停用第二卡時，UNKNOWN 本身無法證明卡槽已關閉。每次寫入前都重新核對。
function Get-TwDisabledSlotProof($Device,[string]$Boot) {
    foreach ($key in 'phone1_on','phone2_on','airplane_mode_on') {
        $expected = if ($key -eq 'phone1_on') { '1' } else { '0' }
        if (((Read-TwAdb $Device @('settings','get','global',$key)) -join '').Trim() -cne $expected) { return }
    }
    $subs = @(Read-TwAdb $Device @('dumpsys','isub'))
    $ids = @{}
    foreach ($row in $subs -cmatch '\bsimSlotIndex=[01]\b') {
        # 同一張卡的紀錄可能重複；不可混合不同訂閱的欄位。
        foreach ($key in 'id','simSlotIndex','areUiccApplicationsEnabled') {
            if ([regex]::Matches($row,"\b$key=").Count -ne 1) { return }
        }
        if ($row -cnotmatch '\bid=(\d+)\b') { return }
        $id = $Matches[1]
        if ($id -eq '2147483647' -or $row -cnotmatch '\bsimSlotIndex=([01])\b') { return }
        $slot = [int]$Matches[1]
        if ($ids.ContainsKey($slot) -and $ids[$slot] -cne $id) { return }
        if ($slot -eq 0) {
            if ($row -cnotmatch '\bareUiccApplicationsEnabled=1\b' -or
                $row -cnotmatch '\bmcc=466\b' -or $row -cnotmatch '\bmnc=92\b' -or
                [regex]::Matches($row,'\b(?:mcc|mnc)=').Count -ne 2) { return }
        } elseif ($row -cnotmatch '\bareUiccApplicationsEnabled=0\b') { return }
        $ids[$slot] = $id
    }
    if ($ids.Count -ne 2 -or $ids[0] -ceq $ids[1]) { return }
    $dds = $ids[0]
    $tel = @(Read-TwAdb $Device @('dumpsys','telephony.registry'))
    $defaults = @($subs -match '^\s*m?defaultDataSubId\s*=')
    $active = @($tel -cmatch '^\s*mActiveDataSubId\s*=')
    $primary = @($tel -cmatch '^\s*mDefaultPhoneId\s*=')
    if ($defaults.Count -ne 1 -or $defaults[0] -notmatch "^\s*m?defaultDataSubId\s*=\s*$dds\s*$" -or
        $active.Count -ne 1 -or $active[0] -cnotmatch "^\s*mActiveDataSubId\s*=\s*$dds\s*$" -or
        $primary.Count -ne 1 -or $primary[0] -cnotmatch '^\s*mDefaultPhoneId\s*=\s*0\s*$') { return }

    # 僅採用第一槽 PS/WWAN 的本地註冊，排除 WLAN、語音與第二槽資訊。
    $first = $false
    $service = $null
    foreach ($row in $tel) {
        if ($row -cmatch '^\s*Phone Id=(\d+)\b') { $first = $Matches[1] -eq '0' }
        if ($first -and $row -cmatch '^\s*mServiceState=') {
            if ($null -ne $service) { return }
            $service = $row
        }
    }
    $ps = [regex]::Matches([string]$service, '\bdomain=PS\s+transportType=WWAN\b.*?(?=\bdomain=|}|$)')
    if ($ps.Count -ne 1) { return }
    $reg = $ps[0].Value
    if ($reg -cnotmatch '\bregistrationState=HOME\b' -or
        [regex]::Matches($reg,'\bregistrationState=').Count -ne 1 -or
        $reg -cmatch '\bnetworkRegistrationState=(?!HOME\b)') { return }

    # 只在執行期間比對同一組卡槽，原始 ID 和 dumpsys 不寫入輸出。
    $bytes = [Text.Encoding]::UTF8.GetBytes("$Boot|$dds|$($ids[1])")
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
}

# AP、CP 只用來核對同一次操作，支援範圍由手機讀回的兩份 XML 決定。
function Assert-TwWriteState($State,$Original,[ValidateSet('Apply','Restore')][string]$Action) {
    foreach ($field in 'Model','AP','CP','Android','OneUI') {
        if ([string]::IsNullOrWhiteSpace($State.$field) -or $State.$field -in 'unknown','n/a' -or
            $State.$field -match '[,|\r\n]' -or $State.$field -cne $Original.$field) {
            throw "裝置或韌體資料不完整或已變動，未符合寫入條件 ($field)。"
        }
    }
    if (!(Test-TwQualcommPhone $State) -or $State.CSC -cne 'BRI' -or
        $State.Knox -ne '0' -or $State.Locked -ne '1' -or $State.Verified -cne 'green' -or
        $State.UID -ne '2000' -or ($State.USB -split ',') -notcontains 'diag') {
        throw '裝置、韌體或開機狀態未符合台版機型寫入條件。'
    }
    if ($State.Boot -notmatch '^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$' -or
        $State.Boot -cne $Original.Boot -or $State.SIM -cne $Original.SIM -or
        $State.SimOperator -cne $Original.SimOperator) {
        throw '開機或 SIM 狀態已變動，請重新檢查。'
    }
    if ($Action -eq 'Restore') { return }
    $disabled = $State.Model -ceq 'SM-S9160' -and $State.SIM -ceq 'LOADED,UNKNOWN' -and
        $State.PSObject.Properties['DisabledSlotProof'] -and $Original.PSObject.Properties['DisabledSlotProof'] -and
        $State.DisabledSlotProof -cmatch '^[0-9A-F]{64}$' -and $State.DisabledSlotProof -ceq $Original.DisabledSlotProof
    $single = if ($State.Model -ceq 'SM-F7110') { 'LOADED' } else { 'LOADED,ABSENT' }
    if (($State.SIM -cne $single -and -not $disabled) -or
        $State.SimOperator -notmatch '^46692,?$' -or $State.Operator -notmatch '^46692,?$') {
        throw '套用需中華電信 46692 單卡，SIM 1 本地註冊，SIM 2 無卡或 S23+ 已確認停用。'
    }
}

function Open-TwPort([string]$Name,[bool]$Writable) {
    [TwSa.PolicyPort]::new($Name,$Writable)
}

# 預覽碼只綁定本次開機、裝置、兩檔內容與實際操作，不保存原始識別資訊。
function Get-TwPreviewId($Device,$State,$Before,$Plan,[string]$Action,[string]$Scope) {
    $parts = @(
        'Pair-1', $Device.Serial, $State.Boot, $State.Model, $State.AP, $State.CP,
        $State.Android, $State.OneUI, $State.CSC, $State.SIM, $State.SimOperator,
        $State.DisabledSlotProof, $Plan.Kind, $Action.ToLowerInvariant(), $Scope.ToLowerInvariant()
        foreach ($name in $TwTargets) {
            Get-TwHash $Before[$name]
            Get-TwHash $Plan.After[$name]
        }
    )
    (Get-TwHash ([Text.Encoding]::UTF8.GetBytes(($parts -join [char]0)))).Substring(0,16)
}

function Read-TwSnapshot($Connection,[switch]$AllowMissing,[switch]$PairOnly) {
    $data = @{}
    $names = if ($PairOnly) { $TwTargets } else { $TwFiles }
    foreach ($name in $names) {
        if ($AllowMissing -and !$PairOnly) {
            $bytes = $Connection.ReadOptional($name)
            if ($null -eq $bytes) { continue }
        } else { $bytes = $Connection.Read($name) }
        if ($null -eq $bytes -or $bytes.Length -eq 0) { throw "未讀到有效內容：$name" }
        $data[$name] = $bytes
    }
    return $data
}

function Get-TwSnapshot([string]$Name,[switch]$AllowMissing,[switch]$PairOnly) {
    try { $connection = Open-TwPort $Name $false }
    catch {
        if ($_.Exception.GetBaseException().Message -ceq 'Device rejected Hello (0x13).') {
            throw "診斷埠 $Name 拒絕 EFS 交握（Hello 0x13），未讀取政策。請確認此機型的診斷介面。"
        }
        throw
    }
    try { Read-TwSnapshot $connection -AllowMissing:$AllowMissing -PairOnly:$PairOnly }
    finally { $connection.Dispose() }
}

function Invoke-TwChanges($Device,$State,[string]$Name,[hashtable]$Before,$Plan,[string]$Action,[string]$Run) {
    # 確認提示之後重新配對，拒絕連線中途換機。每個寫入目標重開一次連線。
    if ($Before.Count -ne 2 -or $Plan.After.Count -ne 2) { throw '實機寫入只接受兩份目標檔。' }
    foreach ($pair in $Before,$Plan.After) {
        $route = Get-TwPolicyRoute $pair
        if ($route.Kind -cne $Plan.Kind -or $route.Kind -cnotin 'A','B' -or
            !$pair.ContainsKey('policies.xml') -or (!$Plan.Structural -and (Get-TwProfileName $pair) -cne $Plan.Profile)) {
            throw '寫入前後政策組合不符。'
        }
    }
    $expected = $Before.Clone()
    $journal = Join-Path $Run 'events.log'
    foreach ($item in $Plan.Changes) {
        $newState = Get-TwDeviceState $Device -ForApply:($Action -eq 'Apply')
        Assert-TwWriteState $newState $State $Action
        if ((Resolve-TwPort $Device.Serial $Name) -ne $Name -or -not (Test-TwCallIdle $Device)) {
            throw '無法確認原本的診斷埠或通話閒置狀態。'
        }
        $conn = Open-TwPort $Name $true
        try {
            Assert-TwEqual $expected (Read-TwSnapshot $conn -PairOnly) -AllowMissing
            $file = $item.File
            Add-Content -LiteralPath $journal -Value "$(Get-Date -Format o) START $file $($item.From) -> $($item.To)"
            if ($Plan.Structural) {
                $conn.ReplaceXml($file,$expected[$file],$Plan.After[$file],$Plan.Kind,($Action -eq 'Restore'))
            } else {
                $conn.Replace($file,$expected[$file],$Plan.After[$file])
            }
            $expected[$file] = $Plan.After[$file]
            Assert-TwEqual $expected (Read-TwSnapshot $conn -PairOnly) -AllowMissing
            Add-Content -LiteralPath $journal -Value "$(Get-Date -Format o) VERIFIED $file"
        } finally { $conn.Dispose() }
    }
    $final = Get-TwDeviceState $Device -ForApply:($Action -eq 'Apply')
    Assert-TwWriteState $final $State $Action
    if ((Resolve-TwPort $Device.Serial $Name) -ne $Name) { throw '診斷埠已變動。' }
    $readback = Get-TwSnapshot $Name -PairOnly
    Assert-TwEqual $Plan.After $readback -AllowMissing
    Save-TwFolder (Join-Path $Run 'after') $readback -PairOnly
    Add-Content -LiteralPath $journal -Value "$(Get-Date -Format o) ALL VERIFIED"
    return $final
}
