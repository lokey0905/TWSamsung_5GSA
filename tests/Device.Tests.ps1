#requires -Version 7.4
# 純合成資料。替代所有 ADB 查詢和診斷埠，不呼叫手機。
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot '../src/Policy.ps1')
. (Join-Path $PSScriptRoot '../src/Device.ps1')

function Assert-True([bool]$Condition,[string]$Label) {
    if (-not $Condition) { throw "Failed: $Label" }
}

function Assert-Rejected([scriptblock]$Body,[string]$Expected) {
    try { $null = & $Body }
    catch {
        if ($_.Exception.Message -notlike "*$Expected*") { throw }
        return
    }
    throw "Expected rejection: $Expected"
}

$device = [pscustomobject]@{ Serial='TEST-DEVICE' }
$plusProps = @{
    'ro.product.manufacturer'='samsung'; 'ro.product.model'='SM-S9160'; 'ro.boot.sales_code'='BRI'
    'ro.soc.manufacturer'='Qualcomm'; 'ro.board.platform'='kalama'; 'ro.hardware'='qcom'
    'ro.build.PDA'='S9160ZHS6EZA1'; 'gsm.version.baseband'='S9160ZCS6EZA1,S9160ZCS6EZA1'
    'ro.build.version.release'='16'; 'ro.build.version.oneui'='80000'; 'ro.boot.warranty_bit'='0'
    'ro.boot.flash.locked'='1'; 'ro.boot.verifiedbootstate'='green'; 'sys.usb.state'='acm,diag,adb'
    'gsm.sim.state'='LOADED,ABSENT'; 'gsm.sim.operator.numeric'='46692,'; 'gsm.operator.numeric'='46692,'
}
$sample = @{
    'id -u'='2000'; 'cat /proc/sys/kernel/random/boot_id'=[guid]::NewGuid().ToString()
    'settings get global phone1_on'='1'; 'settings get global phone2_on'='0'
    'settings get global airplane_mode_on'='0'
    'dumpsys isub'=@(
        '  defaultDataSubId=42'
        '  id=41 simSlotIndex=1 isEmbedded=0 areUiccApplicationsEnabled=0'
        '  id=42 simSlotIndex=0 mcc=466 mnc=92 areUiccApplicationsEnabled=1'
    )
    'dumpsys telephony.registry'=@(
        '  Phone Id=0'
        '    mServiceState={domain=PS transportType=WLAN registrationState=HOME, domain=PS transportType=WWAN registrationState=HOME accessNetworkTechnology=LTE}'
        '  Phone Id=1'
        '    mServiceState={domain=PS transportType=WWAN registrationState=HOME}'
        '  mActiveDataSubId=42'
        '  mDefaultPhoneId=0'
    )
}
function Read-TwAdb($Device,[string[]]$Arguments) {
    if ($Arguments[0] -eq 'getprop') { return $props[$Arguments[1]] }
    $key = $Arguments -join ' '
    if (-not $responses.ContainsKey($key)) { throw 'Missing mock response' }
    $responses[$key]
}

$responses = $sample.Clone()
$props = $plusProps.Clone()
$plus = Get-TwDeviceState $device -ForApply
Assert-TwWriteState $plus $plus Apply
Assert-TwWriteState $plus $plus Restore
foreach ($model in 'SM-S7110','SM-F7110','SM-A5260','SM-G9910','SM-A426B','SM-S9990') {
    $props['ro.product.model'] = $model
    $other = Get-TwDeviceState $device
    Assert-Rejected { Assert-TwWriteState $other $plus Apply } '寫入條件'
    Assert-Rejected { Assert-TwWriteState $other $plus Restore } '寫入條件'
}
$props = $plusProps.Clone()
$props['ro.soc.manufacturer'] = ''
$props['ro.hardware'] = ''
$props['ro.board.platform'] = 'lito'
$null = Get-TwDeviceState $device
$props['ro.board.platform'] = 'unknown'
Assert-Rejected { Get-TwDeviceState $device } 'Qualcomm'
foreach ($case in @(
    @('ro.soc.manufacturer','MediaTek'), @('ro.boot.hardware','exynos2100'), @('ro.board.platform','mt6853'),
    @('ro.soc.model','S5E9925'), @('ro.product.manufacturer','other'), @('ro.kernel.qemu','1'),
    @('ro.boot.qemu','1'), @('ro.product.model','other')
)) {
    $props = $plusProps.Clone()
    $props[$case[0]] = $case[1]
    Assert-Rejected { Get-TwDeviceState $device -AllowNoDiag } 'Qualcomm'
}
$props = $plusProps.Clone()
$props['sys.usb.state'] = 'mtp,adb'
Assert-Rejected { Get-TwDeviceState $device } 'DIAG'
$adbOnly = Get-TwDeviceState $device -AllowNoDiag
Assert-Rejected { Assert-TwWriteState $adbOnly $adbOnly Apply } '寫入條件'
$responses['id -u'] = '0'
Assert-Rejected { Get-TwDeviceState $device -AllowNoDiag } 'shell'
$responses = $sample.Clone()
Write-Host 'PASS Samsung Qualcomm detection, conflicts, device drift and ADB-only status'

