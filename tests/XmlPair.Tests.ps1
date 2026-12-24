#requires -Version 7.4
# 合成兩檔，無需手機、序列埠或實機備份。
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../src/Policy.ps1')

function New-XmlPair([string]$Carrier,[string]$Loader) {
    @{
        'carrier_policy.xml' = [Text.Encoding]::UTF8.GetBytes($Carrier)
        'policies.xml' = [Text.Encoding]::UTF8.GetBytes($Loader)
    }
}

function Assert-Pair($Expected,$Actual,[string]$Label) {
    if ($Actual.Count -ne 2) { throw "$Label expected only two files" }
    foreach ($file in 'carrier_policy.xml','policies.xml') {
        if (![Linq.Enumerable]::SequenceEqual[byte]($Expected[$file],$Actual[$file])) {
            throw "$Label unexpected bytes in $file"
        }
    }
}

function Assert-PairRejected([string]$Label,[scriptblock]$Operation) {
    try { $null = & $Operation }
    catch {
        if ($_.Exception -is [Management.Automation.ParameterBindingException]) { throw }
        return
    }
    throw "Unexpected acceptance of $Label"
}

# BOM、CRLF、中文及同名註解都在目標前。以預期的 UTF-8 全檔比對，包含未選中的清單與載入項。
$crlf = [string][char]13 + [char]10
$prefix = [string][char]0xFEFF + '<?xml version="1.0" encoding="UTF-8"?>' + $crlf
$load = '<policy file="/policyman/carrier_policy.xml" execute_for="subs" load_for="subs" refresh_on_sim_change="true" />'
$other = $load.Replace('carrier_policy.xml','post.xml')
$loaderHead = $prefix + "<policy_list><!-- 測試 $load -->$crlf  $other$crlf  "
$loader = $loaderHead + $load + '</policy_list>'
$disabled = $loaderHead + $load.Replace('true" />','false"/>') + '</policy_list>'

$sa = '<nr5g_sa_bands base="none" />'
$nsa = '<nr5g_nsa_bands base="hardware" />'
$off = "$sa$crlf      $nsa"
$on = '<nr5g_sa_bands base="hardware" />' + "$crlf  $nsa"
$local = '<rf_band_list name="rf_bands_tw_no_SA">' + $off + '</rf_band_list>'
$shared = '<rf_band_list name="rf_bands_no_SA_roam">' + $off + '</rf_band_list>'
$mcc = '<mcc_list name="tw_mccs">466</mcc_list>'
$head = $prefix + "<policy><!-- 測試 $local $shared -->$crlf<initial>$mcc"
$rat = '<rat_capability base="hardware" />'
$tw = '<case><location_mcc_in list="tw_mccs"/><then><rf_bands list="rf_bands_tw_no_SA"/>' + $rat + '</then></case>'
$fallback = '<case><true/><then><rf_bands list="rf_bands_no_SA_roam"/>' + $rat + '</then></case>'
$tail = "$fallback</select></policy>"

