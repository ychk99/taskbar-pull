<#
  Runs the live click tests:  powershell -File tests\run-cases.ps1 -AppDir dist\stage\TaskbarPull -Cases 1,2,3
  Writes a transcript to -Out. Waits (up to -WaitMin minutes) for the user to be idle >= 2 min with no
  game or full-screen app in front, stops the user's own "Taskbar Pull" task for the burst and starts
  it again afterwards. Aborts at once if the user touches mouse/keyboard during a burst.
  -SlowDiskMs 2500 tests a copy of the app for which each write of its log takes that long, as on a PC whose disk is busy.
#>
param(
    [Parameter(Mandatory)] [string]$AppDir,
    [string[]]$Cases = @('1', '2', '3', '4a', '4b', '4c', '4d', '5', '5a', '5b', '5c', '5d', '5e', '6', '7', '8', 'P', 'P2', 'F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'G1', 'G2', 'T'),
    [string]$Out,
    [int]$WaitMin = 90,
    [int]$SlowDiskMs,
    [switch]$NoUserInstance
)
$Cases = @($Cases -split ',' | Where-Object { $_ })
$TestDir = Join-Path $env:TEMP 'tp-tests'
if (!$Out) { $Out = Join-Path $PSScriptRoot '..\dist\test-results.txt' }
. "$PSScriptRoot\harness.ps1"
$AppDir = (Resolve-Path $AppDir).Path
$script:HLog = $Out
New-Item -ItemType Directory -Force $TestDir | Out-Null
Copy-Item "$PSScriptRoot\tpwin.ahk" $TestDir -Force
foreach ($n in 'TPTestA', 'TPTestB', 'TPTestC', 'TPTestM', 'TPTestF') { Copy-Item "$AppDir\TaskbarPull.exe" "$TestDir\$n.exe" -Force }
$Profile = Join-Path $TestDir 'profile'
if ($SlowDiskMs) {
    $slow = Join-Path $TestDir 'slow-disk'; New-Item -ItemType Directory -Force $slow | Out-Null; Copy-Item "$AppDir\*" $slow -Recurse -Force
    $f = "$slow\lib\Log.ahk"; $txt = [IO.File]::ReadAllText($f); $new = $txt.Replace('FileAppend(', 'SlowAppend(')
    if ($new -eq $txt) { throw 'no write to slow down in lib\Log.ahk: not testing' }
    $new += "`nSlowAppend(text, file, enc) {`n    DllCall(`"Sleep`", `"uint`", $SlowDiskMs)      `; nothing else runs meanwhile, as in a write that waits for the disk`n    FileAppend(text, file, enc)`n}`n"
    [IO.File]::WriteAllText($f, $new, (New-Object System.Text.UTF8Encoding $true)); $AppDir = $slow
}

