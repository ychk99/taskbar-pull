# Which windows in front make Windows drop the tests' input. -Probe looks once, with the rights it was started with.
param([string]$AppDir, [string]$OutDir, [string]$Probe)
. "$PSScriptRoot\..\tests\harness.ps1"
if ($Probe) {
    $il = "$((whoami /groups | Select-String 'Mandatory Label').Line)" -replace '.*Mandatory Label\\(\w+( \w+)?) Mandatory Level.*', '$1'
    $fg = Get-ForegroundInfo; Start-Sleep 2
    $s = Test-SafeToTest -MinIdleSec 1; $ok = [TP]::InputWorks()
    "RESULT $Probe | tests: $il | in front: $($fg.Exe) | input works: $ok | safe to test: $($s.Ok) $($s.Why)"
    # ways to get a window of the tests in front of it, and to give the front back
    if ($Probe -eq 'plain-tests_admin-window') {
        Add-Type -Namespace W -Name U -MemberDefinition '[DllImport("user32.dll")] public static extern void SwitchToThisWindow(IntPtr h, bool alt);'
        $b = [TP]::FindWindow('AutoHotkeyGUI', 'Plain'); $a = [TP]::FindWindow('AutoHotkeyGUI', 'Window with administrator rights')
        function Say([string]$what) { Start-Sleep -Milliseconds 500; "RESULT front | $what | in front: $((Get-ForegroundInfo).Exe) $((Get-ForegroundInfo).Title) | input works: $([TP]::InputWorks())" }
        $r = [TP]::Front($b); Say "SetForegroundWindow answers $r"
        [W.U]::SwitchToThisWindow($b, $true); Say 'SwitchToThisWindow'
        $r = [TP]::Front($a); Say "back: SetForegroundWindow answers $r"
        [void][TP]::ShowWindow($b, 6); Start-Sleep -Milliseconds 400; [void][TP]::ShowWindow($b, 9); Say 'minimized and restored'
        $r = [TP]::Front($a); Say "back: SetForegroundWindow answers $r"
        [W.U]::SwitchToThisWindow($a, $true); Say 'back: SwitchToThisWindow'
        $t = Get-Screens | Where-Object Primary
        $x = $t.Rect[0] + 400; $y = [int](($t.Work[3] + $t.Rect[3]) / 2)
        try { Send-Tap $x $y; Say "tap on the taskbar at $x,$y" } catch { "RESULT front | tap: $_" }
        $r = [TP]::Front($a); Say "back: SetForegroundWindow answers $r"
    }
    exit 0
}
New-Item -ItemType Directory -Force $OutDir | Out-Null
# starts a program as Windows does for a user without administrator rights (runas /trustlevel does not lower the level here)
Add-Type -TypeDefinition @'
using System; using System.ComponentModel; using System.Runtime.InteropServices; using System.Security.AccessControl; using System.Security.Principal; using System.Text;
public static class Plain {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct SI { public int cb; public string a, b, c; public int x, y, w, h, cx, cy, fill, flags; public short show, n; public IntPtr r, i, o, e; }
  [StructLayout(LayoutKind.Sequential)] struct PI { public IntPtr p, t; public int pid, tid; }
  [StructLayout(LayoutKind.Sequential)] struct LABEL { public IntPtr sid; public int attr; }
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool OpenProcessToken(IntPtr p, uint a, out IntPtr t);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool CreateRestrictedToken(IntPtr t, uint f, int a, IntPtr b, int c, IntPtr d, int e, IntPtr g, out IntPtr n);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SetTokenInformation(IntPtr t, int c, ref LABEL l, int n);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool SetTokenInformation(IntPtr t, int c, ref IntPtr acl, int n);
  [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool ConvertStringSidToSid(string s, out IntPtr sid);
  [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool CreateProcessAsUser(IntPtr t, string app, StringBuilder cmd, IntPtr a, IntPtr b, bool i, uint f, IntPtr env, string dir, ref SI si, out PI pi);
  static void Check(bool ok) { if (!ok) throw new Win32Exception(); }
  public static int Start(string cmd) {
    IntPtr t, n, sid; Check(OpenProcessToken(GetCurrentProcess(), 0xF01FF, out t)); Check(CreateRestrictedToken(t, 4, 0, IntPtr.Zero, 0, IntPtr.Zero, 0, IntPtr.Zero, out n));
    Check(ConvertStringSidToSid("S-1-16-8192", out sid)); LABEL l; l.sid = sid; l.attr = 0x20; Check(SetTokenInformation(n, 25, ref l, Marshal.SizeOf(typeof(LABEL)) + 12));
    // what the program makes belongs to the user, not to the administrators' group it has no part in any more
    RawAcl acl = new RawSecurityDescriptor("D:(A;;GA;;;" + WindowsIdentity.GetCurrent().User.Value + ")(A;;GA;;;SY)").DiscretionaryAcl; byte[] b = new byte[acl.BinaryLength]; acl.GetBinaryForm(b, 0);
    IntPtr m = Marshal.AllocHGlobal(b.Length); Marshal.Copy(b, 0, m, b.Length); Check(SetTokenInformation(n, 6, ref m, IntPtr.Size));
    SI si = new SI(); si.cb = Marshal.SizeOf(typeof(SI)); PI pi; Check(CreateProcessAsUser(n, null, new StringBuilder(cmd), IntPtr.Zero, IntPtr.Zero, false, 0, IntPtr.Zero, null, ref si, out pi)); return pi.pid;
  }
}
'@
$k = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
"RESULT Windows: $((Get-CimInstance Win32_OperatingSystem).Caption) | EnableLUA $($k.EnableLUA) | EnableUIPI $($k.EnableUIPI)"
foreach ($e in 'TPTestA', 'TPTestB', 'TPTestC') { Copy-Item "$AppDir\TaskbarPull.exe" "$OutDir\$e.exe" -Force }
icacls $OutDir /grant '*S-1-1-0:(OI)(CI)F' /t /q
function Look([string]$name, [bool]$plain) {
    $f = "$OutDir\$name.txt"; $cmd = "$PSScriptRoot\hidden.ahk $name $OutDir $PSCommandPath"
    if ($plain) { [void][Plain]::Start("$OutDir\TPTestC.exe $cmd") } else { Start-Process "$OutDir\TPTestC.exe" -ArgumentList $cmd }
    for ($i = 0; $i -lt 200 -and @(Get-Content $f -ErrorAction SilentlyContinue) -notcontains 'done'; $i++) { Start-Sleep -Milliseconds 100 }
    Get-Content $f
}
$tpwin = (Resolve-Path "$PSScriptRoot\..\tests\tpwin.ahk").Path
Start-Process "$OutDir\TPTestA.exe" -ArgumentList "`"$tpwin`"", '"Window with administrator rights"'
[void][Plain]::Start("$OutDir\TPTestB.exe $tpwin Plain")
$w = @{}
foreach ($k in 'Window with administrator rights', 'Plain') { for ($i = 0; $i -lt 100 -and -not $w[$k]; $i++) { $h = [TP]::FindWindow('AutoHotkeyGUI', $k); if ($h -ne [IntPtr]::Zero) { $w[$k] = $h }; Start-Sleep -Milliseconds 100 } }
"windows: $($w.Count)"
[void][TP]::Front($w['Window with administrator rights']); Start-Sleep 1
# as on a PC where no app may put itself in front
Add-Type -Namespace W -Name L -MemberDefinition '[DllImport("user32.dll", SetLastError = true)] public static extern bool SystemParametersInfo(uint a, uint b, IntPtr v, uint f); [DllImport("user32.dll")] public static extern bool SystemParametersInfo(uint a, uint b, out uint v, uint f);'
$v = [uint32]0; [void][W.L]::SystemParametersInfo(0x2000, 0, [ref]$v, 0); $set = [W.L]::SystemParametersInfo(0x2001, 0, [IntPtr]0x7fffffff, 0); $n = [uint32]0; [void][W.L]::SystemParametersInfo(0x2000, 0, [ref]$n, 0)
"RESULT an app may put itself in front $v ms after the last input; set $set, now $n ms"
Look 'plain-tests_admin-window' $true
foreach ($h in $w.Values) { [void][TP]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) }
