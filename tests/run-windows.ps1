<#
  Code-only test of the app's windows: no mouse or keyboard input, nothing is activated, and the
  PC's own Taskbar Pull and settings are not touched, so it can run on a locked PC or while someone
  uses it (the windows are cloaked: they never show on screen).
    powershell -File tests\run-windows.ps1 -AppDir dist\stage\TaskbarPull [-Monitor 1] [-Dpi 120,168] [-Shots docs\screenshots] [-Keys]
  tests\ui-preview.ahk opens the welcome window, the three settings pages and the About box of the
  build in -AppDir, in English and French, light and dark, saves a picture of each (PrintWindow) and
  checks each layout: every control inside the window, no two controls overlapping, one-line texts
  that fit. -Dpi lays the windows out for other scalings too (96 = 100 %, 120 = 125 %, 240 = 250 %).
  -Keys also walks the Tab order and the access keys with posted key messages; this gives the test
  window the focus inside its own process, so use it only on a PC nobody is using.
  -Shots copies the pictures taken at the screen's own scaling into that folder. -SampleNames shows the
  screens as "Monitor 1", "Monitor 2"... from left to right instead of their models, for the pictures.
  Results go to -Out (default dist\test-windows); exit code 0 = no problem found.
#>
param(
    [Parameter(Mandatory)] [string]$AppDir,
    [string]$Out,
    [int]$Monitor = 0,          # screen number, left to right (0 = the one with the mouse pointer)
    [string]$Dpi = '',         # for example 120,168,240
    [string]$Shots,
    [switch]$Keys,
    [switch]$SampleNames        # screens shown as "Monitor 1", "Monitor 2"... (pictures for the documentation)
)
$ErrorActionPreference = 'Stop'
$AppDir = (Resolve-Path $AppDir).Path
if (!$Out) { $Out = Join-Path $PSScriptRoot '..\dist\test-windows' }
$Test = Join-Path $env:TEMP 'tp-window-tests'
New-Item -ItemType Directory -Force "$Test\lib", "$Test\assets", $Out | Out-Null
Copy-Item "$AppDir\lib\*.ahk" "$Test\lib" -Force
Copy-Item "$AppDir\assets\*.ico" "$Test\assets" -Force
Copy-Item "$PSScriptRoot\ui-preview.ahk" $Test -Force
if ($SampleNames) {
    # the test copy of lib\Ui.ahk names the screens Monitor 1, Monitor 2... from left to right instead of by model
    $ui = [IO.File]::ReadAllText("$Test\lib\Ui.ahk")
    $line = [regex]::Match($ui, '(?m)^ScreenLabel\(m\) => [^\r\n]*').Value
    if (!$line) { throw 'ScreenLabel not found in lib\Ui.ahk' }
    $ui = $ui.Replace($line, "ScreenLabel(m) {`r`n    for i, x in ScreenList()`r`n        if (x.gdi = m.gdi)`r`n            return `"Monitor `" i`r`n    return `"Monitor`"`r`n}")
    [IO.File]::WriteAllText("$Test\lib\Ui.ahk", $ui, (New-Object System.Text.UTF8Encoding $true))
}
$Out = (Resolve-Path $Out).Path
$fails = 0
foreach ($d in @(0) + @($Dpi -split ',' | Where-Object { $_ } | ForEach-Object { [int]$_ })) {
    foreach ($lang in 'en', 'fr') {
        foreach ($mode in 'light', 'dark') {
            $a = @("`"$Test\ui-preview.ahk`"", "`"$Out`"", $lang, $mode)
            if ($Keys) { $a += 'keys' }
            if ($Monitor) { $a += "mon=$Monitor" }
            if ($d) { $a += "dpi=$d" }
            # no -WindowStyle Hidden: Windows would apply it to the first window the test shows
            $p = Start-Process "$AppDir\TaskbarPull.exe" -ArgumentList $a -PassThru
            if (-not $p.WaitForExit(120000)) { $p.Kill(); Write-Host "TIMEOUT $lang $mode $d"; $fails++; continue }
            if ($p.ExitCode) { $fails++ }
            Get-Content "$Out\report-$lang-$mode.txt" -Encoding UTF8 | Select-Object -Last 1 | ForEach-Object { "$lang $mode $(if ($d) { "dpi $d" } else { 'screen dpi' }): $_" }
        }
    }
}
if ($Shots) {
    New-Item -ItemType Directory -Force $Shots | Out-Null
    Get-ChildItem "$Out\*.png" | Where-Object { $_.Name -notmatch '-\d+\.png$' } | Copy-Item -Destination $Shots -Force
}
exit $fails
