# 已知兩檔組合沿用來源與結果 SHA-256，其他版本由 XML 結構定位。偏移從第 0 位元組算起。
function New-TwCarrierRule([string]$Kind,[int]$Offset,[string]$StockHash,[string]$TrialHash) {
    $list = if ($Kind -ceq 'A') { 'rf_bands_tw_no_SA' } else { 'rf_bands_no_SA_roam' }
    # 從下一行借四格縮排，保留換行與 NSA 元素。13 位元組的區間內有 12 個相異位置。
    @{
        Kind=$Kind; Scope='SA'; List=$list; Offset=$Offset
        Stock=('none" />' + [char]10 + '    '); Trial=('hardware" />' + [char]10)
        StockHash=$StockHash; TrialHash=$TrialHash
        XPath='/policy/initial/rf_band_list[@name="' + $list + '"]/nr5g_sa_bands'
        Attribute='base'; StockValue='none'; TrialValue='hardware'
    }
}
$TwCarrierRules = @{
    'S23' = New-TwCarrierRule 'A' 3015 '8C76A974291B1CE359850086D564986957CBD8DB8C5240806A746EB33358B2F8' '47DE5683023A43B4B99B82BDA320B2C37F77CEA25303CEC10A7DF1D8BC841147'
    'S23FE' = New-TwCarrierRule 'B' 1457 'B43D29B2C3F55C5BF6D1F220ADE1996AE851F3D1CDE1D93F26D50C9773CF34FE' '01BD8AE35A9A61FE93B475312439E8CB3E622CBACBD07D0BB76A5F15E6FC8DAB'
    'Shared3032' = New-TwCarrierRule 'B' 1300 '9E58E70F54D1C85FE68093FA617F90934A5A2535EB318F54A5DB4D83101828DA' 'E6DF143061F538D1E82F93482FE5EC20DB00D00DDECB030E72E8C26E3AA3A6AA'
    'Flip3' = New-TwCarrierRule 'B' 1453 'F035AF01B7CC67E62D3A6E86C765B14AD3AA8F7C31E5F2A90B40D4CF74753578' '9595295E3D999AAE6FA7B0AA241CAB1FFCB775468ABBC948E45960BE1F4BF6F7'
}
# 舊版 S23 已開放台灣清單。套用略過，還原則使用原來的 35 位元組區間。
$TwLegacy = $TwCarrierRules.S23.Clone()
$TwLegacy.Offset = 2988
$TwLegacy.Stock = '      <nr5g_sa_bands base="none" />'
$TwLegacy.Trial = '  <nr5g_sa_bands base="hardware" />'
$TwLegacy.TrialHash = '0A4E1BFC5A877B147A1A2529BB5CF807DB2751E40740F8D4D2C3A916CBBF41D8'