# 兩版 A52 與一組虛構機型／韌體應通過相同狀態檢查。能否修改由目標 XML 決定。
$bPhones = @(
    @('SM-S7110','16','80500','S7110ZHS8GZG1','S7110ZCS8GZG1','LOADED,ABSENT'),
    @('SM-G9900','12','40100','G9900ZHS3CVJ1','G9900ZHS3CVJ1','LOADED,ABSENT'),
    @('SM-F7110','13','50101','F7110ZSS5FWK2','F7110ZCS5FWK2','LOADED'),
    @('SM-A5260','14','60100','A5260ZHSCGYC1','A5260ZHSCGYC1','LOADED,ABSENT'),
    @('SM-A5260','13','50100','A5260ZHS4EWG1','A5260ZHU4EWE1','LOADED,ABSENT'),
    @('SM-S9990','17','90000','S9990ZHS1TEST','S9990ZCS1TEST','LOADED,ABSENT')
)
foreach ($data in $bPhones) {
    $model,$android,$oneUI,$ap,$cp,$sim = $data
    $props = $plusProps.Clone()
    $props['ro.product.model'] = $model
    $props['ro.build.version.release'] = $android
    $props['ro.build.version.oneui'] = $oneUI
    $props['ro.build.PDA'] = $ap
    $props['gsm.version.baseband'] = if ($model -eq 'SM-A5260') { "$cp,$cp" } else { $cp }
    $props['gsm.sim.state'] = $sim
    $props['gsm.sim.operator.numeric'] = '46692'
    $props['gsm.operator.numeric'] = if ($sim -eq 'LOADED') { '46692' } else { '46692,' }
    $phone = Get-TwDeviceState $device -ForApply
    Assert-True ($phone.CP -ceq $cp) "$model CP normalization"
    Assert-TwWriteState $phone $phone Apply
    Assert-TwWriteState $phone $phone Restore
    foreach ($badField in @{
        Model=$plus.Model; AP=$plus.AP; CP=$plus.CP; Android='15'; OneUI='70000'
    }.GetEnumerator()) {
        $bad = $phone.PSObject.Copy()
        $bad.($badField.Key) = $badField.Value
        Assert-Rejected { Assert-TwWriteState $bad $phone Apply } '寫入條件'
        Assert-Rejected { Assert-TwWriteState $bad $phone Restore } '寫入條件'
    }
    foreach ($badField in @{
        CSC='TGY'; Knox='1'; Locked='0'; Verified='orange'
    }.GetEnumerator()) {
        $bad = $phone.PSObject.Copy()
        $bad.($badField.Key) = $badField.Value
        Assert-Rejected { Assert-TwWriteState $bad $bad Apply } '寫入條件'
        Assert-Rejected { Assert-TwWriteState $bad $bad Restore } '寫入條件'
    }
    $bad = $phone.PSObject.Copy()
    $bad.Boot = [guid]::NewGuid().ToString()
    Assert-Rejected { Assert-TwWriteState $bad $phone Apply } '開機'
    Assert-Rejected { Assert-TwWriteState $bad $phone Restore } '開機'

    foreach ($invalidSim in 'ABSENT','ABSENT,ABSENT','ABSENT,LOADED','LOADED,LOADED','LOADED,UNKNOWN','LOADED') {
        if ($invalidSim -ceq $sim) { continue }
        $bad = $phone.PSObject.Copy()
        $bad.SIM = $invalidSim
        Assert-Rejected { Assert-TwWriteState $bad $bad Apply } '單卡'
    }
    # 外國 SIM、國外漫遊、未註冊及格式不明都不能啟用。
    foreach ($value in '45400','44010','466','4669','466920','','46692,46601') {
        foreach ($field in 'SimOperator','Operator') {
            $bad = $phone.PSObject.Copy()
            $bad.$field = $value
            Assert-Rejected { Assert-TwWriteState $bad $bad Apply } '單卡'
        }
    }
    # 不限電信商。46689 註冊在 46697 代表合併後的門號。
    foreach ($pair in @('46601','46601'),@('46697','46697'),@('46689','46697')) {
        $props['gsm.sim.operator.numeric'],$props['gsm.operator.numeric'] = $pair
        $responses['dumpsys isub'] = $sample['dumpsys isub'] -creplace 'mnc=92',"mnc=$($pair[0].Substring(3))"
        $any = Get-TwDeviceState $device -ForApply
        Assert-TwWriteState $any $any Apply
        $found = Get-TwSingleSim $any
        Assert-True ($found.Slot -eq 0 -and $found.Plmn -ceq "466-$($pair[0].Substring(3))") "$model carrier $($pair[0])"
    }
    # 單獨使用卡槽 2 時，SIM 與網路都必須屬於卡槽 2。
    $props['gsm.sim.state'] = 'ABSENT,LOADED'
    $props['gsm.sim.operator.numeric'] = $props['gsm.operator.numeric'] = ',46692'
    $responses['dumpsys isub'] = @('defaultDataSubId=42','id=42 simSlotIndex=1 mcc=466 mnc=92 areUiccApplicationsEnabled=1')
    $second = Get-TwDeviceState $device -ForApply
    $responses = $sample.Clone()
    if ($sim -eq 'LOADED') {
        Assert-Rejected { Assert-TwWriteState $second $second Apply } '單卡'
    } else {
        Assert-TwWriteState $second $second Apply
        Assert-True ((Get-TwSingleSim $second).Slot -eq 1) "$model second slot"
        foreach ($field in 'SimOperator','Operator') {
            foreach ($value in '46692,','46692','46601,46692',',45400',',') {
                $bad = $second.PSObject.Copy()
                $bad.$field = $value
                Assert-Rejected { Assert-TwWriteState $bad $bad Apply } '單卡'
            }
        }
    }
    # 雙卡不論電信商都不能啟用，但可以還原。
    foreach ($operators in '46692,46692','46692,46697') {
        $dual = $phone.PSObject.Copy()
        $dual.SIM = 'LOADED,LOADED'; $dual.SimOperator = $operators; $dual.Operator = $operators
        Assert-Rejected { Assert-TwWriteState $dual $dual Apply } '單卡'
        Assert-TwWriteState $dual $dual Restore
    }
}
Write-Host 'PASS both A52 builds, new firmware, session stability, boot integrity, any Taiwan carrier and single-SIM checks'

