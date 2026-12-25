#requires -Version 7.4
# 預設只使用合成政策。提供已知 B 類原廠備份可測試預設雙項、單項與還原，來源檔保持不變。
param([string]$BDirectory)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'src/Console.ps1')
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'src/Policy.ps1')
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'src/Report.ps1')

# 沒有手機備份時，也檢查所有已支援的 A、B 類政策均能配對換卡刷新規則。
foreach ($key in $TwProfiles.Keys) {
    $rule = $TwRefreshRules[$key]
    if (!$rule -or $rule.StockHash -cne $TwProfiles[$key]['policies.xml'] -or
        $rule.TrialHash -ceq $rule.StockHash -or $rule.TrialHash -cnotmatch '^[0-9A-F]{64}$') {
        throw "Missing or inconsistent refresh rule for $key"
    }
}

function Assert-SampleRoute([string]$Label, [string]$Xml, [string]$Kind, [string]$SaBase='unknown', [int]$Case=-1) {
    $files = @{}
    if ($Xml) { $files['carrier_policy.xml'] = [Text.Encoding]::UTF8.GetBytes($Xml) }
    $route = Get-TwPolicyRoute -Files $files
    if ($route.Kind -cne $Kind -or $route.SaBase -cne $SaBase -or $route.KnownSample -ne $false -or
        ($Case -ge 0 -and $route.CaseNumber -ne $Case)) {
        throw "FAIL $Label (kind=$($route.Kind), base=$($route.SaBase), case=$($route.CaseNumber), known=$($route.KnownSample))"
    }
}

$tw = '<mcc_list name="tw_mccs"> 466 </mcc_list>'
$sa = '<nr5g_sa_bands base="none" />'
$local = "<rf_band_list name='rf_bands_tw_no_SA'>$sa</rf_band_list>"
$shared = "<rf_band_list name='rf_bands_no_SA_roam'>$sa</rf_band_list>"
$rat = '<rat_capability base="none"><include> G W L 5G </include></rat_capability>'
$location = '<location_mcc_in list="tw_mccs" />'
$sim = '<imsi_mcc_in list="tw_mccs" />'
$fallback = "<case><true/><then><rf_bands list='rf_bands_no_SA_roam'/>$rat</then></case>"
$taiwan = "<case>$location<then><rf_bands list='rf_bands_tw_no_SA'/>$rat</then></case>"
$allow = "<case><all_of>$sim$location</all_of><then><rf_bands base='hardware'/>$rat</then></case>"

# A 與 C 都含共用清單。先命中的台灣條件決定結果。
$a = "<policy><initial>$tw$local$shared</initial><select>$taiwan$fallback</select></policy>"
$trial = $a.Replace($local, $local.Replace($sa, '<nr5g_sa_bands base="hardware" />'))
$c = "<policy><initial>$tw$shared</initial><select>$allow$fallback</select></policy>"
$row = '<policy><initial><rf_bands base="hardware"/><rat_capability base="hardware"/></initial></policy>'
Assert-SampleRoute 'TW restricted' $a A none 1
Assert-SampleRoute 'TW changed, fallback unchanged' $trial A hardware 1
Assert-SampleRoute 'TW SIM and location before fallback' $c C hardware 1
Assert-SampleRoute 'ROW hardware without select' $row C hardware 0

# 其他台灣電信商須與 466-92 落到同一分支，才能沿用分類與修改位置。
foreach ($xml in $a,$c) {
    $files = @{'carrier_policy.xml'=[Text.Encoding]::UTF8.GetBytes($xml)}
    foreach ($plmn in '466-92','466-01','466-97','466-89') { Assert-TwSimRoute $files $plmn }
}
$own = '<plmn_list name="own_plmns">466-97</plmn_list>'
$ownCase = "<case><imsi_plmn_in list='own_plmns'/><then><rf_bands base='hardware'/>$rat</then></case>"
$split = @{'carrier_policy.xml'=[Text.Encoding]::UTF8.GetBytes(
    "<policy><initial>$tw$own$local$shared</initial><select>$ownCase$taiwan$fallback</select></policy>")}
