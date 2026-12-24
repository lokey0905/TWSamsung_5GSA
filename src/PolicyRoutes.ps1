# 靜態判讀 ONLINE 且已有所在地的情境。只解讀專案樣本使用的 XML 子集。
# 雜湊用於標示曾比對的樣本，不能代替選擇分支，也不能授權寫入。
$TwCarrierSamples = @{
    '4887705ACC0F9527723F686C0250742BEEC8176A6EA11113CCA1DDC8901438AF' = 'C'
    '8C3253CE8242D207F2DB2A94A167B8253E30D400B9D90D8649CEA4E7A23B9524' = 'C'
}
foreach ($rule in $TwCarrierRules.Values) {
    $TwCarrierSamples[$rule.StockHash] = $rule.Kind
    $TwCarrierSamples[$rule.TrialHash] = $rule.Kind
}
$TwCarrierSamples[$TwLegacy.TrialHash] = 'A'

function Stop-TwRoute([string]$Reason) {
    throw [IO.InvalidDataException]::new($Reason)
}

function Get-TwRouteContext([xml]$Document) {
    $root = $Document.SelectSingleNode('/policy')
    if (!$root -or $root.SelectNodes('initial').Count -ne 1 -or $root.SelectNodes('select').Count -gt 1 -or
        $root.SelectNodes('if').Count -gt 1 -or $root.SelectNodes('svc_mode').Count -gt 1 -or
        $root.SelectSingleNode('*[not(self::initial or self::if or self::svc_mode or self::select)]') -or
        $root.SelectSingleNode('initial/*[not(self::mcc_list or self::plmn_list or self::rf_band_list or
            self::define_fullrat_config or self::rf_bands or self::rat_capability or self::rf_bands_if or
            self::rat_capability_if or self::freq_list_if or self::ue_mode or self::feature or self::boolean_define)]')) {
        Stop-TwRoute '政策結構未支援。'
    }
    # 只跳過已知的離線或無所在地停止條件，不能忽略會改變選擇結果的其他 if。
    $guard = $root.SelectSingleNode('if')
    if ($guard -and ($guard.SelectNodes('.//*').Count -ne 7 -or
        !$guard.SelectSingleNode('any_of/not/phone_operating_mode[normalize-space(.)="ONLINE"]') -or
        !$guard.SelectSingleNode('any_of/not/have_location') -or !$guard.SelectSingleNode('then/stop') -or
        $guard.SelectNodes('any_of/not').Count -ne 2 -or $guard.SelectSingleNode('any_of/not[count(*)!=1]') -or
        $guard.SelectSingleNode('.//@*') -or $guard.Attributes.Count)) {
        Stop-TwRoute '未知的前置條件。'
    }
    if ($root.SelectSingleNode('svc_mode[normalize-space(.)!="FULL"]')) { Stop-TwRoute '未知的服務模式。' }

    $lists = [hashtable]::new([StringComparer]::Ordinal)
    foreach ($node in $root.SelectNodes('initial/mcc_list | initial/plmn_list | initial/rf_band_list')) {
        $key = $node.GetAttribute('name')
        if (!$key -or $lists.ContainsKey($key) -or $node.Attributes.Count -ne 1) {
            Stop-TwRoute '清單名稱重複或無效。'
        }
        if ($node.LocalName -cne 'rf_band_list') {
            $pattern = if ($node.LocalName -ceq 'mcc_list') { '^[0-9]{3}$' } else { '^[0-9]{3}-[0-9]{2,3}$' }
            if ($node.SelectSingleNode('*') -or @($node.InnerText.Trim() -split '\s+' -cnotmatch $pattern).Count -gt 0) {
                Stop-TwRoute 'MCC 或 PLMN 清單無效。'
            }
        }
        $lists[$key] = $node
    }
    $cases = $root.SelectNodes('select/case')
    if ($root.SelectSingleNode('select') -and (!$cases.Count -or $root.SelectSingleNode('select/*[not(self::case)]') -or
        $root.SelectSingleNode('select/@*'))) { Stop-TwRoute '未知的選擇結構。' }
    [pscustomobject]@{ Initial=$root.SelectSingleNode('initial'); Lists=$lists; Cases=$cases }
}

