# 精確對應 SM-S9180 BRI / S9180ZCS6EZA1。偏移量以檔案首位元組為 0。
$TwRules = [ordered]@{
    'carrier_policy.xml' = @{
        Scope = 'SA'
        Offset = 2988
        Stock = '      <nr5g_sa_bands base="none" />'
        Trial = '  <nr5g_sa_bands base="hardware" />'
        StockHash = '8C76A974291B1CE359850086D564986957CBD8DB8C5240806A746EB33358B2F8'
        TrialHash = '0A4E1BFC5A877B147A1A2529BB5CF807DB2751E40740F8D4D2C3A916CBBF41D8'
        XPath = '/policy/initial/rf_band_list[@name="rf_bands_tw_no_SA"]/nr5g_sa_bands'
        Attribute = 'base'
        StockValue = 'none'
        TrialValue = 'hardware'
    }
    'policies.xml' = @{
        Scope = 'Refresh'
        Offset = 767
        Stock = 'true" />'
        Trial = 'false"/>'
        StockHash = '729BC5A0852FE11C97113B97826FE4221FDDB9C1FE1381EA78F2E82C640E1D39'
        TrialHash = 'F45507219BF3534D93B6E345F22BBA42CEF39AA1B93DE8DF816D047D8465DD83'
        XPath = '/policy_list/policy[@file="/policyman/carrier_policy.xml"]'
        Attribute = 'refresh_on_sim_change'
        StockValue = 'true'
        TrialValue = 'false'
    }
}
$TwUnchanged = [ordered]@{
    'disable_sa_ndds.xml' = '3CECBAB5E3F99A9A78DF097399C64F2457B2BEB384E59669AD1971BB6827E3F9'
    'generic_band_restrictions.xml' = '6015D84020396EA5627040FEAE4EB83BA55431261FDC81F7C6133B62AEAF0AA1'
    'lte_feature_restrictions.xml' = 'A2C179173A58E1352373CF5AB46C77E7F876FFD8CEFB31007FA1B098BF189D29'
    'pre.xml' = 'C4BEF198A9BC66DBF5B693032F9EABC7C521E03E8CFA17644F6ABC38EF0F35FD'
}
$TwFiles = @($TwRules.Keys) + @($TwUnchanged.Keys)

function Get-TwHash([byte[]]$Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes))
}

function Read-TwFolder([string]$Directory) {
    $root = (Get-Item -LiteralPath $Directory -ErrorAction Stop).FullName
    $result = @{}
    foreach ($name in $TwFiles) {
        $file = Get-Item -LiteralPath (Join-Path $root $name) -ErrorAction Stop
        if ($file.Length -lt 1 -or $file.Length -gt 131072) { throw "檔案大小不符：$name" }
        $result[$name] = [IO.File]::ReadAllBytes($file.FullName)
    }
    return $result
}

function Get-TwStates([hashtable]$Files) {
    foreach ($name in $TwFiles) {
        $hash = Get-TwHash $Files[$name]
        $state = 'Unknown'
        $value = '-'
        if ($TwRules.Contains($name)) {
            $rule = $TwRules[$name]
            if ($hash -ceq $rule.StockHash) { $state = 'Stock'; $value = $rule.StockValue }
            if ($hash -ceq $rule.TrialHash) { $state = 'Trial'; $value = $rule.TrialValue }
        } elseif ($hash -ceq $TwUnchanged[$name]) {
            $state = 'Stock'
        }
        [pscustomobject]@{ File=$name; State=$state; Value=$value; Bytes=$Files[$name].Length; SHA256=$hash }
    }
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

function Get-TwPlan {
    param(
        [hashtable]$Files,
        [ValidateSet('Apply','Restore')][string]$Action,
        [ValidateSet('Both','SA','Refresh')][string]$Scope
    )
    $unknown = @(Get-TwStates $Files | Where-Object State -eq 'Unknown')
    if ($unknown.Count) { throw "有未驗證的檔案版本，停止修改：$($unknown.File -join ', ')" }

    # 套用時先改 SA，還原時先恢復刷新設定。已在目標狀態的檔案會略過。
    $order = @($TwRules.Keys)
    $target = 'Trial'
    if ($Action -eq 'Restore') { [array]::Reverse($order); $target = 'Stock' }
    $after = $Files.Clone()
    $changes = foreach ($name in $order) {
        $rule = $TwRules[$name]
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
            File=$name; Attribute=$rule.Attribute; From=$rule[$from+'Value']
            To=$rule[$target+'Value']; Offset=$offset; Width=$new.Length
        }
    }
    [pscustomobject]@{ Changes=@($changes); After=$after }
}

function Assert-TwEqual([hashtable]$Expected,[hashtable]$Actual) {
    foreach ($name in $TwFiles) {
        if (-not [Linq.Enumerable]::SequenceEqual[byte]($Expected[$name],$Actual[$name])) {
            throw "完整檔案比對失敗：$name"
        }
    }
}

function Save-TwFolder([string]$Path,[hashtable]$Files) {
    $null = New-Item -ItemType Directory -Path $Path -ErrorAction Stop
    foreach ($name in $TwFiles) {
        $file = Join-Path $Path $name
        $stream = [IO.File]::Open($file,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($Files[$name],0,$Files[$name].Length); $stream.Flush($true) }
        finally { $stream.Dispose() }
    }
    Assert-TwEqual $Files (Read-TwFolder $Path)
    Get-TwStates $Files | Export-Csv -LiteralPath (Join-Path $Path 'SHA256.csv') -Encoding utf8BOM
}
