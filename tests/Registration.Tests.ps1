#requires -Version 7.4
# 全部輸入都是合成資料，不呼叫 adb。
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot '../src/Registration.ps1')

function Read-TwAdb($Device,[string[]]$Arguments) {
    switch ($Arguments -join ' ') {
        'dumpsys isub' { return $Device.Subs }
        'dumpsys telephony.registry' { return $Device.Rows }
        default { throw 'Unexpected command' }
    }
}

function Assert-Registration([string]$Case,[string]$Expected,[string[]]$Subs,[string[]]$Rows) {
    $result = @(Get-TwRegistration ([pscustomobject]@{Subs=$Subs; Rows=$Rows}))
    if ($result.Count -ne 1 -or $result[0] -cnotmatch $Expected -or
        $result[0] -cmatch 'PRIVATE|731|[\r\n]') { throw "FAIL $Case" }
}

$id = 'defaultDataSubId=731'
$active = 'mActiveDataSubId=731'
$entry = '{id=731 simSlotIndex=1 name=PRIVATE areUiccApplicationsEnabled=1}'
$subs = @($id,'{id=31 simSlotIndex=0 areUiccApplicationsEnabled=1}',$entry,$entry)
$sa = 'domain=PS transportType=WWAN registrationState=HOME networkRegistrationState=HOME accessNetworkTechnology=NR'
$lte = $sa.Replace('=NR','=LTE')
$other = 'domain=PS transportType=WLAN registrationState=HOME accessNetworkTechnology=IWLAN domain=CS transportType=WWAN registrationState=HOME accessNetworkTechnology=NR'
$rows = @('Phone Id=0',"mServiceState=$lte",'Phone Id=1',"mServiceState=$other $sa",$active)
$wait = '待確認'
Assert-Registration 'slot 2 home' 'SIM 2\s+PS/WWAN HOME / NR（已註冊 5G SA）' $subs $rows
Assert-Registration 'slot 1 roaming' 'SIM 1\s+PS/WWAN ROAMING / NR' @($id,$entry.Replace('Index=1','Index=0')) @('Phone Id=0',("mServiceState=$sa" -replace 'HOME','ROAMING'),$active)
Assert-Registration 'NSA icon, other SIM SA' 'SIM 2\s+PS/WWAN HOME / LTE（本次未見 SA 註冊）' $subs @('Phone Id=0',"mServiceState=$sa",'Phone Id=1',"mServiceState=$other $lte",'mTelephonyDisplayInfo=overrideNetwork=NR_NSA',$active)
Assert-Registration 'data switch' $wait $subs ($rows -replace 'SubId=731','SubId=31')
Assert-Registration 'ambiguous default' $wait ($subs -replace 'SubId=731','SubId=31 old=731') $rows
Assert-Registration 'invalid subscription' $wait ($subs -replace '731','-1') ($rows -replace '731','-1')
Assert-Registration 'disabled' $wait ($subs -replace 'Enabled=1','Enabled=0') $rows
Assert-Registration 'ambiguous slot' $wait ($subs + $entry.Replace('Index=1','Index=0')) $rows
Assert-Registration 'multiple subscriptions on a line' $wait @($id,($subs[1] + $entry)) $rows
Assert-Registration 'no matching slot' $wait ($subs -replace 'Index=1','Index=-1') $rows
Assert-Registration 'no active ID' $wait $subs ($rows -notmatch 'mActiveDataSubId')
Assert-Registration 'unknown RAT' $wait $subs ($rows -replace 'Technology=NR','Technology=PRIVATE')
Assert-Registration 'not registered' 'PS/WWAN 尚未註冊' $subs ($rows -replace 'HOME','NOT_REG_SEARCHING')
Assert-Registration 'denied' 'PS/WWAN DENIED' $subs ($rows -replace 'HOME','DENIED')
Assert-Registration 'network denial without RAT' 'PS/WWAN DENIED' $subs ($rows -replace 'networkRegistrationState=HOME accessNetworkTechnology=NR','networkRegistrationState=DENIED')
foreach ($field in 'registrationState=EMERGENCY','networkRegistrationState=EMERGENCY','registrationState=EMERGENCY_ONLY',
    'registrationState=NOT_REG_SEARCHING emergencyEnabled=true','registrationState=HOME mEmergencyOnly=true') {
    Assert-Registration "emergency $field" 'SIM 2\s+PS/WWAN EMERGENCY（僅限緊急通話）' $subs @(
        'Phone Id=1',"mServiceState=$other domain=PS transportType=WWAN $field",$active)
}
Assert-Registration 'ignore voice/WLAN, other slot, service list and unrelated emergency flags' 'SIM 2\s+PS/WWAN HOME / NR' $subs @(
    'Phone Id=0',"mServiceState=$lte emergencyEnabled=true",'Phone Id=1',
    "mServiceState=mEmergencyOnly=true $($other -replace 'HOME','EMERGENCY') $sa emergencyEnabled=false availableServices=[VOICE,DATA,EMERGENCY]",$active)
$emergency = 'domain=PS transportType=WWAN registrationState=EMERGENCY'
Assert-Registration 'mixed same slot packets' 'PS/WWAN EMERGENCY' $subs @('Phone Id=1',"mServiceState=$lte $emergency",$active)
Assert-Registration 'mixed same slot rows' 'PS/WWAN DENIED' $subs @('Phone Id=1',"mServiceState=$sa","mServiceState=$($lte.Replace('HOME','DENIED'))",$active)
Assert-Registration 'emergency without active subscription' 'SIM 2\s+PS/WWAN EMERGENCY' $subs @('Phone Id=1',"mServiceState=$emergency",'mActiveDataSubId=-1')
Assert-Registration 'inactive cannot confirm SA' $wait $subs ($rows -replace 'mActiveDataSubId=731','mActiveDataSubId=-1')
Assert-Registration 'conflicting active subscription' $wait $subs @('Phone Id=1',"mServiceState=$emergency",'mActiveDataSubId=31')
Assert-Registration 'unrecognized registration' $wait $subs ($rows -replace 'HOME','PRIVATE')
Assert-Registration 'network conflict' $wait $subs ($rows -replace 'networkRegistrationState=HOME','networkRegistrationState=ROAMING')
Assert-Registration 'voice and WLAN only' $wait $subs @('Phone Id=1',"mServiceState=$other",$active)
Assert-Registration 'ambiguous packet rows' $wait $subs @('Phone Id=1',"mServiceState=$lte $sa",$active)
Assert-Registration 'do not combine records' $wait $subs @('Phone Id=1',"mServiceState=domain=PS transportType=WWAN registrationState=HOME $other",$active)
function Read-TwAdb { throw 'PRIVATE' }
Assert-Registration 'ADB unavailable' $wait $subs $rows
'PASS offline registration: default/active SIM, PS/WWAN, NSA, conflicting or missing evidence, privacy.'