foreach ($case in @(
    @('ro.build.PDA',''), @('ro.build.PDA','unknown'), @('gsm.version.baseband',''),
    @('gsm.version.baseband','unknown'), @('gsm.version.baseband','S9160ZCS6EZA1,S9160ZCS7EZA1'),
    @('ro.build.version.release',''), @('ro.build.version.oneui',''),
    @('ro.boot.sales_code','TGY'), @('ro.boot.warranty_bit','1')
)) {
    $props = $plusProps.Clone()
    $props[$case[0]] = $case[1]
    $mixed = Get-TwDeviceState $device
    Assert-Rejected { Assert-TwWriteState $mixed $mixed Apply } '寫入條件'
    Assert-Rejected { Assert-TwWriteState $mixed $mixed Restore } '寫入條件'
}
$props = $plusProps.Clone()
$props['gsm.sim.state'] = 'LOADED,UNKNOWN'
Assert-True ($null -eq (Get-TwDeviceState $device).ApplyEvidence) 'skip proof for reads and restore'
$verified = Get-TwDeviceState $device -ForApply
Assert-TwWriteState $verified $verified Apply
Assert-True ($verified.ApplyEvidence.Proof -match '^[A-F0-9]{64}$') 'no raw subscription IDs'
$responses['dumpsys isub'] = $responses['dumpsys isub'] -creplace 'mnc=92','mnc=97'
$mismatch = Get-TwDeviceState $device -ForApply
Assert-Rejected { Assert-TwWriteState $mismatch $verified Apply } 'SIM 業者'
Assert-Rejected { Assert-TwWriteState $mismatch $mismatch Apply } 'SIM 業者'
$props['gsm.sim.operator.numeric'] = $props['gsm.operator.numeric'] = '46697,'
$otherCarrier = Get-TwDeviceState $device -ForApply
Assert-TwWriteState $otherCarrier $otherCarrier Apply
Assert-True ($verified.ApplyEvidence.Proof -cne $otherCarrier.ApplyEvidence.Proof) 'SIM PLMN bound to slot proof'
$responses = $sample.Clone()
$props['gsm.sim.operator.numeric'] = $props['gsm.operator.numeric'] = '46692,'
# 停用第二槽的核對不限機型。S25 Ultra 的韌體與 SIM 狀態取自使用者回報，其餘為模擬值。
$disabledProps = $props.Clone()
foreach ($data in @(
    @('SM-S9180','S9180ZHS6EZA1','S9180ZCS6EZA1','16','80000','92','1','0'),
    @('SM-S9380','S9380ZHSFDZL1','S9380ZCSFDZL1','17','90000','97','1','0'),
    @('SM-G9900','G9900ZHS3CVJ1','G9900ZHS3CVJ1','12','40100','01','true','false')
)) {
    $model,$ap,$cp,$android,$oneUI,$mnc,$on,$off = $data
    $props = $disabledProps.Clone()
    $props['ro.product.model'] = $model; $props['ro.build.PDA'] = $ap; $props['gsm.version.baseband'] = $cp
    $props['ro.build.version.release'] = $android; $props['ro.build.version.oneui'] = $oneUI
    $props['gsm.sim.operator.numeric'] = $props['gsm.operator.numeric'] = "466$mnc,"
    $responses = $sample.Clone()
    $responses['dumpsys isub'] = $responses['dumpsys isub'] -creplace 'mnc=92',"mnc=$mnc" -creplace 'Enabled=1',"Enabled=$on" -creplace 'Enabled=0',"Enabled=$off"
    $disabledPhone = Get-TwDeviceState $device -ForApply
    Assert-TwWriteState $disabledPhone $disabledPhone Apply
    Assert-True ((Get-TwSingleSim $disabledPhone).Plmn -ceq "466-$mnc") "$model disabled slot carrier"
    # 第二槽其實仍啟用時，任何機型都要停止。
    $responses['settings get global phone2_on'] = '1'
    $active = Get-TwDeviceState $device -ForApply
    Assert-Rejected { Assert-TwWriteState $active $active Apply } '單卡'
}
$props = $disabledProps.Clone()
$responses = $sample.Clone()
$responses['dumpsys isub'] = $sample['dumpsys isub'] -cnotmatch 'simSlotIndex=1'
$noRecord = Get-TwDeviceState $device -ForApply
Assert-Rejected { Assert-TwWriteState $noRecord $noRecord Apply } '無法確認第二卡槽'
Assert-Rejected { Assert-TwWriteState $noRecord $verified Apply -Phase After } '無法確認第二卡槽'
Assert-TwWriteState $noRecord $noRecord Restore
foreach ($case in @(
    @('settings get global phone2_on','0','1'), @('settings get global phone1_on','1','0'),
    @('settings get global airplane_mode_on','0','1'), @('dumpsys isub','Enabled=0','Enabled=1'),
    @('dumpsys isub','Enabled=1','Enabled=0'), @('dumpsys isub','SlotIndex=1','SlotIndex=-1'),
    @('dumpsys isub','mcc=466','mcc=454'), @('dumpsys isub','mnc=92',''), @('dumpsys isub','defaultDataSubId=42','defaultDataSubId=41'),
    @('dumpsys isub','defaultDataSubId=42','defaultDataSubId=41 old=42'),
    @('dumpsys telephony.registry','mActiveDataSubId=42','mActiveDataSubId=41'),
    @('dumpsys telephony.registry','mDefaultPhoneId=0','mDefaultPhoneId=1'),
    @('dumpsys telephony.registry','HOME accessNetworkTechnology','DENIED accessNetworkTechnology'),
    @('dumpsys telephony.registry','HOME accessNetworkTechnology','ROAMING accessNetworkTechnology'),
    @('dumpsys telephony.registry','HOME accessNetworkTechnology','UNKNOWN accessNetworkTechnology'),
    @('dumpsys telephony.registry','HOME accessNetworkTechnology','HOME networkRegistrationState=DENIED accessNetworkTechnology'),
    @('dumpsys telephony.registry','transportType=WLAN','transportType=WWAN'),
    @('dumpsys isub','id=42','id=42 id=99'),
    @('dumpsys isub','id=42','id=42 simSlotIndex=1 id=40'),
    @('dumpsys isub','Enabled=0','Enabled=0 areUiccApplicationsEnabled=1')
)) {
    $responses = $sample.Clone()
    $responses[$case[0]] = $responses[$case[0]] -creplace $case[1],$case[2]
    $bad = Get-TwDeviceState $device -ForApply
    Assert-Rejected { Assert-TwWriteState $bad $bad Apply } '單卡'
}
$responses = $sample.Clone()
$responses.Remove('dumpsys isub')
Assert-Rejected { Get-TwDeviceState $device -ForApply } 'Missing mock response'
$incomplete = Get-TwDeviceState $device
Assert-Rejected { Assert-TwWriteState $incomplete $incomplete Apply } '單卡'
Assert-TwWriteState $incomplete $incomplete Restore
$responses = $sample.Clone()
foreach ($key in 'dumpsys isub','dumpsys telephony.registry') {
    $responses[$key] = $responses[$key] -replace '42','82'
}
$changed = Get-TwDeviceState $device -ForApply
Assert-TwWriteState $changed $changed Apply
Assert-Rejected { Assert-TwWriteState $changed $verified Apply } '單卡'
Assert-Rejected { Assert-TwWriteState $changed $verified Apply -Phase After } '單卡'
Write-Host 'PASS disabled slot evidence on any model and subscription drift'

