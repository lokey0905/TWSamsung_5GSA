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
. (Join-Path $PSScriptRoot 'Registration.ps1')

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

# 台版 S20 FE 保留已驗證的唯讀捷徑。其他情況先從 MI_02 開始。
function Get-TwDiagInterface($State,[string]$Action) {
    if ($Action -in 'Check','Backup' -and $State.Model -ceq 'SM-G781B' -and $State.CSC -ceq 'BRI') {
        return 'MI_03'
    }
    return 'MI_02'
}

# 自動配對指定介面。手動指定 COM 時也必須核對其介面與 USB 父裝置。
function Resolve-TwDiagEndpoint([string]$Serial,[string]$Port,[string]$Interface) {
    if (!$Serial -or (!$Port -and !$Interface)) { throw '缺少配對所需的裝置或診斷介面。' }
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
        if ($interfaces.Count -ne 1 -or $interfaces[0] -notin 'MI_02','MI_03') { continue }
        $detected = $interfaces[0].ToUpperInvariant()
        if ($Interface -and $detected -ne $Interface) { continue }
        $id = $dev.InstanceId
        for ($i=0; $i -lt 5; $i++) {
            $parent = Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_Parent -ErrorAction SilentlyContinue @query
            if (-not $parent -or -not $parent.Data) { break }
            $id = $parent.Data
            if ($id -match '^USB\\' -and ($id -split '\\')[-1] -eq $Serial) {
                [pscustomobject]@{ Name=$number; Interface=$detected }
                break
            }
        }
    })
    if ($matching.Count -ne 1) {
        $requested = if ($Interface) { $Interface } else { "$Port（MI_02 或 MI_03）" }
        throw "無法唯一配對 USB 裝置和 Samsung DiagSerd $requested。請確認驅動、DM + MODEM + ADB 及 COM 埠。"
    }
    return $matching[0]
}

function Resolve-TwPort([string]$Serial,[string]$Port,[ValidateSet('MI_02','MI_03')][string]$Interface='MI_02') {
    return (Resolve-TwDiagEndpoint $Serial $Port $Interface).Name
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
    $state.ApplyEvidence = $null
    if ($ForApply) {
        $sim = Get-TwSingleSim $state
        # 換網時網路代碼可能短暫清空，仍須核對同一張 SIM。
        if ($sim) {
            $state.ApplyEvidence = Get-TwApplyEvidence $Device $state $sim
        }
    }
    [pscustomobject]$state
}

function Test-TwCallIdle($Device) {
    $calls = @(Read-TwAdb $Device @('dumpsys','telephony.registry') |
        Where-Object { $_ -match '^\s*mCallState=' })
    return ($calls.Count -gt 0 -and @($calls | Where-Object { $_ -notmatch '^\s*mCallState=0\s*$' }).Count -eq 0)
}

