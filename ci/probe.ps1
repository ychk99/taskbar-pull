# what the taskbar thumbnails show to other programs, and which window is in front after clicks in and around them
param([string]$AppDir, [string]$OutDir)
$TestDir = Join-Path $env:TEMP 'tp-tests'
. "$PSScriptRoot\..\tests\harness.ps1"
New-Item -ItemType Directory -Force $TestDir, $OutDir | Out-Null
$out = "$OutDir\probe.txt"; $script:HLog = $out
Copy-Item "$PSScriptRoot\..\tests\tpwin.ahk" $TestDir -Force
foreach ($n in 'TPTestB', 'TPTestM', 'TPTool') { Copy-Item "$AppDir\TaskbarPull.exe" "$TestDir\$n.exe" -Force }
$screens = Get-Screens
$prim = $screens | Where-Object Primary | Select-Object -First 1
$other = $screens | Where-Object { -not $_.Primary } | Select-Object -First 1
$os = [Environment]::OSVersion.Version.Build
HLog "build $os; other screen $($other.Dev) [$($other.Rect -join ',')] dpi $([TP]::Dpi($other.Mon))"
$busy = "$TestDir\busy.txt"
$watch = Start-Process "$TestDir\TPTool.exe" -ArgumentList "`"$PSScriptRoot\watch.ahk`"", "`"$out`"" -PassThru
function Slow($title, $how = 'plain') {
    Start-Process "$TestDir\TPTestB.exe" -ArgumentList "`"$PSScriptRoot\slow.ahk`"", "`"$title`"", "`"$busy`"", $how | Out-Null
    for ($i = 0; $i -lt 50; $i++) { $h = [TP]::FindWindow('AutoHotkeyGUI', $title); if ($h -ne [IntPtr]::Zero) { return $h }; Start-Sleep -Milliseconds 100 }
}
function Probe([string]$label, [string[]]$points) { Start-Process "$TestDir\TPTool.exe" -ArgumentList (@("`"$PSScriptRoot\probe.ahk`"", "`"$out`"", "`"$label`"") + $points) -Wait }
function Scan([string]$label, [string[]]$more) { Start-Process "$TestDir\TPTool.exe" -ArgumentList (@("`"$PSScriptRoot\scan.ahk`"", "`"$out`"", "`"$label`"") + $more) -Wait }
# the test windows' button: found by UI Automation on Windows 11, by a scan of the taskbar on Windows 10
function FindB {
    $b = Find-TaskbarButton $other.Taskbar 'TPTestB'
    if ($b -or $os -ge 22000) { return $b }
    $t = [TP]::Rect($other.Taskbar); $y = [int](($t[1] + $t[3]) / 2)
    Scan 'taskbar' 'row', "$($t[0] + 4)", "$($t[0] + 1200)", "$y", '12'
    foreach ($l in Get-Content $out -Encoding UTF8 | Select-Object -Last 40) { if ($l -match "\[taskbar\].*TPTestB.*\[(-?\d+),(-?\d+),(-?\d+),(-?\d+)\]") { return [pscustomobject]@{ Name = 'by scan'; Id = ''; X = [int](([int]$matches[1] + [int]$matches[3]) / 2); Y = [int](([int]$matches[2] + [int]$matches[4]) / 2) } } }
    $null
}
function Shot([string]$name) { $r = $other.Rect; [TP]::ShotRect($r[0], $r[3] - [int](($r[3] - $r[1]) / 2), $r[2], $r[3], "$OutDir\$name.png") }
$k = [TP]::Dpi($other.Mon) / 96.0
Add-Type -Name Mv -Namespace P -MemberDefinition '[DllImport("user32.dll")] public static extern void mouse_event(uint f, int dx, int dy, int d, System.IntPtr e);'
# points the mouse somewhere with movements like those of a mouse
function Hover([int]$x, [int]$y) { [void][TP]::SetCursorPos($x - 6, $y); foreach ($i in 1..6) { [P.Mv]::mouse_event(1, 1, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 30 }; [void][TP]::SetCursorPos($x, $y); [P.Mv]::mouse_event(1, 1, 0, 0, [IntPtr]::Zero); [P.Mv]::mouse_event(1, -1, 0, 0, [IntPtr]::Zero) }
function DumpBar($bar) {
    $root = [Windows.Automation.AutomationElement]::FromHandle($bar)
    foreach ($e in $root.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)) { $c = $e.Current; HLog ("   {0} | {1} | {2} | {3} | {4}" -f $c.ControlType.ProgrammaticName, $c.ClassName, $c.Name, $c.AutomationId, $c.BoundingRectangle) }
}
# opens the thumbnails of the B windows on the other screen's taskbar; returns the points of the thumbnails
function Open([int]$count, [switch]$Quiet) {
    $b = FindB
    if (!$b) { HLog 'no button'; if (!$script:Dumped) { $script:Dumped = 1; HLog 'other taskbar'; DumpBar $other.Taskbar; HLog 'main taskbar'; DumpBar $prim.Taskbar; $rr = $other.Rect; [TP]::ShotRect($rr[0], $rr[1], $rr[2], $rr[3], "$OutDir\nobutton.png"); $rr = $prim.Rect; [TP]::ShotRect($rr[0], $rr[1], $rr[2], $rr[3], "$OutDir\nobutton-main.png") }; return $null }
    Send-Click $b.X $b.Y; Start-Sleep -Milliseconds 1200
    $fg = [TP]::GetForegroundWindow(); $cls = [TP]::Cls($fg)
    $w = if ($cls -eq 'TaskListThumbnailWnd') { $fg } else { [TP]::Windows('TaskListThumbnailWnd', $null) | Where-Object { [TP]::IsWindowVisible($_) } | Select-Object -First 1 }
    $pts = @()
    if ($w) { $pts = @(Thumbs10 $b) } else {
        for ($i = 0; $i -lt $count; $i++) { $p = Get-ThumbPoint $b $other $i $count; $pts += [pscustomobject]@{ X = $p.X; Y = $p.Y; XX = [int]($p.X + 72 * $k); XY = [int]($p.Y - 68 * $k) } }
    }
    if (!$Quiet) { if ($os -ge 22000) { Scan 'thumbnails' 'tree', "$($pts[0].X)", "$($pts[0].Y)" } }
    if (!$Quiet) { HLog "open: foreground [$cls]; thumbnails $(($pts | ForEach-Object { "$($_.X),$($_.Y)" }) -join ' ')" }
    , $pts
}
# thumbnails of Windows 10 above a taskbar button, from UI Automation
function Thumbs10($b) {
    Scan 'items' 'tree', "$($b.X)", "$($b.Y - [int](60 * $k))"
    $l = @(Get-Content $out -Encoding UTF8 | Select-Object -Last 14); $from = 0
    for ($i = 0; $i -lt $l.Count; $i++) { if ($l[$i] -match '\[items\] control view') { $from = $i } }
    for ($i = $from; $i -lt $l.Count; $i++) { if ($l[$i] -match "\[items\].*type 50007 \[(-?\d+),(-?\d+),(-?\d+),(-?\d+)\]") { $q = [int]$matches[1], [int]$matches[2], [int]$matches[3], [int]$matches[4]; [pscustomobject]@{ X = [int](($q[0] + $q[2]) / 2); Y = [int](($q[1] + $q[3]) / 2) + 20; XX = [int]($q[2] - 16 * $k); XY = [int]($q[1] + 16 * $k) } } }
}
# the place of a single thumbnail
function One($b) { if ($os -lt 22000) { return @(Thumbs10 $b)[0] }; $q = Get-ThumbPoint $b $other 0 1; [pscustomobject]@{ X = $q.X; Y = $q.Y; XX = [int]($q.X + 72 * $k); XY = [int]($q.Y - 68 * $k) } }
function Step([string]$t) { HLog "---- $t" }
function Idle { Start-Sleep -Milliseconds 2500; Close-Flyout; Start-Sleep -Milliseconds 500 }