# 全部寫完後可在沒有網路代碼、暫無使用中數據卡時驗證檔案。訂閱紀錄衝突仍須拒絕。
foreach ($mode in 'LOADED,ABSENT','LOADED,UNKNOWN') {
    $props = $plusProps.Clone()
    $props['gsm.sim.state'] = $mode
    $responses = $sample.Clone()
    $connected = Get-TwDeviceState $device -ForApply
    Assert-TwWriteState $connected $connected Apply
    $responses['dumpsys telephony.registry'] = $sample['dumpsys telephony.registry'] -creplace 'mActiveDataSubId=42','mActiveDataSubId=-1'
    $noData = Get-TwDeviceState $device -ForApply
    Assert-Rejected { Assert-TwWriteState $noData $connected Apply -Phase Between } '下一份檔案'
    if ($mode -eq 'LOADED,UNKNOWN') {
        $responses['dumpsys telephony.registry'] = $sample['dumpsys telephony.registry'] -creplace 'HOME accessNetworkTechnology','ROAMING accessNetworkTechnology'
        $roaming = Get-TwDeviceState $device -ForApply
        Assert-Rejected { Assert-TwWriteState $roaming $connected Apply -Phase Between } 'PS/WWAN HOME'
        $warn = Assert-TwWriteState $roaming $connected Apply -Phase After 3>&1 | Out-String
        Assert-True ($warn -match 'PS/WWAN ROAMING') 'disabled second slot roaming only warns during final readback'
    }
    $props['gsm.operator.numeric'] = ','
    $responses['dumpsys isub'] = $sample['dumpsys isub'] -creplace 'defaultDataSubId=42','defaultDataSubId=-1'
    foreach ($reg in 'DENIED','EMERGENCY','NOT_REG_SEARCHING','UNKNOWN') {
        $responses['dumpsys telephony.registry'] = $sample['dumpsys telephony.registry'] -creplace 'HOME accessNetworkTechnology',"$reg accessNetworkTechnology" -creplace 'mActiveDataSubId=42','mActiveDataSubId=-1' -creplace 'mDefaultPhoneId=0','mDefaultPhoneId=-1'
        $loss = Get-TwDeviceState $device -ForApply
        $reason = if ($reg -in 'DENIED','EMERGENCY') { "PS/WWAN $reg" } else { '單卡' }
        Assert-Rejected { Assert-TwWriteState $loss $connected Apply } $reason
        $warn = Assert-TwWriteState $loss $connected Apply -Phase After 3>&1 | Out-String
        Assert-True ($warn -match '繼續讀回驗證' -and $loss.ApplyEvidence.Proof -ceq $connected.ApplyEvidence.Proof) "retain subscription proof after loss $mode $reg"
    }
    $responses['dumpsys isub'] = $sample['dumpsys isub']
    $responses['dumpsys telephony.registry'] = $sample['dumpsys telephony.registry'] -creplace 'mActiveDataSubId=42','mActiveDataSubId=41'
    $conflict = Get-TwDeviceState $device -ForApply
    Assert-Rejected { Assert-TwWriteState $conflict $connected Apply -Phase After } '單卡'
}
Write-Host 'PASS post-write network loss with same subscription, emergency rejection and missing disabled slot record'