# group_is 的執行期值無法從 XML 得知，用 $null 保留不確定性。格式不明仍立即停止。
function Test-TwCondition($Node,$Context,[string]$SimPlmn,[string]$LocationMcc,[int]$Depth=0) {
    if ($Depth -gt 12 -or $Node.NamespaceURI) { Stop-TwRoute '條件格式未支援。' }
    $op = $Node.LocalName
    $children = $Node.SelectNodes('*')
    if ($op -ceq 'group_is') {
        if ($Node.Attributes.Count -or $children.Count -or $Node.InnerText.Trim() -cnotmatch '^[0-9]+$') {
            Stop-TwRoute '群組條件格式未支援。'
        }
        return $null
    }
    # 只檢查本層文字。邏輯節點的 InnerText 也會包含子節點的群組編號。
    if ($Node.SelectSingleNode('text()[normalize-space(.)!=""]')) { Stop-TwRoute '條件格式未支援。' }
    if ($op -cin 'all_of','any_of','not') {
        if ($Node.Attributes.Count -or !$children.Count -or ($op -ceq 'not' -and $children.Count -ne 1)) {
            Stop-TwRoute '邏輯條件不完整。'
        }
        $flags = @(foreach ($child in $children) {
            Test-TwCondition $child $Context $SimPlmn $LocationMcc ($Depth+1)
        })
        if ($op -ceq 'all_of' -and $flags -contains $false) { return $false }
        if ($op -ceq 'any_of' -and $flags -contains $true) { return $true }
        if ($flags -contains $null) { return $null }
        if ($op -ceq 'not') { return !$flags[0] }
        return $op -ceq 'all_of'
    }
    if ($children.Count) { Stop-TwRoute '無法判讀巢狀條件。' }
    if ($op -ceq 'true' -and !$Node.Attributes.Count) { return $true }
    $list = $Context.Lists[$Node.GetAttribute('list')]
    $expected = if ($op -ceq 'imsi_plmn_in') { 'plmn_list' } else { 'mcc_list' }
    if (!$list -or $list.LocalName -cne $expected -or $Node.Attributes.Count -ne 1) {
        Stop-TwRoute '條件清單不存在或類型不符。'
    }
    $value = switch -CaseSensitive ($op) {
        'location_mcc_in' { $LocationMcc }
        'imsi_mcc_in' { $SimPlmn.Substring(0,3) }
        'imsi_plmn_in' { $SimPlmn }
        default { Stop-TwRoute '未知的選擇條件。' }
    }
    return ($list.InnerText.Trim() -split '\s+') -ccontains $value
}

