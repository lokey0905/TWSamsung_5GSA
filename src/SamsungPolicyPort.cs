using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO.Ports;
using System.Security.Cryptography;
using System.Text;

namespace TwSa
{
    // Reads are limited to known policy paths. Writes also require exact digest pairs.
    public sealed class PolicyPort : IDisposable
    {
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
        {
            Check(enableWrites, "This connection is read-only.");
            Check(expected != null && desired != null && expected.Length <= MaxBytes &&
                  desired.Length == expected.Length, "Invalid image sizes.");
            byte[] path = PolicyPath(leaf);
            // Keep the validated bytes independent of mutable PowerShell arrays.
            byte[] before = (byte[])expected.Clone();
            byte[] after = (byte[])desired.Clone();
            int offset;
            byte[] slice = ValidateChange(leaf, before, after, out offset);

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

        // Each digest pair pins both directions of a change to one tested file revision.
        private static byte[] ValidateChange(string leaf, byte[] before, byte[] after, out int offset)
        {
            string originalHash, modifiedHash, originalText, modifiedText;
            switch (leaf)
            {
                case Carrier:
                    offset = 2988;
                    originalHash = "8C76A974291B1CE359850086D564986957CBD8DB8C5240806A746EB33358B2F8";
                    modifiedHash = "0A4E1BFC5A877B147A1A2529BB5CF807DB2751E40740F8D4D2C3A916CBBF41D8";
                    originalText = "      <nr5g_sa_bands base=\"none\" />";
                    modifiedText = "  <nr5g_sa_bands base=\"hardware\" />";
                    break;
                case Loader:
                    offset = 767;
                    originalHash = "729BC5A0852FE11C97113B97826FE4221FDDB9C1FE1381EA78F2E82C640E1D39";
                    modifiedHash = "F45507219BF3534D93B6E345F22BBA42CEF39AA1B93DE8DF816D047D8465DD83";
                    originalText = "true\" />";
                    modifiedText = "false\"/>";
                    break;
                default:
                    throw new ArgumentException("This policy cannot be edited.", nameof(leaf));
            }

            string from = Convert.ToHexString(SHA256.HashData(before));
            string to = Convert.ToHexString(SHA256.HashData(after));
            bool apply = from == originalHash && to == modifiedHash;
            Check(apply || (from == modifiedHash && to == originalHash), "Unrecognized policy digest pair.");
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
