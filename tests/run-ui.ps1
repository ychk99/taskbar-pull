<#
  First-run, settings, start-with-Windows and tray-menu tests of the real app:
    powershell -File tests\run-ui.ps1 -AppDir dist\stage\TaskbarPull -Steps FirstRun,Settings,Tray [-Shots docs\screenshots]
  Uses a test profile (APPDATA / LOCALAPPDATA redirected). The app's windows are driven with window
  messages (BM_CLICK, BM_GETCHECK), not with the mouse or the keyboard, but they do open on screen and
  take the focus, so the steps wait until nobody has used the PC for 2 minutes (harness.ps1). The PC's
  own Taskbar Pull is asked to exit first and started again at the end. The window pictures for the
  documentation come from run-windows.ps1; the Tray step adds the tray menu (a screen capture of its
  rectangle, so the PC must not be locked).
#>
param(
    [Parameter(Mandatory)] [string]$AppDir,
    [string[]]$Steps = @('FirstRun', 'Settings', 'Tray', 'Keys'),
    [string]$Shots,
    [string]$Out,
    [int]$WaitMin = 90
)
$Steps = @($Steps -split ',' | Where-Object { $_ })
$TestDir = Join-Path $env:TEMP 'tp-tests'
if (!$Out) { $Out = Join-Path $PSScriptRoot '..\dist\test-ui.txt' }
if (!$Shots) { $Shots = Join-Path $PSScriptRoot '..\docs\screenshots' }
. "$PSScriptRoot\harness.ps1"
$AppDir = (Resolve-Path $AppDir).Path
$script:HLog = $Out
$KeyShots = Join-Path (Split-Path $Out) 'test-ui-keys'
New-Item -ItemType Directory -Force $TestDir, $Shots, $KeyShots | Out-Null
# Stand-ins: the app under test is a copy of the build whose start-with-Windows and admin-mode code use a
# test registry key and a test task name, so pressing Start or OK never changes the PC's own Run value
# or its admin-mode task.
$StandIn = Join-Path $TestDir ('app-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
Copy-Item $AppDir $StandIn -Recurse
$su = Join-Path $StandIn 'lib\Startup.ahk'
$txt = [IO.File]::ReadAllText($su)
$new = $txt.Replace('global RunKey := "HKCU\Software\Microsoft\Windows\CurrentVersion\Run"', 'global RunKey := "HKCU\Software\Taskbar Pull tests\Run"').
    Replace('global AdminTaskName := "Taskbar Pull (admin mode)"', 'global AdminTaskName := "Taskbar Pull tests (admin mode)"')
if (($new -split 'Taskbar Pull tests').Count -ne 3) { throw 'the stand-ins could not be set in lib\Startup.ahk: not testing' }
[IO.File]::WriteAllText($su, $new, (New-Object System.Text.UTF8Encoding $true))
$AppDir = $StandIn
$RunKeyPath = 'HKCU:\Software\Taskbar Pull tests\Run'
HLog "app under test: $AppDir (Run value and admin-mode task replaced by stand-ins)"
function RunValue { (Get-ItemProperty $RunKeyPath -Name 'Taskbar Pull' -ErrorAction SilentlyContinue).'Taskbar Pull' }
function RunValueRestore($v) {
    if ($v) { Set-ItemProperty $RunKeyPath -Name 'Taskbar Pull' -Value $v } else { Remove-ItemProperty $RunKeyPath -Name 'Taskbar Pull' -ErrorAction SilentlyContinue }
}
function Result($case, [bool]$pass, [string]$detail) { HLog "RESULT $case $(if ($pass) {'PASS'} else {'FAIL'}) $detail" }

Add-Type @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class TPUi {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr p, EnumProc f, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    // the visible Button controls of a window, in tab order
    public static List<IntPtr> Buttons(IntPtr parent) {
        var l = new List<IntPtr>();
        EnumChildWindows(parent, (h, x) => { var s = new StringBuilder(64); GetClassName(h, s, 64); if (s.ToString() == "Button" && IsWindowVisible(h)) l.Add(h); return true; }, IntPtr.Zero);
        return l;
    }
    public static int Kind(IntPtr h) { return GetWindowLong(h, -16) & 0xF; }   // 3 check box, 9 option button
    // centre of a menu item of an open popup menu (window class #32768), found by the start of its text
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int l, t, r, b; }
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern int GetMenuItemCount(IntPtr m);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetMenuString(IntPtr m, uint i, StringBuilder s, int n, uint f);
    [DllImport("user32.dll")] static extern bool GetMenuItemRect(IntPtr h, IntPtr m, uint i, out RECT r);
    public static int[] MenuItemPoint(IntPtr menuWnd, string textStart) {
        IntPtr hm = SendMessage(menuWnd, 0x01E1, IntPtr.Zero, IntPtr.Zero);   // MN_GETHMENU
        int n = GetMenuItemCount(hm);
        for (int i = 0; i < n; i++) {
            var s = new StringBuilder(256); GetMenuString(hm, (uint)i, s, 256, 0x400);   // MF_BYPOSITION
            RECT r;
            if (s.ToString().Replace("&", "").StartsWith(textStart) && GetMenuItemRect(IntPtr.Zero, hm, (uint)i, out r))
                return new int[] { (r.l + r.r) / 2, (r.t + r.b) / 2 };
        }
        return null;
    }
    // the thread of window h is in menu mode (GUI_INMENUMODE, GUI_SYSTEMMENUMODE, GUI_POPUPMENUMODE)
    [StructLayout(LayoutKind.Sequential)] struct GUITHREADINFO { public int cb, flags; public IntPtr active, focus, capture, menuOwner, moveSize, caret; public RECT rc; }
    [DllImport("user32.dll")] static extern bool GetGUIThreadInfo(uint tid, ref GUITHREADINFO g);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    public static bool InMenuMode(IntPtr h) {
        uint pid; var g = new GUITHREADINFO(); g.cb = Marshal.SizeOf(g);
        return GetGUIThreadInfo(GetWindowThreadProcessId(h, out pid), ref g) && (g.flags & 0x1C) != 0;
    }
    // access-key underlines hidden (WM_QUERYUISTATE: UISF_HIDEACCEL) and the keyboard cues setting of Windows
    public static bool CuesHidden(IntPtr h) { return ((int)SendMessage(h, 0x0129, IntPtr.Zero, IntPtr.Zero) & 2) != 0; }
    [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint b, ref bool v, uint f);
    public static bool CuesAlwaysOn() { bool v = false; SystemParametersInfo(0x100A, 0, ref v, 0); return v; }   // SPI_GETKEYBOARDCUES
    // relative mouse move of one unit and back (MOUSEEVENTF_MOVE), no button
    [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx, dy, mouseData, dwFlags, time; public IntPtr extra; }
    [StructLayout(LayoutKind.Explicit)] struct INPUT { [FieldOffset(0)] public int type; [FieldOffset(8)] public MOUSEINPUT mi; }
    [DllImport("user32.dll")] static extern uint SendInput(uint n, INPUT[] i, int size);
    public static void Nudge() {
        var a = new INPUT[2];
        a[0].mi.dx = 1; a[0].mi.dwFlags = 1; a[1].mi.dx = -1; a[1].mi.dwFlags = 1;
        SendInput(2, a, Marshal.SizeOf(typeof(INPUT)));
    }
}
'@