function Resolve-TwSelection($Context,[string]$SimPlmn,[string]$LocationMcc) {
    $branch = $Context.Initial
    $condition = $null
    $number = 0
    $usesGroup = $false
    foreach ($case in $Context.Cases) {
        $number++
        $parts = $case.SelectNodes('*')
        if ($case.Attributes.Count -or $parts.Count -ne 2 -or $parts[1].NamespaceURI -or $parts[1].LocalName -cne 'then' -or
            $parts[1].Attributes.Count -or ($parts[0].LocalName -ceq 'true' -and $number -ne $Context.Cases.Count)) {
            Stop-TwRoute '分支結構或預設分支順序不符。'
        }
        if ($parts[0].SelectSingleNode('descendant-or-self::group_is')) { $usesGroup = $true }
        $matchesCase = Test-TwCondition $parts[0] $Context $SimPlmn $LocationMcc
        if ($null -eq $matchesCase) { Stop-TwRoute '需要實際基頻群組才能判斷適用分支。' }
        if ($matchesCase) {
            $condition = $parts[0]
            $branch = $parts[1]
            break
        }
    }
    if ($number -and !$condition) { Stop-TwRoute '未找到適用的分支。' }
    if ($branch.SelectNodes('rf_bands').Count -ne 1 -or $branch.SelectNodes('rat_capability').Count -gt 1 -or
        $branch.SelectSingleNode('*[not(self::rf_bands or self::rat_capability or self::freq_list or self::boolean_define)]')) {
        Stop-TwRoute '不支援的頻段或制式結構。'
    }
    $rf = $branch.SelectSingleNode('rf_bands')
    if ($rf.Attributes.Count -ne 1 -or $rf.HasChildNodes) { Stop-TwRoute '頻段條件不明。' }
    $rat = $branch.SelectSingleNode('rat_capability')
    # A52s 的 then 只指定 RF。群組推論和沿用 initial 都只限直接開放硬體的 C 類，
    # 不讓原本無法判讀的 A、B 類透過這兩項推論取得寫入資格。
    if ($usesGroup -or !$rat) {
        if ($rf.GetAttribute('base') -cne 'hardware' -or
            $Context.Initial.SelectSingleNode('rat_capability_if | rf_bands_if | define_fullrat_config')) {
            Stop-TwRoute '涉及群組或沿用初始制式，無法確認硬體頻段。'
        }
    }
    if (!$rat) {
        if (!$number -or $Context.Initial.SelectNodes('rat_capability').Count -ne 1) {
            Stop-TwRoute '缺少唯一的初始制式。'
        }
        $rat = $Context.Initial.SelectSingleNode('rat_capability')
        if ($rat.GetAttribute('base') -cne 'hardware') {
            Stop-TwRoute '初始制式未明確允許硬體能力。'
        }
    }
    $supported = ($rat.GetAttribute('base') -ceq 'hardware' -and !$rat.SelectSingleNode('* | text()[normalize-space(.)!=""]')) -or
        ($rat.GetAttribute('base') -ceq 'none' -and $rat.SelectNodes('*').Count -eq 1 -and
         $rat.SelectSingleNode('include[not(*)]') -and ($rat.InnerText.Trim() -split '\s+') -ccontains '5G')
    if (!$supported -or $rat.Attributes.Count -ne 1) { Stop-TwRoute '無法確認 5G 制式條件。' }

    $name = $rf.GetAttribute('list')
    if ($rf.GetAttribute('base') -ceq 'hardware') {
        $base = 'hardware'
    } else {
        $list = $Context.Lists[$name]
        if (!$list -or $list.LocalName -cne 'rf_band_list' -or $list.SelectNodes('nr5g_sa_bands').Count -ne 1) {
            Stop-TwRoute '未找到唯一的 SA 頻段設定。'
        }
        $sa = $list.SelectSingleNode('nr5g_sa_bands')
        $base = $sa.GetAttribute('base')
        if ($sa.Attributes.Count -ne 1 -or $base -cnotin 'none','hardware') { Stop-TwRoute 'SA 基準不明。' }
        if ($sa.HasChildNodes) {
            # 其他地區常見 none 加非空 include，不能將它當成空清單。
            if ($base -cne 'none' -or $sa.SelectNodes('*').Count -ne 1 -or
                !$sa.SelectSingleNode('include[not(*)]') -or $sa.InnerText.Trim() -notmatch '^\d+(\s+\d+)*$') {
                Stop-TwRoute 'SA 頻段有未支援的條件。'
            }
            $base = 'subset'
        }
    }
    [pscustomobject]@{ CaseNumber=$number; Condition=$condition; BandList=$name; SaBase=$base }
}

# 預設以中華電信測試情境作為基準。指定其他 PLMN 時只改變模擬的電信商，不讀取或保存用戶 IMSI。
function Get-TwPolicyRoute([hashtable]$Files,[string]$SimPlmn='466-92') {
    $result = [pscustomobject]@{
        Kind='Unknown'; SaBase='unknown'; CaseNumber=-1; BandList=''; KnownSample=$false
        Summary='待確認。查無 carrier_policy.xml，部分機型插卡後才會載入，請插卡後重新檢查。'
    }
    if (!$Files.ContainsKey('carrier_policy.xml')) { return $result }
    $bytes = $Files['carrier_policy.xml']
    try {
        $doc = Get-TwXml $bytes
        $ctx = Get-TwRouteContext $doc
        $selection = Resolve-TwSelection $ctx $SimPlmn '466'
        $condition = $selection.Condition
        $base = $selection.SaBase
        $number = $selection.CaseNumber
        if ($selection.BandList -ceq 'rf_bands_tw_no_SA' -and $condition -and
            $condition.LocalName -ceq 'location_mcc_in' -and
            $ctx.Lists[$condition.GetAttribute('list')].InnerText.Trim() -ceq '466' -and
            $base -cin 'none','hardware') {
            $result.Kind = 'A'
            $result.Summary = "台灣專用規則 rf_bands_tw_no_SA，SA base=$base。"
        } elseif ($selection.BandList -ceq 'rf_bands_no_SA_roam' -and $base -cin 'none','hardware' -and
                  $condition -and $condition.LocalName -ceq 'true') {
            $result.Kind = 'B'
            $result.Summary = "跨區共用規則 rf_bands_no_SA_roam，SA base=$base。"
        } elseif (!$selection.BandList -and $base -ceq 'hardware') {
            $result.Kind = 'C'
            $result.Summary = if ($number) { '此台灣 SIM 情境允許硬體 SA 頻段。' }
                else { 'ROW 通用規則採用硬體頻段。' }
        } else { Stop-TwRoute '無法歸入已支援的台灣規則。' }
        $result.CaseNumber = $number
        $result.BandList = $selection.BandList
        $result.SaBase = $base
        $result.KnownSample = $TwCarrierSamples[(Get-TwHash $bytes)] -ceq $result.Kind
        if (!$result.KnownSample) { $result.Summary += ' 新樣本，分支依 XML 結構推算。' }
        elseif ($result.Kind -ceq 'B') { $result.Summary += ' 同一清單也用於其他地區，可能影響漫遊。' }
        elseif ($result.Kind -ceq 'C') { $result.Summary += ' 無需修改這項政策。' }
    } catch [IO.InvalidDataException] {
        $result.Summary = '待確認。' + $_.Exception.Message
        $nodes = $doc.SelectNodes($TwCarrierRules.S23.XPath)
        if ($nodes.Count -eq 1 -and $nodes[0].GetAttribute('base') -cin 'none','hardware','current') {
            $result.Summary += " 僅觀察到 rf_bands_tw_no_SA 的 base=$($nodes[0].GetAttribute('base'))。"
        }
    } catch [Xml.XmlException] {
        $result.Summary = '待確認。無法安全解析 carrier_policy.xml，仍可備份原始檔案。'
    }
    return $result
}