# 換卡刷新依兩檔組合配對。
$TwRefreshXPath = '/policy_list/policy[@file="/policyman/carrier_policy.xml"]'
function New-TwRefreshRule([int]$Offset,[string]$StockHash,[string]$TrialHash) {
    @{
        List='-'; Scope='Refresh'; Offset=$Offset
        Stock='true" />'; Trial='false"/>'
        StockHash=$StockHash; TrialHash=$TrialHash
        XPath=$TwRefreshXPath; Attribute='refresh_on_sim_change'
        StockValue='true'; TrialValue='false'
    }
}
$TwRefreshRules = @{
    'S23' = New-TwRefreshRule 767 '729BC5A0852FE11C97113B97826FE4221FDDB9C1FE1381EA78F2E82C640E1D39' 'F45507219BF3534D93B6E345F22BBA42CEF39AA1B93DE8DF816D047D8465DD83'
    'S21FE' = New-TwRefreshRule 782 'BE7B72AF733F9CA6227C3A1A60E9BF4CF7BD8703F7C2E99CC546C5F7F207E959' 'CFF91C72823F6857F95089856811D2F34B06D71A4B46635B4ACAC9C452F00282'
    'S23FE' = New-TwRefreshRule 767 '86E6813F5DA52D13E854F3128676D65DBC3263D671E68C504DD70A7E6ED1E981' 'D21FB1A271F04663E7B6B6F324AB4910B2A5FFF70056C3C0998BDF9C30C57CF3'
    'Flip3' = New-TwRefreshRule 784 '3CEE5EC640B6BC82DC75BCCE2A7F9DD30457866097ED331C62FA1AE1205A460D' 'EE3FEA631BAD09E142C045495D98B122AD586DE834E2503A731D7381901F101A'
    'A52' = New-TwRefreshRule 442 '3D37572A86083AA2D4835B465048BAEDACFE4967463061D79058D0C905A2CD21' 'E84BB49717E41931BF9541A482A867B5E9DF21EE47C7C16BC9FB672F1A94535F'
}
# 兩份目標檔決定修補方式。其餘路徑只用於唯讀檢查及備份。
$TwTargets = 'carrier_policy.xml','policies.xml'
$TwFiles = $TwTargets + @('disable_sa_ndds.xml','generic_band_restrictions.xml','lte_feature_restrictions.xml','pre.xml')
$TwProfiles = @{
    'S23'   = @{ Carrier='S23';        'policies.xml'=$TwRefreshRules.S23.StockHash }
    'S23FE' = @{ Carrier='S23FE';      'policies.xml'=$TwRefreshRules.S23FE.StockHash }
    'S21FE' = @{ Carrier='Shared3032'; 'policies.xml'=$TwRefreshRules.S21FE.StockHash }
    'Flip3' = @{ Carrier='Flip3';      'policies.xml'=$TwRefreshRules.Flip3.StockHash }
    'A52'   = @{ Carrier='Shared3032'; 'policies.xml'=$TwRefreshRules.A52.StockHash }
}

function Initialize-TwPolicyTypes {
    if (-not ('TwSa.PolicyPort' -as [type])) {
        $refs = @('System.IO.Ports','System.Collections','System.Runtime','System.Diagnostics.Process',
                  'System.ComponentModel.Primitives','System.Security.Cryptography','System.Threading',
                  'System.Xml.ReaderWriter','System.Xml.XDocument','System.Linq','System.Text.Encoding.Extensions','System.Memory')
        $paths = @('PolicyXml.cs','SamsungPolicyPort.cs') | ForEach-Object { Join-Path $PSScriptRoot $_ }
        Add-Type -LiteralPath $paths -ReferencedAssemblies $refs
    }
    if (![TwSa.PolicyPort].GetField('PolicyRevision') -or [TwSa.PolicyPort]::PolicyRevision -ne 4 -or
        !('TwSa.PolicyXml' -as [type])) {
        throw '目前已載入舊版傳輸模組，請開啟新的 PowerShell 7 工作階段再執行。'
    }
}

function Get-TwHash([byte[]]$Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes))
}

function Read-TwFolder([string]$Directory, [switch]$AllowMissing, [switch]$PairOnly) {
    $item = Get-Item -LiteralPath $Directory -ErrorAction Stop
    if (-not $item.PSIsContainer) { throw '輸入路徑必須是資料夾。' }
    $root = $item.FullName
    $result = @{}
    $names = if ($PairOnly) { $TwTargets } else { $TwFiles }
    foreach ($name in $names) {
        try { $file = Get-Item -LiteralPath (Join-Path $root $name) -Force -ErrorAction Stop }
        catch [System.Management.Automation.ItemNotFoundException] {
            if ($AllowMissing -and !$PairOnly) { continue }
            throw "缺少必要檔案：$name"
        }
        if ($file.PSIsContainer -or $file.Length -lt 1 -or $file.Length -gt 131072) { throw "檔案大小不符：$name" }
        $result[$name] = [IO.File]::ReadAllBytes($file.FullName)
    }
    return $result
}

