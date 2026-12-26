# opens the thumbnails of two test windows on the second screen's taskbar and takes pictures of them
param([string]$AppDir, [string]$OutDir)
$TestDir = Join-Path $env:TEMP 'tp-tests'
. "$PSScriptRoot\..\tests\harness.ps1"
New-Item -ItemType Directory -Force $TestDir, $OutDir | Out-Null
Copy-Item "$PSScriptRoot\..\tests\tpwin.ahk" $TestDir -Force
foreach ($n in 'TPTestB', 'TPTestM') { Copy-Item "$AppDir\TaskbarPull.exe" "$TestDir\$n.exe" -Force }
$screens = Get-Screens
$screens | ForEach-Object { HLog "taskbar on $($_.Dev) [$($_.Rect -join ',')] work [$($_.Work -join ',')] primary $($_.Primary) dpi $([TP]::Dpi($_.Mon))" }
$prim = $screens | Where-Object Primary | Select-Object -First 1
$other = $screens | Where-Object { -not $_.Primary } | Select-Object -First 1
$b1 = Start-TestWindow 'TPTestB' 'Taskbar Pull test B1'; $b2 = Start-TestWindow 'TPTestB' 'Taskbar Pull test B2'; $m = Start-TestWindow 'TPTestM' 'Taskbar Pull test M'
foreach ($h in $b1, $b2, $m) { Set-TestWindow $h $prim }
Start-Sleep 2
foreach ($s in $prim, $other) {
    $r = $s.Rect
    $b = Find-TaskbarButton $s.Taskbar 'TPTestB'
    HLog "button on $($s.Dev): $($b.Name) | $($b.Id) | $($b.X),$($b.Y)"
    if (!$b) { [TP]::ShotRect($r[0], $r[1], $r[2], $r[3], "$OutDir\$($s.Dev.Trim('\.'))-none.png"); continue }
    Send-Click $b.X $b.Y; Start-Sleep -Milliseconds 1500
    HLog "foreground after the click: $([TP]::Cls([TP]::GetForegroundWindow())) '$([TP]::Text([TP]::GetForegroundWindow()))'"
    Dump-Flyout
    $t = Find-Thumbnail 'Taskbar Pull test B1'; HLog "thumbnail by UI Automation: $($t.X),$($t.Y); by layout: $((Get-ThumbPoint $b $s 0 2).X),$((Get-ThumbPoint $b $s 0 2).Y)"
    [TP]::ShotRect($r[0], $r[3] - [int](($r[3] - $r[1]) / 2), $r[2], $r[3], "$OutDir\$($s.Dev.Trim('\.'))-flyout.png")
    Close-Flyout
    HLog "foreground after Esc: $([TP]::Cls([TP]::GetForegroundWindow())) '$([TP]::Text([TP]::GetForegroundWindow()))'"
    Start-Sleep 1
}
foreach ($h in $b1, $b2, $m) { [void][TP]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) }
