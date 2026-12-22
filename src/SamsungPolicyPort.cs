using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO.Ports;
using System.Security.Cryptography;
using System.Text;

namespace TwSa
{
    // Reads are limited to known policy paths. Writes require known digests or a byte-exact replay of the XML patch.
    public sealed class PolicyPort : IDisposable
    {
        // Increment when adding digest pairs that require a fresh host session.
        public const int PolicyRevision = 4;

        private enum Op : byte
        {
            Hello = 0, Open = 2, Close = 3, Read = 4, Write = 5, Stat = 15, Lstat = 16, StatFs = 19
        }

        private const string Carrier = "carrier_policy.xml";
        private const string Loader = "policies.xml";
        private const int MaxBytes = 128 * 1024;
        private readonly SerialPort port;
        private readonly bool enableWrites;
        private readonly object gate = new object();

        public PolicyPort(string portName, bool enableWrites)
        {
            if (!BitConverter.IsLittleEndian)
                throw new PlatformNotSupportedException("Little-endian host required.");
            this.enableWrites = enableWrites;
            port = new SerialPort(portName, 115200, Parity.None, 8, StopBits.One)
            {
                Handshake = Handshake.None, DtrEnable = false, RtsEnable = false,
                ReadTimeout = 200, WriteTimeout = 1000
            };
            try
            {
                port.Open();
                byte[] hello = Exchange(Op.Hello, N(1), N(4096), N(1), N(4096), N(1), N(4096),
                                        N(1), N(1), N(1), N(-1));
                Check(hello.Length == 44 && I(hello, 28) == 1, "Unexpected EFS negotiation.");
            }
            catch
            {
                port.Dispose();
                throw;
            }
        }

        public void Dispose()
        {
            lock (gate) port.Dispose();
        }

        public byte[] Read(string leaf)
        {
            byte[] path = PolicyPath(leaf);
            lock (gate) return ReadFile(path);
        }

        public byte[] ReadOptional(string leaf)
        {
            Check(!enableWrites, "Optional reads require a read-only connection.");
            byte[] path = PolicyPath(leaf);
            lock (gate) return ReadFile(path, allowMissing: true);
        }

        public void Replace(string leaf, byte[] expected, byte[] desired)
            => ReplaceCore(leaf, expected, desired, null, false);

        // An unknown revision can only use the same two XML edits in either direction.
        public void ReplaceXml(string leaf, byte[] expected, byte[] desired, string kind, bool restore)
        {
            Check(kind == "A" || kind == "B", "Invalid policy branch.");
            ReplaceCore(leaf, expected, desired, kind, restore);
        }

        private void ReplaceCore(string leaf, byte[] expected, byte[] desired, string kind, bool restore)
        {
            Check(enableWrites, "This connection is read-only.");
            Check(expected != null && desired != null && expected.Length <= MaxBytes &&
                  desired.Length == expected.Length, "Invalid image sizes.");
            byte[] path = PolicyPath(leaf);
            // Keep the validated bytes independent of mutable PowerShell arrays.
            byte[] before = (byte[])expected.Clone();
            byte[] after = (byte[])desired.Clone();
            int offset;
            byte[] slice;
            if (kind == null)
                slice = ValidateChange(leaf, before, after, out offset);
            else
            {
                int width;
                byte[] patched = PolicyXml.Apply(leaf, restore ? after : before, kind, out offset, out width);
                Check(Same(patched, restore ? before : after), "Unexpected XML patch or backup.");
                slice = new byte[width];
                Array.Copy(after, offset, slice, 0, width);
            }

            lock (gate)
            {
                CheckSpace();
                Check(Same(ReadFile(path), before), "Policy changed since the backup.");
                Check(Size(path, true) == before.Length, "Policy metadata changed.");
                int fd = Open(path, true);
                try
                {
                    Check(Same(ReadHandle(fd, path, before.Length, true), before),
                          "Policy changed on the read/write descriptor.");
                    // Exactly one write. A lost reply must never trigger a second write.
                    byte[] ack = Exchange(Op.Write, N(fd), N(offset), slice);
                    Check(ack.Length == 20 && I(ack, 4) == fd && I(ack, 8) == offset &&
                          I(ack, 12) == slice.Length && I(ack, 16) == 0,
                          "Incomplete or ambiguous write. Reconnect and check the full file.");
                }
                finally { Close(fd); }
                Check(Same(ReadFile(path), after), "Reopened policy differs from the expected result.");
            }
        }