# 一般單卡容許舊版缺少欄位，但明確矛盾時停止。UNKNOWN 必須另證明第二張卡已停用。
function Get-TwApplyEvidence($Device,$State,$Sim) {
    $disabled = $State.SIM -ceq 'LOADED,UNKNOWN'
    if ($disabled) {
        foreach ($key in 'phone1_on','phone2_on','airplane_mode_on') {
            $expected = if ($key -eq 'phone1_on') { '1' } else { '0' }
            if (((Read-TwAdb $Device @('settings','get','global',$key)) -join '').Trim() -cne $expected) { return }
        }
    }
    $subs = @(Read-TwAdb $Device @('dumpsys','isub'))
    $ids = @{}
    $verified = $false
    foreach ($row in $subs -cmatch '\bsimSlotIndex=[01]\b') {
        # 同一張卡可能重複列出。不得拼接多張卡的資料，也不使用已移除的舊訂閱。
        foreach ($key in 'id','simSlotIndex','areUiccApplicationsEnabled','mcc','mnc') {
            if ([regex]::Matches($row,"\b$key=").Count -gt 1) { return }
        }
        $slot = [int][regex]::Match($row,'\bsimSlotIndex=([01])\b').Groups[1].Value
        $enabled = $row -cmatch '\bareUiccApplicationsEnabled=(1|true)\b'
        $off = $row -cmatch '\bareUiccApplicationsEnabled=(0|false)\b'
        if ($slot -ne $Sim.Slot) {
            if ($enabled -or ($disabled -and !$off)) { return }
            if (!$disabled) { continue }
        } elseif ($off -or ($disabled -and !$enabled)) { return }

        $id = [regex]::Match($row,'\bid=(\d+)\b').Groups[1].Value
        if (!$id -or $id -eq '2147483647') {
            if ($disabled) { return }
        } else {
            if ($ids.ContainsKey($slot) -and $ids[$slot] -cne $id) { return }
            $ids[$slot] = $id
        }
        if ($slot -ne $Sim.Slot) { continue }

        # 比對的是同槽 SIM 的兩個來源。網路業者碼可能因電信商合併而不同。
        $mcc = [regex]::Match($row,'\bmcc=(\d{3})\b').Groups[1].Value
        $mnc = [regex]::Match($row,'\bmnc=(\d{1,3})\b').Groups[1].Value
        if (($mcc -and $mcc -cne '466') -or ($mnc -and "466-$($mnc.PadLeft(2,'0'))" -cne $Sim.Plmn)) { return }
        if ($enabled -and $mcc -and $mnc -and $id -and $id -ne '2147483647') { $verified = $true }
        elseif ($disabled) { return }
    }
    if ($disabled -and ($ids.Count -ne 2 -or $ids[0] -ceq $ids[1])) { return }
    $dds = $ids[$Sim.Slot]
    $tel = @(Read-TwAdb $Device @('dumpsys','telephony.registry'))
    $data = Get-TwDataSubscription $subs $tel
    if ($data.Conflict -or ($dds -and $data.Id -and $dds -cne $data.Id)) { return }
    # 缺少卡槽對應時，仍用可讀的數據訂閱偵測換卡，並保留資料不完整警告。
    if (!$dds -and $data.Id) { $ids[$Sim.Slot] = $data.Id }
    if ($disabled) {
        $primary = @($tel -cmatch '^\s*mDefaultPhoneId\s*=')
        if ($primary.Count -gt 1 -or ($primary.Count -eq 1 -and $primary[0] -cnotmatch '^\s*mDefaultPhoneId\s*=\s*(?:0|-1)\s*$')) { return }
        # 未指定預設卡時保留兩槽的訂閱證據。寫入前仍要求所有欄位齊全。
        $verified = $verified -and $primary.Count -eq 1 -and $primary[0] -cmatch '^\s*mDefaultPhoneId\s*=\s*0\s*$'
    }
    # 即使舊版無法解析預設數據卡，也不能略過同槽明確的 DENIED。
    $packet = Get-TwPacketRegistration $tel $Sim.Slot
    $bytes = [Text.Encoding]::UTF8.GetBytes("$($State.Boot)|$($Sim.Plmn)|$($State.SIM)|$($ids[0])|$($ids[1])")
    [pscustomobject]@{
        Proof = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
        SimState = $State.SIM; Plmn = $Sim.Plmn; Verified = $verified -and $data.Complete
        Registration = $packet.State
    }
}

# 傳回唯一一張台灣 SIM 的卡槽與 PLMN，不限電信商。雙卡、無卡、外國 SIM 或卡槽資料矛盾時傳回空值。
# TaiwanNetwork 只檢查同槽網路業者碼，PS/WWAN 註冊另外核對。
function Get-TwSingleSim($State) {
    $slot = switch -CaseSensitive ($State.SIM) {
        'LOADED' { 0 }
        'LOADED,ABSENT' { 0 }
        'LOADED,UNKNOWN' { 0 }
        'ABSENT,LOADED' { 1 }
        default { return }
    }
    $pattern = if ($slot) { '^,466([0-9]{2})$' } else { '^466([0-9]{2}),?$' }
    if ($State.SimOperator -cnotmatch $pattern) { return }
    [pscustomobject]@{ Slot=$slot; Plmn="466-$($Matches[1])"; TaiwanNetwork=($State.Operator -cmatch $pattern) }
}

