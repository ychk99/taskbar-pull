# the code-only touch cases while a virtual touchscreen is there, and what Windows says about that touchscreen
param([string]$AppDir)
$TestDir = Join-Path $env:TEMP 'tp-tests'
. "$PSScriptRoot\..\tests\harness.ps1"
New-Item -ItemType Directory -Force $TestDir | Out-Null
Copy-Item "$PSScriptRoot\..\tests\tpwin.ahk" $TestDir -Force; Copy-Item "$AppDir\TaskbarPull.exe" "$TestDir\TPTestA.exe" -Force
"touchscreen: $([TP]::Touchscreen()) (error $([TP]::TouchError))"
$prim = Get-Screens | Where-Object Primary | Select-Object -First 1
$a = Start-TestWindow 'TPTestA' 'Taskbar Pull test A'; Set-TestWindow $a $prim; Start-Sleep 3
try { & "$PSScriptRoot\..\tests\run-touch.ps1" -AppDir $AppDir } catch { "$_" }
[void][TP]::PostMessage($a, 0x10, [IntPtr]::Zero, [IntPtr]::Zero); Start-Sleep 1

"---- the same with the time taken before the app button is looked up, as in the first 1.1.2"
$old = Join-Path $env:TEMP 'tp-app-old'; Copy-Item $AppDir $old -Recurse
$f = "$old\lib\Touch.ahk"; $s = [IO.File]::ReadAllText($f)
$n = ($s -replace '(TouchArm\(tap\) \{\r?\n    global TouchLastTap)', "`$1`r`n    t0 := A_TickCount").Replace('TouchLastTap := {at: A_TickCount,', 'TouchLastTap := {at: t0,')
"changed: $($n -ne $s -and $n.Contains('{at: t0,') -and $n.Contains('t0 := A_TickCount'))"
[IO.File]::WriteAllText($f, $n, (New-Object Text.UTF8Encoding $true))
$a = Start-TestWindow 'TPTestA' 'Taskbar Pull test A'; Set-TestWindow $a $prim; Start-Sleep 3
if ($n.Contains('t0 := A_TickCount')) { try { & "$PSScriptRoot\..\tests\run-touch.ps1" -AppDir $old } catch { "$_" } }
[void][TP]::PostMessage($a, 0x10, [IntPtr]::Zero, [IntPtr]::Zero); Start-Sleep 1