Assert-TwSimRoute $split '466-01'
$rejected = $false
try { Assert-TwSimRoute $split '466-97' } catch { $rejected = $_.Exception.Message -match '466-97.*不同' }
if (!$rejected) { throw 'Carrier-specific branch must stop Apply' }
$display = Show-TwPolicyReport -Files $split -Action Check -SimState 'LOADED,ABSENT' -SimPlmn '466-97' *>&1 | Out-String
if ($display -notmatch '模擬台灣大哥大 SIM（466-97）' -or $display -notmatch '已允許 SA（C 類') { throw 'Carrier-specific display' }

# 同一份 XML 的 C 類特例和 B 類預設分支互換。摘要、表格及備份清單都要看指定業者。
$loaderBytes = [Text.Encoding]::UTF8.GetBytes('<policy_list><policy file="/policyman/carrier_policy.xml" execute_for="subs" load_for="subs" refresh_on_sim_change="true" /></policy_list>')
$splitXml = "<policy><initial>$own$shared</initial><select>$ownCase$fallback</select></policy>"
$backupRoot = Join-Path (Split-Path $PSScriptRoot -Parent) ('work/tests/' + [guid]::NewGuid().ToString('N'))
foreach ($exception in '466-97','466-92') {
    $files = @{
        'carrier_policy.xml' = [Text.Encoding]::UTF8.GetBytes($splitXml.Replace('466-97',$exception))
        'policies.xml' = $loaderBytes
    }
    $expectedState,$expectedValue,$expectedText = if ($exception -ceq '466-97') {
        'Allowed','hardware','已允許 SA（C 類'
    } else {
        'Parsed','none','受限（B 類'
    }
    $display = Show-TwPolicyReport -Files $files -Action Backup -SimPlmn '466-97' *>&1 | Out-String
    if ($display -notmatch $expectedText -or $display -notmatch '466-92.*不同.*無法啟用' -or
        $display -match '下一步|已通過結構檢查|無法產生雙項預覽|已知樣本') { throw "Inconsistent SIM report $display" }
    $baseline = Get-TwStates $files | Where-Object File -ceq 'carrier_policy.xml'
    $baselineValue = if ($exception -ceq '466-92') { 'hardware' } else { 'none' }
    if ($baseline.Value -cne $baselineValue) { throw 'Offline default must still use 466-92' }
    $rows = @(Get-TwStates $files -SimPlmn '466-97')
    $dir = Join-Path $backupRoot $exception
    Save-TwFolder $dir $files -AllowMissing -SimPlmn '466-97'
    $manifest = @(Import-Csv -LiteralPath (Join-Path $dir 'SHA256.csv'))
    foreach ($table in $rows,$manifest) {
        if ($table[0].State -cne $expectedState -or $table[0].Value -cne $expectedValue -or
            $table[1].State -cne 'Parsed' -or $table[1].Value -cne 'true') { throw "Wrong table or manifest for $exception" }
    }
}
$files['carrier_policy.xml'] = [Text.Encoding]::UTF8.GetBytes($splitXml.Replace('466-97','466-92').Replace('rf_bands_no_SA_roam','unrecognized'))
$unresolved = Get-TwStates $files -PairOnly -SimPlmn '466-97' | Where-Object File -ceq 'carrier_policy.xml'
if ($unresolved.State -cne 'Unknown' -or $unresolved.Value -cne '-') { throw 'Unknown SIM route inherited baseline C' }
$display = Show-TwPolicyReport -Files $files -Action Check -SimPlmn '466-97' *>&1 | Out-String
if ($display -notmatch '無法確認.*無法啟用' -or $display -match '不同|已允許 SA') { throw "Unresolved SIM report $display" }
'PASS carrier-specific C/B split, unknown SIM route, consistent report, table and backup manifest.'

# A52s 的 ROW 結構。群組值來自基頻，台灣所在地和中華電信卡即可排除印度分支。
$group = '<group_is> 26 </group_is>'
$india = '<mcc_list name="india_mccs">404 405</mcc_list>'
$jio = '<plmn_list name="jio_ind_plmns">405-840 405-854</plmn_list>'
$gate = "<all_of>$group<location_mcc_in list='india_mccs'/><imsi_plmn_in list='jio_ind_plmns'/></all_of>"
$hardwareRat = '<rat_capability base="hardware"/>'
$useHardware = '<rf_bands base="hardware"/>'
$a52s = @"
<policy>
  <initial>
    $useHardware$hardwareRat
    <boolean_define name="carrier:dss_is_enabled" initial="true"/>
    $india$jio
    <rf_band_list name="rf_bands_jio"><nr5g_sa_bands base="hardware"/><nr5g_nsa_bands base="none"/></rf_band_list>
  </initial>
  <if><any_of><not><phone_operating_mode>ONLINE</phone_operating_mode></not><not><have_location/></not></any_of><then><stop/></then></if>
  <svc_mode>FULL</svc_mode>
  <select>
    <case>$gate<then><rf_bands list="rf_bands_jio"/></then></case>
    <case><true/><then>$useHardware</then></case>
  </select>