# AP、CP 只用來核對同一次操作，支援範圍由手機讀回的兩份 XML 決定。
function Assert-TwWriteState($State,$Original,[ValidateSet('Apply','Restore')][string]$Action,
    [ValidateSet('Before','Between','After')][string]$Phase='Before') {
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
    $disabled = $State.SIM -ceq 'LOADED,UNKNOWN'
    $single = if ($State.Model -ceq 'SM-F7110') { @('LOADED') } else { 'LOADED,ABSENT','ABSENT,LOADED' }
    $sim = Get-TwSingleSim $State
    if (($State.SIM -cnotin $single -and -not $disabled) -or !$sim) {
        throw '套用需單卡，請確認只啟用一張台灣電信商的 SIM。'
    }
    $evidence = $State.ApplyEvidence
    if ($disabled -and !$evidence) {
        throw '單卡核對失敗。無法確認第二卡槽已停用，或 SIM 業者、卡槽與訂閱資料不一致。請確認是否插入第二張 SIM 或啟用 eSIM，待系統完成辨識後重新檢查。'
    }
    if (!$evidence -or !$Original.ApplyEvidence -or $evidence.SimState -cne $State.SIM -or $evidence.Plmn -cne $sim.Plmn -or
        $evidence.Proof -cnotmatch '^[0-9A-F]{64}$' -or $evidence.Proof -cne $Original.ApplyEvidence.Proof) {
        throw '單卡核對失敗。SIM 業者、卡槽或訂閱資料不一致或已變動，請確認第二張卡已取出或停用，稍候再檢查。'
    }
    $slot = $sim.Slot + 1
    # 全部寫入後只剩獨立讀回與備份。網路重新註冊不影響檔案比對，仍須通過上面的裝置和 SIM 身分核對。
    $lostData = !$evidence.Verified -and ($disabled -or $Original.ApplyEvidence.Verified)
    $lostRegistration = $evidence.Registration -ceq 'UNKNOWN' -and $Original.ApplyEvidence.Registration -cne 'UNKNOWN'
    if ($Phase -eq 'After') {
        if (!$sim.TaiwanNetwork -or $lostData -or $evidence.Registration -cnotin 'HOME','ROAMING' -or
            ($disabled -and $evidence.Registration -cne 'HOME')) {
            Write-Warning "寫入後 SIM $slot 的網路狀態需重新確認（PS/WWAN $($evidence.Registration)）。繼續讀回驗證檔案，稍後請再檢查註冊狀態。"
        }
        return
    }
    if ($evidence.Registration -ceq 'DENIED') { throw "單卡檢查失敗。SIM $slot 行動數據註冊遭拒（PS/WWAN DENIED），請先確認門號與網路服務。" }
    if ($evidence.Registration -ceq 'EMERGENCY') { throw "單卡檢查失敗。SIM $slot 僅限緊急通話（PS/WWAN EMERGENCY），請先確認門號與網路服務。" }
    if ($disabled -and $evidence.Registration -ceq 'ROAMING') {
        throw '單卡檢查失敗。停用第二槽時須確認 SIM 1 為 PS/WWAN HOME。'
    }
    if (!$sim.TaiwanNetwork -and $State.Operator -cnotin '',',') {
        throw "單卡檢查失敗。無法確認 SIM $slot 的網路業者代碼屬於台灣。"
    }
    if ($Phase -eq 'Between' -and (!$sim.TaiwanNetwork -or $lostData -or $lostRegistration -or $evidence.Registration -ceq 'UNREGISTERED')) {
        throw [TimeoutException]::new("SIM $slot 尚未恢復原本的數據卡與 PS/WWAN 註冊狀態，停止寫入下一份檔案。")
    }
    if ($evidence.Registration -ceq 'UNREGISTERED') { throw "單卡檢查失敗。SIM $slot 的 PS/WWAN 尚未註冊，請等待連上台灣網路。" }
    if (!$sim.TaiwanNetwork) { throw "單卡檢查失敗。請確認 SIM $slot 已連上台灣的行動網路。" }
    if ($disabled -and (!$evidence.Verified -or $evidence.Registration -cne 'HOME')) {
        throw '單卡檢查失敗。停用第二槽時須確認 SIM 1 為預設及使用中的數據卡，且已註冊 PS/WWAN HOME。請等候網路註冊再試。'
    }
    if (!$evidence.Verified -and ([object]::ReferenceEquals($State,$Original) -or $Original.ApplyEvidence.Verified)) {
        Write-Warning "SIM $slot 的訂閱資料不完整，無法交叉核對全部欄位。請確認使用中的 SIM 與預設數據卡一致。"
    }
    if ($evidence.Registration -ceq 'UNKNOWN' -and
        ([object]::ReferenceEquals($State,$Original) -or $Original.ApplyEvidence.Registration -cne 'UNKNOWN')) {
        Write-Warning "無法判讀 SIM $slot 的 PS/WWAN 註冊狀態。請先確認已連上台灣行動網路。"
    }
}

