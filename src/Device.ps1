# 僅在連線模式載入。所有 ADB 呼叫都指定同一台裝置，序號不寫進備份。
function Initialize-TwPort {
    if (-not ('TwSa.PolicyPort' -as [type])) {
        $refs = @('System.IO.Ports','System.Collections','System.Runtime','System.Diagnostics.Process',
                  'System.ComponentModel.Primitives','System.Security.Cryptography','System.Threading')
        Add-Type -LiteralPath (Join-Path $PSScriptRoot 'SamsungPolicyPort.cs') -ReferencedAssemblies $refs
    }
    if ([TwSa.PolicyPort]::Crc([Text.Encoding]::ASCII.GetBytes('123456789')) -ne 0x906E -or
        [BitConverter]::ToString([TwSa.PolicyPort]::Frame([byte[]]@(0))) -cne '00-78-F0-7E') {
        throw 'DIAG CRC / HDLC 自我檢查失敗。'
    }
}

function Resolve-TwAdb([string]$Adb,[string]$Serial) {
    $exe = (Get-Command -Name $Adb -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $lines = @(& $exe devices)
    if ($LASTEXITCODE -ne 0) { throw 'adb devices 失敗。' }
    $ids = @(foreach ($line in $lines) {
        if ($line -match '^(\S+)\s+device\s*$') { $Matches[1] }
    })
    if ($Serial) { $ids = @($ids | Where-Object { $_ -ceq $Serial }) }
    if ($ids.Count -ne 1) { throw '請確認 USB 偵錯已授權。若有多台裝置，請使用 -Serial 指定。' }
    [pscustomobject]@{ Exe=$exe; Serial=$ids[0] }
}

function Resolve-TwPort([string]$Serial,[string]$Port) {
    $ports = @(Get-PnpDevice -PresentOnly -Class Ports | Where-Object {
        $_.Status -eq 'OK' -and $_.FriendlyName -match 'SAMSUNG'
    })
    $matching = @(foreach ($dev in $ports) {
        $number = [regex]::Match($dev.FriendlyName,'(?i)\bCOM[0-9]+\b').Value.ToUpperInvariant()
        if (-not $number -or ($Port -and $number -ne $Port)) { continue }
        $hw = (Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName DEVPKEY_Device_HardwareIds).Data
        if (($hw -join ' ') -notmatch 'DiagSerd' -or
            ($dev.InstanceId+' '+($hw -join ' ')) -notmatch 'MI_02\b') { continue }
        $id = $dev.InstanceId
        for ($i=0; $i -lt 5; $i++) {
            $parent = Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_Parent -ErrorAction SilentlyContinue
            if (-not $parent -or -not $parent.Data) { break }
            $id = $parent.Data
            if ($id -match '^USB\\' -and ($id -split '\\')[-1] -eq $Serial) {
                $number
                break
            }
        }
    })
    if ($matching.Count -ne 1) {
        throw '無法唯一配對 USB 裝置和 Samsung DiagSerd MI_02。請確認驅動、DM + MODEM + ADB 及 COM 埠。'
    }
    return $matching[0]
}

function Read-TwAdb($Device,[string[]]$Arguments) {
    $result = @(& $Device.Exe -s $Device.Serial shell @Arguments 2>$null)
    if ($LASTEXITCODE -ne 0) { throw "ADB 讀取失敗：$($Arguments[0])" }
    $result
}

function Get-TwDeviceState($Device) {
    $keys = [ordered]@{
        Model='ro.product.model'; CSC='ro.boot.sales_code'; AP='ro.build.PDA'; CP='gsm.version.baseband'
        Android='ro.build.version.release'; OneUI='ro.build.version.oneui'; Knox='ro.boot.warranty_bit'
        Locked='ro.boot.flash.locked'; Verified='ro.boot.verifiedbootstate'; USB='sys.usb.state'
        SIM='gsm.sim.state'; SimOperator='gsm.sim.operator.numeric'; Operator='gsm.operator.numeric'
        Network='gsm.network.type'
    }
    $state = [ordered]@{}
    foreach ($key in $keys.Keys) {
        $state[$key] = ((Read-TwAdb $Device @('getprop',$keys[$key])) -join '').Trim()
    }
    $state.CP = ($state.CP -split ',')[0]
    $state.UID = ((Read-TwAdb $Device @('id','-u')) -join '').Trim()
    $state.Boot = ((Read-TwAdb $Device @('cat','/proc/sys/kernel/random/boot_id')) -join '').Trim()
    if ($state.Model -notin @('SM-S9180','SM-S9160','SM-G9980') -or
        ($state.USB -split ',') -notcontains 'diag' -or $state.UID -ne '2000') {
        throw '需要相符台版機型、一般 ADB shell 和已啟用的 DIAG 介面。'
    }
    [pscustomobject]$state
}

function Test-TwCallIdle($Device) {
    $calls = @(Read-TwAdb $Device @('dumpsys','telephony.registry') |
        Where-Object { $_ -match '^\s*mCallState=' })
    return ($calls.Count -gt 0 -and @($calls | Where-Object { $_ -notmatch '^\s*mCallState=0\s*$' }).Count -eq 0)
}

function Assert-TwWriteState($State,$Original,[string]$Action) {
    if ($State.Model -cne 'SM-S9180' -or $State.CSC -cne 'BRI' -or
        $State.AP -cne 'S9180ZHS6EZA1' -or $State.CP -cne 'S9180ZCS6EZA1' -or
        $State.Android -ne '16' -or $State.OneUI -ne '80000' -or
        $State.Knox -ne '0' -or $State.Locked -ne '1' -or $State.Verified -cne 'green' -or
        $State.UID -ne '2000' -or ($State.USB -split ',') -notcontains 'diag') {
        throw '裝置、韌體或開機狀態未符合已驗證的 SM-S9180 BRI 寫入條件。'
    }
    if ($State.Boot -notmatch '^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$' -or
        $State.Boot -cne $Original.Boot -or $State.SIM -cne $Original.SIM -or
        $State.SimOperator -cne $Original.SimOperator) {
        throw '開機或 SIM 狀態已變動，請重新檢查。'
    }
    if ($Action -eq 'Apply' -and ($State.SIM -cne 'LOADED,ABSENT' -or
        $State.SimOperator.TrimEnd(',') -ne '46692' -or $State.Operator.TrimEnd(',') -ne '46692')) {
        throw '套用僅針對已實測的中華電信 46692 單卡，需由 SIM 1 在本地網路註冊。'
    }
}

function Open-TwPort([string]$Name,[bool]$Writable) {
    [TwSa.PolicyPort]::new($Name,$Writable)
}

function Read-TwSnapshot($Connection) {
    $data = @{}
    foreach ($name in $TwFiles) { $data[$name] = $Connection.Read($name) }
    return $data
}

function Get-TwSnapshot([string]$Name) {
    $connection = Open-TwPort $Name $false
    try { Read-TwSnapshot $connection }
    finally { $connection.Dispose() }
}

function Invoke-TwChanges($Device,$State,[string]$Name,[hashtable]$Before,$Plan,[string]$Action,[string]$Run) {
    # 確認提示之後重新配對，拒絕連線中途換機。每個寫入目標重開一次連線。
    $expected = $Before.Clone()
    $journal = Join-Path $Run 'events.log'
    foreach ($item in $Plan.Changes) {
        $newState = Get-TwDeviceState $Device
        Assert-TwWriteState $newState $State $Action
        if ((Resolve-TwPort $Device.Serial $Name) -ne $Name -or -not (Test-TwCallIdle $Device)) {
            throw '無法確認原本的診斷埠或通話閒置狀態。'
        }
        $conn = Open-TwPort $Name $true
        try {
            Assert-TwEqual $expected (Read-TwSnapshot $conn)
            $file = $item.File
            Add-Content -LiteralPath $journal -Value "$(Get-Date -Format o) START $file $($item.From) -> $($item.To)"
            $conn.Replace($file,$expected[$file],$Plan.After[$file])
            $expected[$file] = $Plan.After[$file]
            Assert-TwEqual $expected (Read-TwSnapshot $conn)
            Add-Content -LiteralPath $journal -Value "$(Get-Date -Format o) VERIFIED $file"
        } finally { $conn.Dispose() }
    }
    $final = Get-TwDeviceState $Device
    Assert-TwWriteState $final $State $Action
    if ((Resolve-TwPort $Device.Serial $Name) -ne $Name) { throw '診斷埠已變動。' }
    $readback = Get-TwSnapshot $Name
    Save-TwFolder (Join-Path $Run 'after') $readback
    Assert-TwEqual $Plan.After $readback
    Add-Content -LiteralPath $journal -Value "$(Get-Date -Format o) ALL VERIFIED"
    return $final
}
