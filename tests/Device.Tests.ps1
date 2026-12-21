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
$plus = Get-TwDeviceState $device
Assert-TwWriteState $plus $plus Apply
Assert-TwWriteState $plus $plus Restore
foreach ($model in 'SM-S7110','SM-F7110','SM-A5260','SM-G9910','SM-A426B','SM-S9990') {
    $props['ro.product.model'] = $model
    $other = Get-TwDeviceState $device
    Assert-Rejected { Assert-TwWriteState $other $other Apply } '寫入條件'
    Assert-Rejected { Assert-TwWriteState $other $other Restore } '寫入條件'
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
Write-Host 'PASS Samsung Qualcomm detection, conflicts, generic read-only model and ADB-only status'

foreach ($case in @(
    @('ro.product.model','SM-S9180'), @('ro.build.PDA','S9180ZHS6EZA1'),
    @('gsm.version.baseband','S9180ZCS6EZA1'), @('gsm.version.baseband','S9160ZCS6EZA1,other'),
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
Assert-True ($null -eq (Get-TwDeviceState $device).DisabledSlotProof) 'skip proof for reads and restore'
$verified = Get-TwDeviceState $device -ForApply
Assert-TwWriteState $verified $verified Apply
Assert-True ($verified.DisabledSlotProof -match '^[A-F0-9]{64}$') 'no raw subscription IDs'
$disabledUltra = $verified.PSObject.Copy()
$disabledUltra.Model='SM-S9180'; $disabledUltra.AP='S9180ZHS6EZA1'; $disabledUltra.CP='S9180ZCS6EZA1'
Assert-Rejected { Assert-TwWriteState $disabledUltra $disabledUltra Apply } '單卡'
foreach ($case in @(
    @('settings get global phone2_on','0','1'), @('settings get global phone1_on','1','0'),
    @('settings get global airplane_mode_on','0','1'), @('dumpsys isub','Enabled=0','Enabled=1'),
    @('dumpsys isub','Enabled=1','Enabled=0'), @('dumpsys isub','SlotIndex=1','SlotIndex=-1'),
    @('dumpsys isub','mnc=92','mnc=01'), @('dumpsys isub','defaultDataSubId=42','defaultDataSubId=41'),
    @('dumpsys telephony.registry','mActiveDataSubId=42','mActiveDataSubId=41'),
    @('dumpsys telephony.registry','mDefaultPhoneId=0','mDefaultPhoneId=1'),
    @('dumpsys telephony.registry','HOME accessNetworkTechnology','DENIED accessNetworkTechnology'),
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
Write-Host 'PASS S23+ model/firmware pairing, disabled slot evidence and subscription drift'

$mock = [pscustomobject]@{ Missing='pre.xml'; Closed=0; Error=$false }
function Open-TwPort([string]$Name,[bool]$Writable) {
    if ($Writable) { throw 'Unexpected write' }
    $mock
}
$mock | Add-Member ScriptMethod Dispose { $this.Closed++ }
$mock | Add-Member ScriptMethod Read {
    param($Name)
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
Write-Host 'PASS optional vs strict snapshots and error propagation'