function Trace([string]$label, [string[]]$more) { Start-Process "$TestDir\TPTool.exe" -ArgumentList (@("`"$PSScriptRoot\trace.ahk`"", "`"$out`"", "`"$label`"") + $more) -Wait }
function Edges([string]$label, $x, $y) { Start-Process "$TestDir\TPTool.exe" -ArgumentList "`"$PSScriptRoot\edges.ahk`"", "`"$out`"", "`"$label`"", "$x", "$y" -Wait }
$m = Start-TestWindow 'TPTestM' 'Taskbar Pull test M'; Set-TestWindow $m $prim; Start-Sleep 2
$r = $other.Rect; $away = @{ X = $r[0] + [int](200 * $k); Y = $r[3] - [int](400 * $k) }
$b1 = $b2 = [IntPtr]::Zero
# points at the only thumbnail above the button of the B window; returns the point
function Point { $script:b = FindB; if (!$script:b) { HLog 'no button'; return $null }; Hover $script:b.X $script:b.Y; Start-Sleep -Milliseconds 1500; $q = One $script:b; if (!$q) { HLog 'no thumbnail'; return $null }; Hover $q.X $q.Y; Start-Sleep -Milliseconds 500; $q }
function Away { Hover $away.X $away.Y; Start-Sleep -Milliseconds 1500 }
function EndB { Get-Process TPTestB -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 1 }

