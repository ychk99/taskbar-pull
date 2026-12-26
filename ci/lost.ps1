# how many clicks the app notices when each write of its log takes 2.5 s: the version before the change and this one
param([string]$NewDir, [string]$OldDir, [string]$OutDir)
$TestDir = "$OutDir\lost"; New-Item -ItemType Directory -Force $TestDir | Out-Null
$AppDir = "$TestDir\before"
. "$PSScriptRoot\..\tests\harness.ps1"
$bar = Get-Screens | Where-Object { -not $_.Primary } | Select-Object -First 1; $r = [TP]::Rect($bar.Taskbar)
$x = [int]($r[0] + ($r[2] - $r[0]) * 0.12); $y = [int](($r[1] + $r[3]) / 2)
"clicks at $x,$y on [$([TP]::Cls([TP]::RootAt($x, $y)))]"
foreach ($v in @{ n = 'before'; d = $OldDir }, @{ n = 'now'; d = $NewDir }) {
    $AppDir = "$TestDir\$($v.n)"; Copy-Item $v.d $AppDir -Recurse
    $f = "$AppDir\lib\Log.ahk"; $t = [IO.File]::ReadAllText($f); $s = $t.Replace('FileAppend(', 'SlowAppend(')
    if ($s -eq $t) { throw 'no write to slow down' }
    [IO.File]::WriteAllText($f, $s + "`nSlowAppend(text, file, enc) {`n    DllCall(`"Sleep`", `"uint`", 2500)`n    FileAppend(text, file, enc)`n}`n", (New-Object Text.UTF8Encoding $true))
    $Profile = "$TestDir\profile-$($v.n)"; Write-Settings $Profile; [void](Start-App $Profile); Start-Sleep 25
    foreach ($i in 1..10) { Send-Click $x $y; Start-Sleep -Milliseconds 1200 }
    Start-Sleep 28
    $lines = @(Get-AppLog $Profile); $seen = @($lines | Where-Object { $_ -match '\[plain\] plain click at' })
    "RESULT $($v.n): clicks 10, noticed $($seen.Count)"; $seen | ForEach-Object { '   ' + $_.Substring(11, 60) }
    Stop-App; Start-Sleep 3
}