# 同槽 SIM 業者與數據註冊分開核對。舊版可能缺少訂閱或註冊欄位。
foreach ($slot in 0,1) {
    $props = $plusProps.Clone()
    $props['gsm.sim.state'] = @('LOADED,ABSENT','ABSENT,LOADED')[$slot]
    $props['gsm.sim.operator.numeric'] = @('46601,',',46601')[$slot]
    $props['gsm.operator.numeric'] = @('46697,',',46697')[$slot]
    $responses = $sample.Clone()
    $entry = "id=42 simSlotIndex=$slot mcc=466 mnc=1 areUiccApplicationsEnabled=true"
    $subs = @('mDefaultDataSubId=42',$entry,$entry,'id=15 simSlotIndex=-1 mcc=466 mnc=92 areUiccApplicationsEnabled=1')
    $rows = @('mActiveDataSubId=42',"Phone Id=$(1-$slot)",
        'mServiceState=domain=PS transportType=WWAN registrationState=DENIED',
        "Phone Id=$slot",'mServiceState=domain=CS transportType=WWAN registrationState=DENIED domain=PS transportType=WLAN registrationState=DENIED domain=PS transportType=WWAN registrationState=ROAMING accessNetworkTechnology=LTE')
    $responses['dumpsys isub'] = $subs
    $responses['dumpsys telephony.registry'] = $rows
    $start = Get-TwDeviceState $device -ForApply
    Assert-TwWriteState $start $start Apply
    Assert-True ($start.ApplyEvidence.Verified -and $start.ApplyEvidence.Registration -ceq 'ROAMING') 'same-slot domestic roaming and numeric MNC'
    Assert-True (($start.ApplyEvidence | ConvertTo-Json) -notmatch 'id=|DataSubId|simSlotIndex|mServiceState') 'no raw subscription or modem output'
    foreach ($invalid in 'mnc=97','mnc=001','mnc=01 mnc=97') {
        $responses['dumpsys isub'] = $subs -creplace 'mnc=1',$invalid
        $bad = Get-TwDeviceState $device -ForApply
        Assert-Rejected { Assert-TwWriteState $bad $bad Apply } 'SIM 業者'
        Assert-TwWriteState $bad $bad Restore
    }
    $responses['dumpsys isub'] = $subs -creplace '42','43'
    $bad = Get-TwDeviceState $device -ForApply
    Assert-Rejected { Assert-TwWriteState $bad $bad Apply } '訂閱'
    $responses['dumpsys telephony.registry'] = $rows -creplace '42','43'
    $changed = Get-TwDeviceState $device -ForApply
    Assert-TwWriteState $changed $changed Apply
    Assert-Rejected { Assert-TwWriteState $changed $start Apply } '訂閱'
    foreach ($partial in $false,$true) {
        $responses['dumpsys isub'] = if ($partial) { 'unrecognized isub' } else { $subs }
        foreach ($state in 'DENIED','HOME networkRegistrationState=DENIED','NOT_REG_SEARCHING','NOT_REG_OR_SEARCHING',
            'EMERGENCY','HOME networkRegistrationState=EMERGENCY','UNKNOWN emergencyEnabled=true','HOME mEmergencyOnly=true') {
            $responses['dumpsys telephony.registry'] = $rows -creplace 'ROAMING accessNetworkTechnology=LTE',$state
            $bad = Get-TwDeviceState $device -ForApply
            Assert-Rejected { Assert-TwWriteState $bad $bad Apply } 'PS/WWAN'
            Assert-TwWriteState $bad $bad Restore
        }
        $responses['dumpsys telephony.registry'] = $rows -creplace 'ROAMING','UNKNOWN'
        $unclear = Get-TwDeviceState $device -ForApply
        $warnings = Assert-TwWriteState $unclear $unclear Apply 3>&1 | Out-String
        Assert-True ($warnings -match '無法判讀.*PS/WWAN' -and ($warnings -match '訂閱資料不完整') -eq $partial) 'missing information warns'
    }
    $responses['dumpsys isub'] = 'defaultDataSubId=42'
    $responses['dumpsys telephony.registry'] = $rows
    $partialState = Get-TwDeviceState $device -ForApply
    $responses['dumpsys isub'] = 'defaultDataSubId=47'
    $responses['dumpsys telephony.registry'] = $rows -creplace '42','47'
    $swapped = Get-TwDeviceState $device -ForApply
    Assert-Rejected { Assert-TwWriteState $swapped $partialState Apply } '訂閱'
}
Write-Host 'PASS slot-specific PLMN, active subscription, denial without RAT, missing fields and restore'

