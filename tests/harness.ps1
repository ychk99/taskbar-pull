<#
  Taskbar Pull test harness (Windows PowerShell 5.1, dot-source it: . .\tests\harness.ps1).
  Live tests on the real desktop with simulated input, under these rules:
    - only while the user has been idle >= 2 min and no game / full-screen app is in front;
    - short bursts; the cursor is put back and focus is given back after each case;
    - only test windows created here (renamed AutoHotkey copies running tests\tpwin.ahk), their
      taskbar buttons found through UI Automation; Alt and clicks sent with SendInput;
    - a click or tap goes to a taskbar, its thumbnails, the desktop or a window of the tests only, never to
      a window of another app: what is at its place is looked up just before it (Place).
  The app under test runs from a staged build with APPDATA / LOCALAPPDATA pointed at a test
  profile, so it never touches the real settings.
#>
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, UIAutomationClientsideProviders, System.Drawing
# the managed UIA client needs the client-side proxies to see standard Win32 controls (buttons, list views)
try { [Windows.Automation.ClientSettings]::RegisterClientSideProviderAssembly([UIAutomationClientsideProviders.UIAutomationClientSideProviders].Assembly.GetName()) } catch { }
if (-not ('TP' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Text; using System.Drawing; using System.Drawing.Imaging;
public static class TP {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int l, t, r, b; }
  [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx, dy, mouseData, dwFlags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Sequential)] struct KEYBDINPUT { public ushort vk, scan; public int flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit)] struct INPUT { [FieldOffset(0)] public int type; [FieldOffset(8)] public MOUSEINPUT mi; [FieldOffset(8)] public KEYBDINPUT ki; }
  [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public int cb; public uint dwTime; }
  [StructLayout(LayoutKind.Sequential)] struct POINT { public int x, y; }
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct MONITORINFOEX { public int cb; public RECT rc, work; public int flags; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dev; }
  [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr c);
  [DllImport("user32.dll")] static extern uint SendInput(uint n, INPUT[] i, int size);
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO i);
  [DllImport("kernel32.dll")] public static extern uint GetTickCount();
  [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint f);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr h, uint f);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFOEX mi);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr p, IntPtr after, string cls, string title);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, IntPtr l, uint f, uint ms, out IntPtr r);
  // sends a message to a window of another program and waits for its answer, for up to 20 s
  public static void Ask(IntPtr h, uint m) { IntPtr r; SendMessageTimeout(h, m, IntPtr.Zero, IntPtr.Zero, 0, 20000, out r); }
  [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint f);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool f);
  [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr h);
  [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
  // bring one of our own test windows forward (attaches to the foreground thread's input state)
  public static bool Front(IntPtr h) {
    uint pid; uint fgt = GetWindowThreadProcessId(GetForegroundWindow(), out pid), me = GetCurrentThreadId();
    bool att = fgt != me && AttachThreadInput(me, fgt, true);
    BringWindowToTop(h); bool ok = SetForegroundWindow(h);
    if (att) AttachThreadInput(me, fgt, false);
    return ok;
  }
  [DllImport("user32.dll")] static extern IntPtr OpenInputDesktop(uint f, bool inherit, uint access);
  [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetUserObjectInformation(IntPtr h, int n, StringBuilder b, int len, out int need);
  // the desktop that gets the input: "Default" while the PC is in use or idle; "Screen-saver" while the
  // screen saver runs; "" while the PC is locked (that desktop cannot be opened)
  public static string InputDesktop() {
    IntPtr d = OpenInputDesktop(0, false, 0x0001); if (d == IntPtr.Zero) return "";
    var sb = new StringBuilder(256); int need; GetUserObjectInformation(d, 2, sb, 512, out need); CloseDesktop(d); return sb.ToString();
  }
  [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr hm, int t, out uint x, out uint y);
  public static int Dpi(IntPtr hm) { uint x, y; GetDpiForMonitor(hm, 0, out x, out y); return (int)x; }
  // ---- our own dialogs' Win32 controls (the managed UIA client only sees them as panes)
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr p, EnumProc f, IntPtr l);
  [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h);
  public static IntPtr Child(IntPtr parent, string cls, string text) {
    IntPtr found = IntPtr.Zero;
    EnumChildWindows(parent, (h, l) => { if ((cls == null || Cls(h) == cls) && (text == null || Text(h).Replace("&", "") == text)) { found = h; return false; } return true; }, IntPtr.Zero);
    return found;
  }
  [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint a, bool i, uint pid);
  [DllImport("kernel32.dll")] static extern IntPtr VirtualAllocEx(IntPtr p, IntPtr a, int n, uint t, uint pr);
  [DllImport("kernel32.dll")] static extern bool VirtualFreeEx(IntPtr p, IntPtr a, int n, uint t);
  [DllImport("kernel32.dll")] static extern bool WriteProcessMemory(IntPtr p, IntPtr a, byte[] b, int n, out IntPtr w);
  [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr p, IntPtr a, byte[] b, int n, out IntPtr r);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  public static int LvCount(IntPtr lv) { return (int)SendMessage(lv, 0x1004, IntPtr.Zero, IntPtr.Zero); }
  public static bool LvChecked(IntPtr lv, int i) { return (((int)SendMessage(lv, 0x102C, (IntPtr)i, (IntPtr)0xF000)) >> 12) == 2; }
  // LVITEMW in the list view's process: mask 0, iItem 4, iSubItem 8, state 12, stateMask 16, pszText 24, cchTextMax 32
  static string LvCall(IntPtr lv, int i, int sub, bool setCheck, bool on) {
    uint pid; GetWindowThreadProcessId(lv, out pid);
    IntPtr hp = OpenProcess(0x38, false, pid); IntPtr mem = VirtualAllocEx(hp, IntPtr.Zero, 1024, 0x3000, 4); IntPtr n;
    var it = new byte[88];
    BitConverter.GetBytes(i).CopyTo(it, 4); BitConverter.GetBytes(sub).CopyTo(it, 8);
    string res = null;
    if (setCheck) {
      BitConverter.GetBytes((on ? 2 : 1) << 12).CopyTo(it, 12); BitConverter.GetBytes(0xF000).CopyTo(it, 16);
      WriteProcessMemory(hp, mem, it, 88, out n); SendMessage(lv, 0x102B, (IntPtr)i, mem);
    } else {
      BitConverter.GetBytes(mem.ToInt64() + 128).CopyTo(it, 24); BitConverter.GetBytes(256).CopyTo(it, 32);
      WriteProcessMemory(hp, mem, it, 88, out n); SendMessage(lv, 0x1073, (IntPtr)i, mem);
      var buf = new byte[512]; ReadProcessMemory(hp, mem + 128, buf, 512, out n);
      res = Encoding.Unicode.GetString(buf); int z = res.IndexOf('\0'); if (z >= 0) res = res.Substring(0, z);
    }
    VirtualFreeEx(hp, mem, 0, 0x8000); CloseHandle(hp);
    return res;
  }
  public static string LvText(IntPtr lv, int i, int sub) { return LvCall(lv, i, sub, false, false); }
  public static void LvSetCheck(IntPtr lv, int i, bool on) { LvCall(lv, i, 0, true, on); }
  public static bool PM() { return SetProcessDpiAwarenessContext(new IntPtr(-4)); }
  public static uint LastSend;
  static void Send(INPUT[] a) { SendInput((uint)a.Length, a, Marshal.SizeOf(typeof(INPUT))); LastSend = GetTickCount(); }
  public static void Key(ushort vk, bool up) { var i = new INPUT[1]; i[0].type = 1; i[0].ki.vk = vk; i[0].ki.flags = up ? 2 : 0; Send(i); }
  // what is at (x, y): "taskbar", "thumbnails", "desktop", "test" (a window of the tests or of the app under test), or "" for a window of another app
  public static string Place(int x, int y) {
    IntPtr h = RootAt(x, y); string c = Cls(h);
    if (c == "Shell_TrayWnd" || c == "Shell_SecondaryTrayWnd") return "taskbar";
    if (c == "XamlExplorerHostIslandWindow" || c == "TaskListThumbnailWnd") return "thumbnails";
    if (c == "Progman" || c == "WorkerW") return "desktop";
    uint pid; GetWindowThreadProcessId(h, out pid);
    try { string n = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName; if (n == "TaskbarPull" || n.StartsWith("TPTest")) return "test"; } catch (ArgumentException) { }
    return "";
  }
  // false, and no click, when a window of another app is there
  public static bool Click(int x, int y) {
    SetCursorPos(x, y); System.Threading.Thread.Sleep(40); if (Place(x, y) == "") return false;
    var i = new INPUT[2]; i[0].type = 0; i[0].mi.dwFlags = 2; i[1].type = 0; i[1].mi.dwFlags = 4; Send(i); return true;
  }
  // the mouse to (x, y) as a movement and not a jump: SetCursorPos sends none
  public static void MoveTo(int x, int y) {
    int l = GetSystemMetrics(76), t = GetSystemMetrics(77), w = GetSystemMetrics(78), h = GetSystemMetrics(79);
    var i = new INPUT[1]; i[0].type = 0; i[0].mi.dwFlags = 0xC001;   // a place on all screens together, 65536 steps wide and high
    i[0].mi.dx = (int)(((x - l) * 65536L + w - 1) / w); i[0].mi.dy = (int)(((y - t) * 65536L + h - 1) / h); Send(i);
  }
  public static void Move(int dx, int dy) { var i = new INPUT[1]; i[0].type = 0; i[0].mi.dx = dx; i[0].mi.dy = dy; i[0].mi.dwFlags = 1; Send(i); }
  // Windows drops the tests' keys and clicks, without an error, while a window with administrator rights is in front and
  // the tests run without them. A mouse movement by 0 pixels shows whether input arrives
  public static bool InputWorks() {
    uint t = GetTickCount(); System.Threading.Thread.Sleep(40); Move(0, 0); System.Threading.Thread.Sleep(60);
    return (int)(LastInputTick() - t) > 0;
  }
  // ---- one finger on a virtual touchscreen, like the one a streaming app creates for a tablet's touches (Windows 10 1809 and later)
  [DllImport("user32.dll", SetLastError = true)] static extern IntPtr CreateSyntheticPointerDevice(int type, uint max, int feedback);
  [DllImport("user32.dll", SetLastError = true)] static extern bool InjectSyntheticPointerInput(IntPtr dev, byte[] info, uint n);
  [DllImport("user32.dll")] static extern int GetSystemMetrics(int n);
  static IntPtr TouchDev = IntPtr.Zero; public static int TouchError;
  // Windows removes it when this process ends
  public static bool Touchscreen() {
    if (TouchDev == IntPtr.Zero) { TouchDev = CreateSyntheticPointerDevice(2, 1, 3); if (TouchDev == IntPtr.Zero) TouchError = Marshal.GetLastWin32Error(); }
    return TouchDev != IntPtr.Zero;
  }
  static bool Contact(int x, int y, int flags) {
    x -= GetSystemMetrics(76); y -= GetSystemMetrics(77);   // places on it count from the top left corner of all screens together
    var b = new byte[152];   // POINTER_TYPE_INFO: type, then POINTER_TOUCH_INFO at 8: type, flags, place, mask, contact area, orientation, pressure
    int[] v = { 0, 2, 8, 2, 20, flags, 40, x, 44, y, 108, 7, 112, x - 4, 116, y - 4, 120, x + 4, 124, y + 4, 144, 90, 148, 512 };
    for (int i = 0; i < v.Length; i += 2) BitConverter.GetBytes(v[i + 1]).CopyTo(b, v[i]);
    bool ok = InjectSyntheticPointerInput(TouchDev, b, 1); if (!ok) TouchError = Marshal.GetLastWin32Error();
    LastSend = GetTickCount(); return ok;
  }
  // a tap that takes ms milliseconds on a busy PC too, as a finger does; TapMs is what it took
  public static int TapMs;
  public static bool Tap(int x, int y, int ms) {
    if (!Touchscreen()) return false;
    if (Place(x, y) == "") { TouchError = 0; return false; }
    var me = System.Threading.Thread.CurrentThread; var was = me.Priority; me.Priority = System.Threading.ThreadPriority.Highest;
    uint t0 = GetTickCount(); bool ok = Contact(x, y, 0x10006);                                                                // down, in range, in contact
    for (int t = 0; ok && t < ms; t += 10) { System.Threading.Thread.Sleep(10); ok = Contact(x, y, 0x20006); }                  // still there
    System.Threading.Thread.Sleep(10); ok &= Contact(x, y, 0x40000);                                                            // up
    TapMs = (int)(GetTickCount() - t0); me.Priority = was; return ok;
  }
  public static uint IdleMs() { var i = new LASTINPUTINFO(); i.cb = Marshal.SizeOf(i); GetLastInputInfo(ref i); return GetTickCount() - i.dwTime; }
  public static uint LastInputTick() { var i = new LASTINPUTINFO(); i.cb = Marshal.SizeOf(i); GetLastInputInfo(ref i); return i.dwTime; }
  public static int[] Cursor() { POINT p; GetCursorPos(out p); return new int[] { p.x, p.y }; }
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT p);
  [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, uint f);
  public static IntPtr RootAt(int x, int y) { POINT p; p.x = x; p.y = y; return GetAncestor(WindowFromPoint(p), 2); }
  public static int[] Rect(IntPtr h) { RECT r; GetWindowRect(h, out r); return new int[] { r.l, r.t, r.r, r.b }; }
  public static string Text(IntPtr h) { var s = new StringBuilder(512); GetWindowText(h, s, 512); return s.ToString(); }
  public static string Cls(IntPtr h) { var s = new StringBuilder(256); GetClassName(h, s, 256); return s.ToString(); }
  public static string MonDev(IntPtr hm) { var mi = new MONITORINFOEX(); mi.cb = Marshal.SizeOf(mi); GetMonitorInfo(hm, ref mi); return mi.dev; }
  public static int[] MonRect(IntPtr hm, bool work) { var mi = new MONITORINFOEX(); mi.cb = Marshal.SizeOf(mi); GetMonitorInfo(hm, ref mi); var r = work ? mi.work : mi.rc; return new int[] { r.l, r.t, r.r, r.b }; }
  public static System.Collections.Generic.List<IntPtr> Windows(string cls, string titleStart) {
    var list = new System.Collections.Generic.List<IntPtr>();
    // FindWindowEx where the class is known: EnumWindows leaves the main taskbar out while Start or Search is open
    if (cls == null) EnumWindows((h, l) => { if (titleStart == null || Text(h).StartsWith(titleStart)) list.Add(h); return true; }, IntPtr.Zero);
    else for (IntPtr h = FindWindowEx(IntPtr.Zero, IntPtr.Zero, cls, null); h != IntPtr.Zero; h = FindWindowEx(IntPtr.Zero, h, cls, null)) if (titleStart == null || Text(h).StartsWith(titleStart)) list.Add(h);
    return list;
  }
  // PNG of one window only (PW_RENDERFULLCONTENT), never the desktop around it
  public static void Shot(IntPtr h, string path) {
    var r = Rect(h); int w = r[2] - r[0], hh = r[3] - r[1];
    using (var bmp = new Bitmap(w, hh, PixelFormat.Format32bppArgb)) {
      using (var g = Graphics.FromImage(bmp)) { var dc = g.GetHdc(); PrintWindow(h, dc, 2); g.ReleaseHdc(dc); }
      bmp.Save(path, ImageFormat.Png);
    }
  }
  // PNG of a screen rectangle (used only for the tray menu, which covers that rectangle)
  public static void ShotRect(int l, int t, int r, int b, string path) {
    using (var bmp = new Bitmap(r - l, b - t, PixelFormat.Format32bppArgb)) {
      using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(l, t, 0, 0, new Size(r - l, b - t));
      bmp.Save(path, ImageFormat.Png);
    }
  }
}
'@
}
[void][TP]::PM()