        private static byte[] PolicyPath(string leaf)
        {
            switch (leaf)
            {
                case Carrier:
                case Loader:
                case "pre.xml":
                case "generic_band_restrictions.xml":
                case "disable_sa_ndds.xml":
                case "lte_feature_restrictions.xml":
                    return Encoding.ASCII.GetBytes("/policyman/" + leaf + "\0");
                default:
                    throw new ArgumentException("Unknown policy filename.", nameof(leaf));
            }
        }

        // A five-file profile requires an explicit ENOENT for its one absent path.
        public void AssertMissing(string leaf)
        {
            Check(enableWrites && (leaf == "pre.xml" || leaf == "disable_sa_ndds.xml"),
                  "Expected absence is not permitted for this policy.");
            lock (gate)
                Check(Size(PolicyPath(leaf), false, allowMissing: true) == 0, "Unexpected policy present.");
        }

        // Bind the direction, exact image pair and the only permitted byte range independently of the planner.
        private static byte[] ValidateChange(string leaf, byte[] before, byte[] after, out int offset)
        {
            string from = Convert.ToHexString(SHA256.HashData(before));
            string to = Convert.ToHexString(SHA256.HashData(after));
            string originalText, modifiedText;
            bool apply;
            if (leaf == Carrier)
            {
                const string legacy = "0A4E1BFC5A877B147A1A2529BB5CF807DB2751E40740F8D4D2C3A916CBBF41D8";
                (string stock, string trial, int position) = before.Length switch
                {
                    6741 => ("8C76A974291B1CE359850086D564986957CBD8DB8C5240806A746EB33358B2F8",
                             "47DE5683023A43B4B99B82BDA320B2C37F77CEA25303CEC10A7DF1D8BC841147", 3015),
                    3766 => ("B43D29B2C3F55C5BF6D1F220ADE1996AE851F3D1CDE1D93F26D50C9773CF34FE",
                             "01BD8AE35A9A61FE93B475312439E8CB3E622CBACBD07D0BB76A5F15E6FC8DAB", 1457),
                    3032 => ("9E58E70F54D1C85FE68093FA617F90934A5A2535EB318F54A5DB4D83101828DA",
                             "E6DF143061F538D1E82F93482FE5EC20DB00D00DDECB030E72E8C26E3AA3A6AA", 1300),
                    3727 => ("F035AF01B7CC67E62D3A6E86C765B14AD3AA8F7C31E5F2A90B40D4CF74753578",
                             "9595295E3D999AAE6FA7B0AA241CAB1FFCB775468ABBC948E45960BE1F4BF6F7", 1453),
                    _ => throw new InvalidOperationException("Unrecognized policy digest pair.")
                };
                apply = from == stock && to == trial;
                if (from == legacy && to == stock && before.Length == 6741)
                {
                    // Accept the previous S23 Taiwan-only image for restoration, never as a write target.
                    offset = 2988;
                    originalText = "      <nr5g_sa_bands base=\"none\" />";
                    modifiedText = "  <nr5g_sa_bands base=\"hardware\" />";
                }
                else
                {
                    Check(apply || (from == trial && to == stock), "Unrecognized policy digest pair.");
                    offset = position;
                    originalText = "none\" />\n    ";
                    modifiedText = "hardware\" />\n";
                }
            }
            else if (leaf == Loader)
            {
                (string stock, string trial, int position) = before.Length switch
                {
                    1886 => ("729BC5A0852FE11C97113B97826FE4221FDDB9C1FE1381EA78F2E82C640E1D39",
                             "F45507219BF3534D93B6E345F22BBA42CEF39AA1B93DE8DF816D047D8465DD83", 767),
                    1776 => ("BE7B72AF733F9CA6227C3A1A60E9BF4CF7BD8703F7C2E99CC546C5F7F207E959",
                             "CFF91C72823F6857F95089856811D2F34B06D71A4B46635B4ACAC9C452F00282", 782),
                    1887 => ("86E6813F5DA52D13E854F3128676D65DBC3263D671E68C504DD70A7E6ED1E981",
                             "D21FB1A271F04663E7B6B6F324AB4910B2A5FFF70056C3C0998BDF9C30C57CF3", 767),
                    1779 => ("3CEE5EC640B6BC82DC75BCCE2A7F9DD30457866097ED331C62FA1AE1205A460D",
                             "EE3FEA631BAD09E142C045495D98B122AD586DE834E2503A731D7381901F101A", 784),
                    1685 => ("3D37572A86083AA2D4835B465048BAEDACFE4967463061D79058D0C905A2CD21",
                             "E84BB49717E41931BF9541A482A867B5E9DF21EE47C7C16BC9FB672F1A94535F", 442),
                    _ => throw new InvalidOperationException("Unrecognized policy digest pair.")
                };
                apply = from == stock && to == trial;
                Check(apply || (from == trial && to == stock), "Unrecognized policy digest pair.");
                offset = position;
                originalText = "true\" />";
                modifiedText = "false\"/>";
            }
            else throw new ArgumentException("This policy cannot be edited.", nameof(leaf));
            string oldText = apply ? originalText : modifiedText;
            byte[] patch = Encoding.ASCII.GetBytes(apply ? modifiedText : originalText);
            Check(oldText.Length == patch.Length &&
                  Encoding.ASCII.GetString(before, offset, patch.Length) == oldText,
                  "Unexpected bytes at the approved offset.");
            byte[] candidate = (byte[])before.Clone();
            Array.Copy(patch, 0, candidate, offset, patch.Length);
            Check(Same(candidate, after), "Additional policy changes detected.");
            return patch;
        }