$mock = [pscustomobject]@{ Missing='pre.xml'; Closed=0; Error=$false; Reads=@() }
function Open-TwPort([string]$Name,[bool]$Writable) {
    if ($Writable) { throw 'Unexpected write' }
    $mock
}
$mock | Add-Member ScriptMethod Dispose { $this.Closed++ }
$mock | Add-Member ScriptMethod Read {
    param($Name)
    $this.Reads += $Name
    if ($Name -eq $this.Missing) { throw 'required file missing' }
    return ,([byte[]]@(65,66))
}
$mock | Add-Member ScriptMethod ReadOptional {
    param($Name)
    if ($this.Error) { throw 'device error' }
    if ($Name -eq $this.Missing) { return $null }
    return $this.Read($Name)
}
$available = Get-TwSnapshot 'mock' -AllowMissing
Assert-True ($available.Count -eq 5 -and -not $available.ContainsKey('pre.xml')) 'missing file skipped'
Assert-Rejected { Get-TwSnapshot 'mock' } 'required file missing'
$mock.Error=$true
Assert-Rejected { Get-TwSnapshot 'mock' -AllowMissing } 'device error'
Assert-True ($mock.Closed -eq 3) 'connections disposed'

# 寫入前只嚴格讀兩份目標檔。可選讀取仍設為失敗，避免誤用。
$mock.Reads = @()
$pair = Get-TwSnapshot 'mock' -PairOnly
Assert-True ($pair.Count -eq 2 -and ($mock.Reads -join ',') -ceq 'carrier_policy.xml,policies.xml') 'pair-only reads'
foreach ($name in 'carrier_policy.xml','policies.xml') {
    $mock.Missing = $name
    Assert-Rejected { Get-TwSnapshot 'mock' -PairOnly } 'required file missing'
}
Assert-True ($mock.Closed -eq 6) 'pair snapshot connections disposed'
Write-Host 'PASS optional, strict and target-only snapshots with error propagation'