</policy>
"@
Assert-SampleRoute 'A52s Jio excluded, inherit initial RAT' $a52s C hardware 2
Assert-SampleRoute 'foreign SIM filter alone excludes Jio' ($a52s.Replace('404 405','466')) C hardware 2
Assert-SampleRoute 'location alone excludes Jio' ($a52s.Replace('405-840','466-92')) C hardware 2
Assert-SampleRoute 'group still decisive' ($a52s.Replace('404 405','466').Replace('405-840','466-92')) Unknown
Assert-SampleRoute 'group alone' ($a52s.Replace($gate,$group)) Unknown
Assert-SampleRoute 'negated group remains unknown' ($a52s.Replace($gate,"<not>$group</not>")) Unknown
Assert-SampleRoute 'disjunction remains unknown' ($a52s.Replace('all_of','any_of')) Unknown
$direct = $a52s.Replace('<rf_bands list="rf_bands_jio"/>',$useHardware)
Assert-SampleRoute 'unknown AND false under NOT' ($direct.Replace($gate,"<not>$gate</not>")) C hardware 1
Assert-SampleRoute 'unknown OR true' ($direct.Replace($gate,"<any_of>$group<true/></any_of>")) C hardware 1
foreach ($bad in '<group_is/>','<group_is>x</group_is>','<group_is a="1">26</group_is>',
        '<group_is><value>26</value></group_is>','bad text','<unknown/>') {
    Assert-SampleRoute "invalid group condition $bad" ($a52s.Replace($group,$bad)) Unknown
}
foreach ($bad in '',"$hardwareRat$hardwareRat",'<rat_capability base="none"/>','<rat_capability base="hardware">text</rat_capability>',
        '<rat_capability base="hardware"><exclude>5G</exclude></rat_capability>',"$hardwareRat<rat_capability_if/>") {
    Assert-SampleRoute "invalid inherited RAT $bad" ($a52s.Replace($hardwareRat,$bad)) Unknown
}
Assert-SampleRoute 'explicit deny overrides initial RAT' ($a52s.Replace('<true/><then>','<true/><then><rat_capability base="none"/>')) Unknown
$explicit = $a52s.Replace('<true/><then>',"<true/><then>$hardwareRat")
Assert-SampleRoute 'explicit RAT with group' $explicit C hardware 2
Assert-SampleRoute 'text in hardware RAT' ($explicit.Replace($hardwareRat,'<rat_capability base="hardware">bad</rat_capability>')) Unknown
Assert-SampleRoute 'group with conditional RAT override' ($explicit.Replace('</initial>','<rat_capability_if/></initial>')) Unknown
Assert-SampleRoute 'group exclusion cannot enable B writes' ($a52s.Replace('</initial>',"$shared</initial>").Replace("<case><true/><then>$useHardware</then></case>",$fallback)) Unknown
Assert-SampleRoute 'inherited RAT cannot enable A writes' ($a.Replace('<initial>',"<initial>$hardwareRat").Replace($rat,'')) Unknown
$a52sFiles = @{
    'carrier_policy.xml' = [Text.Encoding]::UTF8.GetBytes($a52s)
    'policies.xml' = $loaderBytes
}
$carrierRow = Get-TwStates $a52sFiles | Where-Object File -ceq 'carrier_policy.xml'
$display = Show-TwPolicyReport -Files $a52sFiles -Action Check -Offline *>&1 | Out-String
if ($display -notmatch '已允許 SA（C 類，無需修改）' -or $display -notmatch 'case 2 / rf_bands / base=hardware' -or
    $display -match '下一步|修改影響|已註冊|已知樣本') { throw 'C policy display' }