foreach ($kind in 'A','B') {
    $select = '</initial><select>'
    if ($kind -eq 'A') { $select += $tw }
    $carrier = "$head$local$shared$select$tail"
    $patched = if ($kind -eq 'A') { $head + $local.Replace($off,$on) + "$shared$select$tail" }
               else { "$head$local" + $shared.Replace($off,$on) + "$select$tail" }
    $stock = New-XmlPair $carrier $loader
    $saOnly = New-XmlPair $patched $loader
    $refreshOnly = New-XmlPair $carrier $disabled
    $both = New-XmlPair $patched $disabled
    if ($kind -eq 'B' -and @(Get-TwBPreview $stock).Count -ne 9) { throw 'Expected B preview' }
    $apply = Get-TwPlan $stock Apply Both
    if (!$apply.Structural -or $apply.Kind -cne $kind -or
        ($apply.Changes.File -join ',') -cne 'carrier_policy.xml,policies.xml') {
        throw "$kind structural classification or apply order"
    }
    Assert-Pair $both $apply.After "$kind Apply"
    Assert-Pair (New-XmlPair $carrier $loader) $stock "$kind source unchanged"
    $undo = Get-TwPlan $apply.After Restore Both -OriginalFiles $stock
    if (($undo.Changes.File -join ',') -cne 'policies.xml,carrier_policy.xml') { throw "$kind restore order" }
    Assert-Pair $stock $undo.After "$kind Restore"
    if ((Get-TwPlan $both Apply Both).Changes.Count) { throw "$kind repeated write" }

    foreach ($scope in 'SA','Refresh') {
        $one = if ($scope -eq 'SA') { $saOnly } else { $refreshOnly }
        $otherOnly = if ($scope -eq 'SA') { $refreshOnly } else { $saOnly }
        Assert-Pair $one (Get-TwPlan $stock Apply $scope).After "$kind Apply $scope"
        Assert-Pair $otherOnly (Get-TwPlan $both Restore $scope -OriginalFiles $stock).After "$kind Restore $scope"
        Assert-Pair $stock (Get-TwPlan $one Restore Both -OriginalFiles $stock).After "$kind partial restore"
        $resume = Get-TwPlan $one Apply Both
        if ($resume.Changes.Count -ne 1) { throw "$kind rewrote an enabled setting" }
        Assert-Pair $both $resume.After "$kind resume"
        # 若原始備份已有一項啟用，還原後必須保留該項。
        Assert-Pair $one (Get-TwPlan $both Restore Both -OriginalFiles $one).After "$kind preserve factory setting"
    }
    Assert-PairRejected 'no backup' { Get-TwPlan $both Restore Both }
    # 所有來源與目標的排列，包括兩項方向相反、已符合與只選其中一項。
    foreach ($current in $stock,$saOnly,$refreshOnly,$both) {
        foreach ($snapshot in $stock,$saOnly,$refreshOnly,$both) {
            foreach ($scope in 'SA','Refresh','Both') {
                $expected = $current.Clone()
                if ($scope -ne 'Refresh') { $expected['carrier_policy.xml'] = $snapshot['carrier_policy.xml'] }
                if ($scope -ne 'SA') { $expected['policies.xml'] = $snapshot['policies.xml'] }
                $plan = Get-TwPlan $current RestoreBackup $scope -OriginalFiles $snapshot
                Assert-Pair $expected $plan.After "$kind snapshot $scope"
                if ($plan.BackupHashes.Count -ne 2 -or !$plan.Structural) { throw 'Invalid preview source' }
            }
        }
    }
    foreach ($file in $stock.Keys) {
        $partial = $stock.Clone()
        $partial.Remove($file)
        Assert-PairRejected "missing $file" { Get-TwPlan $partial Apply Both }
        Assert-PairRejected "backup missing $file" { Get-TwPlan $both Restore Both -OriginalFiles $partial }
        $wrong = $stock.Clone()
        $text = [Text.Encoding]::UTF8.GetString($stock[$file]).Replace('測試','不同')
        $wrong[$file] = [Text.Encoding]::UTF8.GetBytes($text)
        Assert-PairRejected "different original $file" { Get-TwPlan $both Restore Both -OriginalFiles $wrong }
        $otherScope = if ($file -eq 'policies.xml') { 'SA' } else { 'Refresh' }
        Assert-PairRejected "unselected file drift $file" { Get-TwPlan $both RestoreBackup $otherScope -OriginalFiles $wrong }
        Assert-PairRejected "different target $file" { Get-TwPlan $stock RestoreBackup Both -OriginalFiles $wrong }
    }
}

$a = "$head$local$shared</initial><select>$tw$tail"
foreach ($bad in @(
    $a.Replace($mcc,"$mcc$mcc"), $a.Replace($local,"$local$local"), $a.Replace($sa,"$sa$sa"),
    $a.Replace('location_mcc_in','unknown_condition'), $a.Replace('>466<','>466 454<'),
    $a.Replace($sa,'<nr5g_sa_bands base="none"><include>77</include></nr5g_sa_bands>'),
    $a.Replace($tw,$tw.Replace('list="rf_bands_tw_no_SA"','base="hardware"')),
    $a.Replace('<policy>','<!DOCTYPE policy><policy>'), '<policy>'
)) {
    Assert-PairRejected 'invalid, ambiguous or unrestricted carrier' { Get-TwPlan (New-XmlPair $bad $loader) Apply Both }
}
foreach ($bad in @(
    $loader.Replace($load,"$load$load"), $loader.Replace($load,''), $loader.Replace('load_for="subs"','load_for="device"'),
    $loader.Replace('true','unknown'), $loader.Replace('<policy_list>','<!DOCTYPE policy_list><policy_list>'), '<policy_list>'
)) {
    Assert-PairRejected 'invalid or ambiguous loader' { Get-TwPlan (New-XmlPair $a $bad) Apply SA }
}
'PASS structural XML pairs A/B, exact UTF-8 bytes, partial states, backup-bound restore and invalid inputs.'
