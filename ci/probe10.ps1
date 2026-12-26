# the Windows 10 taskbar: quick and slower clicks with Alt on the button of an app with two windows, and what closes the
# thumbnails that open by pointing at a button, without the app and with it
param([string]$AppDir, [string]$OutDir)
$TestDir = Join-Path $env:TEMP 'tp-tests'
. "$PSScriptRoot\..\tests\harness.ps1"
New-Item -ItemType Directory -Force $TestDir, $OutDir | Out-Null
$out = "$OutDir\probe.txt"; $script:HLog = $out
Copy-Item "$PSScriptRoot\..\tests\tpwin.ahk" $TestDir -Force
foreach ($n in 'TPTestA', 'TPTestB', 'TPTestM', 'TPTool') { Copy-Item "$AppDir\TaskbarPull.exe" "$TestDir\$n.exe" -Force }
$Profile = Join-Path $TestDir 'profile'
$screens = Get-Screens
$prim = $screens | Where-Object Primary | Select-Object -First 1
$other = $screens | Where-Object { -not $_.Primary } | Select-Object -First 1
$k = [TP]::Dpi($other.Mon) / 96.0
HLog "build $([Environment]::OSVersion.Version.Build); other screen $($other.Dev) [$($other.Rect -join ',')] dpi $([TP]::Dpi($other.Mon)); taskbar [$([TP]::Rect($other.Taskbar) -join ',')]"
function Tool([string]$script, [string]$label, [string[]]$more) {
    $p = Start-Process "$TestDir\TPTool.exe" -ArgumentList (@('/ErrorStdOut=UTF-8', "`"$PSScriptRoot\$script`"", "`"$out`"", "`"$label`"") + $more) -PassThru -RedirectStandardError "$TestDir\err.txt"
    if (!$p.WaitForExit(15000)) { HLog "$script did not end"; $p.Kill() }
    $e = Get-Content "$TestDir\err.txt" -Encoding UTF8; if ($e) { HLog "$script`: $($e -join ' / ')" }
}
function Shot([string]$name) { $r = $other.Rect; [TP]::ShotRect($r[0], $r[3] - [int](($r[3] - $r[1]) / 2), $r[2], $r[3], "$OutDir\$name.png") }
$a = Start-TestWindow 'TPTestA' 'Taskbar Pull test A'; $m = Start-TestWindow 'TPTestM' 'Taskbar Pull test M'
$b1 = Start-TestWindow 'TPTestB' 'Taskbar Pull test B1'; $b2 = Start-TestWindow 'TPTestB' 'Taskbar Pull test B2'
foreach ($h in $a, $m, $b1, $b2) { Set-TestWindow $h $prim }
Start-Sleep 2
foreach ($app in 1, 0) {
    if (!$app) { Stop-App }
    if ($app) { Write-Settings $Profile; [void](Start-App $Profile); Start-Sleep 2 }
    foreach ($how in @(1, 0), @(1, 60)) {
        $label = "two windows, alt $($how[0]), button held $($how[1]) ms, app running: $app"; HLog "---- $label"
        foreach ($h in $b1, $b2) { Set-TestWindow $h $prim }; [void][TP]::Front($m); Start-Sleep -Milliseconds 600
        $q = Find-TaskbarButton $other.Taskbar 'TPTestB'
        if (!$q) { HLog 'no button'; continue }
        Tool 'alt10.ahk' $label "$($q.X)", "$($q.Y)", "$($how[0])", '260', '1500', "$($how[1])"
        HLog "in front: [$([TP]::Cls([TP]::GetForegroundWindow()))]"
        [void](Click-Desktop); Start-Sleep -Milliseconds 700
    }
    foreach ($mode in 'alt', 'go', 'click', 'altclick') {
        $label = "pointing at A's button, then: $mode, app running: $app"; HLog "---- $label"
        Set-TestWindow $a $prim; [void][TP]::Front($a); Start-Sleep -Milliseconds 600
        $q = Find-TaskbarButton $other.Taskbar 'TPTestA'
        if (!$q) { HLog 'no button'; continue }
        Tool 'alt10.ahk' $label "$($q.X)", "$([int]($q.Y - 80 * $k))", '0', '600', '1500', '30', "$($q.X)", "$($q.Y)", $mode
        HLog "in front: [$([TP]::Cls([TP]::GetForegroundWindow()))]; A on $((Get-WinState $a).Screen)"
        [void](Click-Desktop); Start-Sleep -Milliseconds 700
    }
}
Stop-App
Get-Content "$Profile\Local\Taskbar Pull\logs\*.log" -Encoding UTF8 -ErrorAction SilentlyContinue | Add-Content "$OutDir\app.txt" -Encoding UTF8
foreach ($h in $a, $m, $b1, $b2) { [void][TP]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) }