if ($carrierRow.State -cne 'Allowed' -or $carrierRow.Value -cne 'hardware' -or (Get-TwProfileName $a52sFiles)) {
    throw 'C must display the hardware policy without assigning a writable profile'
}
foreach ($verb in 'Apply','Restore') {
    foreach ($scope in 'Both','SA','Refresh') {
        try { $null = Get-TwPlan $a52sFiles $verb $scope }
        catch { if ($_.Exception.Message -notmatch '^C 類.*無需修改') { throw }; continue }
        throw "Unexpected A52s $verb $scope"
    }
}
'PASS A52s class C: decisive MCC/PLMN, unknown groups, inherited RAT and read-only plans.'

# 有列出 466，卻沒有台灣優先分支。第一個條件僅適用 460。
$homeList = '<mcc_list name="home_mccs">460</mcc_list>'
$other = $allow.Replace('tw_mccs','home_mccs')
$b = "<policy><initial>$tw$homeList$shared</initial><select>$other$fallback</select></policy>"
Assert-SampleRoute 'TW reaches shared fallback' $b B none 2
Assert-SampleRoute 'shared fallback already allowed' ($b.Replace($sa, '<nr5g_sa_bands base="hardware" />')) B hardware 2
Assert-SampleRoute 'unsupported earlier condition' ($b.Replace($other, $other.Replace('all_of','unknown_gate'))) Unknown
Assert-SampleRoute 'MCC list includes another location' ($a.Replace(' 466 ', ' 454 466 ')) Unknown
Assert-SampleRoute 'none with included bands' ($a.Replace($sa, '<nr5g_sa_bands base="none"><include>77</include></nr5g_sa_bands>')) Unknown
Assert-SampleRoute 'duplicate RF list' ($a.Replace($local, "$local$local")) Unknown
Assert-SampleRoute 'duplicate MCC list' ($a.Replace($tw, "$tw$tw")) Unknown
Assert-SampleRoute 'empty MCC list' ($b.Replace('>460<','> <')) Unknown
Assert-SampleRoute 'unsupported initial condition' ($b.Replace('<initial>', '<initial><gating/>')) Unknown
Assert-SampleRoute 'no 5G in RAT' ($b.Replace('G W L 5G', 'G W L')) Unknown
Assert-SampleRoute 'unexpected guard' ($b.Replace('<select>','<if><true/><then><stop/></then></if><select>')) Unknown
Assert-SampleRoute 'missing carrier file' '' Unknown

# 補齊所有檔名，分支可辨識但載入條件不完整時仍須停止。
$fixture = @{}
foreach ($name in $TwFiles) { $fixture[$name] = [Text.Encoding]::UTF8.GetBytes('<policy/>') }
foreach ($sample in @($a, $trial, $b, $c, $row)) {
    $fixture['carrier_policy.xml'] = [Text.Encoding]::UTF8.GetBytes($sample)
    $reason = if ($sample -in @($c,$row)) { '^C 類.*無需修改' } else { '未驗證|新組合還原需要' }
    foreach ($verb in 'Apply','Restore') {
        try { $null = Get-TwPlan -Files $fixture -Action $verb -Scope SA }
        catch {
            if ($_.Exception.Message -notmatch $reason) { throw }
            continue
        }
        throw "Unexpected $verb for an unverified sample"
    }
}
'PASS synthetic routes A/B/C, ambiguous or missing XML, and strict write checks.'

# 不指定離線來源時，入口必須在載入 ADB 前拒絕。測試使用不存在的 ADB 執行檔。
$entry = Join-Path (Split-Path $PSScriptRoot -Parent) 'TWSamsung_5GSA.ps1'
try {
    & $entry -Action SimulateB -Adb 'test-no-adb.exe' *> $null
    throw 'SimulateB accepted phone mode'
} catch { if ($_.Exception.Message -notmatch '僅限離線') { throw } }
$fixture['carrier_policy.xml'] = [Text.Encoding]::UTF8.GetBytes($b)
try {
    $null = Get-TwBPreview $fixture
    throw 'SimulateB accepted a malformed loader'
} catch { if ($_.Exception.Message -notmatch '未驗證') { throw } }