# Get-PnpDeviceProperty 支援 ShouldProcess。-WhatIf 預覽時仍須實際查詢，才能配對診斷埠。
function Get-PnpDevice {
    param([switch]$PresentOnly,[string]$Class)
    [pscustomobject]@{ Status='OK'; FriendlyName='SAMSUNG Mobile USB Serial Port (COM91)'; InstanceId='USB\VID_04E8&DIAGSERD\1' }
}
function Get-PnpDeviceProperty {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$InstanceId,[string]$KeyName)
    if (-not $PSCmdlet.ShouldProcess($InstanceId,$KeyName)) { return }
    $value = if ($KeyName -eq 'DEVPKEY_Device_Parent') { 'USB\VID_04E8&PID_685D\TEST-DEVICE' } else { @('USB\DiagSerd&MI_02') }
    [pscustomobject]@{ Data=$value }
}
foreach ($preview in $false,$true) {
    $found = & { $WhatIfPreference = $preview; Resolve-TwPort 'TEST-DEVICE' }
    Assert-True ($found -ceq 'COM91') "port pairing with WhatIf=$preview"
}
Assert-Rejected { Resolve-TwPort 'OTHER-DEVICE' } '無法唯一配對'
Write-Host 'PASS diagnostic port pairing during preview'

# 同一支 S20 FE 有兩個 DiagSerd，另一支手機也有 MI_03。只能選到同機、同介面的唯一埠。
$fe = [pscustomobject]@{Model='SM-G781B'; CSC='BRI'}
$portsFixture = @{ COM91='MI_02'; COM92='MI_03'; COM93='MI_03' }
function Get-PnpDevice {
    param([switch]$PresentOnly,[string]$Class)
    foreach ($name in $portsFixture.Keys) {
        [pscustomobject]@{ Status='OK'; FriendlyName="SAMSUNG test ($name)"; InstanceId="USB\TEST&$($portsFixture[$name])\$name" }
    }
}
function Get-PnpDeviceProperty($InstanceId,$KeyName) {
    $name = ($InstanceId -split '\\')[-1]
    if (!$portsFixture.ContainsKey($name)) { return }
    $data = if ($KeyName -eq 'DEVPKEY_Device_HardwareIds') { "USB\DiagSerd&$($portsFixture[$name])" }
        elseif ($name -eq 'COM93') { 'USB\VID_04E8&PID_685D\OTHER-DEVICE' }
        else { 'USB\VID_04E8&PID_685D\TEST-DEVICE' }
    [pscustomobject]@{Data=$data}
}
foreach ($verb in 'Check','Backup','Apply','Restore') {
    $iface = Get-TwDiagInterface $fe $verb
    $expected = if ($verb -in 'Check','Backup') { 'COM92' } else { 'COM91' }
    Assert-True ((Resolve-TwPort 'TEST-DEVICE' '' -Interface $iface) -eq $expected) "S20 FE $verb"
}
foreach ($other in @(@{Model='SM-G781B';CSC='XYZ'},@{Model='SM-S9160';CSC='BRI'})) {
    Assert-True ((Get-TwDiagInterface $other Check) -ceq 'MI_02') 'Keep other models and CSCs unchanged'
}
Assert-Rejected { Resolve-TwPort 'TEST-DEVICE' COM91 -Interface MI_03 } '唯一配對'
Assert-Rejected { Resolve-TwPort 'TEST-DEVICE' COM93 -Interface MI_03 } '唯一配對'
Assert-Rejected { Resolve-TwPort 'TEST-DEVICE' COM92 } '唯一配對'
$portsFixture.COM94='MI_03'
Assert-Rejected { Resolve-TwPort 'TEST-DEVICE' '' -Interface MI_03 } '唯一配對'
$portsFixture.Remove('COM94')
$portsFixture.Remove('COM92')
Assert-Rejected { Resolve-TwPort 'TEST-DEVICE' '' -Interface MI_03 } '唯一配對'
function Open-TwPort([string]$Name,[bool]$Writable) {
    if ($Name -ne 'COM91' -or $Writable) { throw 'Unexpected port or write access' }
    throw [InvalidOperationException]::new('Device rejected Hello (0x13).')
}
Assert-Rejected { Get-TwSnapshot 'COM91' -AllowMissing } '拒絕 EFS 交握（Hello 0x13）'
Assert-Rejected { Get-TwSnapshot 'COM90' -AllowMissing } 'Unexpected port'
Write-Host 'PASS S20 FE MI_03 read-only pairing, serial isolation, ambiguity and EFS negotiation errors'