$script:HLog = $null
function HLog([string]$m) { $line = "{0} {1}" -f (Get-Date -Format 'HH:mm:ss.fff'), $m; Write-Host $line; if ($script:HLog) { Add-Content $script:HLog $line -Encoding UTF8 } }

# ---------------------------------------------------------------- safety
$GameExes = 'League of Legends.exe', 'VALORANT-Win64-Shipping.exe'
$GamePaths = '\steamapps\common\', '\Riot Games\', '\Epic Games\', '\XboxGames\'
function Get-ForegroundInfo {
    $h = [TP]::GetForegroundWindow(); $procId = [uint32]0; [void][TP]::GetWindowThreadProcessId($h, [ref]$procId)
    $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
    $path = try { $p.Path } catch { '' }
    $hm = [TP]::MonitorFromWindow($h, 2); $mr = [TP]::MonRect($hm, $false); $wr = [TP]::Rect($h)
    $full = $wr[0] -le $mr[0] -and $wr[1] -le $mr[1] -and $wr[2] -ge $mr[2] -and $wr[3] -ge $mr[3] -and ([TP]::Cls($h) -notin 'Progman', 'WorkerW')
    [pscustomobject]@{ Hwnd = $h; Exe = "$($p.ProcessName).exe"; Path = $path; Title = [TP]::Text($h); Full = $full }
}
function Test-SafeToTest([int]$MinIdleSec = 120) {
    $fg = Get-ForegroundInfo
    $game = ($GameExes -contains $fg.Exe) -or ($GamePaths | Where-Object { $fg.Path -and $fg.Path -like "*$_*" })
    $idle = [TP]::IdleMs() / 1000
    # live tests (with an idle time) need the PC unlocked: real input would end the screen saver or reach the lock screen
    $desk = if ($MinIdleSec -gt 0) { [TP]::InputDesktop() } else { 'Default' }
    $why = if ($game) { "a game is in front ($($fg.Exe))" } elseif ($fg.Full -and $fg.Exe -notlike 'TPTest*') { "a full-screen window is in front ($($fg.Exe))" } elseif ($desk -ne 'Default') { "the PC is locked or its screen saver is on (input desktop '$desk')" } elseif ($idle -lt $MinIdleSec) { "user active $([int]$idle) s ago" } elseif ($MinIdleSec -gt 0 -and -not [TP]::InputWorks()) { "Windows drops the tests' clicks while $($fg.Exe) is in front (it has administrator rights and the tests have none)" } else { '' }
    [pscustomobject]@{ Ok = ($why -eq ''); Why = $why; IdleSec = [int]$idle; Fg = $fg }
}
# true when nobody but the harness gave input since the last injected event
function Test-NoUserInput { ([TP]::LastInputTick() - [TP]::LastSend) -le 400 -or [TP]::LastSend -eq 0 }

