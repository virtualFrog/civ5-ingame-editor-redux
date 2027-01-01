// Runs Lua scripts with the game's own Lua library, exports databases, and draws the results.
using System; using System.IO; using System.Text; using System.Collections.Generic; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices; using System.Globalization;
public static class LuaHost {
  const CallingConvention C = CallingConvention.Cdecl;
  [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern IntPtr LoadLibrary(string p);
  [DllImport("lua51_Win32.dll", CallingConvention=C)] static extern IntPtr luaL_newstate();
  [DllImport("lua51_Win32.dll", CallingConvention=C)] static extern void luaL_openlibs(IntPtr L);
  [DllImport("lua51_Win32.dll", CallingConvention=C)] static extern int luaL_loadbuffer(IntPtr L, byte[] b, int n, string name);
  [DllImport("lua51_Win32.dll", CallingConvention=C)] static extern int lua_pcall(IntPtr L, int a, int r, int e);
  [DllImport("lua51_Win32.dll", CallingConvention=C)] static extern IntPtr lua_tolstring(IntPtr L, int i, out int n);
  [DllImport("lua51_Win32.dll", CallingConvention=C)] static extern void lua_pushstring(IntPtr L, string s);
  [DllImport("lua51_Win32.dll", CallingConvention=C)] static extern void lua_setfield(IntPtr L, int i, string k);
  [DllImport("lua51_Win32.dll", CallingConvention=C)] static extern void lua_close(IntPtr L);
  public static void Init(string gameDir) { if (LoadLibrary(gameDir + "\\lua51_Win32.dll") == IntPtr.Zero) throw new Exception("Lua library: error " + Marshal.GetLastWin32Error()); }
  static string Pop(IntPtr L) { int n; IntPtr p = lua_tolstring(L, -1, out n); if (p == IntPtr.Zero) return "(no message)"; byte[] b = new byte[n]; Marshal.Copy(p, b, 0, n); return Encoding.UTF8.GetString(b); }
  public static string Check(string file) { byte[] b = File.ReadAllBytes(file); IntPtr L = luaL_newstate(); int r = luaL_loadbuffer(L, b, b.Length, "@" + Path.GetFileName(file)); string m = r == 0 ? null : Pop(L); lua_close(L); return m; }
  public static string Run(string file, string[] names, string[] values) {
    byte[] b = File.ReadAllBytes(file); IntPtr L = luaL_newstate(); luaL_openlibs(L);
    for (int i = 0; i < names.Length; i++) { lua_pushstring(L, values[i]); lua_setfield(L, -10002, names[i]); }
    int r = luaL_loadbuffer(L, b, b.Length, "@" + Path.GetFileName(file)); if (r == 0) r = lua_pcall(L, 0, 0, 0);
    string m = r == 0 ? null : Pop(L); lua_close(L); return m; }
}
public static class Sql {
  const CallingConvention C = CallingConvention.StdCall;
  [DllImport("winsqlite3", CallingConvention=C)] static extern int sqlite3_open_v2(byte[] f, out IntPtr db, int flags, IntPtr v);
  [DllImport("winsqlite3", CallingConvention=C)] static extern int sqlite3_prepare_v2(IntPtr db, byte[] s, int n, out IntPtr st, IntPtr t);
  [DllImport("winsqlite3", CallingConvention=C)] static extern int sqlite3_step(IntPtr s);
  [DllImport("winsqlite3", CallingConvention=C)] static extern int sqlite3_column_count(IntPtr s);
  [DllImport("winsqlite3", CallingConvention=C)] static extern int sqlite3_column_type(IntPtr s, int i);
  [DllImport("winsqlite3", CallingConvention=C)] static extern IntPtr sqlite3_column_name(IntPtr s, int i);
  [DllImport("winsqlite3", CallingConvention=C)] static extern IntPtr sqlite3_column_decltype(IntPtr s, int i);
  [DllImport("winsqlite3", CallingConvention=C)] static extern IntPtr sqlite3_column_text(IntPtr s, int i);
  [DllImport("winsqlite3", CallingConvention=C)] static extern int sqlite3_finalize(IntPtr s);
  [DllImport("winsqlite3", CallingConvention=C)] static extern int sqlite3_close(IntPtr s);
  static string S(IntPtr p) { if (p == IntPtr.Zero) return null; int n = 0; while (Marshal.ReadByte(p, n) != 0) n++; byte[] b = new byte[n]; Marshal.Copy(p, b, 0, n); return Encoding.UTF8.GetString(b); }
  static string Q(string s) { return "\"" + s.Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("\r", "").Replace("\n", "\\n").Replace("\0","") + "\""; }
  static List<string> Query(IntPtr db, string sql, bool lua) {
    IntPtr st; List<string> r = new List<string>(); if (sqlite3_prepare_v2(db, Encoding.UTF8.GetBytes(sql + "\0"), -1, out st, IntPtr.Zero) != 0) throw new Exception(sql);
    while (sqlite3_step(st) == 100) { if (!lua) { r.Add(S(sqlite3_column_text(st, 0))); continue; }
      StringBuilder b = new StringBuilder("{"); int n = sqlite3_column_count(st);
      for (int i = 0; i < n; i++) { int t = sqlite3_column_type(st, i); if (t == 5) continue; string d = (S(sqlite3_column_decltype(st, i)) ?? "").ToLowerInvariant(); string v = S(sqlite3_column_text(st, i));
        b.Append("[" + Q(S(sqlite3_column_name(st, i))) + "]="); if (d == "boolean") b.Append(v == "1" || v == "true" ? "true" : "false"); else if (t == 1 || t == 2) b.Append(v); else b.Append(Q(v)); b.Append(","); }
      r.Add(b.Append("}").ToString()); } sqlite3_finalize(st); return r; }
  // Every table becomes a function that returns its rows, because one Lua function can only hold so many constants
  public static void Dump(string dbFile, string outFile, string like) {
    IntPtr db; if (sqlite3_open_v2(Encoding.UTF8.GetBytes(dbFile + "\0"), out db, 1, IntPtr.Zero) != 0) throw new Exception(dbFile);
    using (StreamWriter w = new StreamWriter(outFile, false, new UTF8Encoding(false))) { w.WriteLine("local T={}");
      foreach (string t in Query(db, "SELECT name FROM sqlite_master WHERE type='table' AND name LIKE '" + like + "'", false)) { List<string> rows = Query(db, "SELECT * FROM \"" + t + "\"", true); w.WriteLine("do local t={} T[" + Q(t) + "]=t;");
        for (int i = 0; i < rows.Count; i += 100) { w.WriteLine("(function()"); for (int j = i; j < Math.Min(i + 100, rows.Count); j++) w.WriteLine("t[" + (j + 1) + "]=" + rows[j]); w.WriteLine("end)();"); } w.WriteLine("end"); }
      w.WriteLine("return T"); } sqlite3_close(db); }
}
public static class Art {
  static Dictionary<string, Tuple<string, long, int>> index = new Dictionary<string, Tuple<string, long, int>>(StringComparer.OrdinalIgnoreCase); static Dictionary<string, Bitmap> cache = new Dictionary<string, Bitmap>(StringComparer.OrdinalIgnoreCase);
  public static List<string> Missing = new List<string>();
  public static void AddFolder(string d) { foreach (string f in Directory.GetFiles(d, "*.dds", SearchOption.AllDirectories)) index[Path.GetFileName(f)] = Tuple.Create(f, 0L, (int)new FileInfo(f).Length); }
  public static void AddArchive(string f) { using (BinaryReader r = new BinaryReader(File.OpenRead(f))) { r.BaseStream.Position = 10; int n = r.ReadInt32();
    for (int i = 0; i < n; i++) { int len = r.ReadInt32(); string name = Encoding.ASCII.GetString(r.ReadBytes(len)); r.BaseStream.Position += (4 - len % 4) % 4; r.ReadBytes(8); int size = r.ReadInt32(); uint off = r.ReadUInt32(); index[Path.GetFileName(name)] = Tuple.Create(f, (long)off, size); } } }
  static void Col(int c, byte[] o, int p) { int r = c >> 11, g = (c >> 5) & 63, b = c & 31; o[p + 2] = (byte)(r * 255 / 31); o[p + 1] = (byte)(g * 255 / 63); o[p] = (byte)(b * 255 / 31); }
  static Bitmap Decode(byte[] d) { int h = BitConverter.ToInt32(d, 12), w = BitConverter.ToInt32(d, 16), flags = BitConverter.ToInt32(d, 80), bits = BitConverter.ToInt32(d, 88); string cc = Encoding.ASCII.GetString(d, 84, 4); byte[] o = new byte[w * h * 4]; int s = 128;
    if ((flags & 4) != 0) { byte[] c = new byte[16]; int[] a = new int[16];
      for (int y = 0; y < h; y += 4) for (int x = 0; x < w; x += 4) { bool one = cc == "DXT1";
        if (cc == "DXT5") { int a0 = d[s], a1 = d[s + 1]; ulong m = 0; for (int i = 0; i < 6; i++) m |= (ulong)d[s + 2 + i] << (8 * i); for (int i = 0; i < 16; i++) { int k = (int)(m >> (3 * i)) & 7; a[i] = k == 0 ? a0 : k == 1 ? a1 : a0 > a1 ? ((8 - k) * a0 + (k - 1) * a1) / 7 : k == 6 ? 0 : k == 7 ? 255 : ((6 - k) * a0 + (k - 1) * a1) / 5; } s += 8; }
        else if (!one) { for (int i = 0; i < 16; i++) a[i] = ((d[s + i / 2] >> (4 * (i & 1))) & 15) * 17; s += 8; }
        int c0 = d[s] | d[s + 1] << 8, c1 = d[s + 2] | d[s + 3] << 8; Col(c0, c, 0); Col(c1, c, 4); bool three = one && c0 <= c1;
        for (int i = 0; i < 3; i++) { c[8 + i] = (byte)(three ? (c[i] + c[4 + i]) / 2 : (2 * c[i] + c[4 + i]) / 3); c[12 + i] = (byte)(three ? 0 : (c[i] + 2 * c[4 + i]) / 3); }
        for (int i = 0; i < 16; i++) { int px = x + i % 4, py = y + i / 4; if (px >= w || py >= h) continue; int k = (d[s + 4 + i / 4] >> (2 * (i % 4))) & 3, p = (py * w + px) * 4; o[p] = c[k * 4]; o[p + 1] = c[k * 4 + 1]; o[p + 2] = c[k * 4 + 2]; o[p + 3] = one ? (byte)(three && k == 3 ? 0 : 255) : (byte)a[i]; } s += 8; } }
    else { uint[] mk = new uint[4]; for (int i = 0; i < 4; i++) mk[i] = BitConverter.ToUInt32(d, 92 + 4 * i); int bp = bits / 8; bool lum = (flags & 0x20000) != 0 || bp == 1;
      for (int i = 0; i < w * h; i++, s += bp) { uint v = 0; for (int k = 0; k < bp; k++) v |= (uint)d[s + k] << (8 * k); Func<uint, byte> g = delegate(uint q) { if (q == 0) return 255; int sh = 0; while (((q >> sh) & 1) == 0) sh++; uint mx = q >> sh; return (byte)(((v & q) >> sh) * 255 / mx); };
        if (lum) { byte l = mk[0] == 0 ? (byte)255 : g(mk[0]); o[i * 4] = o[i * 4 + 1] = o[i * 4 + 2] = l; } else { o[i * 4] = g(mk[2]); o[i * 4 + 1] = g(mk[1]); o[i * 4 + 2] = g(mk[0]); } o[i * 4 + 3] = g(mk[3]); } }
    Bitmap bm = new Bitmap(w, h, PixelFormat.Format32bppArgb); BitmapData bd = bm.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb); Marshal.Copy(o, 0, bd.Scan0, o.Length); bm.UnlockBits(bd); return bm; }
  static byte[] Load(string n) { Tuple<string, long, int> e; if (!index.TryGetValue(n, out e)) return null; using (FileStream f = File.OpenRead(e.Item1)) { f.Position = e.Item2; byte[] d = new byte[e.Item3]; int got = 0; while (got < d.Length) { int q = f.Read(d, got, d.Length - got); if (q <= 0) break; got += q; } return d; } }
  // Many of the game's images are stored as unique blocks, with an index that says which block goes where
  static Bitmap Assemble(Bitmap s, byte[] d) { int h = BitConverter.ToInt32(d, 12), w = BitConverter.ToInt32(d, 16), bp = BitConverter.ToInt32(d, 88) / 8, max = 0; int[] ix = new int[w * h];
    for (int i = 0; i < ix.Length; i++) { ix[i] = bp == 1 ? d[128 + i] : BitConverter.ToUInt16(d, 128 + 2 * i); max = Math.Max(max, ix[i]); }
    int k = 32; while (k > 1 && (s.Width % k != 0 || s.Height % k != 0 || (s.Width / k) * (s.Height / k) <= max)) k /= 2;
    Bitmap o = new Bitmap(w * k, h * k, PixelFormat.Format32bppArgb); BitmapData a = s.LockBits(new Rectangle(0, 0, s.Width, s.Height), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb), b = o.LockBits(new Rectangle(0, 0, o.Width, o.Height), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb); int[] row = new int[k];
    for (int i = 0; i < ix.Length; i++) for (int y = 0; y < k; y++) { Marshal.Copy(new IntPtr(a.Scan0.ToInt64() + (ix[i] / (s.Width / k) * k + y) * a.Stride + ix[i] % (s.Width / k) * k * 4), row, 0, k); Marshal.Copy(row, 0, new IntPtr(b.Scan0.ToInt64() + (i / w * k + y) * b.Stride + i % w * k * 4), k); }
    s.UnlockBits(a); o.UnlockBits(b); return o; }
  static Bitmap Get(string n) { n = n.Substring(n.LastIndexOfAny(new char[] { '/', '\\' }) + 1); if (!n.EndsWith(".dds", StringComparison.OrdinalIgnoreCase)) n += ".dds"; Bitmap b; if (cache.TryGetValue(n, out b)) return b; byte[] d = Load(n); if (d == null) Missing.Add(n); else try { b = Decode(d); byte[] x = Load(n.Substring(0, n.Length - 4) + "-index.dds"); if (x != null) b = Assemble(b, x); } catch (Exception x) { Missing.Add(n + " (" + x.Message + ")"); } cache[n] = b; return b; }
  public static void Draw(string list, string png, int width, int height) { using (Bitmap bm = new Bitmap(width, height)) using (Graphics g = Graphics.FromImage(bm)) { g.Clear(Color.FromArgb(74, 98, 62)); g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBilinear; g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.Half;
    foreach (string line in File.ReadLines(list)) { string[] p = line.Split('|'); Func<int, float> F = delegate(int i) { return float.Parse(p[i], CultureInfo.InvariantCulture); }; g.SetClip(new RectangleF(F(1), F(2), F(3), F(4)));
      RectangleF dst = new RectangleF(F(5), F(6), F(7), F(8)); float cr = F(9), cg = F(10), cb = F(11), ca = F(12); if (dst.Width <= 0 || dst.Height <= 0) continue;
      if (p[0] == "B") { using (Brush br = new SolidBrush(Color.FromArgb((int)(ca * 255), (int)(cr * 255), (int)(cg * 255), (int)(cb * 255)))) g.FillRectangle(br, dst); continue; }
      Bitmap t = Get(p[13]); if (t == null) { g.FillRectangle(Brushes.Magenta, dst); continue; } float sw = F(16), sh = F(17); if (sw <= 0) { sw = t.Width; sh = t.Height; }
      using (ImageAttributes ia = new ImageAttributes()) { ColorMatrix cm = new ColorMatrix(); cm.Matrix00 = cr; cm.Matrix11 = cg; cm.Matrix22 = cb; cm.Matrix33 = ca; ia.SetColorMatrix(cm); ia.SetWrapMode(System.Drawing.Drawing2D.WrapMode.TileFlipXY);
        g.DrawImage(t, new PointF[] { new PointF(dst.X, dst.Y), new PointF(dst.Right, dst.Y), new PointF(dst.X, dst.Bottom) }, new RectangleF(F(14), F(15), sw, sh), GraphicsUnit.Pixel, ia); } }
    bm.Save(png, ImageFormat.Png); } }
}