        private void CheckSpace()
        {
            byte[] r = Exchange(Op.StatFs, new byte[] { 47, 0 });
            Check(r.Length >= 36 && I(r, 4) == 0, "EFS storage statistics unavailable.");
            int block = I(r, 20), total = I(r, 24), available = I(r, 28), free = I(r, 32);
            Check(block >= 128 && block <= 1048576 && available >= 16 && available <= total &&
                  free >= 16 && free <= total && (long)block * Math.Min(available, free) >= 65536,
                  "Insufficient or inconsistent EFS free space.");
        }

        private int Size(byte[] path, bool editing, bool allowMissing = false)
        {
            // Only STAT includes size and link count. LSTAT rejects symlink paths.
            byte[] link = Exchange(Op.Lstat, path);
            Check(link.Length == 24, "Unexpected EFS LSTAT response length.");
            int error = I(link, 4);
            // Only an initial ENOENT is optional. A valid file always has positive size.
            if (allowMissing && error == 2) return 0;
            Check(error == 0, $"EFS LSTAT failed (errno={error}).");
            Check((I(link, 8) & 0xf000) == 0x8000, "Cannot verify a regular policy file.");
            byte[] st = Exchange(Op.Stat, path);
            Check(st.Length == 32 && I(st, 4) == 0 && I(st, 8) == I(link, 8) &&
                  I(st, 16) == 1 && (!editing || I(st, 8) == 0x81ff), "Unexpected policy metadata.");
            int size = I(st, 12);
            Check(size > 0 && size <= MaxBytes, "Invalid policy size.");
            return size;
        }

        private int Open(byte[] path, bool editing)
        {
            Check(!editing || enableWrites, "This connection is read-only.");
            // Only O_RDONLY and O_RDWR. Never create, truncate or append.
            byte[] r = Exchange(Op.Open, N(editing ? 2 : 0), N(0), path);
            Check(r.Length == 12 && I(r, 8) == 0 && I(r, 4) >= 0, "EFS open failed.");
            return I(r, 4);
        }

        private void Close(int fd)
        {
            byte[] r = Exchange(Op.Close, N(fd));
            Check(r.Length == 8 && I(r, 4) == 0, "EFS close unconfirmed.");
        }

        private byte[] ReadFile(byte[] path, bool allowMissing = false)
        {
            int size = Size(path, false, allowMissing);
            if (allowMissing && size == 0) return null;
            int fd = Open(path, false);
            try { return ReadHandle(fd, path, size, false); }
            finally { Close(fd); }
        }