# ---------------------------------------------------------------- screens and taskbars
function Get-Screens {
    $list = @()
    foreach ($tb in [TP]::Windows('Shell_TrayWnd', $null) + [TP]::Windows('Shell_SecondaryTrayWnd', $null)) {
        $hm = [TP]::MonitorFromWindow($tb, 2)
        $list += [pscustomobject]@{ Taskbar = $tb; Mon = $hm; Dev = [TP]::MonDev($hm); Rect = [TP]::MonRect($hm, $false); Work = [TP]::MonRect($hm, $true); Primary = ([TP]::Cls($tb) -eq 'Shell_TrayWnd') }
    }
    $list
}
function Get-WinScreen($h) { [TP]::MonDev([TP]::MonitorFromWindow($h, 2)) }

# Taskbar button of a test app on a given taskbar (UIA), as { Name, X, Y }
function Find-TaskbarButton($taskbar, [string]$exeLike) {
    $root = [Windows.Automation.AutomationElement]::FromHandle($taskbar)
    $cond = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::Button)
    foreach ($e in $root.FindAll([Windows.Automation.TreeScope]::Descendants, $cond)) {
        $id = $e.Current.AutomationId; $nm = $e.Current.Name
        if ($id -like "*$exeLike*" -or $nm -like "*$exeLike*") {
            $r = $e.Current.BoundingRectangle
            return [pscustomobject]@{ Name = $nm; Id = $id; X = [int]($r.X + $r.Width / 2); Y = [int]($r.Y + $r.Height / 2) }
        }
    }
    $null
}
# The thumbnail flyout: EnumWindows does not list it, but it takes the foreground when it opens
function Get-FlyoutWindows {
    $fg = [TP]::GetForegroundWindow(); $list = @()
    if ([TP]::Cls($fg) -in 'XamlExplorerHostIslandWindow', 'TaskListThumbnailWnd') { $list += $fg }
    $list += [TP]::Windows('TaskListThumbnailWnd', $null) | Where-Object { [TP]::IsWindowVisible($_) -and $_ -ne $fg }
    $list
}
# Point on thumbnail number $Index (0 = first window opened) of $Count in the flyout above a taskbar
# button. .NET's UI Automation does not see the Windows 11 flyout, so this uses its layout: items
# 172 px wide (at 100 %), centred on the button, their centre 104 px above the button's centre, the x
# in the top right corner (CloseX, CloseY).
function Get-ThumbPoint($Btn, $Screen, [int]$Index, [int]$Count) {
    $k = [TP]::Dpi($Screen.Mon) / 96.0
    $x = [int]($Btn.X + ($Index - ($Count - 1) / 2) * 172 * $k); $y = [int]($Btn.Y - 104 * $k)
    [pscustomobject]@{ Name = "thumbnail $($Index + 1)/$Count"; X = $x; Y = $y; CloseX = [int]($x + 72 * $k); CloseY = [int]($y - 68 * $k) }
}
# Thumbnail of a window in the taskbar's thumbnail flyout (UIA), as { Name, X, Y }
function Find-Thumbnail([string]$title) {
    $desk = [Windows.Automation.AutomationElement]::RootElement
    foreach ($h in Get-FlyoutWindows) {
        $root = [Windows.Automation.AutomationElement]::FromHandle($h)
        foreach ($e in $root.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)) {
            if ($e.Current.Name -like "$title*") {
                $r = $e.Current.BoundingRectangle
                if ($r.Width -gt 20) { return [pscustomobject]@{ Name = $e.Current.Name; X = [int]($r.X + $r.Width / 2); Y = [int]($r.Y + $r.Height / 2) } }
            }
        }
    }
    $null
}

