<#
  How fast Taskbar Pull notices a click on a PC that is out of memory and whose disk is busy, by the way it was started:
    task7-old   the version before the change, started by its admin-mode task (priority 7: background work)
    task7-new   this version, started by that same old task
    task5-new   this version, started by the task it makes itself
  The clicks go to an empty part of the taskbar: the app writes one line for each of them.
#>
param([string]$AppDir, [string]$OldDir, [string]$OutDir, [int]$Seconds = 100, [int]$EveryMs = 2500, [string]$Role = 'main', [string]$Arg = '')
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Diagnostics; using System.IO; using System.Runtime.InteropServices; using System.Text; using System.Threading;
public static class St {
  [StructLayout(LayoutKind.Sequential)] struct MEM { public uint len, load; public ulong tp, ap, tf, af, tv, av, ext; }
  [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MEM m);
  static MEM Mem() { var m = new MEM(); m.len = (uint)Marshal.SizeOf(m); GlobalMemoryStatusEx(ref m); return m; }
  public static long FreeMB() { return (long)(Mem().ap >> 20); }
  public static long CommitMB() { return (long)(Mem().af >> 20); }
  // takes memory until `leave` MB are free, then goes over all of it again and again
  public static void Hog(int leave, string stop, string log) {
    var rnd = new Random(1); var src = new byte[1 << 20]; rnd.NextBytes(src); var l = new List<byte[]>(); long n = 0; var w = Stopwatch.StartNew();
    while (!File.Exists(stop)) {
      if (FreeMB() > leave && CommitMB() > 1500) {
        var b = new byte[64 << 20]; for (int i = 0; i < 64; i++) { Buffer.BlockCopy(src, 0, b, i << 20, 1 << 20); b[(i << 20) + 5] = (byte)l.Count; } l.Add(b);
      } else {
        foreach (var b in l) { for (int i = 0; i < b.Length; i += 4096) b[i]++; n++; if (FreeMB() > leave + 200) break; }
      }
      if (w.ElapsedMilliseconds > 5000) { w.Restart(); File.AppendAllText(log, DateTime.Now.ToString("HH:mm:ss") + " taken " + l.Count * 64 + " MB, free " + FreeMB() + " MB, commit left " + CommitMB() + " MB, blocks gone over " + n + "\r\n"); }
    }
  }
  [DllImport("kernel32.dll")] static extern IntPtr VirtualAlloc(IntPtr a, IntPtr n, uint t, uint p);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateFileW(string f, uint a, uint s, IntPtr sa, uint c, uint fl, IntPtr t);
  [DllImport("kernel32.dll")] static extern bool SetFilePointerEx(IntPtr f, long d, out long at, uint m);
  [DllImport("kernel32.dll")] static extern bool ReadFile(IntPtr f, IntPtr b, uint n, out uint got, IntPtr o);
  public static long Reads, ReadErrors;
  // reads random places of a big file past the cache, from many threads
  public static void Disk(string file, int gb, int threads, string stop) {
    if (!File.Exists(file)) { var rnd = new Random(2); var b = new byte[4 << 20]; rnd.NextBytes(b); using (var f = File.Create(file)) for (int i = 0; i < gb * 256; i++) f.Write(b, 0, b.Length); }
    var ts = new List<Thread>();
    for (int k = 0; k < threads; k++) { int seed = k; var t = new Thread(() => {
      var r = new Random(seed); IntPtr buf = VirtualAlloc(IntPtr.Zero, new IntPtr(1 << 20), 0x3000, 4); uint got; long at;
      IntPtr f = CreateFileW(file, 0x80000000, 3, IntPtr.Zero, 3, 0x20000000, IntPtr.Zero);
      while (!File.Exists(stop)) for (int j = 0; j < 50; j++) { SetFilePointerEx(f, (long)r.Next(gb * 1000) << 20, out at, 0); if (ReadFile(f, buf, 1 << 20, out got, IntPtr.Zero)) Interlocked.Increment(ref Reads); else Interlocked.Increment(ref ReadErrors); }
    }); t.IsBackground = true; t.Start(); ts.Add(t); }
    var w = Stopwatch.StartNew(); foreach (var t in ts) t.Join();
    File.WriteAllText(Path.Combine(Path.GetDirectoryName(stop), "disk.txt"), Reads + " MB read in " + (int)w.Elapsed.TotalSeconds + " s, errors " + ReadErrors);
  }
  [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx, dy, mouseData, dwFlags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit, Size = 40)] struct INPUT { [FieldOffset(0)] public int type; [FieldOffset(8)] public MOUSEINPUT mi; }
  [DllImport("user32.dll")] static extern uint SendInput(uint n, INPUT[] i, int size);
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("kernel32.dll")] static extern bool SetProcessWorkingSetSizeEx(IntPtr h, IntPtr min, IntPtr max, uint f);
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
  [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr c);
  static double One(int flag) { var i = new INPUT[1]; i[0].mi.dwFlags = flag; var w = Stopwatch.StartNew(); SendInput(1, i, 40); return w.Elapsed.TotalMilliseconds; }
  // one click every `every` ms; how long Windows took to hand each press to the programs that listen to the mouse, the app among them
  public static string Probe(int x, int y, int seconds, int every, string log) {
    SetProcessDpiAwarenessContext(new IntPtr(-4)); Process.GetCurrentProcess().PriorityClass = ProcessPriorityClass.High;
    bool kept = SetProcessWorkingSetSizeEx(GetCurrentProcess(), new IntPtr(150 << 20), new IntPtr(300 << 20), 1);
    One(1); var end = Stopwatch.StartNew(); var sb = new StringBuilder("own memory kept: " + kept + "\r\n"); int n = 0;
    while (end.Elapsed.TotalSeconds < seconds) {
      SetCursorPos(x, y); Thread.Sleep(30); string at = DateTime.Now.ToString("HH:mm:ss.fff");
      double d = One(2); double u = One(4); n++;
      sb.Append(at + " press " + d.ToString("0.0") + " ms, release " + u.ToString("0.0") + " ms, free " + FreeMB() + " MB\r\n"); Thread.Sleep(every);
    }
    File.WriteAllText(log, sb.ToString()); return n.ToString();
  }
  [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint a, bool i, int pid);
  [DllImport("kernel32.dll")] static extern IntPtr OpenThread(uint a, bool i, int tid);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("ntdll.dll")] static extern int NtQueryInformationProcess(IntPtr h, int c, out int v, int n, IntPtr r);
  [DllImport("ntdll.dll")] static extern int NtQueryInformationThread(IntPtr h, int c, out int v, int n, IntPtr r);
  public static string Prio(int pid) {
    var p = Process.GetProcessById(pid); int io = -1, pg = -1; var h = OpenProcess(0x1000, false, pid);
    NtQueryInformationProcess(h, 33, out io, 4, IntPtr.Zero); NtQueryInformationProcess(h, 39, out pg, 4, IntPtr.Zero); CloseHandle(h);
    var s = "processor " + p.PriorityClass + ", disk " + io + ", memory " + pg + " | threads (processor/disk/memory):";
    foreach (ProcessThread t in p.Threads) { int a = -1, b = -1; var q = OpenThread(0x40, false, t.Id); NtQueryInformationThread(q, 22, out a, 4, IntPtr.Zero); NtQueryInformationThread(q, 24, out b, 4, IntPtr.Zero); CloseHandle(q); s += " " + t.CurrentPriority + "/" + a + "/" + b; }
    return s;
  }
}
'@
$stop = "$OutDir\stop"
if ($Role -eq 'hog') { [St]::Hog([int]$Arg, $stop, "$OutDir\hog.txt"); exit }
if ($Role -eq 'disk') { $f, $gb, $n = $Arg -split '\|'; [St]::Disk($f, [int]$gb, [int]$n, $stop); exit }
if ($Role -eq 'probe') { $x, $y, $log = $Arg -split '\|'; [St]::Probe([int]$x, [int]$y, $Seconds, $EveryMs, $log); exit }