        private byte[] ReadHandle(int fd, byte[] path, int size, bool editing)
        {
            var bytes = new byte[size];
            for (int offset = 0; offset < size;)
            {
                int count = Math.Min(1024, size - offset);
                byte[] r = Exchange(Op.Read, N(fd), N(count), N(offset));
                Check(r.Length == 20 + count && I(r, 4) == fd && I(r, 8) == offset &&
                      I(r, 12) == count && I(r, 16) == 0, "Short or mismatched EFS read.");
                Array.Copy(r, 20, bytes, offset, count);
                offset += count;
            }
            Check(Size(path, editing) == size, "Policy changed size during read.");
            return bytes;
        }

        private static byte[] N(int value) => BitConverter.GetBytes(value);
        private static int I(byte[] data, int index) => BitConverter.ToInt32(data, index);

        private static void Check(bool condition, string message)
        {
            if (!condition) throw new InvalidOperationException(message);
        }

        private static bool Same(byte[] a, byte[] b)
        {
            if (a.Length != b.Length) return false;
            for (int i = 0; i < a.Length; i++)
                if (a[i] != b[i]) return false;
            return true;
        }

        public static ushort Crc(byte[] data)
        {
            uint crc = 0xffff;
            foreach (byte b in data)
            {
                crc ^= b;
                for (int bit = 0; bit < 8; bit++)
                    crc = (crc & 1) != 0 ? (crc >> 1) ^ 0x8408 : crc >> 1;
            }
            return (ushort)(crc ^ 0xffff);
        }

        public static byte[] Frame(byte[] data)
        {
            var body = new List<byte>(data);
            ushort crc = Crc(data);
            body.Add((byte)crc);
            body.Add((byte)(crc >> 8));
            var frame = new List<byte>();
            foreach (byte b in body)
            {
                if (b == 0x7d || b == 0x7e)
                {
                    frame.Add(0x7d);
                    frame.Add((byte)(b ^ 0x20));
                }
                else frame.Add(b);
            }
            frame.Add(0x7e);
            return frame.ToArray();
        }

        private static bool IsRefusal(byte code)
        {
            return code == 0x13 || code == 0x14 || code == 0x15 || code == 0x18 ||
                   code == 0x42 || code == 0x47 || code == 0x96;
        }

        private byte[] Exchange(Op op, params byte[][] args)
        {
            var request = new List<byte> { 0x4b, 19, (byte)op, 0 };
            foreach (byte[] arg in args) request.AddRange(arg);
            byte[] frame = Frame(request.ToArray());
            port.Write(frame, 0, frame.Length);

            var timer = Stopwatch.StartNew();
            var buffer = new List<byte>();
            bool escaped = false, overflow = false;
            int received = 0;
            while (timer.ElapsedMilliseconds < 5000 && received < 1048576)
            {
                int raw;
                try { raw = port.ReadByte(); }
                catch (TimeoutException) { continue; }
                if (raw < 0) continue;
                received++;
                byte b = (byte)raw;
                if (b == 0x7e)
                {
                    if (buffer.Count >= 3 && !overflow && !escaped)
                    {
                        int len = buffer.Count - 2;
                        var reply = new byte[len];
                        buffer.CopyTo(0, reply, 0, len);
                        if (Crc(reply) == (buffer[len] | (buffer[len + 1] << 8)))
                        {
                            // Unrelated indications may share this stream.
                            bool refusal = IsRefusal(reply[0]);
                            int i = refusal ? 1 : 0;
                            if (len >= i + 4 && reply[i] == 0x4b && reply[i + 1] == 19 &&
                                reply[i + 2] == (byte)op && reply[i + 3] == 0)
                            {
                                Check(!refusal, $"Device rejected {op} (0x{reply[0]:X2}).");
                                Check(len >= 8, $"Short response to {op}.");
                                return reply;
                            }
                        }
                    }
                    buffer.Clear();
                    escaped = overflow = false;
                }
                else if (overflow || buffer.Count >= 65536) overflow = true;
                else if (escaped) { buffer.Add((byte)(b ^ 0x20)); escaped = false; }
                else if (b == 0x7d) escaped = true;
                else buffer.Add(b);
            }
            throw new TimeoutException($"No matching CRC-valid response to {op}.");
        }
    }
}