if ($BDirectory) {
    $original = Read-TwFolder $BDirectory -AllowMissing
    $report = @(Get-TwBPreview $original)
    if ($report.Count -ne 9) { throw 'Invalid scenario count' }
    $carrier = 'carrier_policy.xml'
    $before = $original[$carrier]
    $cases = switch ($before.Length) {
        3032 { 3 }
        3727 { 4 }
        3766 { 4 }
        default { throw 'Expected a stock B fixture' }
    }
    foreach ($sample in $report) {
        $expect = $sample.LocationMCC -in '466','310' -or
            ($sample.LocationMCC -in '454','455' -and ($cases -eq 3 -or $sample.SimPLMN -eq '466-92'))
        if ($expect -ne $sample.Changed) { throw 'Unexpected roaming scope' }
        if ($expect -and ($sample.CurrentSA -cne 'none' -or $sample.SimulatedSA -cne 'hardware' -or
            $sample.CaseNumber -ne $cases)) { throw 'Invalid B result' }
        if (!$expect -and $sample.CurrentSA -cne $sample.SimulatedSA) { throw 'Unexpected branch change' }
    }
    $result = (& $entry -Action SimulateB -InputDirectory $BDirectory *>&1 | Out-String)
    if ($result -notmatch 'B 類離線模擬' -or $result -notmatch '466-92\s+466\s+\d+\s+none\s+hardware') { throw 'Preview CLI failed' }

    function Assert-BBlocked([hashtable]$Files) {
        foreach ($verb in 'Apply','Restore') {
            foreach ($scope in 'SA','Refresh','Both') {
                try { $null = Get-TwPlan $Files $verb $scope }
                catch { if ($_.Exception.Message -notmatch '未驗證|新組合還原需要') { throw }; continue }
                throw "Unexpected B $verb $scope"
            }
        }
    }
    $profile = Get-TwProfileName $original
    if ($profile) {
        $stockDisplay = Show-TwPolicyReport -Files $original -Action Check -SimState 'LOADED,ABSENT' *>&1 | Out-String
        if ($stockDisplay -notmatch '受限（B 類，跨區共用）' -or $stockDisplay -notmatch '其他地區的漫遊' -or
            $stockDisplay -notmatch "case $cases / rf_bands_no_SA_roam / base=none" -or
            $stockDisplay -notmatch "$profile 已知樣本" -or $stockDisplay -notmatch '只處理 5G SA') { throw 'B policy display' }
        $noSim = Show-TwPolicyReport -Files $original -Action Check -SimState 'ABSENT,ABSENT' *>&1 | Out-String
        if ($noSim -notmatch '插入卡槽 1' -or $noSim -match '只處理 5G SA') { throw 'No SIM hint' }
        $changedDisplay = Show-TwPolicyReport -Files (Get-TwPlan $original Apply Both).After -Action Check -Offline *>&1 | Out-String
        if ($changedDisplay -notmatch '已允許 SA（B 類，跨區共用）' -or $changedDisplay -notmatch '已關閉（false）' -or
            $changedDisplay -match '受限|已註冊|下一步') { throw 'Changed B policy display' }
    }
    Assert-BBlocked @{$carrier=$before}
    if (!$profile) {
        Assert-BBlocked $original
        'PASS B preview only, incomplete or unverified file set rejected.'
        return
    }

    $plan = Get-TwPlan $original Apply SA
    $after = $plan.After[$carrier]
    $diff = @(for ($i=0; $i -lt $before.Length; $i++) { if ($before[$i] -ne $after[$i]) { $i } })
    if ($after.Length -ne $before.Length -or $diff.Count -ne 12 -or $plan.Changes.Count -ne 1 -or
        $plan.Changes[0].File -cne $carrier -or $plan.Changes[0].List -cne 'rf_bands_no_SA_roam' -or
        $plan.Changes[0].Width -ne 13 -or $plan.Changes[0].Offset -ne $diff[0]) { throw 'B patch size or target' }
    $doc = Get-TwXml $before
    $doc.SelectSingleNode('/policy/initial/rf_band_list[@name="rf_bands_no_SA_roam"]/nr5g_sa_bands').SetAttribute('base','hardware')
    if ($doc.OuterXml -cne (Get-TwXml $after).OuterXml) { throw 'Changed unrelated XML' }
    $check = $plan.After.Clone()
    $check[$carrier] = $before
    Assert-TwEqual $original $check -AllowMissing
    $updated = Get-TwPolicyRoute $plan.After
    if ($updated.Kind -cne 'B' -or !$updated.KnownSample -or $updated.SaBase -cne 'hardware' -or
        (Get-TwPlan $plan.After Apply SA).Changes.Count -or (Get-TwPlan $original Restore SA).Changes.Count -or
        @(Get-TwBPreview $plan.After | Where-Object Changed).Count) { throw 'B idempotence or preview' }
    Assert-TwEqual $original (Get-TwPlan $plan.After Restore SA).After -AllowMissing

    # 不從主程式取預期位置或雜湊。即使共用 SA 檔案，載入檔仍須依各韌體獨立核對。
    $offset,$stockHash,$trialHash = switch -CaseSensitive ($profile) {
        'S21FE' { 782,'BE7B72AF733F9CA6227C3A1A60E9BF4CF7BD8703F7C2E99CC546C5F7F207E959','CFF91C72823F6857F95089856811D2F34B06D71A4B46635B4ACAC9C452F00282' }
        'S23FE' { 767,'86E6813F5DA52D13E854F3128676D65DBC3263D671E68C504DD70A7E6ED1E981','D21FB1A271F04663E7B6B6F324AB4910B2A5FFF70056C3C0998BDF9C30C57CF3' }
        'Flip3' { 784,'3CEE5EC640B6BC82DC75BCCE2A7F9DD30457866097ED331C62FA1AE1205A460D','EE3FEA631BAD09E142C045495D98B122AD586DE834E2503A731D7381901F101A' }
        'A52' { 442,'3D37572A86083AA2D4835B465048BAEDACFE4967463061D79058D0C905A2CD21','E84BB49717E41931BF9541A482A867B5E9DF21EE47C7C16BC9FB672F1A94535F' }
        default { throw "Unknown B fixture $profile" }
    }
    $loader = 'policies.xml'
    $stockLoader = $original[$loader]
    if ((Get-TwHash $stockLoader) -cne $stockHash -or
        [Text.Encoding]::ASCII.GetString($stockLoader,$offset,8) -cne 'true" />' -or
        (Get-TwRefreshSummary $original) -cne 'true') { throw "$profile stock loader" }
    $patchedLoader = $stockLoader.Clone()
    [Text.Encoding]::ASCII.GetBytes('false"/>').CopyTo($patchedLoader,$offset)
    if ((Get-TwHash $patchedLoader) -cne $trialHash) { throw "$profile expected loader hash" }
    $refreshOnly = $original.Clone()
    $refreshOnly[$loader] = $patchedLoader
    $both = $plan.After.Clone()
    $both[$loader] = $patchedLoader
    $state = @(Get-TwStates $both | Where-Object File -ceq $loader)
    if ($state.Count -ne 1 -or $state[0].State -cne 'Trial' -or $state[0].Value -cne 'false' -or
        (Get-TwRefreshSummary $both) -cne 'false') { throw "$profile loader not recognized" }

    # 四種起始狀態各自測試三種範圍的套用、還原及重複執行，含只完成一項時的恢復。
    foreach ($source in @($original,$plan.After,$refreshOnly,$both)) {
        if ((Get-TwProfileName $source) -cne $profile) { throw "$profile profile lost" }
        foreach ($verb in 'Apply','Restore') {
            $goal = if ($verb -eq 'Apply') { $both } else { $original }
            foreach ($scope in 'SA','Refresh','Both') {
                $expected = $source.Clone()
                if ($scope -ne 'Refresh') { $expected[$carrier] = $goal[$carrier] }
                if ($scope -ne 'SA') { $expected[$loader] = $goal[$loader] }
                $order = @($carrier,$loader)
                if ($verb -eq 'Restore') { [array]::Reverse($order) }
                $changed = @($order | Where-Object { (Get-TwHash $source[$_]) -cne (Get-TwHash $expected[$_]) })
                $step = Get-TwPlan $source $verb $scope
                Assert-TwEqual $expected $step.After -AllowMissing
                if ($scope -eq 'Both') {
                    Assert-TwEqual $expected (Get-TwPlan $source $verb).After -AllowMissing
                }
                $actual = @($step.Changes | ForEach-Object { $_.File })
                if (($actual -join ',') -cne ($changed -join ',') -or
                    (Get-TwPlan $step.After $verb $scope).Changes.Count) {
                    throw "$profile $verb $scope order or idempotence"
                }
                foreach ($change in $step.Changes) {
                    if ($change.File -ceq $loader -and ($change.Offset -ne $offset -or $change.Width -ne 8 -or
                        $change.Attribute -cne 'refresh_on_sim_change')) { throw "$profile refresh range" }
                }
            }
        }
    }

    foreach ($name in $TwTargets) {
        $bad = $original.Clone()
        if ($bad.ContainsKey($name)) {
            $bad.Remove($name)
            Assert-BBlocked $bad
            $bad[$name] = $original[$name].Clone()
            $bad[$name][0] = 0
        } else { $bad[$name] = [Text.Encoding]::UTF8.GetBytes('<policy/>') }
        Assert-BBlocked $bad
    }
    $pair = Read-TwFolder $BDirectory -PairOnly
    if ($pair.Count -ne 2 -or (Get-TwProfileName $pair) -cne $profile) { throw 'Target pair not recognized' }
    foreach ($leaf in $TwFiles) {
        if ($leaf -cin $TwTargets) { continue }
        $custom = $pair.Clone()
        $custom[$leaf] = [Text.Encoding]::UTF8.GetBytes('<additional/>')
        $result = (Get-TwPlan $custom Apply).After
        if ((Get-TwHash $result[$leaf]) -cne (Get-TwHash $custom[$leaf])) { throw 'Unrelated file changed' }
        foreach ($f in $TwTargets) {
            if ((Get-TwHash $result[$f]) -cne (Get-TwHash $both[$f])) { throw 'Auxiliary file affected plan' }
        }
    }
    $root = Join-Path (Split-Path $PSScriptRoot -Parent) ('work/tests/' + [guid]::NewGuid().ToString('N'))
    & $entry -InputDirectory $BDirectory -Action Apply -WhatIf -BackupRoot $root *> $null
    if (Test-Path -LiteralPath $root) { throw 'WhatIf created files' }

    function Assert-BCommand($Source,$Verb,$Expected,[string]$Scope) {
        $dest = Join-Path $root ([guid]::NewGuid().ToString('N'))
        $options = @{ InputDirectory=$Source; Action=$Verb; BackupRoot=$dest }
        if ($Scope) { $options.Scope = $Scope }
        $sourceFiles = Read-TwFolder $Source -AllowMissing
        $messages = (& $entry @options *>&1 | Out-String)
        $saChanged = (Get-TwHash $sourceFiles[$carrier]) -cne (Get-TwHash $Expected[$carrier])
        $refreshChanged = (Get-TwHash $sourceFiles[$loader]) -cne (Get-TwHash $Expected[$loader])
        if (($messages -match 'B 類調整') -ne $saChanged -or ($messages -match 'refresh_on_sim_change') -ne $refreshChanged -or
            $messages -match '保留換卡刷新') { throw "$profile CLI $Verb $Scope warnings" }
        $runs = @(Get-ChildItem -LiteralPath $dest -Directory)
        if ($runs.Count -ne 1) { throw "$profile CLI $Verb $Scope output" }
        Assert-TwEqual $sourceFiles (Read-TwFolder (Join-Path $runs[0].FullName 'before') -AllowMissing) -AllowMissing
        $resultPath = Join-Path $runs[0].FullName 'after'
        Assert-TwEqual $Expected (Read-TwFolder $resultPath -AllowMissing) -AllowMissing
        return $resultPath
    }
    # 未指定範圍時套用與還原兩項。已完成其中一項時，只補上剩餘項目。
    $bothPath = Assert-BCommand $BDirectory Apply $both
    $null = Assert-BCommand $bothPath Restore $original
    $noop = Join-Path $root 'noop'
    & $entry -InputDirectory $bothPath -Action Apply -BackupRoot $noop *> $null
    & $entry -InputDirectory $BDirectory -Action Restore -BackupRoot $noop *> $null
    if (Test-Path -LiteralPath $noop) { throw "$profile repeated command created files" }
    $saPath = Assert-BCommand $BDirectory Apply $plan.After SA
    $refreshPath = Assert-BCommand $BDirectory Apply $refreshOnly Refresh
    $null = Assert-BCommand $refreshPath Restore $original Refresh
    $null = Assert-BCommand $bothPath Restore $refreshOnly SA
    $null = Assert-BCommand $bothPath Restore $plan.After Refresh
    foreach ($path in $saPath,$refreshPath) {
        $null = Assert-BCommand $path Apply $both
        $null = Assert-BCommand $path Restore $original
    }
    $explicitPath = Assert-BCommand $BDirectory Apply $both Both
    $null = Assert-BCommand $explicitPath Restore $original Both
    Assert-TwEqual $original (Read-TwFolder $BDirectory -AllowMissing) -AllowMissing
    "PASS B $profile preview, 24 transitions, SA/Refresh/Both, default Both, full restore and mismatched files refused."
}