# 檢查畫面的啟用提示與實際寫入須比對相同欄位。修改位置仍以 466-92 為基準。
function Get-TwSimRouteConflict([hashtable]$Files,[string]$SimPlmn,$Actual) {
    if ($SimPlmn -ceq '466-92') { return }
    $baseline = Get-TwPolicyRoute $Files
    if ('Unknown' -cin $Actual.Kind,$baseline.Kind) {
        return "無法確認 SIM 業者（$SimPlmn）與中華電信（466-92）在台灣適用同一條規則"
    }
    foreach ($field in 'Kind','CaseNumber','BandList','SaBase') {
        if ($Actual.$field -cne $baseline.$field) {
            return "SIM 業者（$SimPlmn）在台灣適用的規則與中華電信（466-92）不同"
        }
    }
}

function Assert-TwSimRoute([hashtable]$Files,[string]$SimPlmn) {
    $conflict = Get-TwSimRouteConflict $Files $SimPlmn (Get-TwPolicyRoute $Files $SimPlmn)
    if ($conflict) { throw "$conflict，停止操作。" }
}

function Get-TwCarrierSummary([hashtable]$Files,[string]$SimPlmn='466-92') {
    $route = Get-TwPolicyRoute $Files $SimPlmn
    $where = if ($route.CaseNumber -gt 0) { "case $($route.CaseNumber)" }
        elseif ($route.CaseNumber -eq 0) { 'initial' } else { '待確認' }
    return "[$($route.Kind) / $where] $($route.Summary)"
}

# 既有樣本可單檔模擬，新組合先驗證兩份 XML。
function Get-TwBPreview([hashtable]$Files) {
    $route = Get-TwPolicyRoute $Files
    if ($route.Kind -cne 'B') { throw '僅可模擬已核對的 B 類 carrier_policy.xml。' }
    if (!$route.KnownSample) { $null = Get-TwPlan $Files Apply SA }
    $doc = Get-TwXml $Files['carrier_policy.xml']
    $context = Get-TwRouteContext $doc
    $preview = $doc.CloneNode($true)
    $preview.SelectSingleNode('/policy/initial/rf_band_list[@name="rf_bands_no_SA_roam"]/nr5g_sa_bands').SetAttribute('base','hardware')
    $next = Get-TwRouteContext $preview
    foreach ($pair in '466-92/466','466-01/466','454-01/466','466-92/454','454-01/454','455-01/455','460-00/460','001-01/001','466-92/310') {
        $sim,$location = $pair.Split('/')
        $current = Resolve-TwSelection $context $sim $location
        $simulated = Resolve-TwSelection $next $sim $location
        [pscustomobject]@{
            SimPLMN=$sim; LocationMCC=$location; CaseNumber=$current.CaseNumber
            CurrentSA=$current.SaBase; SimulatedSA=$simulated.SaBase; Changed=($current.SaBase -cne $simulated.SaBase)
        }
    }
}
