namespace TwSa
{
    using System;
    using System.IO;
    using System.Linq;
    using System.Text;
    using System.Xml;
    using System.Xml.Linq;

    // The caller resolves the Taiwan branch. Only these two leaf attributes are editable.
    public static class PolicyXml
    {
        private const string Carrier = "carrier_policy.xml";
        private const string Loader = "policies.xml";
        private const string Path = "/policyman/carrier_policy.xml";
        private static readonly UTF8Encoding Utf8 = new UTF8Encoding(false, true);

        private static void Require(bool valid, string reason)
        {
            if (!valid) throw new InvalidDataException(reason);
        }

        private static XAttribute Read(string leaf, byte[] data, string kind, out string text, out int bom)
        {
            Require((leaf == Carrier || leaf == Loader) && (kind == "A" || kind == "B"), "Unknown policy target.");
            Require(data != null && data.Length > 0 && data.Length <= 131072, "Invalid policy size.");
            bom = data.Length >= 3 && data[0] == 0xef && data[1] == 0xbb && data[2] == 0xbf ? 3 : 0;
            text = Utf8.GetString(data, bom, data.Length - bom);
            var settings = new XmlReaderSettings {
                DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null, IgnoreWhitespace = true
            };
            using var reader = XmlReader.Create(new StringReader(text), settings);
            var doc = XDocument.Load(reader, LoadOptions.SetLineInfo);
            string encoding = doc.Declaration?.Encoding;
            Require(encoding == null || string.Equals(encoding, "UTF-8", StringComparison.OrdinalIgnoreCase),
                    "Policy must be UTF-8.");
            Require(!doc.Descendants().Any(e => e.Name.Namespace != XNamespace.None ||
                    e.Attributes().Any(a => a.IsNamespaceDeclaration || a.Name.Namespace != XNamespace.None) ||
                    e.Ancestors().Skip(32).Any()), "Unsupported namespace or nesting.");

            XElement root = doc.Root;
            if (leaf == Loader)
            {
                Require(root.Name == "policy_list" && root.Elements().All(e => e.Name == "policy" && !e.Nodes().Any()),
                        "Unexpected policy list structure.");
                XElement[] items = root.Elements("policy").Where(e => (string)e.Attribute("file") == Path).ToArray();
                Require(items.Length == 1 && (string)items[0].Attribute("execute_for") == "subs" &&
                        (string)items[0].Attribute("load_for") == "subs" && items[0].Attributes().Count() == 4,
                        "Expected a single subscription carrier loader.");
                XAttribute refresh = items[0].Attribute("refresh_on_sim_change");
                Require(refresh?.Value == "true" || refresh?.Value == "false", "Invalid refresh setting.");
                return refresh;
            }

            string name = kind == "A" ? "rf_bands_tw_no_SA" : "rf_bands_no_SA_roam";
            var lists = root.Descendants("rf_band_list").Where(e => (string)e.Attribute("name") == name).ToArray();
            Require(root.Name == "policy" && root.Elements("initial").Count() == 1 && lists.Length == 1 &&
                    lists[0].Parent == root.Element("initial") && lists[0].Attributes().Count() == 1,
                    "Expected one initial target band list.");
            XElement[] bands = lists[0].Descendants("nr5g_sa_bands").ToArray();
            Require(bands.Length == 1 && bands[0].Parent == lists[0] && !bands[0].Nodes().Any() &&
                    bands[0].Attributes().Count() == 1, "Expected one empty SA element.");
            XAttribute value = bands[0].Attribute("base");
            Require(value?.Value == "none" || value?.Value == "hardware", "Invalid SA base.");
            return value;
        }

        public static string Value(string leaf, byte[] data, string kind) =>
            Read(leaf, data, kind, out _, out _).Value;

        // Line positions refer to UTF-16 characters. Count original line endings before converting to byte offsets.
        private static int Position(string text, IXmlLineInfo info)
        {
            Require(info.HasLineInfo(), "Missing XML source position.");
            int pos = 0;
            for (int line = 1; line < info.LineNumber; line++)
            {
                while (pos < text.Length && text[pos] != '\r' && text[pos] != '\n') pos++;
                Require(pos < text.Length, "Invalid XML line.");
                if (text[pos++] == '\r' && pos < text.Length && text[pos] == '\n') pos++;
            }
            return pos + info.LinePosition - 1;
        }

        private static int SkipSpace(string text, int pos)
        {
            while (pos < text.Length && (text[pos] == ' ' || text[pos] == '\t' ||
                   text[pos] == '\r' || text[pos] == '\n')) pos++;
            return pos;
        }

        public static byte[] Apply(string leaf, byte[] stock, string kind, out int offset, out int width)
        {
            XAttribute attr = Read(leaf, stock, kind, out string text, out int bom);
            string old = leaf == Carrier ? "none" : "true";
            string next = leaf == Carrier ? "hardware" : "false";
            Require(attr.Value == old, "Not an unmodified target value.");
            int name = Position(text, attr);
            Require(text.AsSpan(name).StartsWith(attr.Name.LocalName.AsSpan()), "Attribute position mismatch.");
            int eq = SkipSpace(text, name + attr.Name.LocalName.Length);
            Require(text[eq] == '=', "Expected XML attribute assignment.");
            int quote = SkipSpace(text, eq + 1);
            int start = quote + 1, end = start + old.Length + 1;
            Require((text[quote] == '"' || text[quote] == '\'') && text[end-1] == text[quote] &&
                    text.Substring(start, old.Length) == old, "Expected an unescaped attribute value.");

            // Keep the stock file length. Use only adjacent formatting spaces, never remove a newline.
            int need = next.Length - old.Length;
            string pad = new string(' ', need);
            int close = SkipSpace(text, end);
            int remove = -1, first = start, last = end;
            if (text[close] == '/' || text[close] == '>')
            {
                last = close + (text[close] == '/' ? 2 : 1);
                if (close - end >= need && text.Substring(end, need) == pad) remove = end;
                else
                {
                    int limit = SkipSpace(text, last);
                    if (limit < text.Length && text[limit] == '<')
                    {
                        remove = text.IndexOf(pad, last, limit - last, StringComparison.Ordinal);
                        if (remove >= 0) last = remove + need;
                    }
                }
            }
            else if (close - end > need && text.Substring(end, need) == pad) remove = end;

            if (remove < 0)
            {
                // Reordered attributes or compact closing tags may have spare indentation before the element.
                int tag = Position(text, attr.Parent) - 1;
                Require(tag >= need && text[tag] == '<' && text.Substring(tag - need, need) == pad,
                        "Insufficient local space for a fixed-size policy edit.");
                first = remove = tag - need;
            }

            offset = bom + Utf8.GetByteCount(text.AsSpan(0, first));
            width = Utf8.GetByteCount(text.AsSpan(first, last - first));
            Require(width <= 160, "Policy edit spans too many bytes.");
            string part = text.Substring(first, last - first);
            string patch = remove < start
                ? part.Remove(start - first, old.Length).Insert(start - first, next).Remove(remove - first, need)
                : part.Remove(remove - first, need).Remove(start - first, old.Length).Insert(start - first, next);
            byte[] bytes = Utf8.GetBytes(patch);
            Require(bytes.Length == width, "Policy edit would change the file size.");
            byte[] result = (byte[])stock.Clone();
            bytes.CopyTo(result, offset);

            attr.Value = next;
            XAttribute applied = Read(leaf, result, kind, out _, out _);
            Require(applied.Value == next && XNode.DeepEquals(attr.Document, applied.Document),
                    "Unexpected additional XML changes.");
            return result;
        }
    }
}