# 先依 SIM 選分支。Stock / Trial 需符合已知雜湊，Parsed 只表示能從 XML 讀出設定。
function Get-TwStates([hashtable]$Files,[switch]$PairOnly,[string]$SimPlmn='466-92') {
    $names = if ($PairOnly) { $TwTargets } else { $TwFiles }
    foreach ($name in $names) {
        if (-not $Files.ContainsKey($name)) {
            [pscustomobject]@{ File=$name; State='Missing'; Value='-'; Bytes=$null; SHA256='' }
            continue
        }
        $hash = Get-TwHash $Files[$name]
        $state = 'Unknown'
        $value = '-'
        if ($name -ceq 'carrier_policy.xml') {
            $route = Get-TwPolicyRoute $Files $SimPlmn
            if ($route.Kind -ceq 'C') {
                $state='Allowed'; $value=$route.SaBase
            } elseif ($route.Kind -cin 'A','B') {
                $value = $route.SaBase
                $state = 'Parsed'
                if ($route.KnownSample) {
                    if ($hash -cin $TwCarrierRules.Values.StockHash) { $state='Stock' }
                    elseif ($hash -cin $TwCarrierRules.Values.TrialHash) { $state='Trial' }
                    elseif ($hash -ceq $TwLegacy.TrialHash) { $state='Trial'; $value='hardware (舊版)' }
                }
            }
        } elseif ($name -ceq 'policies.xml') {
            if ($hash -cin $TwRefreshRules.Values.StockHash) { $state='Stock'; $value='true' }
            elseif ($hash -cin $TwRefreshRules.Values.TrialHash) { $state='Trial'; $value='false' }
            else {
                $refresh = Get-TwRefreshSummary $Files
                if ($refresh -cin 'true','false') { $state='Parsed'; $value=$refresh }
            }
        } else {
            $state='Auxiliary'
        }
        [pscustomobject]@{ File=$name; State=$state; Value=$value; Bytes=$Files[$name].Length; SHA256=$hash }
    }
}

function Get-TwProfileName([hashtable]$Files) {
    foreach ($name in $TwTargets) { if (!$Files.ContainsKey($name)) { return } }
    $sa = Get-TwHash $Files['carrier_policy.xml']
    $loader = Get-TwHash $Files['policies.xml']
    $matching = @(foreach ($key in $TwProfiles.Keys) {
        $carrier = $TwCarrierRules[$TwProfiles[$key].Carrier]
        $refresh = $TwRefreshRules[$key]
        if ($loader -cnotin $refresh.StockHash,$refresh.TrialHash) { continue }
        if ($sa -cin $carrier.StockHash,$carrier.TrialHash -or
            ($key -ceq 'S23' -and $sa -ceq $TwLegacy.TrialHash)) { $key }
    })
    if ($matching.Count -eq 1) { return $matching[0] }
}

