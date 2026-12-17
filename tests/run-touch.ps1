# Windows PowerShell 5.1. Test the touch path without clicking or changing focus.
# powershell -NoProfile -File tests\run-touch.ps1 -AppDir dist\stage\TaskbarPull
param([Parameter(Mandatory)] [string]$AppDir)
$ErrorActionPreference = 'Stop'
$AppDir = (Resolve-Path $AppDir).Path
. "$PSScriptRoot\harness.ps1"
$dir = Join-Path $env:TEMP "tp-touch-tests-$PID"
New-Item -ItemType Directory -Force "$dir\lib" | Out-Null
Copy-Item "$AppDir\lib\*.ahk" "$dir\lib"
Copy-Item "$PSScriptRoot\touch-cases.ahk" $dir
$bad = 0
$tested = 0
foreach ($screen in Get-Screens) {
    $root = [Windows.Automation.AutomationElement]::FromHandle($screen.Taskbar)
    $cond = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ClassNameProperty, 'Taskbar.TaskListButtonAutomationPeer')
    $buttons = $root.FindAll([Windows.Automation.TreeScope]::Descendants, $cond)
    if (!$buttons.Count) { continue }
    $r = $buttons.Item([int][Math]::Floor($buttons.Count / 2)).Current.BoundingRectangle
    $x = [int]($r.X + $r.Width / 2)
    $y = [int]($r.Y + $r.Height / 2)
    $tray = $root.Current.BoundingRectangle
    $tx = [int]($tray.Right - 6)
    $ty = [int]($tray.Y + $tray.Height / 2)
    Write-Output "Testing $($screen.Dev)"
    $result = & "$AppDir\TaskbarPull.exe" /ErrorStdOut "$dir\touch-cases.ahk" $x $y $tx $ty $screen.Taskbar.ToInt64() 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -or $result -notmatch 'Passed \d+, failed 0') { $bad++ }
    Write-Output $result
    $tested++
}
if (!$tested) { throw 'No visible Windows 11 taskbar with app buttons.' }
if ($bad) { throw "$bad taskbar test runs failed." }