. "$PSScriptRoot\..\tests\harness.ps1"
New-Item -ItemType Directory -Force $OutDir | Out-Null
$app = "$OutDir\TaskbarPull"; $task = 'Taskbar Pull (admin mode)'
$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value; $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$logs = "$env:LOCALAPPDATA\Taskbar Pull\logs"
New-Item -ItemType Directory -Force "$env:APPDATA\Taskbar Pull" | Out-Null
Set-Content "$env:APPDATA\Taskbar Pull\settings.ini" "[General]`r`nFirstRunDone=1`r`nEnabled=1`r`nAltClick=1`r`nPlainClick=0`r`nLogging=1`r`nStartWithWindows=1`r`nAdminMode=1`r`nLanguage=en" -Encoding Unicode
function AppLog {
    # the app writes its log in quiet moments: this message makes it write now (the version before the change does not know it)
    $w = [TP]::Windows('AutoHotkey', $null) | Where-Object { [TP]::Text($_) -like "*$app\TaskbarPull.ahk - AutoHotkey*" } | Select-Object -First 1; if ($w) { [TP]::Ask($w, 0x8003) }
    $f = Get-ChildItem "$logs\*.log" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1; if ($f) { @(Get-Content $f.FullName -Encoding UTF8) } else { @() } }
function Put($from) { New-Item -ItemType Directory -Force $app | Out-Null; Copy-Item "$from\*" $app -Recurse -Force }
function Task($what) { $p = Start-Process "$app\TaskbarPull.exe" -ArgumentList "`"$app\TaskbarPull.ahk`"", '/admin-task', $what, "`"$user`"", $sid -Wait -PassThru; "task $what`: exit code $($p.ExitCode)" }
function Quit { Start-Process "$app\TaskbarPull.exe" -ArgumentList "`"$app\TaskbarPull.ahk`"", '/quit' -Wait; Start-Sleep 1; Get-Process TaskbarPull -ErrorAction SilentlyContinue | Stop-Process -Force }
function Launch {
    $n = (AppLog).Count; schtasks /run /tn $task | Out-Null
    for ($i = 0; $i -lt 300 -and -not (AppLog | Select-Object -Skip $n | Where-Object { $_ -like '*`[start`] screens:*' }); $i++) { Start-Sleep -Milliseconds 100 }
    AppLog | Select-Object -Skip $n | Where-Object { $_ -match '\[start\] (Taskbar Pull|Windows had)' } | ForEach-Object { $_.Substring(11, [Math]::Min(170, $_.Length - 11)) }
}
# an empty part of a taskbar: Windows' own element there is the bar itself, not a button
$bar = Get-Screens | Where-Object { -not $_.Primary } | Select-Object -First 1; if (-not $bar) { $bar = Get-Screens | Select-Object -First 1 }
$tr = [TP]::Rect($bar.Taskbar); $x = [int]($tr[0] + ($tr[2] - $tr[0]) * 0.12); $y = [int](($tr[1] + $tr[3]) / 2)
"clicks at $x,$y on [$([TP]::Cls([TP]::RootAt($x, $y)))]"
Get-CimInstance Win32_PageFileUsage | ForEach-Object { "page file $($_.Name) $($_.AllocatedBaseSize) MB" }
Get-CimInstance Win32_OperatingSystem | ForEach-Object { "memory $([int]($_.TotalVisibleMemorySize / 1024)) MB, free $([int]($_.FreePhysicalMemory / 1024)) MB, commit limit $([int]($_.TotalVirtualMemorySize / 1024)) MB" }
$pf = (Get-CimInstance Win32_PageFileUsage | Select-Object -First 1).Name; $drive = if ($pf) { $pf.Substring(0, 2) } else { 'C:' }
$me = $PSCommandPath
function Child($role, $arg) { Start-Process powershell -WindowStyle Hidden -PassThru -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$me`"", '-OutDir', "`"$OutDir`"", '-Role', $role, '-Arg', "`"$arg`"", '-Seconds', $Seconds, '-EveryMs', $EveryMs }
function Measure-Clicks($name) {
    $n = (AppLog).Count; $log = "$OutDir\probe-$name.txt"
    $p = Child 'probe' "$x|$y|$log"; $p.WaitForExit()
    Start-Sleep 5
    $press = @(Get-Content $log | ForEach-Object { if ($_ -match 'press ([\d.]+) ms') { [double]$matches[1] } }) | Sort-Object
    $seen = @(AppLog | Select-Object -Skip $n | Where-Object { $_ -match '\[plain\] plain click at' }).Count
    "RESULT $name clicks $($press.Count), noticed $seen, missed $($press.Count - $seen); press ms: median $($press[[int]($press.Count * 0.5)]), 90 % $($press[[int]($press.Count * 0.9)]), max $($press[-1])"
}

"--- a PC with memory free"
Put $OldDir; Task create; Launch
"priority: " + [St]::Prio((Get-Process TaskbarPull | Select-Object -First 1).Id)
$keep = $Seconds; $Seconds = 15; $EveryMs = 700; Measure-Clicks 'free-old'; $Seconds = $keep; $EveryMs = 2500
Quit
$free = [St]::FreeMB()
$disk = Child 'disk' "$drive\tpdisk.bin|4|24"
$hog = Child 'hog' '150'
Start-Sleep 60
"--- memory taken: free $([St]::FreeMB()) MB (before $free), commit left $([St]::CommitMB()) MB"
foreach ($round in 1, 2) {
    Put $OldDir; if ($round -eq 2) { Task delete; Task create }
    Launch; "priority: " + [St]::Prio((Get-Process TaskbarPull | Select-Object -First 1).Id); Start-Sleep 10; Measure-Clicks "task7-old-$round"; Quit
    Put $AppDir
    Launch; "priority: " + [St]::Prio((Get-Process TaskbarPull | Select-Object -First 1).Id); Start-Sleep 10; Measure-Clicks "task7-new-$round"; Quit
    Task delete; Task create
    Launch; "priority: " + [St]::Prio((Get-Process TaskbarPull | Select-Object -First 1).Id); Start-Sleep 10; Measure-Clicks "task5-new-$round"; Quit
}
Set-Content $stop 'x'; Start-Sleep 6
Get-Content "$OutDir\disk.txt" -ErrorAction SilentlyContinue; Get-Content "$OutDir\hog.txt" | Select-Object -First 4; '...'; Get-Content "$OutDir\hog.txt" | Select-Object -Last 4
$hog, $disk | Where-Object { -not $_.HasExited } | Stop-Process -Force
Remove-Item "$drive\tpdisk.bin" -ErrorAction SilentlyContinue
