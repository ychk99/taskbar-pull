# Test clicks and taps on a window of another app must be refused, and that window must get none of them.
# Leaves the windows that cover the screens open for the click tests; -Check reads at the end what they got.
param([string]$AppDir, [string]$OutDir, [switch]$Check)
$log = "$OutDir\cover.txt"
if ($Check) {
    $got = @(Get-Content $log | Where-Object { $_ -match 'click|touch' })
    "RESULT cover $(if ($got.Count) { 'FAIL' } else { 'PASS' }) clicks and taps that reached the other app's windows: $($got.Count) $($got -join '; ')"
    "keys they got: $((Get-Content $log | Where-Object { $_ -match 'key' } | Group-Object { $_.Substring(9) } | ForEach-Object { "$($_.Count) x $($_.Name)" }) -join ', ')"
    exit 0
}
. "$PSScriptRoot\..\tests\harness.ps1"
New-Item -ItemType Directory -Force $OutDir | Out-Null; Remove-Item $log -ErrorAction SilentlyContinue
Copy-Item "$AppDir\TaskbarPull.exe" "$OutDir\Cover.exe" -Force
Start-Process "$OutDir\Cover.exe" -ArgumentList "`"$PSScriptRoot\cover.ahk`"", "`"$log`""
Start-Sleep 4
$n = 0
foreach ($s in Get-Screens) {
    $x = [int](($s.Rect[0] + $s.Rect[2]) / 2); $y = [int](($s.Rect[1] + $s.Rect[3]) / 2)
    foreach ($how in 'click', 'Alt+click', 'tap') {
        $n++; $why = ''
        try { switch ($how) { 'click' { Send-Click $x $y } 'Alt+click' { Send-Click $x $y -Alt } 'tap' { Send-Tap $x $y } } } catch { $why = "$_" }
        "RESULT guard$n $(if ($why -like 'not clicked: a window of another app*') { 'PASS' } else { 'FAIL' }) $how at $x,$y on $($s.Dev): $(if ($why) { $why } else { 'it was sent' })"
    }
}
"desktop free somewhere: $(Click-Desktop)"
Front-Desktop; Start-Sleep -Milliseconds 300
"RESULT front $(if ([TP]::Cls([TP]::GetForegroundWindow()) -in 'Progman', 'WorkerW') { 'PASS' } else { 'FAIL' }) in front after Front-Desktop: [$([TP]::Cls([TP]::GetForegroundWindow()))]"
