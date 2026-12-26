<#
  Code-only engine tests: no mouse or keyboard input and no hooks, so they can run on a locked PC or
  while someone uses it (the test windows never take the focus and are not drawn).
    powershell -File tests\run-engine.ps1 -AppDir dist\stage\TaskbarPull [-Cases M1,P1] [-Visible]
  tests\engine-cases.ahk calls the engine's own functions (MoveWin, ClickAt, OnWinEvent) of the
  build in -AppDir with test windows from tests\tpwin.ahk. Results are appended to -Out
  (default dist\test-engine.txt) and printed; exit code 0 = every case passed.
#>
param(
    [Parameter(Mandatory)] [string]$AppDir,
    [string[]]$Cases = @(),
    [string]$Out,
    [switch]$Visible        # draw the test windows (by default they are cloaked)
)
$ErrorActionPreference = 'Stop'
$AppDir = (Resolve-Path $AppDir).Path
$TestDir = Join-Path $env:TEMP 'tp-engine-tests'
. "$PSScriptRoot\harness.ps1"
# never while a game or a full-screen app is in front (no idle time needed: nothing is clicked or typed)
$safe = Test-SafeToTest -MinIdleSec 0
if (-not $safe.Ok) { Write-Host "ABORT: $($safe.Why)"; exit 2 }
$fg0 = [TP]::GetForegroundWindow()
if (!$Out) { $Out = Join-Path $PSScriptRoot '..\dist\test-engine.txt' }
New-Item -ItemType Directory -Force $TestDir, "$TestDir\lib", (Split-Path $Out) | Out-Null
Copy-Item "$AppDir\lib\*.ahk" "$TestDir\lib" -Force
Copy-Item "$PSScriptRoot\engine-cases.ahk", "$PSScriptRoot\tpwin.ahk" $TestDir -Force
foreach ($n in 'TPTestW', 'TPTestP') { Copy-Item "$AppDir\TaskbarPull.exe" "$TestDir\$n.exe" -Force }

$skip = if (Test-Path $Out) { @(Get-Content $Out).Count } else { 0 }
Add-Content $Out "=== $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') engine tests of $AppDir on $env:COMPUTERNAME" -Encoding UTF8
$skip++
$a = @('/ErrorStdOut=UTF-8', "`"$TestDir\engine-cases.ahk`"", "`"$((Resolve-Path $Out).Path)`"", "`"$TestDir`"", "`"$(($Cases -split ',' | Where-Object { $_ }) -join ',')`"")
if ($Visible) { $a += 'visible' }
$p = Start-Process "$AppDir\TaskbarPull.exe" -ArgumentList $a -PassThru -WindowStyle Hidden -RedirectStandardError "$TestDir\errors.txt"
$null = $p.Handle       # without it the exit code is lost
$done = $p.WaitForExit(600000)
if (-not $done) { Stop-Process -Id $p.Id -Force; Add-Content $Out 'ERROR: not finished after 10 minutes, stopped' -Encoding UTF8 }
Get-Content "$TestDir\errors.txt" -Encoding UTF8 | Add-Content $Out -Encoding UTF8
# a test window can take the focus when nobody has used the PC for a while: give it back
if ([TP]::GetForegroundWindow() -ne $fg0 -and [TP]::IsWindow($fg0)) { [void][TP]::Front($fg0) }
Get-Content $Out -Encoding UTF8 | Select-Object -Skip $skip
exit $(if ($done) { $p.ExitCode } else { 1 })
