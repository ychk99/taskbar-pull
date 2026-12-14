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
    [string[]]$Steps = @('FirstRun', 'Settings', 'Tray'),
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
New-Item -ItemType Directory -Force $TestDir, $Shots | Out-Null
$RunKeyPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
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
function Test-DarkMode { (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction SilentlyContinue).AppsUseLightTheme -eq 0 }

# ---- wait until it is safe
$deadline = (Get-Date).AddMinutes($WaitMin)
while ($true) { $s = Test-SafeToTest; if ($s.Ok) { break }; if ((Get-Date) -gt $deadline) { HLog "ABORT: not safe within $WaitMin min ($($s.Why))"; exit 2 }; HLog "waiting: $($s.Why)"; Start-Sleep 30 }
$fg0 = [TP]::GetForegroundWindow()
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
            }
        } catch { Result $step $false "error: $_" }
    }
} finally {
    Stop-App
    if ([TP]::GetForegroundWindow() -ne $fg0 -and [TP]::IsWindow($fg0)) { [void][TP]::Front($fg0) }
    HLog "run value at the end: '$(RunValue)' (before: '$runBefore')"
    RunValueRestore $runBefore
    Start-UserInstance
}