function Open-TwPort([string]$Name,[bool]$Writable) {
    [TwSa.PolicyPort]::new($Name,$Writable)
}

# 啟用預覽也綁定本次卡槽與訂閱，不保存原始識別資訊。
function Get-TwPreviewId($Device,$State,$Before,$Plan,[string]$Action,[string]$Scope,[string]$Name,[string]$Interface) {
    $parts = @(
        'Pair-2', $Device.Serial, $Name, $Interface, $State.Boot, $State.Model, $State.AP, $State.CP,
        $State.Android, $State.OneUI, $State.CSC, $State.SIM, $State.SimOperator,
        $Plan.Kind, $Action.ToLowerInvariant(), $Scope.ToLowerInvariant()
        if ($Action -eq 'Apply' -or ($Action -eq 'RestoreBackup' -and $State.ApplyEvidence)) { $State.ApplyEvidence.Proof }
        if ($Action -eq 'RestoreBackup') { $Plan.BackupHashes }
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
            # 只標記唯讀連線建構時的明確拒絕。讀取檔案的例外不得觸發換埠。
            $failure = [IO.InvalidDataException]::new("診斷埠 $Name 拒絕 EFS 交握（Hello 0x13），未讀取政策。請確認此機型的診斷介面。",$_.Exception)
            $failure.Data['EfsHello'] = 0x13
            throw $failure
        }
        throw
    }
    try { Read-TwSnapshot $connection -AllowMissing:$AllowMissing -PairOnly:$PairOnly }
    finally { $connection.Dispose() }
}

# 只有初次唯讀探測能切換介面。後續寫入和獨立讀回不會再進入這個流程。
function Get-TwInitialSnapshot($Device,$State,[string]$Action,[string]$Port) {
    if ($Port) {
        $endpoint = Resolve-TwDiagEndpoint -Serial $Device.Serial -Port $Port
        $name = $endpoint.Name
        $interface = $endpoint.Interface
    } else {
        $interface = Get-TwDiagInterface $State $Action
        $name = Resolve-TwPort $Device.Serial -Interface $interface
    }
    $readOnly = $Action -in 'Check','Backup'
    $options = @{ AllowMissing=$readOnly; PairOnly=(!$readOnly) }
    try {
        $files = Get-TwSnapshot $name @options
    } catch [IO.InvalidDataException] {
        if ($Port -or $interface -cne 'MI_02' -or $_.Exception.Data['EfsHello'] -ne 0x13) { throw }
        Write-Warning "$name（MI_02）拒絕 EFS 交握（Hello 0x13），改以唯讀方式檢查同一裝置的 MI_03。"
        $interface = 'MI_03'
        $alternate = Resolve-TwPort $Device.Serial -Interface $interface
        if ($alternate -eq $name) { throw '診斷介面對應的 COM 埠已變動，請重新檢查。' }
        $name = $alternate
        $files = Get-TwSnapshot $name @options
    }
    [pscustomobject]@{ Name=$name; Interface=$interface; Files=$files }
}