Step 'M a click below the thumbnail, inside its window (M active, then the window of the thumbnail active)'
$b1 = Start-TestWindow 'TPTestB' 'Taskbar Pull test B3'; Set-TestWindow $b1 $prim; Start-Sleep 1
foreach ($w in $m, $b1) {
    [void][TP]::Front($w); Start-Sleep -Milliseconds 500
    $q = Point; if ($q) { $y = $script:b.Y - [int](30 * $k); Hover $q.X $y; Start-Sleep -Milliseconds 300; Shot "M-$([TP]::Text($w).Split(' ')[-1])"; Trace "below the thumbnail, $([TP]::Text($w)) active" "$($q.X)", "$y", '80', '2500' }; Away
}
foreach ($hold in 200, 350, 700) {
    Step "XD the x pressed, the mouse leaves after 20 ms and lets go elsewhere after $hold ms (M active)"
    [void][TP]::Front($m); Start-Sleep -Milliseconds 500
    $q = Point; if ($q) { Hover $q.XX $q.XY; Start-Sleep -Milliseconds 400; Trace "x pressed, released elsewhere after $hold ms" "$($q.XX)", "$($q.XY)", "$hold", '2500', '20', "$($away.X)", "$($away.Y)" }; Away
    HLog "window left: $([TP]::IsWindow($b1))"
}
EndB
Start-Process "$TestDir\TPTestB.exe" -ArgumentList "`"$PSScriptRoot\bar.ahk`"", "`"Taskbar Pull test bar`"", "`"$out`"" | Out-Null; Start-Sleep 4
$b1 = [TP]::FindWindow('AutoHotkeyGUI', 'Taskbar Pull test bar'); Set-TestWindow $b1 $prim
foreach ($hold in 200, 350, 700) {
    Step "BD a button under the thumbnail pressed, the mouse leaves after 20 ms and lets go elsewhere after $hold ms (M active)"
    [void][TP]::Front($m); Start-Sleep -Milliseconds 500
    $q = Point; if ($q) { $by = $script:b.Y - [int](52 * $k); Hover $q.X $by; Start-Sleep -Milliseconds 400; Trace "button pressed, released elsewhere after $hold ms" "$($q.X)", "$by", "$hold", '2500', '20', "$($away.X)", "$($away.Y)" }; Away
}
EndB
Idle
foreach ($h in $b1, $b2, $m) { [void][TP]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) }
Stop-Process -Id $watch.Id -ErrorAction SilentlyContinue