# ---- helpers for the app's windows (Win32 messages to their controls)
function Wait-Window([string]$title, [int]$sec = 8) {
    for ($i = 0; $i -lt $sec * 10; $i++) { $h = [TP]::FindWindow('AutoHotkeyGUI', $title); if ($h -ne [IntPtr]::Zero -and [TP]::IsWindowVisible($h)) { return $h }; Start-Sleep -Milliseconds 100 }
    throw "window '$title' did not appear"
}
function Find-El($h, [string]$name, [string]$cls = 'Button') { $c = [TP]::Child($h, $cls, $name); if ($c -eq [IntPtr]::Zero) { throw "control '$name' not found" }; $c }
function Invoke-El($h, [string]$name) { [void][TP]::SendMessage((Find-El $h $name), 0xF5, [IntPtr]::Zero, [IntPtr]::Zero); Start-Sleep -Milliseconds 400 }   # BM_CLICK
function Get-Check($h, [string]$name) { [int][TP]::SendMessage((Find-El $h $name), 0xF0, [IntPtr]::Zero, [IntPtr]::Zero) -eq 1 }                    # BM_GETCHECK
function Set-Check($h, [string]$name, [bool]$on) { if ((Get-Check $h $name) -ne $on) { [void][TP]::SendMessage((Find-El $h $name), 0xF5, [IntPtr]::Zero, [IntPtr]::Zero) }; Start-Sleep -Milliseconds 150 }
# the screen check boxes: the check boxes that follow "Only on these screens"
function Get-ScreenChecks($h) {
    $after = $false
    foreach ($b in [TPUi]::Buttons($h)) {
        if ($after) {
            if ([TPUi]::Kind($b) -ne 3) { break }
            [pscustomobject]@{ Name = [TP]::Text($b); On = ([int][TP]::SendMessage($b, 0xF0, [IntPtr]::Zero, [IntPtr]::Zero) -eq 1); H = $b }
        } elseif ([TP]::Text($b).Replace('&', '') -eq 'Only on these screens') { $after = $true }
    }
}
function Read-Ini([string]$Profile) { $f = "$Profile\Roaming\Taskbar Pull\settings.ini"; if (Test-Path $f) { Get-Content $f } else { @() } }
function Main-Hwnd { [TP]::Windows('AutoHotkey', $null) | Where-Object { [TP]::Text($_) -like "*\TaskbarPull.ahk - AutoHotkey*" } | Select-Object -First 1 }
function Show-TrayMenu {
    [void][TP]::PostMessage((Main-Hwnd), 0x404, [IntPtr]0x404, [IntPtr]0x205); Start-Sleep -Milliseconds 700
    [TP]::Windows('#32768', $null) | Where-Object { [TP]::IsWindowVisible($_) } | Select-Object -First 1
}
function Close-TrayMenu($m) { [void][TP]::PostMessage($m, 0x100, [IntPtr]0x1B, [IntPtr]::Zero); Start-Sleep -Milliseconds 300 }   # Esc, posted
# a small mouse move there and back (no click), so that Windows counts the mouse as the last input
function Send-MouseNudge { [TPUi]::Nudge(); [TP]::LastSend = [TP]::GetTickCount(); Start-Sleep -Milliseconds 100 }
# underlines of a window just opened with the mouse, then while Alt is held down; then the window is closed
function Test-Cues($h, [string]$name, [string]$close) {
    Start-Sleep -Milliseconds 800
    $hidden = [TPUi]::CuesHidden($h)
    [TP]::Shot($h, (Join-Path $KeyShots "keys-$name-mouse.png"))
    $shown = $null
    if ([TP]::GetForegroundWindow() -eq $h) {
        [TP]::Key(0x12, $false); Start-Sleep -Milliseconds 250
        $shown = -not [TPUi]::CuesHidden($h)
        [TP]::Shot($h, (Join-Path $KeyShots "keys-$name-alt.png"))
        [TP]::Key(0x12, $true); Start-Sleep -Milliseconds 300
        # Alt alone selects the window's system menu: Esc leaves it
        if ([TPUi]::InMenuMode($h)) { [TP]::Key(0x1B, $false); [TP]::Key(0x1B, $true); Start-Sleep -Milliseconds 200 }
    }
    Result "Keys-$name" ($hidden -and $shown -ne $false) ("opened with the mouse: underlines " + $(if ($hidden) { 'hidden' } else { 'SHOWN' }) +
        "; with Alt down: " + $(if ($null -eq $shown) { 'not checked (the window is not in front)' } elseif ($shown) { 'shown' } else { 'hidden' }))
    Invoke-El $h $close
}
function Test-DarkMode { (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction SilentlyContinue).AppsUseLightTheme -eq 0 }