function Get-TwXml([byte[]]$Bytes) {
    $settings = [Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $stream = [IO.MemoryStream]::new($Bytes, $false)
    $reader = [Xml.XmlReader]::Create($stream, $settings)
    try {
        $doc = [Xml.XmlDocument]::new()
        $doc.XmlResolver = $null
        $doc.Load($reader)
        return $doc
    } finally {
        $reader.Dispose()
        $stream.Dispose()
    }
}

. (Join-Path $PSScriptRoot 'PolicyRoutes.ps1')

function Get-TwRefreshSummary([hashtable]$Files) {
    if (-not $Files.ContainsKey('policies.xml')) { return '查無 policies.xml' }
    try {
        $doc = Get-TwXml $Files['policies.xml']
        $nodes = $doc.SelectNodes($TwRefreshXPath)
        if ($nodes.Count -eq 1) {
            $value = $nodes[0].GetAttribute('refresh_on_sim_change')
            if ($value -cin 'true','false') { return $value }
        }
    } catch [System.Management.Automation.MethodInvocationException] {
        # 解析失敗仍可備份原始位元組，不能將內容當成已驗證的設定。
    }
    return '無法確認'
}

# 未知版本須逐檔證明兩端只相差一次可逆的欄位變更，包括未選取的項目。
function New-TwStructuralPlan($Files,$Action,$Scope,$Route,$OriginalFiles) {
    Initialize-TwPolicyTypes
    $kind = $Route.Kind
    $carrier = 'carrier_policy.xml'
    $loader = 'policies.xml'
    $snapshot = $Action -eq 'RestoreBackup'
    if ($Action -ne 'Apply' -and (!$OriginalFiles -or !$OriginalFiles.ContainsKey($carrier) -or !$OriginalFiles.ContainsKey($loader))) {
        throw '新組合還原需要兩份原始備份，請以 -OriginalDirectory 指向套用前的 before 資料夾。'
    }
    $after = $Files.Clone()
    $restoreFirst = $Action -eq 'Restore' -or ($snapshot -and (Get-TwRefreshSummary $OriginalFiles) -ceq 'true')
    $order = if ($restoreFirst) { $loader,$carrier } else { $carrier,$loader }
    $changes = foreach ($name in $order) {
        $isSA = $name -ceq $carrier
        $current = $Files[$name]
        $goal = if ($isSA) { 'hardware' } else { 'false' }
        $selected = $Scope -eq 'Both' -or ($isSA -and $Scope -eq 'SA') -or (!$isSA -and $Scope -eq 'Refresh')
        try {
            $from = [TwSa.PolicyXml]::Value($name,$current,$kind)
            if ($isSA -and $from -cne $Route.SaBase) { throw '分支與目標節點不一致。' }
            $restoring = $Action -eq 'Restore' -or ($snapshot -and $from -ceq $goal)
            if ($OriginalFiles -and [Linq.Enumerable]::SequenceEqual[byte]($OriginalFiles[$name],$current)) { continue }
            if ($restoring) {
                $stock = $OriginalFiles[$name]
            } else {
                if (!$snapshot -and (!$selected -or $from -ceq $goal)) { continue }
                $stock = $current
            }
            $offset = $width = 0
            $patched = [TwSa.PolicyXml]::Apply($name,$stock,$kind,[ref]$offset,[ref]$width)
            if ($restoring -and ![Linq.Enumerable]::SequenceEqual[byte]($patched,$current)) {
                throw '原始備份無法重現目前內容。'
            }
            if ($snapshot -and !$restoring -and ![Linq.Enumerable]::SequenceEqual[byte]($patched,$OriginalFiles[$name])) {
                throw '無法從目前政策重現備份內容。'
            }
            if (!$selected) { continue }
            if ($restoring) { $after[$name] = $stock } else { $after[$name] = $patched }
            $to = [TwSa.PolicyXml]::Value($name,$after[$name],$kind)
        } catch {
            throw "未驗證的 XML 或備份不符，停止處理 $name。$($_.Exception.GetBaseException().Message)"
        }
        [pscustomobject]@{
            File=$name
            List=if (!$isSA) { '-' } elseif ($kind -ceq 'A') { 'rf_bands_tw_no_SA' } else { 'rf_bands_no_SA_roam' }
            Attribute=if ($isSA) { 'base' } else { 'refresh_on_sim_change' }
            From=$from; To=$to; Offset=$offset; Width=$width
        }
    }
    $next = Get-TwPolicyRoute $after
    if ($next.Kind -cne $kind -or $next.CaseNumber -ne $Route.CaseNumber -or
        $next.SaBase -cne [TwSa.PolicyXml]::Value($carrier,$after[$carrier],$kind)) {
        throw '修補前後的台灣分支或 SA 基準不符。'
    }
    [pscustomobject]@{ Profile='XML'; Kind=$kind; Changes=@($changes); After=$after; Structural=$true }
}

function Get-TwPlan {
    param(
        [hashtable]$Files,
        [ValidateSet('Apply','Restore','RestoreBackup')][string]$Action,
        [ValidateSet('Both','SA','Refresh')][string]$Scope = 'Both',
        [hashtable]$OriginalFiles
    )
    foreach ($name in $TwTargets) {
        if (!$Files.ContainsKey($name)) { throw "缺少必要檔案 $name，政策組合未驗證。" }
    }
    $route = Get-TwPolicyRoute $Files
    if ($route.Kind -ceq 'C') {
        throw 'C 類已允許 SA，無需修改。僅提供檢查與備份。'
    }
    if ($route.Kind -cnotin 'A','B') {
        throw "未驗證的台灣分支。$($route.Summary)"
    }
    $profile = Get-TwProfileName $Files
    if ($null -ne $OriginalFiles -and $Action -eq 'Apply') { throw '原始備份僅供還原使用。' }
    if ($Action -eq 'RestoreBackup' -and !$OriginalFiles) { throw '請指定要還原的備份。' }
    if ($null -ne $OriginalFiles) {
        foreach ($name in $TwTargets) {
            if (!$OriginalFiles.ContainsKey($name)) { throw "備份缺少必要檔案 $name。" }
        }
        $saved = Get-TwPolicyRoute $OriginalFiles
        $savedProfile = Get-TwProfileName $OriginalFiles
        if ($saved.Kind -cne $route.Kind -or $saved.CaseNumber -ne $route.CaseNumber -or
            $saved.BandList -cne $route.BandList -or ($profile -and $savedProfile -and $profile -cne $savedProfile)) {
            throw '備份的政策組合或台灣分支與目前檔案不符。'
        }
        # 不同縮排的原始檔套用後可能剛好成為已知組合。任一端未知就逐檔驗證可逆性。
        if (!$savedProfile) { $profile = $null }
    }
    if (!$profile) {
        $plan = New-TwStructuralPlan $Files $Action $Scope $route $OriginalFiles
    } else {
        $plan = New-TwKnownPlan $Files $Action $Scope $route $OriginalFiles $profile
    }
    if ($Action -eq 'RestoreBackup') {
        $hashes = foreach ($name in $TwTargets) { Get-TwHash $OriginalFiles[$name] }
        $plan | Add-Member -NotePropertyName BackupHashes -NotePropertyValue $hashes
    }
    return $plan
}

function New-TwKnownPlan($Files,$Action,$Scope,$Route,$OriginalFiles,$Profile) {
    $sa = $TwCarrierRules[$TwProfiles[$profile].Carrier]
    if ($route.Kind -cne $sa.Kind) { throw '台灣分支與已核對的政策組合不符。' }
    $refresh = $TwRefreshRules[$profile]
    if ((Get-TwHash $Files['carrier_policy.xml']) -ceq $TwLegacy.TrialHash) { $sa = $TwLegacy }
    $rules = [ordered]@{ 'carrier_policy.xml'=$sa; 'policies.xml'=$refresh }

    # 套用時先改 SA，還原時先恢復刷新設定。已在目標狀態的檔案會略過。
    $order = @($rules.Keys)
    if ($Action -eq 'Restore' -or ($Action -eq 'RestoreBackup' -and (Get-TwRefreshSummary $OriginalFiles) -ceq 'true')) {
        [array]::Reverse($order)
    }
    $after = $Files.Clone()
    $changes = foreach ($name in $order) {
        $rule = $rules[$name]
        $target = if ($Action -eq 'Apply') { 'Trial' } else { 'Stock' }
        if ($OriginalFiles) {
            # 已核對整組雜湊。舊版 S23 的 hardware 與現行值等效，勿為了縮排重寫。
            if ((Get-TwHash $OriginalFiles[$name]) -cne $rule.StockHash) {
                if ($Action -eq 'Restore' -and (Get-TwHash $Files[$name]) -ceq $rule.StockHash) {
                    throw '原始備份含啟用設定，請改用「從備份還原設定」。'
                }
                $target = 'Trial'
            }
        }
        if ($Scope -ne 'Both' -and $Scope -ne $rule.Scope) { continue }
        $original = $Files[$name]
        if ((Get-TwHash $original) -ceq $rule[$target+'Hash']) { continue }
        $from = if ($target -eq 'Stock') { 'Trial' } else { 'Stock' }
        $old = [Text.Encoding]::ASCII.GetBytes($rule[$from])
        $new = [Text.Encoding]::ASCII.GetBytes($rule[$target])
        $offset = $rule.Offset
        if ($old.Length -ne $new.Length -or
            [Text.Encoding]::ASCII.GetString($original,$offset,$old.Length) -cne $rule[$from]) {
            throw "原始片段不符：$name"
        }
        # 保留 BOM、換行及其他 XML 的原始位元組，絕不將整份 XML 重新序列化。
        $next = [byte[]]$original.Clone()
        [Array]::Copy($new,0,$next,$offset,$new.Length)
        if ((Get-TwHash $next) -cne $rule[$target+'Hash']) { throw "預期的 SHA-256 不符：$name" }

        $doc = Get-TwXml $original
        $nodes = $doc.SelectNodes($rule.XPath)
        if ($nodes.Count -ne 1 -or $nodes[0].GetAttribute($rule.Attribute) -cne $rule[$from+'Value']) {
            throw "XML 節點或屬性不符：$name"
        }
        $nodes[0].SetAttribute($rule.Attribute,$rule[$target+'Value'])
        if ($doc.OuterXml -cne (Get-TwXml $next).OuterXml) { throw "XML 出現額外差異：$name" }
        $after[$name] = $next
        [pscustomobject]@{
            File=$name; List=$rule.List; Attribute=$rule.Attribute; From=$rule[$from+'Value']
            To=$rule[$target+'Value']; Offset=$offset; Width=$new.Length
        }
    }
    [pscustomobject]@{ Profile=$profile; Kind=$route.Kind; Changes=@($changes); After=$after; Structural=$false }
}

function Assert-TwEqual([hashtable]$Expected,[hashtable]$Actual,[switch]$AllowMissing) {
    foreach ($name in $TwFiles) {
        if ($AllowMissing -and -not $Expected.ContainsKey($name) -and -not $Actual.ContainsKey($name)) { continue }
        if (-not $Expected.ContainsKey($name) -or -not $Actual.ContainsKey($name)) {
            throw "完整檔案比對失敗：$name 缺檔"
        }
        if (-not [Linq.Enumerable]::SequenceEqual[byte]($Expected[$name],$Actual[$name])) {
            throw "完整檔案比對失敗：$name"
        }
    }
}

# 只存公開的機型與韌體欄位，避免序列化整個裝置或 SIM 狀態。
function New-TwBackupInfo($Files,$DeviceState,[string]$SimPlmn) {
    $route = Get-TwPolicyRoute $Files $SimPlmn
    $refresh = Get-TwRefreshSummary $Files
    $info = [ordered]@{
        Version = 1
        CreatedUtc = [datetime]::UtcNow.ToString('o')
        Model = ''; AP = ''; CP = ''
        Kind = $route.Kind; SA = $route.SaBase
        Refresh = if ($refresh -cin 'true','false') { $refresh } else { 'unknown' }
        SHA256 = [ordered]@{}
    }
    if ($DeviceState) {
        foreach ($key in 'Model','AP','CP') {
            $value = [string]$DeviceState.$key
            if ($value -cmatch '\A[A-Z][A-Z0-9._-]{2,63}\z') { $info[$key] = $value }
        }
    }
    foreach ($name in $TwFiles) {
        if ($Files.ContainsKey($name)) { $info.SHA256[$name] = Get-TwHash $Files[$name] }
    }
    return $info
}

# 清單用於偵測備份損壞。可寫入的差異另由 Get-TwPlan 與傳輸層獨立核對。
function Read-TwBackup([string]$Directory,$DeviceState,[switch]$Original) {
    $files = Read-TwFolder $Directory -AllowMissing
    foreach ($name in $TwTargets) {
        if (!$files.ContainsKey($name)) { throw "備份缺少必要檔案 $name。" }
    }
    $csv = Join-Path $Directory 'SHA256.csv'
    $json = Join-Path $Directory 'backup.json'
    $hasInfo = Test-Path -LiteralPath $json
    if (Test-Path -LiteralPath $csv) {
        if ((Get-Item -LiteralPath $csv -Force).Length -gt 65536) { throw '備份 SHA256.csv 過大。' }
        $rows = @(Import-Csv -LiteralPath $csv -ErrorAction Stop)
        foreach ($name in $files.Keys) {
            $match = @($rows | Where-Object File -ceq $name)
            if ($match.Count -ne 1 -or $match[0].SHA256 -ne (Get-TwHash $files[$name]) -or
                $match[0].Bytes -ne [string]$files[$name].Length) {
                throw "備份 SHA256.csv 與檔案不符或記錄不唯一，請重新檢查 $name。"
            }
        }
        foreach ($row in $rows) {
            if ($row.File -cnotin $TwFiles -or ($row.SHA256 -and !$files.ContainsKey($row.File))) {
                throw '備份 SHA256.csv 記錄了未知或缺少的檔案。'
            }
        }
    } elseif ($hasInfo -or (!$Original -and !(Get-TwProfileName $files))) {
        throw '備份缺少 SHA256.csv。僅支援可由內建雜湊完整核對的舊版備份。'
    }
    if ($hasInfo) {
        if ((Get-Item -LiteralPath $json -Force).Length -gt 16384) { throw '備份資訊檔過大。' }
        try {
            $info = Get-Content -LiteralPath $json -Raw -Encoding utf8 |
                ConvertFrom-Json -AsHashtable -Depth 4 -NoEnumerate -ErrorAction Stop
        } catch { throw '無法讀取 backup.json，請檢查備份資訊檔。' }
        $route = Get-TwPolicyRoute $files
        if ($info -isnot [Collections.IDictionary] -or ($info['Version'] -isnot [long] -and $info['Version'] -isnot [int]) -or
            $info.Version -ne 1 -or
            $info['SHA256'] -isnot [Collections.IDictionary] -or $info.SHA256.Count -ne $files.Count -or
            $info['Kind'] -isnot [string] -or $info.Kind -cne $route.Kind -or
            $info['SA'] -isnot [string] -or $info.SA -cne $route.SaBase -or
            $info['Refresh'] -isnot [string] -or $info.Refresh -cne (Get-TwRefreshSummary $files)) {
            throw '備份資訊與台灣分支或設定不符。'
        }
        foreach ($name in $files.Keys) {
            if ($info.SHA256[$name] -isnot [string] -or $info.SHA256[$name] -cne (Get-TwHash $files[$name])) {
                throw "備份資訊檔的雜湊不符，請檢查 $name。"
            }
        }
        foreach ($key in 'Model','AP','CP') {
            if ($info[$key] -isnot [string] -or ($DeviceState -and $info[$key] -and $info[$key] -cne $DeviceState.$key)) {
                throw "備份的機型或韌體不符 ($key)，請選擇同一版本的備份。"
            }
        }
    }
    if ($DeviceState -and (!$hasInfo -or !$info.Model -or !$info.AP -or !$info.CP)) {
        Write-Warning '備份缺少部分機型或韌體資訊，將依兩份政策的內容核對相容性。'
    }
    return @{ 'carrier_policy.xml'=$files['carrier_policy.xml']; 'policies.xml'=$files['policies.xml'] }
}

function Save-TwFolder([string]$Path,[hashtable]$Files,[switch]$AllowMissing,[switch]$PairOnly,[string]$SimPlmn='466-92',$DeviceState) {
    if ($PairOnly -and ($Files.Count -ne 2 -or !$Files.ContainsKey($TwTargets[0]) -or !$Files.ContainsKey($TwTargets[1]))) {
        throw '兩份目標檔必須同時備份。'
    }
    $present = @($TwFiles | Where-Object { $Files.ContainsKey($_) })
    if (-not $present.Count) { throw '未讀到任何政策檔，無法建立備份。請確認插卡狀態及診斷介面。' }
    if ($PairOnly) { $AllowMissing = $true }
    if (!$AllowMissing -and $present.Count -ne $TwFiles.Count) { throw '完整備份模式必須備齊六份政策。' }
    $null = New-Item -ItemType Directory -Path $Path -ErrorAction Stop
    foreach ($name in $present) {
        $file = Join-Path $Path $name
        $stream = [IO.File]::Open($file,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($Files[$name],0,$Files[$name].Length); $stream.Flush($true) }
        finally { $stream.Dispose() }
    }
    Assert-TwEqual $Files (Read-TwFolder $Path -AllowMissing:$AllowMissing) -AllowMissing:$AllowMissing
    Get-TwStates $Files -PairOnly:$PairOnly -SimPlmn $SimPlmn | Export-Csv -LiteralPath (Join-Path $Path 'SHA256.csv') -Encoding utf8BOM
    New-TwBackupInfo $Files $DeviceState $SimPlmn | ConvertTo-Json -Depth 3 |
        Set-Content -LiteralPath (Join-Path $Path 'backup.json') -Encoding utf8 -ErrorAction Stop
}
