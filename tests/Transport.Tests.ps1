#requires -Version 7.4
param(
    [string]$OriginalDirectory = (Join-Path $PSScriptRoot '../outputs/s23u-round2-sim-reinsert-20261218/original'),
    [string]$TrialDirectory = (Join-Path $PSScriptRoot '../outputs/s23u-round2-sim-reinsert-20261218/after-insert-2'),
    [string[]]$BDirectory = @()
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$original = (Resolve-Path -LiteralPath $OriginalDirectory).Path
$trial = (Resolve-Path -LiteralPath $TrialDirectory).Path
. (Join-Path $PSScriptRoot '../src/Policy.ps1')
$stockA = Read-TwFolder $original
$newA = (Get-TwPlan $stockA Apply Both).After
$legacyA = Read-TwFolder $trial
Assert-TwEqual $stockA (Get-TwPlan $legacyA Restore Both).After
if (![Linq.Enumerable]::SequenceEqual[byte]($legacyA['policies.xml'],$newA['policies.xml'])) {
    throw 'Unexpected change to the A refresh patch'
}

# 測試只在記憶體替換序列埠，連編譯時都不引用 System.IO.Ports。
$source = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../src/SamsungPolicyPort.cs') -Raw
$edits = [ordered]@{
    'namespace TwSa' = 'namespace TwSaOffline'
    'using System.IO.Ports;' = ''
    'private readonly SerialPort port;' = 'private readonly Fixture port;'
    'new SerialPort(portName,' = 'new Fixture(portName,'
}
foreach ($old in $edits.Keys) {
    if ([regex]::Matches($source, [regex]::Escape($old)).Count -ne 1) { throw "Transport changed near $old" }
    $source = $source.Replace($old, $edits[$old])
}
if ($source -match 'SerialPort|System\.IO\.Ports' -or ('TwSaOffline.PolicyPort' -as [type])) {
    throw 'Cannot guarantee an isolated test. Check the source and run in a fresh pwsh process.'
}
$xml = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../src/PolicyXml.cs') -Raw
$source += [Environment]::NewLine + $xml.Replace('namespace TwSa','namespace TwSaOffline') + [Environment]::NewLine
$source += @'
namespace TwSaOffline
{
    enum Parity { None }
    enum StopBits { One }
    enum Handshake { None }
    public sealed class Fixture : IDisposable
    {
        public static readonly Dictionary<string, byte[]> Files = new Dictionary<string, byte[]>();
        public static string Fault;
        public static int Writes, Opens, Closes, Live;
        public static int CarrierOffset = 3015, CarrierWidth = 13, LoaderOffset = 767;
        private readonly Queue<byte> stream = new Queue<byte>();
        private string file;
        private int flags;
        internal Handshake Handshake;
        public bool DtrEnable, RtsEnable;
        public int ReadTimeout, WriteTimeout;
        internal Fixture(string id, int baud, Parity p, int bits, StopBits sb)
        {
            if (id != "offline") throw new Exception("Only an offline fixture is allowed.");
        }
        public void Open() { Live++; }
        public void Dispose() { Live--; }
        public int ReadByte() => stream.Dequeue();
        private static int Get(byte[] b, int i) => BitConverter.ToInt32(b, i);
        private static void Put(byte[] b, int i, int v) => BitConverter.GetBytes(v).CopyTo(b, i);
        private static string Name(byte[] b, int i)
        {
            string path = Encoding.ASCII.GetString(b, i, b.Length - i - 1);
            if (!path.StartsWith("/policyman/") || b[b.Length-1] != 0) throw new Exception("Unexpected path");
            return path.Substring("/policyman/".Length);
        }

        public void Write(byte[] frame, int first, int size)
        {
            var data = new List<byte>();
            for (int i = first; i < first + size - 1; i++)
                data.Add(frame[i] == 0x7d ? (byte)(frame[++i] ^ 0x20) : frame[i]);
            int length = data.Count - 2;
            byte[] b = data.GetRange(0, length).ToArray();
            if (frame[first+size-1] != 0x7e || PolicyPort.Crc(b) != (data[length] | (data[length+1] << 8)) ||
                b[0] != 0x4b || b[1] != 19 || b[3] != 0) throw new Exception("Unexpected frame");
            const int fd = 126; // Force escaped octets in both directions.
            byte[] r;
            switch (b[2])
            {
                case 0: // HELLO
                    r = new byte[44]; Put(r, 28, Fault == "hello" ? 2 : 1); break;
                case 19: // STATFS
                    r = new byte[48]; Put(r, 20, 512); Put(r, 24, 5118);
                    Put(r, 28, Fault == "space" ? 1 : 2100); Put(r, 32, 2100); break;
                case 15: case 16: // STAT / LSTAT
                    r = new byte[b[2] == 15 ? 32 : 24];
                    if (b[2] == 16 && Fault == "refused")
                    {
                        foreach (byte v in PolicyPort.Frame(new byte[]{0x47,0x4b,19,16,0})) stream.Enqueue(v);
                        return;
                    }
                    if (Fault == "truncated") { r = new byte[8]; Put(r,4,2); break; }
                    if (Fault == "denied") { Put(r,4,13); break; }
                    if (!Files.ContainsKey(Name(b,4)) || (Fault == "missingStat" && b[2] == 15) ||
                        (Fault == "missingAfterRead" && file != null))
                    {
                        Put(r,4,2); break;
                    }
                    Put(r, 8, Fault == "symlink" ? 0xa1ff : 0x81ff);
                    if (b[2] == 15) { Put(r, 12, Fault == "large" ? 131073 : Files[Name(b,4)].Length); Put(r,16,1); }
                    break;
                case 2: // OPEN
                    flags = Get(b, 4);
                    if (file != null || (flags != 0 && flags != 2) || Get(b,8) != 0) throw new Exception("Bad open");
                    if (Fault == "missingOpen") { r = new byte[12]; Put(r,8,2); break; }
                    file = Name(b,12); Opens++; r = new byte[12]; Put(r,4,fd); break;
                case 3: // CLOSE
                    if (file == null || Get(b,4) != fd) throw new Exception("Bad close");
                    Closes++; file = null; r = new byte[8]; break;
                case 4: // READ
                    int count = Get(b,8), offset = Get(b,12);
                    if (count < 1 || count > 1024 || Get(b,4) != fd) throw new Exception("Bad read");
                    r = new byte[20 + count]; Put(r,4,Fault == "descriptor" ? fd+1 : fd);
                    Put(r,8,offset); Put(r,12,count); Array.Copy(Files[file],offset,r,20,count);
                    if (Fault == "shortRead") Array.Resize(ref r, r.Length - 1);
                    if (Fault == "changed" && flags == 2) r[20] ^= 1;
                    break;
                case 5: // WRITE
                    Writes++;
                    int n = b.Length - 12, pos = Get(b,8);
                    if (flags != 2 || Get(b,4) != fd ||
                        !(file == "carrier_policy.xml" && pos == CarrierOffset && n == CarrierWidth ||
                          file == "policies.xml" && pos == LoaderOffset && n == 8)) throw new Exception("Unexpected write");
                    if (Fault == "short") n--;
                    if (Fault != "stale") Array.Copy(b,12,Files[file],pos,n);
                    r = new byte[20]; Put(r,4,fd); Put(r,8,Fault == "wrongOffset" ? pos + 1 : pos); Put(r,12,n); break;
                default: throw new Exception("Unexpected operation");
            }
            Array.Copy(b,r,4);
            // A corrupted response and an unrelated indication must both be ignored.
            byte[] bad = PolicyPort.Frame(r); bad[4] ^= 1;
            foreach (byte v in bad) stream.Enqueue(v);
            foreach (byte v in PolicyPort.Frame(new byte[]{0x4b,62,b[2],0,0,0,0,0})) stream.Enqueue(v);
            foreach (byte v in PolicyPort.Frame(r)) stream.Enqueue(v);
        }
    }
}
'@
Add-Type -TypeDefinition $source -ReferencedAssemblies System.Collections,System.Runtime,System.Diagnostics.Process,System.Security.Cryptography,System.Threading,System.Xml.ReaderWriter,System.Xml.XDocument,System.Linq,System.Text.Encoding.Extensions,System.Memory

function Assert-TransportFailure([scriptblock]$Run, [string]$Message, [int]$Writes = 0) {
    $prior = [TwSaOffline.Fixture]::Writes
    try { & $Run }
    catch {
        if ($_.Exception.GetBaseException().Message -notlike "*$Message*") { throw }
        if ([TwSaOffline.Fixture]::Writes - $prior -ne $Writes) { throw "Unexpected write count for $Message" }
        return
    }
    throw "Expected rejection for $Message"
}

$files = [TwSaOffline.Fixture]::Files
$names = 'carrier_policy.xml','policies.xml','pre.xml','disable_sa_ndds.xml','generic_band_restrictions.xml','lte_feature_restrictions.xml'
foreach ($name in $names) { $files[$name] = $stockA[$name].Clone() }
$ro = [TwSaOffline.PolicyPort]::new('offline',$false)
try {
    foreach ($name in $names) {
        if (![Linq.Enumerable]::SequenceEqual[byte]($files[$name],$ro.Read($name))) { throw "Read failed $name" }
        if (![Linq.Enumerable]::SequenceEqual[byte]($files[$name],$ro.ReadOptional($name))) { throw "Optional read failed $name" }
    }
    Assert-TransportFailure { $ro.Replace('policies.xml',@(),@()) } 'read-only'
    Assert-TransportFailure { $ro.Read('../policies.xml') } 'Unknown policy'
    Assert-TransportFailure { $ro.ReadOptional('../policies.xml') } 'Unknown policy'

    # Missing policies are normal for some SIM/firmware combinations. Empty files are not.
    $saved = $files['pre.xml']
    $opens = [TwSaOffline.Fixture]::Opens
    $null = $files.Remove('pre.xml')
    try {
        if ($null -ne $ro.ReadOptional('pre.xml')) { throw 'Expected a null response for ENOENT' }
        Assert-TransportFailure { $ro.Read('pre.xml') } 'errno=2'
        $files['pre.xml'] = [byte[]]@()
        Assert-TransportFailure { $ro.ReadOptional('pre.xml') } 'policy size'
        if ([TwSaOffline.Fixture]::Opens -ne $opens) { throw 'Missing/empty file was opened' }
    } finally { $files['pre.xml'] = $saved }

    # Once the first LSTAT succeeds, a later ENOENT must stop the backup.
    $readFaults = @{
        refused='Device rejected'; denied='errno=13'; truncated='LSTAT response length'
        missingStat='policy metadata'; missingOpen='open failed'; missingAfterRead='errno=2'
        shortRead='mismatched EFS read'; symlink='regular policy'; large='policy size'
    }
    foreach ($fault in $readFaults.Keys) {
        [TwSaOffline.Fixture]::Fault = $fault
        Assert-TransportFailure { $ro.ReadOptional('pre.xml') } $readFaults[$fault]
    }
    [TwSaOffline.Fixture]::Fault = ''
} finally { $ro.Dispose() }

if ([TwSaOffline.Fixture]::Writes -ne 0) { throw 'Read-only check issued a write' }
foreach ($name in $names[0..1]) {
    $before = $files[$name].Clone()
    $after = $newA[$name]
    $port = [TwSaOffline.PolicyPort]::new('offline',$true)
    try {
        Assert-TransportFailure { $port.ReadOptional($name) } 'read-only connection'
        $null = $files.Remove($name)
        try { Assert-TransportFailure { $port.Replace($name,$before,$after) } 'errno=2' }
        finally { $files[$name] = $before.Clone() }
        $changed = $after.Clone()
        $changed[0] = $changed[0] -bxor 1
        Assert-TransportFailure { $port.Replace($name,$before,$changed) } 'digest pair'
        $port.Replace($name,$before,$after)
        $port.Replace($name,$after,$before)
        if (![Linq.Enumerable]::SequenceEqual[byte]($before,$files[$name])) { throw "Restore failed $name" }
    } finally { $port.Dispose() }
}
if ([TwSaOffline.Fixture]::Writes -ne 4) { throw 'Unexpected successful write count' }

# 舊版只接受還原，不允許把原廠檔寫成舊版或在兩種修改版間直接轉換。
$name = 'carrier_policy.xml'
$port = [TwSaOffline.PolicyPort]::new('offline',$true)
try {
    Assert-TransportFailure { $port.Replace($name,$stockA[$name],$legacyA[$name]) } 'digest pair'
    $files[$name] = $legacyA[$name].Clone()
    Assert-TransportFailure { $port.Replace($name,$legacyA[$name],$newA[$name]) } 'digest pair'
    [TwSaOffline.Fixture]::CarrierOffset = 2988
    [TwSaOffline.Fixture]::CarrierWidth = 35
    $port.Replace($name,$legacyA[$name],$stockA[$name])
    if ([TwSaOffline.Fixture]::Writes -ne 5 -or
        ![Linq.Enumerable]::SequenceEqual[byte]($stockA[$name],$files[$name])) { throw 'Legacy restore failed' }
} finally {
    [TwSaOffline.Fixture]::CarrierOffset = 3015
    [TwSaOffline.Fixture]::CarrierWidth = 13
    $port.Dispose()
}

# 只有指定路徑的完整 LSTAT ENOENT 回應可以證明缺檔。
$port = [TwSaOffline.PolicyPort]::new('offline',$true)
try {
    $opens = [TwSaOffline.Fixture]::Opens
    foreach ($leaf in 'pre.xml','disable_sa_ndds.xml','carrier_policy.xml','policies.xml','generic_band_restrictions.xml','lte_feature_restrictions.xml') {
        $saved = $files[$leaf]
        $null = $files.Remove($leaf)
        try {
            if ($leaf -notin 'pre.xml','disable_sa_ndds.xml') {
                Assert-TransportFailure { $port.AssertMissing($leaf) } ''
                continue
            }
            $port.AssertMissing($leaf)
            foreach ($fault in 'refused','denied','truncated') {
                [TwSaOffline.Fixture]::Fault = $fault
                Assert-TransportFailure { $port.AssertMissing($leaf) } ''
            }
        } finally {
            [TwSaOffline.Fixture]::Fault = ''
            $files[$leaf] = $saved
        }
        Assert-TransportFailure { $port.AssertMissing($leaf) } ''
    }
    if ([TwSaOffline.Fixture]::Opens -ne $opens -or [TwSaOffline.Fixture]::Writes -ne 5) {
        throw 'Unexpected open or write during absence checks'
    }
} finally { $port.Dispose() }

$faults = @{
    hello='negotiation'; space='free space'; symlink='regular policy'; large='policy size'
    descriptor='mismatched EFS read'; changed='read/write descriptor'; short='ambiguous write'; stale='Reopened policy'
}
$name = 'policies.xml'
$before = $files[$name].Clone()
$after = $newA[$name]
foreach ($fault in $faults.Keys) {
    [TwSaOffline.Fixture]::Fault = $fault
    $files[$name] = $before.Clone()
    Assert-TransportFailure {
        $port = [TwSaOffline.PolicyPort]::new('offline',$true)
        try { $port.Replace($name,$before,$after) } finally { $port.Dispose() }
    } $faults[$fault] ([int]($fault -in 'short','stale'))
}
[TwSaOffline.Fixture]::Fault = ''

# S21 FE 與 A52 共用 SA 檔，刷新位置與結果則依各組原廠樣本獨立核對。
function Test-BLoader($Port,[hashtable]$Stock,[hashtable]$SaOnly) {
    $loader = 'policies.xml'
    $before = $Stock[$loader]
    $profile = Get-TwProfileName $Stock
    $length,$offset,$digest = switch -CaseSensitive ($profile) {
        'S21FE' { 1776,782,'CFF91C72823F6857F95089856811D2F34B06D71A4B46635B4ACAC9C452F00282' }
        'S23FE' { 1887,767,'D21FB1A271F04663E7B6B6F324AB4910B2A5FFF70056C3C0998BDF9C30C57CF3' }
        'Flip3' { 1779,784,'EE3FEA631BAD09E142C045495D98B122AD586DE834E2503A731D7381901F101A' }
        'A52' { 1685,442,'E84BB49717E41931BF9541A482A867B5E9DF21EE47C7C16BC9FB672F1A94535F' }
        default { throw 'Unknown B loader fixture' }
    }
    if ($before.Length -ne $length) { throw "Unexpected $profile loader length" }
    $after = $before.Clone()
    [Text.Encoding]::ASCII.GetBytes('false"/>').CopyTo($after,$offset)
    if ((Get-TwHash $after) -cne $digest) { throw "Unexpected $profile loader fixture" }
    $files = [TwSaOffline.Fixture]::Files
    [TwSaOffline.Fixture]::LoaderOffset = $offset
    try {
        $wrongOffset = $before.Clone()
        [Text.Encoding]::ASCII.GetBytes('false"/>').CopyTo($wrongOffset,$offset + 1)
        $unrelated = $after.Clone()
        $unrelated[0] = $unrelated[0] -bxor 1
        Assert-TransportFailure { $Port.Replace($loader,$before,$wrongOffset) } 'digest pair'
        Assert-TransportFailure { $Port.Replace($loader,$before,$unrelated) } 'digest pair'
        Assert-TransportFailure { $Port.Replace('carrier_policy.xml',$before,$after) } 'digest pair'
        foreach ($scope in 'Refresh','Both') {
            $apply = Get-TwPlan $Stock Apply $scope
            $expected = if ($scope -eq 'Both') { $SaOnly.Clone() } else { $Stock.Clone() }
            $expected[$loader] = $after
            Assert-TwEqual $expected $apply.After -AllowMissing:($Stock.Count -lt $TwFiles.Count)
            $restore = Get-TwPlan $apply.After Restore $scope
            Assert-TwEqual $Stock $restore.After -AllowMissing:($Stock.Count -lt $TwFiles.Count)
            $applyOrder = if ($scope -eq 'Both') { 'carrier_policy.xml,policies.xml' } else { $loader }
            $restoreOrder = if ($scope -eq 'Both') { 'policies.xml,carrier_policy.xml' } else { $loader }
            if (($apply.Changes.File -join ',') -cne $applyOrder -or ($restore.Changes.File -join ',') -cne $restoreOrder) {
                throw "Unexpected $profile $scope order"
            }
            foreach ($plan in $apply,$restore) {
                $prior = [TwSaOffline.Fixture]::Writes
                foreach ($item in $plan.Changes) {
                    $leaf = $item.File
                    $Port.Replace($leaf,$files[$leaf],$plan.After[$leaf])
                }
                if ([TwSaOffline.Fixture]::Writes - $prior -ne $plan.Changes.Count) { throw "Incorrect $profile write count" }
                if ($files.Count -ne $Stock.Count) { throw "Unexpected $profile file count" }
                foreach ($leaf in $Stock.Keys) {
                    if (![Linq.Enumerable]::SequenceEqual[byte]($plan.After[$leaf],$files[$leaf])) {
                        throw "$profile $scope readback mismatch for $leaf"
                    }
                }
            }
        }
        # 回應錯報偏移時，資料可能已經寫入。必須停止且不得重試。
        [TwSaOffline.Fixture]::Fault = 'wrongOffset'
        Assert-TransportFailure { $Port.Replace($loader,$before,$after) } 'ambiguous write' 1
        if (![Linq.Enumerable]::SequenceEqual[byte]($after,$files[$loader])) { throw "Unexpected $profile data on ACK mismatch" }
    } finally {
        [TwSaOffline.Fixture]::Fault = ''
        [TwSaOffline.Fixture]::LoaderOffset = 767
        $files[$loader] = $before.Clone()
    }
}

# 用各原廠樣本的已知長度獨立核對傳輸偏移，不從修改計畫取得預期位置。
$name = 'carrier_policy.xml'
$refreshCount = 0
foreach ($directory in $BDirectory) {
    $stockB = Read-TwFolder $directory -AllowMissing
    $newB = (Get-TwPlan $stockB Apply SA).After
    $before = $stockB[$name]
    $after = $newB[$name]
    [TwSaOffline.Fixture]::CarrierOffset = switch ($before.Length) {
        3766 { 1457 }
        3727 { 1453 }
        3032 { 1300 }
        default { throw 'Unknown B fixture' }
    }
    $files.Clear()
    foreach ($leaf in $stockB.Keys) { $files[$leaf] = $stockB[$leaf].Clone() }
    $prior = [TwSaOffline.Fixture]::Writes
    $port = [TwSaOffline.PolicyPort]::new('offline',$true)
    try {
        foreach ($leaf in $names) {
            if (!$stockB.ContainsKey($leaf)) { $port.AssertMissing($leaf) }
        }
        $bad = $after.Clone()
        $bad[0] = $bad[0] -bxor 1
        Assert-TransportFailure { $port.Replace($name,$before,$bad) } 'digest pair'
        Assert-TransportFailure { $port.Replace('policies.xml',$before,$after) } 'digest pair'
        $port.Replace($name,$before,$after)
        if (![Linq.Enumerable]::SequenceEqual[byte]($after,$files[$name])) { throw 'B apply failed' }
        $port.Replace($name,$after,$before)
        if ([TwSaOffline.Fixture]::Writes - $prior -ne 2) { throw 'Expected one B apply and one B restore' }
        foreach ($leaf in $stockB.Keys) {
            if (![Linq.Enumerable]::SequenceEqual[byte]($stockB[$leaf],$files[$leaf])) { throw "B restore failed $leaf" }
        }
        Test-BLoader $port $stockB $newB
        $refreshCount++
    } finally { $port.Dispose() }
}
# 新組合增加一行註解，必須依 XML 位置重新求偏移，且只接受完整可反向重現的結果。
function Test-XmlTransport([hashtable]$Source,[int]$SAOffset,[int]$RefreshOffset) {
    $stock = @{}
    $suffix = [Text.Encoding]::UTF8.GetBytes("<!-- 版本 -->`n")
    foreach ($name in $TwTargets) {
        $raw = $Source[$name]
        $start = [Array]::IndexOf($raw,[byte]10) + 1
        $stock[$name] = [byte[]]($raw[0..($start-1)] + $suffix + $raw[$start..($raw.Length-1)])
    }
    $apply = Get-TwPlan $stock Apply Both
    if (!$apply.Structural -or $apply.Changes.Count -ne 2) { throw 'Expected a new XML combination' }
    $restore = Get-TwPlan $apply.After Restore Both -OriginalFiles $stock
    $files = [TwSaOffline.Fixture]::Files
    $files.Clear()
    foreach ($key in $stock.Keys) { $files[$key]=$stock[$key].Clone() }
    [TwSaOffline.Fixture]::CarrierOffset = $SAOffset + $suffix.Length
    [TwSaOffline.Fixture]::LoaderOffset = $RefreshOffset + $suffix.Length
    $port = [TwSaOffline.PolicyPort]::new('offline',$true)
    try {
        foreach ($key in $stock.Keys) {
            $bad = $apply.After[$key].Clone()
            $bad[$bad.Length-1] = $bad[$bad.Length-1] -bxor 1
            Assert-TransportFailure { $port.ReplaceXml($key,$stock[$key],$bad,$apply.Kind,$false) } 'Unexpected XML'
            Assert-TransportFailure { $port.ReplaceXml($key,$stock[$key],$apply.After[$key],'C',$false) } 'Invalid policy branch'
        }
        foreach ($plan in $apply,$restore) {
            foreach ($change in $plan.Changes) {
                $key = $change.File
                $port.ReplaceXml($key,$files[$key],$plan.After[$key],$apply.Kind,($plan -eq $restore))
            }
            foreach ($key in $stock.Keys) {
                if (![Linq.Enumerable]::SequenceEqual[byte]($plan.After[$key],$files[$key])) { throw 'XML round trip mismatch' }
            }
        }
    } finally {
        $port.Dispose()
        [TwSaOffline.Fixture]::LoaderOffset = 767
    }
}
Test-XmlTransport $stockA 3015 767
foreach ($directory in $BDirectory) {
    $sourcePair = Read-TwFolder $directory -PairOnly
    $saOffset = switch ($sourcePair['carrier_policy.xml'].Length) { 3766 {1457} 3727 {1453} 3032 {1300} }
    $loaderOffset = switch ($sourcePair['policies.xml'].Length) { 1776 {782} 1887 {767} 1779 {784} 1685 {442} }
    Test-XmlTransport $sourcePair $saOffset $loaderOffset
}
if ([TwSaOffline.Fixture]::Live -ne 0 -or [TwSaOffline.Fixture]::Opens -ne [TwSaOffline.Fixture]::Closes) {
    throw 'Mock connection or descriptor leaked'
}
"PASS offline transport: A apply/restore, legacy restore, $($BDirectory.Count) B round trips, $refreshCount B Refresh/Both fixtures, new XML pairs, strict absence checks, no retries or leaked handles."