# ---- wait until it is safe
$deadline = (Get-Date).AddMinutes($WaitMin)
while ($true) { $s = Test-SafeToTest; if ($s.Ok) { break }; if ((Get-Date) -gt $deadline) { HLog "ABORT: not safe within $WaitMin min ($($s.Why))"; exit 2 }; HLog "waiting: $($s.Why)"; Start-Sleep 30 }
$fg0 = [TP]::GetForegroundWindow(); $cursor0 = [TP]::Cursor()
HLog "user idle $($s.IdleSec) s; run value before: '$(RunValue)'"
$runBefore = RunValue
Stop-UserInstance

try {
    foreach ($step in $Steps) {
        if (-not (Test-NoUserInput)) { HLog 'ABORT: user input detected'; break }
        Stop-App
        try {
            switch ($step) {
                'FirstRun' {
                    $P = Join-Path $TestDir 'profile-firstrun'; if (Test-Path $P) { Move-Item $P "$P-old-$(Get-Date -Format HHmmss)" }
                    New-Item -ItemType Directory -Force "$P\Roaming\Taskbar Pull" | Out-Null
                    Set-Content "$P\Roaming\Taskbar Pull\settings.ini" "[General]`r`nLanguage=en" -Encoding Unicode   # language only, no FirstRunDone
                    [void](Start-App $P)
                    $h = Wait-Window 'Welcome to Taskbar Pull'
                    Start-Sleep -Milliseconds 800
                    $iniBefore = (Read-Ini $P) -contains 'FirstRunDone=1'; $runB = RunValue
                    $engineBefore = (Get-AppLog $P) -match '\[start\] engine on'
                    $defaults = "Alt=$(Get-Check $h 'Alt+click') Plain=$(Get-Check $h 'Plain click') Startup=$(Get-Check $h 'Start with Windows')"
                    Result 'FR-before' (-not $iniBefore -and -not $runB -and -not $engineBefore) "window shown; before Start: settings saved=$iniBefore, Run value='$runB', engine started=$([bool]$engineBefore); defaults $defaults"
                    Invoke-El $h 'Start'; Start-Sleep 1
                    $ini = Read-Ini $P
                    Result 'FR-after' (($ini -contains 'FirstRunDone=1') -and (RunValue) -and ((Get-AppLog $P) -match '\[start\] engine on')) "after Start: $($ini -join ' ') | Run value='$(RunValue)'"
                    Stop-App
                    RunValueRestore $runBefore
                }
                'Settings' {
                    $P = Join-Path $TestDir 'profile-settings'; Write-Settings $P
                    [void](Start-App $P); Start-Sleep 1.5
                    [void](Start-App $P)          # a second launch opens the running instance's settings
                    $h = Wait-Window 'Taskbar Pull settings'
                    Set-Check $h 'Plain click' $true
                    Invoke-El $h 'Only on these screens'
                    $rows = @(Get-ScreenChecks $h); $first = $rows[0]
                    if (-not $first.On) { [void][TP]::SendMessage($first.H, 0xF5, [IntPtr]::Zero, [IntPtr]::Zero); Start-Sleep -Milliseconds 150 }
                    Set-Check $h 'Start with Windows' $true
                    Invoke-El $h 'OK'; Start-Sleep 1
                    $ini = Read-Ini $P; $run1 = RunValue
                    Result 'S-save' (($ini -contains 'PlainClick=1') -and ($ini -contains "PlainScreens=$($first.Name)") -and ($ini -contains 'StartWithWindows=1') -and $run1) "saved: $(($ini | Select-String 'PlainClick|PlainScreens|StartWithWindows') -join ' ') | Run value='$run1'"
                    Stop-App; [void](Start-App $P); Start-Sleep 1.5; [void](Start-App $P)
                    $h = Wait-Window 'Taskbar Pull settings'
                    $rows = @(Get-ScreenChecks $h)
                    $re = "Plain=$(Get-Check $h 'Plain click') Chosen=$(Get-Check $h 'Only on these screens') Rows=$(($rows | ForEach-Object { "$($_.Name):$($_.On)" }) -join ',') Startup=$(Get-Check $h 'Start with Windows')"
                    Result 'S-reload' ($re -like "Plain=True Chosen=True Rows=$($first.Name):True*Startup=True") "after restart the window shows: $re"
                    Invoke-El $h 'Advanced'; Invoke-El $h 'Game guard'; Invoke-El $h 'General'
                    Set-Check $h 'Start with Windows' $false
                    Invoke-El $h 'OK'; Start-Sleep 1
                    $run2 = RunValue
                    Result 'W-onoff' ($run1 -and -not $run2) "Start with Windows on -> Run value '$run1'; off -> Run value '$run2'"
                    Stop-App
                    RunValueRestore $runBefore
                }
                'Tray' {
                    foreach ($lang in 'en', 'fr') {
                        $P = Join-Path $TestDir "profile-tray-$lang"; Write-Settings $P @{ Language = $lang }
                        [void](Start-App $P); Start-Sleep 1.5
                        $m = Show-TrayMenu
                        if ($m) {
                            $r = [TP]::Rect($m); $name = "tray-menu-$lang-$(if (Test-DarkMode) { 'dark' } else { 'light' }).png"
                            [TP]::ShotRect($r[0], $r[1], $r[2], $r[3], (Join-Path $Shots $name)); HLog "screenshot $name"
                            Close-TrayMenu $m
                        }
                        Result "Tray-$lang" ([bool]$m) "tray menu shown: $([bool]$m)"
                        Stop-App
                    }
                }
                'Keys' {
                    # access-key underlines: hidden in windows opened with the mouse, shown while Alt is down
                    HLog "Windows setting 'Underline access keys': $(if ([TPUi]::CuesAlwaysOn()) { 'on (every window shows them)' } else { 'off' })"
                    $P = Join-Path $TestDir 'profile-keys'; if (Test-Path $P) { Move-Item $P "$P-old-$(Get-Date -Format HHmmss)" }
                    New-Item -ItemType Directory -Force "$P\Roaming\Taskbar Pull" | Out-Null
                    Set-Content "$P\Roaming\Taskbar Pull\settings.ini" "[General]`r`nLanguage=en" -Encoding Unicode   # the welcome window first
                    Send-MouseNudge
                    [void](Start-App $P)
                    Test-Cues (Wait-Window 'Welcome to Taskbar Pull') 'first-run' 'Cancel'     # Cancel also closes the app
                    Start-Sleep 1; Stop-App
                    Write-Settings $P
                    [void](Start-App $P); Start-Sleep 1.5
                    foreach ($it in @(@{ Item = 'Settings'; Title = 'Taskbar Pull settings'; Name = 'settings'; Close = 'Cancel' },
                                      @{ Item = 'About'; Title = 'About Taskbar Pull'; Name = 'about'; Close = 'OK' })) {
                        $m = Show-TrayMenu
                        $pt = if ($m) { [TPUi]::MenuItemPoint($m, $it.Item) } else { $null }
                        if (-not $pt) { if ($m) { Close-TrayMenu $m }; Result "Keys-$($it.Name)" $false "tray menu item '$($it.Item)' not found"; continue }
                        [TP]::Click($pt[0], $pt[1])           # the menu item clicked with the mouse
                        Test-Cues (Wait-Window $it.Title) $it.Name $it.Close
                    }
                    Stop-App
                }
            }
        } catch { Result $step $false "error: $_" }
    }
} finally {
    Stop-App
    if ([TP]::GetForegroundWindow() -ne $fg0 -and [TP]::IsWindow($fg0)) { [void][TP]::Front($fg0) }
    HLog "run value at the end: '$(RunValue)' (before: '$runBefore')"
    RunValueRestore $runBefore
    Remove-Item 'HKCU:\Software\Taskbar Pull tests' -Recurse -ErrorAction SilentlyContinue   # the stand-in key
    [void][TP]::SetCursorPos($cursor0[0], $cursor0[1])
    Start-UserInstance
}