function Close-Flyout {
    # Esc goes to the flyout (explorer) only when it is in front
    $fg = Get-ForegroundInfo
    if ($fg.Exe -eq 'explorer.exe') { [TP]::Key(0x1B, $false); [TP]::Key(0x1B, $true); Start-Sleep -Milliseconds 300 }
}
# Start or Search left open lies over the windows and gets the tests' keys: Esc closes it
function Close-Start {
    for ($i = 0; $i -lt 3 -and (Get-ForegroundInfo).Exe -in 'SearchHost.exe', 'StartMenuExperienceHost.exe'; $i++) { [TP]::Key(0x1B, $false); [TP]::Key(0x1B, $true); Start-Sleep -Milliseconds 700 }
}
function Dump-Flyout {
    foreach ($h in Get-FlyoutWindows) {
        HLog "flyout window $([TP]::Cls($h)) '$([TP]::Text($h))' [$([TP]::Rect($h) -join ',')]"
        $root = [Windows.Automation.AutomationElement]::FromHandle($h)
        foreach ($e in $root.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)) {
            $c = $e.Current; HLog ("   {0} | {1} | {2} | {3}" -f $c.ControlType.ProgrammaticName, $c.ClassName, $c.Name, $c.BoundingRectangle)
        }
    }
}

# ---------------------------------------------------------------- input
# somebody came back to the PC: the test stops before it moves the mouse or clicks
function Assert-Unused { if (-not (Test-NoUserInput)) { throw 'somebody uses the PC' } }
function Assert-Place([int]$x, [int]$y) {
    Assert-Unused
    if (-not [TP]::Place($x, $y)) { throw "not clicked: a window of another app is at $x,$y [$([TP]::Cls([TP]::RootAt($x, $y)))]" }
}
function Send-Click([int]$x, [int]$y, [switch]$Alt) {
    Assert-Place $x $y
    if ($Alt) { [TP]::Key(0x12, $false); Start-Sleep -Milliseconds 60 }
    $done = [TP]::Click($x, $y)
    if ($Alt) {
        # Alt alone opens the menu of the window in front: with another key in between it does not
        if (-not $done) { [TP]::Key(0xE8, $false); [TP]::Key(0xE8, $true) }
        Start-Sleep -Milliseconds 120; [TP]::Key(0x12, $true)
    }
    if (-not $done) { throw "not clicked: a window of another app came to $x,$y" }
}
# moves the mouse to (x, y) in small steps, as a hand does: a taskbar button shows its thumbnails then, and a thumbnail its x.
# The taskbar of Windows 11 25H2 misses a mouse that jumps to a button more often than not: no thumbnail opens
function Send-Point([int]$x, [int]$y) {
    Assert-Unused
    $c = [TP]::Cursor()
    foreach ($i in 1..15) { [TP]::MoveTo($c[0] + ($x - $c[0]) * $i / 15, $c[1] + ($y - $c[1]) * $i / 15); Start-Sleep -Milliseconds 12 }
    [void][TP]::SetCursorPos($x, $y); [TP]::Move(1, 0); [TP]::Move(-1, 0)
}