# 使用同一組模擬 PnP 裝置，只允許初次唯讀握手明確遭拒時切換一次。
$s20plus = [pscustomobject]@{ Model='SM-G9860'; CSC='BRI' }
$portsFixture.COM92 = 'MI_03'
$probe = @{ Opened=@(); Fail=@{} }
$mock.Missing = 'pre.xml'
$mock.Error = $false
function Open-TwPort([string]$Name,[bool]$Writable) {
    if ($Writable) { throw 'unexpected writable probe' }
    $probe.Opened += $Name
    if ($probe.Fail[$Name]) { throw [InvalidOperationException]::new($probe.Fail[$Name]) }
    return $mock
}
function Assert-ProbeOrder([string]$Expected) {
    Assert-True (($probe.Opened -join ',') -ceq $Expected) "expected '$Expected', got '$($probe.Opened -join ',')'"
    $probe.Opened = @()
}
$hello = 'Device rejected Hello (0x13).'
$first = Get-TwInitialSnapshot $device $s20plus Check
Assert-True ($first.Name -ceq 'COM91' -and $first.Interface -ceq 'MI_02') 'prefer working MI_02'
Assert-ProbeOrder 'COM91'
$probe.Fail.COM91 = $hello
foreach ($action in 'Check','Backup','Apply','Restore','RestoreBackup') {
    $expectedCount = if ($action -in 'Check','Backup') { 5 } else { 2 }
    $result = & { $WhatIfPreference = $true; Get-TwInitialSnapshot $device $s20plus $action 3>$null }
    Assert-True ($result.Name -ceq 'COM92' -and $result.Interface -ceq 'MI_03' -and
        $result.Files.Count -eq $expectedCount) "same-device read-only fallback for $action"
    Assert-ProbeOrder 'COM91,COM92'
}
$null = Get-TwInitialSnapshot $device $fe Check
Assert-ProbeOrder 'COM92'
$null = Get-TwInitialSnapshot $device $s20plus Backup -Port COM92
Assert-ProbeOrder 'COM92'
Assert-Rejected { Get-TwInitialSnapshot $device $s20plus Check -Port COM91 } 'Hello 0x13'
Assert-ProbeOrder 'COM91'
Assert-Rejected { Get-TwInitialSnapshot $device $s20plus Check -Port COM93 } '唯一配對'
$portsFixture.COM94 = 'MI_04'
Assert-Rejected { Get-TwInitialSnapshot $device $s20plus Check -Port COM94 } '唯一配對'
Assert-ProbeOrder ''
$portsFixture.COM94 = 'MI_03'
Assert-Rejected { Get-TwInitialSnapshot $device $s20plus Check 3>$null } '唯一配對'
Assert-ProbeOrder 'COM91'
$portsFixture.Remove('COM94')
$probe.Fail.COM92 = $hello
Assert-Rejected { Get-TwInitialSnapshot $device $s20plus Check 3>$null } 'COM92 拒絕'
Assert-ProbeOrder 'COM91,COM92'
$probe.Fail.Clear()
foreach ($fault in 'timeout','Device rejected Hello (0x14).','Device rejected Read (0x13).') {
    $probe.Fail.COM91 = $fault
    Assert-Rejected { Get-TwInitialSnapshot $device $s20plus Check } $fault
    Assert-ProbeOrder 'COM91'
}
$probe.Fail.Clear()
$mock.Error = $true
Assert-Rejected { Get-TwInitialSnapshot $device $s20plus Check } 'device error'
Assert-ProbeOrder 'COM91'
$mock.Error = $false
$mock.Missing = 'policies.xml'
Assert-Rejected { Get-TwInitialSnapshot $device $s20plus Apply } 'required file missing'
Assert-ProbeOrder 'COM91'
$portsFixture.Remove('COM91')
Assert-Rejected { Get-TwInitialSnapshot $device $s20plus Check } '唯一配對'
Assert-ProbeOrder ''
Write-Host 'PASS initial read-only probing, explicit COM, same-device fallback and no retry for other errors'