function Invoke-TwChanges($Device,$State,[string]$Name,[hashtable]$Before,$Plan,[string]$Action,[string]$Run,
    [ValidateSet('MI_02','MI_03')][string]$Interface='MI_02') {
    # 確認提示之後重新配對，拒絕連線中途換機。每個寫入目標重開一次連線。
    if ($Before.Count -ne 2 -or $Plan.After.Count -ne 2) { throw '實機寫入只接受兩份目標檔。' }
    $plmn = if ($Action -eq 'Apply') { $State.ApplyEvidence.Plmn } else { '466-92' }
    foreach ($pair in $Before,$Plan.After) {
        $route = Get-TwPolicyRoute $pair $plmn
        if ($Action -eq 'Apply' -and (Get-TwSimRouteConflict $pair $plmn $route)) {
            throw '無法確認目前 SIM 業者與中華電信適用相同的政策分支，停止寫入。'
        }
        if ($route.Kind -cne $Plan.Kind -or $route.Kind -cnotin 'A','B' -or
            !$pair.ContainsKey('policies.xml') -or (!$Plan.Structural -and (Get-TwProfileName $pair) -cne $Plan.Profile)) {
            throw '寫入前後政策組合不符。'
        }
    }
    $expected = $Before.Clone()
    $journal = Join-Path $Run 'events.log'
    $phase = 'Before'
    foreach ($item in $Plan.Changes) {
        # 僅在兩次寫入之間短暫等候重新註冊。只重讀狀態，不重試寫入或忽略其他檢查失敗。
        for ($attempt=0; ; $attempt++) {
            $newState = Get-TwDeviceState $Device -ForApply:($Action -eq 'Apply')
            try {
                Assert-TwWriteState $newState $State $Action -Phase $phase
                break
            } catch [TimeoutException] {
                if ($attempt -ge 2) { throw }
                Write-Warning '暫時無法確認行動網路註冊，2 秒後重新檢查。'
                Start-Sleep -Seconds 2
            }
        }
        if ((Resolve-TwPort $Device.Serial $Name -Interface $Interface) -ne $Name -or -not (Test-TwCallIdle $Device)) {
            throw '無法確認原本的診斷埠或通話閒置狀態。'
        }
        $conn = Open-TwPort $Name $true
        try {
            Assert-TwEqual $expected (Read-TwSnapshot $conn -PairOnly) -AllowMissing
            $file = $item.File
            Add-Content -LiteralPath $journal -Value "$(Get-Date -Format o) START $file $($item.From) -> $($item.To)"
            if ($Plan.Structural) {
                # 從備份還原時兩個欄位的方向可能不同。
                $restoring = $item.To -cin 'none','true'
                $conn.ReplaceXml($file,$expected[$file],$Plan.After[$file],$Plan.Kind,$restoring)
            } else {
                $conn.Replace($file,$expected[$file],$Plan.After[$file])
            }
            $expected[$file] = $Plan.After[$file]
            Assert-TwEqual $expected (Read-TwSnapshot $conn -PairOnly) -AllowMissing
            Add-Content -LiteralPath $journal -Value "$(Get-Date -Format o) VERIFIED $file"
        } finally { $conn.Dispose() }
        $phase = 'Between'
    }
    $final = Get-TwDeviceState $Device -ForApply:($Action -eq 'Apply')
    Assert-TwWriteState $final $State $Action -Phase After
    if ((Resolve-TwPort $Device.Serial $Name -Interface $Interface) -ne $Name) { throw '診斷埠已變動。' }
    $readback = Get-TwSnapshot $Name -PairOnly
    Assert-TwEqual $Plan.After $readback -AllowMissing
    Save-TwFolder (Join-Path $Run 'after') $readback -PairOnly -SimPlmn $plmn -DeviceState $final
    Add-Content -LiteralPath $journal -Value "$(Get-Date -Format o) ALL VERIFIED"
    return $final
}
