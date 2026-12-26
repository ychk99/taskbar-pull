# Sets size, place and scaling of the machine's screens: disp.ps1 -Set '1920x1080@100','3840x2160@200' [-Primary 1]
param([string[]]$Set, [switch]$Modes)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class D {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] public struct DM {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dev;
    public ushort spec, drv, size, extra; public uint fields; public int x, y; public uint orient, fixedOut;
    public short color, duplex, yres, tt, collate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string form;
    public ushort logpix; public uint bpp, w, h, flags, freq, a1, a2, a3, a4, a5, a6, a7, a8; }
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] public struct DD {
    public int cb; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string name;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string str; public uint state;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string id;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string key; }
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplayDevicesW(string d, uint i, ref DD dd, uint f);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettingsW(string d, int n, ref DM m);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsExW(string d, ref DM m, IntPtr h, uint f, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsExW(string d, IntPtr m, IntPtr h, uint f, IntPtr l);
  [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint f, out uint p, out uint m);
  [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint f, ref uint np, byte[] p, ref uint nm, byte[] m, IntPtr t);
  [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(byte[] b);
  [DllImport("user32.dll")] static extern int DisplayConfigSetDeviceInfo(byte[] b);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr c);
  public static List<string> Active() {
    var l = new List<string>(); var d = new DD(); d.cb = Marshal.SizeOf(d);
    for (uint i = 0; EnumDisplayDevicesW(null, i, ref d, 0); i++) { if ((d.state & 1) != 0) l.Add(d.name); d.cb = Marshal.SizeOf(d); }
    return l; }
  static DM New() { var m = new DM(); m.size = (ushort)Marshal.SizeOf(m); return m; }
  public static string Modes(string dev) {
    var s = new SortedSet<string>(); var m = New();
    for (int i = 0; EnumDisplaySettingsW(dev, i, ref m); i++) s.Add(m.w + "x" + m.h);
    return string.Join(" ", s); }
  public static string Cur(string dev) { var m = New(); EnumDisplaySettingsW(dev, -1, ref m); return m.w + "x" + m.h + " at " + m.x + "," + m.y; }
  public static int SetMode(string dev, uint w, uint h, int x, int y, bool prim) {
    var m = New(); EnumDisplaySettingsW(dev, -1, ref m); m.w = w; m.h = h; m.x = x; m.y = y; m.fields = 0x80000 | 0x100000 | 0x20;
    return ChangeDisplaySettingsExW(dev, ref m, IntPtr.Zero, (uint)(0x1 | 0x10000000 | (prim ? 0x10 : 0)), IntPtr.Zero); }
  public static int Apply() { return ChangeDisplaySettingsExW(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero); }
  static readonly int[] Steps = { 100, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500 };
  public static string Scale(string dev, int want) {
    uint np, nm; GetDisplayConfigBufferSizes(2, out np, out nm); var p = new byte[np * 72]; var mo = new byte[nm * 64];
    int r = QueryDisplayConfig(2, ref np, p, ref nm, mo, IntPtr.Zero); if (r != 0) return "query " + r;
    for (int i = 0; i < np; i++) {
      var b = new byte[84]; BitConverter.GetBytes(1).CopyTo(b, 0); BitConverter.GetBytes(84).CopyTo(b, 4); Array.Copy(p, i * 72, b, 8, 12);
      if (DisplayConfigGetDeviceInfo(b) != 0) continue;
      string n = Encoding.Unicode.GetString(b, 20, 64); n = n.Substring(0, n.IndexOf('\0')); if (n != dev) continue;
      var g = new byte[32]; BitConverter.GetBytes(-3).CopyTo(g, 0); BitConverter.GetBytes(32).CopyTo(g, 4); Array.Copy(p, i * 72, g, 8, 12);
      r = DisplayConfigGetDeviceInfo(g); if (r != 0) return "get " + r;
      int min = BitConverter.ToInt32(g, 20), cur = BitConverter.ToInt32(g, 24), max = BitConverter.ToInt32(g, 28), rec = -min;
      if (want > 0) {
        int idx = Array.IndexOf(Steps, want); if (idx < 0 || idx > rec + max) return "no step " + want + " (up to " + Steps[rec + max] + ")";
        var s = new byte[24]; BitConverter.GetBytes(-4).CopyTo(s, 0); BitConverter.GetBytes(24).CopyTo(s, 4); Array.Copy(p, i * 72, s, 8, 12);
        BitConverter.GetBytes(idx - rec).CopyTo(s, 20); r = DisplayConfigSetDeviceInfo(s); return "set " + want + ": " + r; }
      return Steps[rec + cur] + "% (up to " + Steps[rec + max] + "%)"; }
    return "not found"; }
}
'@
[void][D]::SetProcessDpiAwarenessContext([IntPtr]-4)
$dev = [D]::Active()
if ($Modes) { foreach ($d in $dev) { "$d modes: $([D]::Modes($d))" } }
if ($Set) {
    # size@scaling, optionally @x,y (the screen at 0,0 is the main one); without a place, side by side from the left
    $x = 0; $all = for ($i = 0; $i -lt $Set.Count; $i++) {
        if ($Set[$i] -notmatch '^(\d+)x(\d+)@(\d+)(?:@(-?\d+),(-?\d+))?$') { throw $Set[$i] }
        $o = @{ dev = $dev[$i]; w = [int]$Matches[1]; h = [int]$Matches[2]; k = [int]$Matches[3]; x = $x; y = 0 }
        if ($Matches[4]) { $o.x = [int]$Matches[4]; $o.y = [int]$Matches[5] }
        $x += $o.w; $o
    }
    foreach ($o in $all | Sort-Object { !($_.x -eq 0 -and $_.y -eq 0) }) {
        $main = $o.x -eq 0 -and $o.y -eq 0
        "$($o.dev) -> $($o.w)x$($o.h) at $($o.x),$($o.y)$(if ($main) { ', main' }): $([D]::SetMode($o.dev, $o.w, $o.h, $o.x, $o.y, $main))"
    }
    "apply: $([D]::Apply())"; Start-Sleep 2
    foreach ($o in $all) { "$($o.dev) $([D]::Scale($o.dev, $o.k))" }
    Start-Sleep 4
}
foreach ($d in $dev) { "$d is $([D]::Cur($d)), $([D]::Scale($d, 0))" }