# ---- wait until it is safe
$deadline = (Get-Date).AddMinutes($WaitMin)
while ($true) {
    $s = Test-SafeToTest
    if ($s.Ok) { break }
    if ((Get-Date) -gt $deadline) { HLog "ABORT: not safe to test within $WaitMin min ($($s.Why))"; exit 2 }
    HLog "waiting: $($s.Why)"; Start-Sleep 30
}
Close-Start
$screens = Get-Screens
$prim = $screens | Where-Object Primary | Select-Object -First 1
$other = $screens | Where-Object { -not $_.Primary } | Sort-Object { $_.Rect[0] } | Select-Object -First 1
HLog ("screens: " + (($screens | ForEach-Object { "$($_.Dev) [$($_.Rect -join ',')]$(if ($_.Primary) {' primary'})" }) -join ' | '))
if (-not $other) { HLog 'ABORT: needs a second screen with a taskbar'; exit 2 }
$cursor0 = [TP]::Cursor(); $fg0 = [TP]::GetForegroundWindow()
HLog "user idle $($s.IdleSec) s; foreground before: $($s.Fg.Exe) `"$($s.Fg.Title)`""

$results = [ordered]@{}
function Result($case, [bool]$pass, [string]$detail) { $results[$case] = "$(if ($pass) {'PASS'} else {'FAIL'}) $detail"; HLog "RESULT $case $(if ($pass) {'PASS'} else {'FAIL'}) $detail" }
function LogSince([datetime]$t) { $k = $t.AddSeconds(-1).ToString('yyyy-MM-dd HH:mm:ss'); Get-AppLog $Profile | ForEach-Object { $_.TrimStart([char]0xFEFF) } | Where-Object { $_ -match '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d' -and $_.Substring(0, 19) -ge $k } }
function Btn($scr, $exe) { $b = Find-TaskbarButton $scr.Taskbar $exe; if (-not $b) { throw "no taskbar button for $exe on $($scr.Dev)" }; $b }
function Settle([int]$ms = 900) { Start-Sleep -Milliseconds $ms }
# waits for a window to be on a screen, for up to 5 s: on a busy PC the first tap after the app's start takes a while
function Wait-On($h, $scr) {
    for ($i = 0; $i -lt 50; $i++) { $st = Get-WinState $h; if ($st.State -ne 'minimized' -and $st.Screen -eq $scr.Dev) { break }; Settle 100 }
    Settle 400; Get-WinState $h
}
# thumbnail number $i of $n above button $b on the other screen's taskbar, once the thumbnails are open (a busy PC takes
# seconds to open them): they are there three times in a row
function Thumb([string]$title, $b, [int]$i, [int]$n) {
    $seen = 0
    for ($k = 0; $k -lt 40; $k++) {
        $th = Find-Thumbnail $title; if (-not $th) { $th = Get-ThumbPoint $b $other $i $n }
        if ([TP]::Place($th.X, $th.Y) -eq 'thumbnails') { if (++$seen -eq 3) { return $th } } else { $seen = 0 }
        Settle 150
    }
    throw "the thumbnails of '$title' did not open"
}
# points at the button of an app that has one window until its thumbnail opens, then at the thumbnail; returns it
function Open-Thumb([string]$title, [string]$exe) {
    $b = Btn $other $exe; Send-Point $b.X $b.Y; Settle 1500
    $th = Thumb $title $b 0 1; Send-Point $th.X $th.Y; Settle 400; $th
}
# Windows 10 and Windows 11 25H2 close a thumbnail that opened by pointing at a button as soon as a key is pressed, Alt
# included: there the cases that click on one (5b, 5c, 5d) do it without Alt, with plain click on. Looked at once, before the first of them
$AltCloses = $null
function Test-AltCloses {
    if ($null -eq $script:AltCloses) {
        $th = Open-Thumb 'Taskbar Pull test M' 'TPTestM'
        [TP]::Key(0x12, $false); Settle 600; $script:AltCloses = [TP]::Place($th.X, $th.Y) -ne 'thumbnails'
        [TP]::Key(0xE8, $false); [TP]::Key(0xE8, $true); [TP]::Key(0x12, $true)
        HLog "a thumbnail that opened by pointing closes when Alt is pressed: $(if ($script:AltCloses) { 'yes, clicked without Alt' } else { 'no' })"
        [void](Click-Desktop); Settle 300
    }
    $script:AltCloses
}
function Click-OpenThumb([int]$x, [int]$y) { if ($AltCloses) { Send-Click $x $y } else { Send-Click $x $y -Alt } }
function Restart-App([hashtable]$General = @{}, [hashtable]$Guard = @{}) {
    Stop-App; Write-Settings $Profile $General $Guard; $t0 = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss.fff'); [void](Start-App $Profile)
    # it lists the screens at the end of its start, which takes seconds on a busy PC, and minutes on one that is out of memory
    for ($i = 0; -not (Get-AppLog $Profile | Where-Object { $_ -like '*`[start`] screens:*' -and $_.TrimStart([char]0xFEFF).Substring(0, 23) -ge $t0 }); $i++) {
        if ($i -ge 1200) { throw 'the app under test did not start' }
        Start-Sleep -Milliseconds 100
    }
    Start-Sleep -Milliseconds 1200
}

if (-not $NoUserInstance) { Stop-UserInstance }
$wins = @{}; $finger = $false
try {
    Restart-App
    $wins.A = Start-TestWindow 'TPTestA' 'Taskbar Pull test A'
    $wins.M = Start-TestWindow 'TPTestM' 'Taskbar Pull test M' 'menu'
    $wins.B1 = Start-TestWindow 'TPTestB' 'Taskbar Pull test B1'
    $wins.B2 = Start-TestWindow 'TPTestB' 'Taskbar Pull test B2'
    foreach ($k in 'M', 'B1', 'B2') { Set-TestWindow $wins[$k] $prim }
    Set-TestWindow $wins.A $prim
    [void][TP]::Front($wins.M)          # the tests' keys go to a test window
    Start-Sleep 1
    foreach ($c in $Cases) {
        if (-not (Test-NoUserInput)) { HLog 'ABORT: user input detected during the burst'; break }
        $fgNow = Get-ForegroundInfo
        if (($GameExes -contains $fgNow.Exe) -or ($fgNow.Full -and $fgNow.Exe -notlike 'TPTest*' -and $fgNow.Exe -ne 'explorer.exe')) { HLog "ABORT: $($fgNow.Exe) full-screen/game in front"; break }
        if (-not [TP]::InputWorks()) { HLog "ABORT: Windows drops the tests' clicks while $($fgNow.Exe) is in front (it has administrator rights and the tests have none)"; break }
        # each case starts with no request open from the one before it
        if (-not (Click-Desktop) -and $c -ne $Cases[0]) { Start-Sleep 9 }
        # taps with a finger do something with plain click on
        if (($c -like 'F*') -ne $finger) { $finger = !$finger; if ($finger) { Restart-App @{ PlainClick = 1; PlainScreens = '*' } } else { Restart-App } }
        $t = Get-Date
        try {
            switch ($c) {
                '1' {   # minimized window -> Alt+click its button on the other screen's taskbar
                    Set-TestWindow $wins.A $prim 'min'; Settle 400
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y -Alt; Settle
                    $st = Get-WinState $wins.A
                    Result $c ($st.State -eq 'normal' -and $st.Screen -eq $other.Dev) "A: $($st.State) on $($st.Screen) [$($st.Rect)] fg=$($st.Foreground)"
                }
                '2' {   # maximized background window -> other screen, maximized there
                    Set-TestWindow $wins.A $prim 'max'; [void][TP]::Front($wins.M); Settle 400
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y -Alt; Settle
                    $st = Get-WinState $wins.A
                    Result $c ($st.State -eq 'maximized' -and $st.Screen -eq $other.Dev) "A: $($st.State) on $($st.Screen) [$($st.Rect)] fg=$($st.Foreground)"
                }
                '3' {   # normal background window on the other screen -> primary screen
                    Set-TestWindow $wins.A $other 'normal'; [void][TP]::Front($wins.M); Settle 400
                    $b = Btn $prim 'TPTestA'; Send-Click $b.X $b.Y -Alt; Settle
                    $st = Get-WinState $wins.A
                    Result $c ($st.State -eq 'normal' -and $st.Screen -eq $prim.Dev) "A: $($st.State) on $($st.Screen) [$($st.Rect)] fg=$($st.Foreground)"
                }
                '4a' {  # active window on the primary screen, Alt+click its button on the other taskbar
                    Set-TestWindow $wins.A $prim 'normal'; [void][TP]::Front($wins.A); Settle 400
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y -Alt; Settle 1100
                    $st = Get-WinState $wins.A
                    Result $c ($st.State -eq 'normal' -and $st.Screen -eq $other.Dev) "A: $($st.State) on $($st.Screen) [$($st.Rect)] fg=$($st.Foreground)"
                }
                '4b' {  # active window already on the clicked screen: the normal minimize is left alone
                    Set-TestWindow $wins.A $other 'normal'; [void][TP]::Front($wins.A); Settle 400
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y -Alt; Settle
                    $st = Get-WinState $wins.A
                    Result $c ($st.State -eq 'minimized') "A: $($st.State) on $($st.Screen)"
                }
                { $_ -in '4c', '4d' } {  # the desktop (4c) or a taskbar (4d) in front: a click on the button of the window used last does not minimize it
                    Set-TestWindow $wins.A $prim 'normal'; [void][TP]::Front($wins.A); Settle 400
                    if ($c -eq '4c') { Front-Desktop } else { [void][TP]::Front($other.Taskbar) }; Settle 600
                    $front = [TP]::Cls([TP]::GetForegroundWindow())
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y -Alt; Settle
                    $st = Get-WinState $wins.A
                    Result $c ($front -in 'Progman', 'WorkerW', 'Shell_TrayWnd', 'Shell_SecondaryTrayWnd' -and $st.State -eq 'normal' -and $st.Screen -eq $other.Dev) "[$front] in front before; A: $($st.State) on $($st.Screen) [$($st.Rect)] fg=$($st.Foreground)"
                }
                '5' {   # combined button: Alt+click opens the flyout, plain click on B2's thumbnail
                    Set-TestWindow $wins.B1 $prim; Set-TestWindow $wins.B2 $prim; [void][TP]::Front($wins.M); Settle 400
                    $b = Btn $other 'TPTestB'; Send-Click $b.X $b.Y -Alt; Settle 1200
                    $th = Thumb 'Taskbar Pull test B2' $b 1 2; Send-Click $th.X $th.Y; Settle
                    $st = Get-WinState $wins.B2
                    Result $c ($st.Screen -eq $other.Dev -and $st.State -ne 'minimized') "B2: $($st.State) on $($st.Screen) fg=$($st.Foreground) (thumbnail at $($th.X),$($th.Y))"
                }
                '5a' {  # the same, plain click on the thumbnail of B1, which is the active window
                    Set-TestWindow $wins.B1 $prim; Set-TestWindow $wins.B2 $prim; [void][TP]::Front($wins.B1); Settle 400
                    $b = Btn $other 'TPTestB'; Send-Click $b.X $b.Y -Alt; Settle 1200
                    $th = Thumb 'Taskbar Pull test B1' $b 0 2; Send-Click $th.X $th.Y; Settle
                    $st = Get-WinState $wins.B1
                    Result $c ($st.Screen -eq $other.Dev -and $st.State -ne 'minimized') "B1: $($st.State) on $($st.Screen) fg=$($st.Foreground) (thumbnail at $($th.X),$($th.Y))"
                }
                '5b' {  # the active window is its app's only one: its thumbnail opens by pointing at the button, Alt+click on it
                    if (Test-AltCloses) { Restart-App @{ PlainClick = 1; PlainScreens = '*' } }
                    Set-TestWindow $wins.A $prim 'normal'; [void][TP]::Front($wins.A); Settle 400
                    $th = Open-Thumb 'Taskbar Pull test A' 'TPTestA'; Click-OpenThumb $th.X $th.Y; Settle
                    $st = Get-WinState $wins.A
                    Result $c ($st.Screen -eq $other.Dev -and $st.State -ne 'minimized') "A: $($st.State) on $($st.Screen) fg=$($st.Foreground) (thumbnail at $($th.X),$($th.Y))"
                }
                { $_ -in '5c', '5d' } {  # Alt+click on the x of a thumbnail: C closes, and M, active before (5c) or brought forward by Windows instead of C (5d), is not moved
                    if (Test-AltCloses) { Restart-App @{ PlainClick = 1; PlainScreens = '*' } }
                    $wins.C = Start-TestWindow 'TPTestC' 'Taskbar Pull test C'
                    Set-TestWindow $wins.C $prim; Set-TestWindow $wins.M $prim; [void][TP]::Front($wins.C); [void][TP]::Front($wins.M)
                    if ($c -eq '5d') { [void][TP]::Front($wins.C) }
                    Settle 400; $before = Get-WinState $wins.M
                    $th = Open-Thumb 'Taskbar Pull test C' 'TPTestC'; Send-Point $th.CloseX $th.CloseY; Settle 400
                    Click-OpenThumb $th.CloseX $th.CloseY; Settle 1200
                    $st = Get-WinState $wins.M; $closed = -not [TP]::IsWindow($wins.C)
                    Result $c ($closed -and $st.Rect -eq $before.Rect) "C closed: $closed; M: $($st.State) on $($st.Screen) [$($st.Rect)], before [$($before.Rect)] fg=$($st.Foreground) (x at $($th.CloseX),$($th.CloseY))"
                }
                '5e' {  # plain click opens the flyout, then Alt+click directly on B1's thumbnail
                    Set-TestWindow $wins.B1 $prim; Set-TestWindow $wins.B2 $prim; [void][TP]::Front($wins.M); Settle 400
                    $b = Btn $other 'TPTestB'; Send-Click $b.X $b.Y; Settle 1200
                    $th = Thumb 'Taskbar Pull test B1' $b 0 2; Send-Click $th.X $th.Y -Alt; Settle
                    $st = Get-WinState $wins.B1
                    Result $c ($st.Screen -eq $other.Dev -and $st.State -ne 'minimized') "B1: $($st.State) on $($st.Screen) fg=$($st.Foreground)"
                }
                '6' {   # plain click with plain click off: normal Windows behaviour
                    Set-TestWindow $wins.A $prim 'min'; Settle 400
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y; Settle
                    $st = Get-WinState $wins.A
                    Result $c ($st.State -eq 'normal' -and $st.Screen -eq $prim.Dev) "A: $($st.State) on $($st.Screen) (not moved)"
                }
                '7' {   # Alt+click inside a window: passed through, nothing moves
                    Set-TestWindow $wins.A $prim 'normal'; [void][TP]::Front($wins.A); Settle 400
                    $r = [TP]::Rect($wins.A); $before = Get-WinState $wins.A
                    Send-Click ($r[0] + 300) ($r[1] + 300) -Alt; Settle
                    $st = Get-WinState $wins.A
                    Result $c ($st.Rect -eq $before.Rect -and $st.Screen -eq $prim.Dev) "A at [$($st.Rect)], before [$($before.Rect)]"
                }
                '8' {   # window with a classic menu bar: moved, and not left in menu mode
                    Set-TestWindow $wins.M $prim 'normal'; [void][TP]::Front($wins.A); Settle 400
                    $b = Btn $other 'TPTestM'; Send-Click $b.X $b.Y -Alt; Settle 1200
                    $st = Get-WinState $wins.M
                    $menu = (LogSince $t | Where-Object { $_ -like '*`[menu`] Alt released*' } | Select-Object -Last 1)
                    Result $c ($st.Screen -eq $other.Dev -and $menu -like '*menu mode: no*') "M on $($st.Screen); $menu"
                }
                'P' {   # plain click on every screen
                    Restart-App @{ PlainClick = 1; PlainScreens = '*' }
                    Set-TestWindow $wins.A $prim 'min'; Settle 400
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y; Settle
                    $st = Get-WinState $wins.A
                    Result $c ($st.State -eq 'normal' -and $st.Screen -eq $other.Dev) "A: $($st.State) on $($st.Screen)"
                }
                'P2' {  # plain click only on the primary screen (chosen by name)
                    $line = (Get-AppLog $Profile | Where-Object { $_ -like '*] screens:*' } | Select-Object -Last 1)
                    $name = ([regex]::Matches($line, '"([^"]+)" \(([^,]*), ([^)]+)\)') | Where-Object { $_.Groups[3].Value -eq $prim.Dev } | Select-Object -First 1).Groups[1].Value
                    Restart-App @{ PlainClick = 1; PlainScreens = $name }
                    Set-TestWindow $wins.A $prim 'min'; Settle 400
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y; Settle
                    $st1 = Get-WinState $wins.A
                    Set-TestWindow $wins.A $other 'min'; Settle 400
                    $b = Btn $prim 'TPTestA'; Send-Click $b.X $b.Y; Settle
                    $st2 = Get-WinState $wins.A
                    Result $c ($st1.Screen -eq $prim.Dev -and $st2.Screen -eq $prim.Dev) "PlainScreens=$name; click on other taskbar -> A on $($st1.Screen) (not pulled); A on other screen + click on primary taskbar -> A on $($st2.Screen) (pulled)"
                    Restart-App
                }
                { $_ -in 'F1', 'F2', 'F3', 'F4' } {  # a tap on a button of another screen's taskbar: minimized window (F1), active window (F2), background window, back to the primary screen (F3), the window used last with the desktop in front (F4)
                    $from, $to = if ($c -eq 'F3') { $other, $prim } else { $prim, $other }
                    Set-TestWindow $wins.A $from $(if ($c -eq 'F1') { 'min' } else { 'normal' })
                    if ($c -ne 'F1') { [void][TP]::Front($(if ($c -eq 'F3') { $wins.M } else { $wins.A })) }
                    if ($c -eq 'F4') { Settle 400; Front-Desktop }; Settle 600
                    $front = [TP]::Cls([TP]::GetForegroundWindow()); $p = [TP]::Cursor() -join ','
                    $b = Btn $to 'TPTestA'; Send-Tap $b.X $b.Y; $ms = [TP]::TapMs
                    $st = Wait-On $wins.A $to
                    Result $c ($st.State -eq 'normal' -and $st.Screen -eq $to.Dev) "[$front] in front before; A: $($st.State) on $($st.Screen) [$($st.Rect)] fg=$($st.Foreground); tap of $ms ms; mouse at $p, then $([TP]::Cursor() -join ',')"
                }
                { $_ -in 'F5', 'F6' } {  # a tap on a combined button opens the thumbnails, a tap on one of them: B2 in the background (F5), B1, the active window (F6)
                    $k, $i = if ($c -eq 'F5') { 'B2', 1 } else { 'B1', 0 }
                    Set-TestWindow $wins.B1 $prim; Set-TestWindow $wins.B2 $prim; [void][TP]::Front($(if ($c -eq 'F5') { $wins.M } else { $wins.B1 })); Settle 600
                    $b = Btn $other 'TPTestB'; Send-Tap $b.X $b.Y; $ms = [TP]::TapMs; Settle 1200
                    $th = Thumb "Taskbar Pull test $k" $b $i 2; Send-Tap $th.X $th.Y
                    $st = Wait-On $wins[$k] $other
                    Result $c ($st.Screen -eq $other.Dev -and $st.State -ne 'minimized') "$k`: $($st.State) on $($st.Screen) fg=$($st.Foreground); taps of $ms and $([TP]::TapMs) ms (thumbnail at $($th.X),$($th.Y))"
                }
                'G1' {  # full-screen test window in front, Alt+click another window's button
                    $kl = Join-Path $TestDir 'F-keys.txt'; Remove-Item $kl -ErrorAction SilentlyContinue
                    if (-not $wins.F) { $wins.F = Start-TestWindow 'TPTestF' 'Taskbar Pull test F' 'full' $kl }
                    $r = $prim.Rect; [void][TP]::SetWindowPos($wins.F, [IntPtr]::Zero, $r[0], $r[1], $r[2] - $r[0], $r[3] - $r[1], 0x14)
                    Set-TestWindow $wins.A $prim 'min'; [void][TP]::Front($wins.F); Settle 600
                    Add-Content $kl "--- G1 burst"
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y -Alt; Settle 1200
                    $keys = Get-Content $kl | Where-Object { $_ -match 'vkE8|vk1B' }
                    $st = Get-WinState $wins.A
                    Result $c (-not $keys -and $st.Screen -eq $other.Dev) "F received vkE8/Esc: $(if ($keys) { $keys -join '; ' } else { 'none' }); A moved to $($st.Screen); F log: $((Get-Content $kl) -join ' / ')"
                }
                'G2' {  # A in front, Alt+click the full-screen window's own button
                    $kl = Join-Path $TestDir 'F-keys.txt'
                    Set-TestWindow $wins.A $prim 'normal'; [void][TP]::Front($wins.A); Settle 500
                    Add-Content $kl "--- G2 burst"
                    $b = Btn $prim 'TPTestF'; Send-Click $b.X $b.Y -Alt; Settle 1200
                    $since = (Get-Content $kl) -join "`n"; $since = $since.Substring($since.LastIndexOf('--- G2'))
                    $bad = $since -split "`n" | Where-Object { $_ -match 'vkE8|vk1B' }
                    $skip = LogSince $t | Where-Object { $_ -like '*skipped mask key*' -or $_ -like '*Esc skipped*' } | Select-Object -First 2
                    Result $c (-not $bad) "F received vkE8/Esc: $(if ($bad) { $bad -join '; ' } else { 'none' }); app: $($skip -join ' | ')"
                    [void][TP]::PostMessage($wins.F, 0x10, [IntPtr]::Zero, [IntPtr]::Zero); $wins.Remove('F')
                }
                'T' {   # tray menu: Enabled off -> Alt+click does nothing; on again -> works
                    $main = Get-AppWindow
                    function Toggle-Tray {
                        [TP]::SetCursorPos($cursor0[0], $cursor0[1]) | Out-Null
                        [void][TP]::PostMessage($main, 0x404, [IntPtr]0x404, [IntPtr]0x205); Start-Sleep -Milliseconds 700   # AHK_NOTIFYICON, WM_RBUTTONUP
                        # the menu is open and in front: its "&Enabled" item answers to the E key
                        $menu = [TP]::Windows('#32768', $null) | Where-Object { [TP]::IsWindowVisible($_) } | Select-Object -First 1
                        $fgPid = [uint32]0; [void][TP]::GetWindowThreadProcessId([TP]::GetForegroundWindow(), [ref]$fgPid)
                        if (-not $menu -or (Get-Process -Id $fgPid).Path -notlike "$AppDir*") { throw 'the tray menu did not open in front' }
                        [TP]::Key(0x45, $false); [TP]::Key(0x45, $true); Start-Sleep -Milliseconds 500
                    }
                    Toggle-Tray
                    Set-TestWindow $wins.A $prim 'min'; Settle 300
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y -Alt; Settle
                    $off = Get-WinState $wins.A
                    Toggle-Tray
                    Set-TestWindow $wins.A $prim 'min'; Settle 300
                    $b = Btn $other 'TPTestA'; Send-Click $b.X $b.Y -Alt; Settle
                    $on = Get-WinState $wins.A
                    $tl = LogSince $t | Where-Object { $_ -like '*`[tray`]*' }
                    Result $c ($off.Screen -eq $prim.Dev -and $on.Screen -eq $other.Dev) "disabled: A restored on $($off.Screen) (not moved); enabled again: A on $($on.Screen); $($tl -join ' | ')"
                }
            }
        } catch {
            if ("$_" -eq 'somebody uses the PC') { HLog "ABORT: somebody uses the PC (case $c not finished)"; break }
            Result $c $false "error: $_"
        }
        HLog ("app log: " + ((LogSince $t | Where-Object { $_ -match '\[(trigger|move|decide|plain|pass|menu|flyout|cancel|tray|error)\]' }) -join "`n    "))
        if ($wins.C) { [void][TP]::PostMessage($wins.C, 0x10, [IntPtr]::Zero, [IntPtr]::Zero); $wins.Remove('C') }
        if ($AltCloses -and $c -in '5b', '5c', '5d') { Restart-App }          # they ran with plain click on
        [TP]::SetCursorPos($cursor0[0], $cursor0[1]) | Out-Null
    }
} catch {
    HLog "ABORT: $_"; throw
} finally {
    $unused = Test-NoUserInput
    foreach ($h in $wins.Values) { [void][TP]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) }
    Start-Sleep 1; Get-Process TPTest* -ErrorAction SilentlyContinue | Stop-Process   # test windows that ignored WM_CLOSE
    Stop-App
    if ($unused) { [void][TP]::SetCursorPos($cursor0[0], $cursor0[1]); [void][TP]::Front($fg0) }
    if (-not $NoUserInstance) { Start-UserInstance }
    HLog ("SUMMARY " + (($results.Keys | ForEach-Object { "$_=$($results[$_].Split(' ')[0])" }) -join ' '))
}