# a tap with one finger on the virtual touchscreen
function Send-Tap([int]$x, [int]$y, [int]$Ms = 60) {
    Assert-Place $x $y
    if (-not [TP]::Tap($x, $y, $Ms)) { throw "no tap at $x,$y (Windows error $([TP]::TouchError); 0: a window of another app came there)" }
}

# clicks the desktop where no window covers it: the desktop is in front then, and a request still open in the app
# under test ends. False when windows cover the desktop on every screen
function Click-Desktop {
    foreach ($s in Get-Screens) {
        $w = $s.Work; $k = [TP]::Dpi($s.Mon) / 96.0
        for ($y = $w[3] - 40 * $k; $y -gt $w[1]; $y -= 60 * $k) {
            for ($x = $w[2] - 40 * $k; $x -gt $w[0]; $x -= 120 * $k) {
                if ([TP]::Cls([TP]::RootAt($x, $y)) -in 'Progman', 'WorkerW') { Send-Click $x $y; Start-Sleep -Milliseconds 150; return $true }
            }
        }
    }
    $false
}
# the desktop in front, also when windows cover it on every screen
function Front-Desktop { if (-not (Click-Desktop)) { [void][TP]::Front([TP]::Windows('Progman', $null)[0]) } }

# ---------------------------------------------------------------- test windows
function Start-TestWindow([string]$Exe, [string]$Title, [string]$Kind = 'plain', [string]$KeyLog = '') {
    $a = @("`"$TestDir\tpwin.ahk`"", "`"$Title`"", $Kind); if ($KeyLog) { $a += "`"$KeyLog`"" }
    Start-Process (Join-Path $TestDir "$Exe.exe") -ArgumentList $a | Out-Null
    for ($i = 0; $i -lt 300; $i++) { $h = [TP]::FindWindow('AutoHotkeyGUI', $Title); if ($h -ne [IntPtr]::Zero) { return $h }; Start-Sleep -Milliseconds 100 }
    throw "test window $Title did not appear"
}
function Set-TestWindow($h, $screen, [string]$State = 'normal', [int]$Width = 1100, [int]$Height = 750) {
    [void][TP]::ShowWindow($h, 9)
    $wk = $screen.Work
    [void][TP]::SetWindowPos($h, [IntPtr]::Zero, $wk[0] + 150, $wk[1] + 120, $Width, $Height, 0x14)
    Start-Sleep -Milliseconds 150
    if ($State -eq 'max') { [void][TP]::ShowWindow($h, 3) }
    if ($State -eq 'min') { [void][TP]::ShowWindow($h, 6) }
}
function Get-WinState($h) {
    $st = if ([TP]::IsIconic($h)) { 'minimized' } elseif ([TP]::IsZoomed($h)) { 'maximized' } else { 'normal' }
    $r = [TP]::Rect($h)
    [pscustomobject]@{ State = $st; Screen = (Get-WinScreen $h); Rect = ($r -join ','); Foreground = ([TP]::GetForegroundWindow() -eq $h) }
}

