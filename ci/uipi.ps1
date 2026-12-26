# Which windows in front make Windows drop the tests' input. -Probe looks once, with the rights it was started with.
param([string]$AppDir, [string]$OutDir, [string]$Probe)
. "$PSScriptRoot\..\tests\harness.ps1"
if ($Probe) {
    $il = "$((whoami /groups | Select-String 'Mandatory Label').Line)" -replace '.*Mandatory Label\\(\w+( \w+)?) Mandatory Level.*', '$1'
    $fg = Get-ForegroundInfo; Start-Sleep 2
    $s = Test-SafeToTest -MinIdleSec 1; $ok = [TP]::InputWorks()
    "RESULT $Probe | tests: $il | in front: $($fg.Exe) | input works: $ok | safe to test: $($s.Ok) $($s.Why)"
    exit 0
}
New-Item -ItemType Directory -Force $OutDir | Out-Null
$k = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
"RESULT Windows: $((Get-CimInstance Win32_OperatingSystem).Caption) | EnableLUA $($k.EnableLUA) | EnableUIPI $($k.EnableUIPI)"
foreach ($e in 'TPTestA', 'TPTestB', 'TPTestC') { Copy-Item "$AppDir\TaskbarPull.exe" "$OutDir\$e.exe" -Force }
icacls $OutDir /grant '*S-1-1-0:(OI)(CI)F' /t /q
function Look([string]$name, [bool]$plain) {
    $f = "$OutDir\$name.txt"; $cmd = "$PSScriptRoot\hidden.ahk $name $OutDir $PSCommandPath"
    if ($plain) { runas /trustlevel:0x20000 "$OutDir\TPTestC.exe $cmd" } else { Start-Process "$OutDir\TPTestC.exe" -ArgumentList $cmd }
    for ($i = 0; $i -lt 200 -and @(Get-Content $f -ErrorAction SilentlyContinue) -notcontains 'done'; $i++) { Start-Sleep -Milliseconds 100 }
    Get-Content $f
}
$tpwin = (Resolve-Path "$PSScriptRoot\..\tests\tpwin.ahk").Path
Start-Process "$OutDir\TPTestA.exe" -ArgumentList "`"$tpwin`"", '"Window with administrator rights"'
runas /trustlevel:0x20000 "$OutDir\TPTestB.exe $tpwin Plain"
$w = @{}
foreach ($k in 'Window with administrator rights', 'Plain') { for ($i = 0; $i -lt 100 -and -not $w[$k]; $i++) { $h = [TP]::FindWindow('AutoHotkeyGUI', $k); if ($h -ne [IntPtr]::Zero) { $w[$k] = $h }; Start-Sleep -Milliseconds 100 } }
"windows: $($w.Count)"
[void][TP]::Front($w['Window with administrator rights']); Start-Sleep 1; Look 'admin-tests_admin-window' $false; Look 'plain-tests_admin-window' $true
[void][TP]::Front($w['Plain']); Start-Sleep 1; Look 'admin-tests_plain-window' $false; Look 'plain-tests_plain-window' $true
foreach ($h in $w.Values) { [void][TP]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) }