# ---------------------------------------------------------------- app under test
function Start-App([string]$Profile, [string[]]$AppArgs = @(), [hashtable]$ExtraEnv = @{}) {
    # a second Taskbar Pull hands its start over to the one already running: never while the PC's own copy runs
    if ((Get-UserInstances).Count) { throw "the PC's own Taskbar Pull is running: the app under test would reach it" }
    $env:APPDATA = "$Profile\Roaming"; $env:LOCALAPPDATA = "$Profile\Local"
    foreach ($k in $ExtraEnv.Keys) { Set-Item "env:$k" $ExtraEnv[$k] }
    New-Item -ItemType Directory -Force $env:APPDATA, $env:LOCALAPPDATA | Out-Null
    $p = if ($AppArgs.Count) { Start-Process "$AppDir\TaskbarPull.exe" -ArgumentList $AppArgs -PassThru } else { Start-Process "$AppDir\TaskbarPull.exe" -PassThru }
    $env:APPDATA = $RealAppData; $env:LOCALAPPDATA = $RealLocalAppData
    foreach ($k in $ExtraEnv.Keys) { Remove-Item "env:$k" -ErrorAction SilentlyContinue }
    $p
}
function Stop-App {
    Get-Process TaskbarPull -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$AppDir*" } | ForEach-Object {
        Start-Process "$AppDir\TaskbarPull.exe" -ArgumentList "`"$AppDir\TaskbarPull.ahk`"", '/quit' -Wait
    }
}
# the main window of the app under test, hidden like every AutoHotkey main window
function Get-AppWindow {
    [TP]::Windows('AutoHotkey', $null) | Where-Object { [TP]::Text($_) -like '*\TaskbarPull.ahk - AutoHotkey*' } | Where-Object {
        $p = [uint32]0; [void][TP]::GetWindowThreadProcessId($_, [ref]$p); (Get-Process -Id $p -ErrorAction SilentlyContinue).Path -like "$AppDir*" } | Select-Object -First 1
}
function Get-AppLog([string]$Profile) {
    # the app writes its log in quiet moments: MSG_LOG (TaskbarPull.ahk) makes it write now
    $w = Get-AppWindow; if ($w) { [TP]::Ask($w, 0x8003) }
    # one file for each day, oldest first: what is new is always at the end, also after midnight
    foreach ($f in Get-ChildItem "$Profile\Local\Taskbar Pull\logs\taskbar-pull-*.log" -ErrorAction SilentlyContinue | Sort-Object Name) {
        # the app may be adding a line at this moment: try again for up to a second
        for ($i = 0; $i -lt 20; $i++) { try { $lines = Get-Content $f.FullName -Encoding UTF8 -ErrorAction Stop; $lines; break } catch { Start-Sleep -Milliseconds 50 } }
    }
}
function Write-Settings([string]$Profile, [hashtable]$General = @{}, [hashtable]$Guard = @{}) {
    $d = "$Profile\Roaming\Taskbar Pull"; New-Item -ItemType Directory -Force $d | Out-Null
    $g = [ordered]@{ FirstRunDone = 1; Enabled = 1; AltClick = 1; PlainClick = 0; PlainScreens = '*'; ArmSeconds = 8; Logging = 1; StartWithWindows = 0; Language = 'en'; AdminMode = 0 }
    foreach ($k in $General.Keys) { $g[$k] = $General[$k] }
    $lines = @('[General]') + ($g.Keys | ForEach-Object { "$_=$($g[$_])" })
    if ($Guard.Count) { $lines += '[GameGuard]'; $lines += $Guard.Keys | ForEach-Object { "$_=$($Guard[$_])" } }
    Set-Content "$d\settings.ini" $lines -Encoding Unicode
}

# ---------------------------------------------------------------- the PC's own Taskbar Pull
# Taskbar Pull runs once per session, so the tests ask the PC's own copy to exit first and start it
# again afterwards, through its admin-mode task when there is one.
$script:UserApp = $null
function Get-UserInstances { @(Get-Process TaskbarPull -ErrorAction SilentlyContinue | Where-Object { -not $_.Path -or $_.Path -notlike "$AppDir*" }) }
function Stop-UserInstance {
    $own = Get-UserInstances
    if (-not $own.Count) { HLog 'no other Taskbar Pull is running'; return }
    # a copy that runs with administrator rights (admin mode) hides its path from a normal process:
    # its admin-mode task gives the path then
    $path = ($own | Where-Object { $_.Path } | Select-Object -First 1).Path
    if (-not $path) {
        $task = Get-ScheduledTask -TaskName 'Taskbar Pull (admin mode)' -ErrorAction SilentlyContinue
        if ($task) { $path = $task.Actions[0].Execute }
    }
    if (-not $path -or -not (Test-Path $path)) { throw "the PC's own Taskbar Pull (pid $($own[0].Id)) is running and its program file was not found: not testing" }
    $script:UserApp = $path
    Start-Process $path -ArgumentList "`"$(Split-Path $path)\TaskbarPull.ahk`"", '/quit' -Wait
    Start-Sleep -Milliseconds 300
    if ((Get-UserInstances).Count) { throw "the PC's own Taskbar Pull did not exit: not testing" }
    HLog "the PC's own Taskbar Pull ($path) was asked to exit"
}
function Start-UserInstance {
    if (-not $script:UserApp) { return }
    if (Get-ScheduledTask -TaskName 'Taskbar Pull (admin mode)' -ErrorAction SilentlyContinue) {
        Start-ScheduledTask -TaskName 'Taskbar Pull (admin mode)'; HLog "the PC's own Taskbar Pull was started again (admin-mode task)"
    } else { Start-Process $script:UserApp; HLog "the PC's own Taskbar Pull was started again" }
}

$RealAppData = $env:APPDATA; $RealLocalAppData = $env:LOCALAPPDATA
