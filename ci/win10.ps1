
# ---------------------------------------------------------------- the Windows 10 taskbar
# .NET's UI Automation finds neither its buttons nor its thumbnails; the COM client does (ci\scan.ahk)
$script:Btn10 = $null
function Scan10([string[]]$How) {
    if (-not (Test-Path "$TestDir\TPTool.exe")) { Copy-Item "$AppDir\TaskbarPull.exe" "$TestDir\TPTool.exe" }
    $f = "$env:TEMP\scan10.txt"; Remove-Item $f -ErrorAction SilentlyContinue
    Start-Process "$TestDir\TPTool.exe" -ArgumentList (@("`"$PWD\ci\scan.ahk`"", "`"$f`"", 'scan') + $How) -Wait
    Get-Content $f -Encoding UTF8
}
function Find-TaskbarButton($taskbar, [string]$exeLike) {
    $t = [TP]::Rect($taskbar); $y = [int](($t[1] + $t[3]) / 2)
    foreach ($l in Scan10 'row', "$($t[0] + 4)", "$($t[0] + 1200)", "$y", '12') {
        if ($l -match "$exeLike.*\[(-?\d+),(-?\d+),(-?\d+),(-?\d+)\]") {
            $script:Btn10 = [pscustomobject]@{ Name = $exeLike; Id = ''; X = [int](([int]$matches[1] + [int]$matches[3]) / 2); Y = [int](([int]$matches[2] + [int]$matches[4]) / 2); Bar = $taskbar }
            return $script:Btn10
        }
    }
    $null
}
# the thumbnail of a window above the button found last
function Find-Thumbnail([string]$title) {
    $b = $script:Btn10; $k = [TP]::Dpi([TP]::MonitorFromWindow($b.Bar, 2)) / 96.0
    $l = @(Scan10 'tree', "$($b.X)", "$([int]($b.Y - 60 * $k))")
    foreach ($s in $l) {
        if ($s -match "name '$([regex]::Escape($title))'.*type 50007 \[(-?\d+),(-?\d+),(-?\d+),(-?\d+)\]") {
            $q = [int]$matches[1], [int]$matches[2], [int]$matches[3], [int]$matches[4]
            return [pscustomobject]@{ Name = $title; X = [int](($q[0] + $q[2]) / 2); Y = [int](($q[1] + $q[3]) / 2) + 20; CloseX = [int]($q[2] - 16 * $k); CloseY = [int]($q[1] + 16 * $k) }
        }
    }
    HLog "no thumbnail '$title' above the button; at that point: $([TP]::Cls([TP]::RootAt($b.X, [int]($b.Y - 60 * $k))))"
    $r = [TP]::MonRect([TP]::MonitorFromWindow($b.Bar, 2), $false)
    [TP]::ShotRect($r[0], $r[3] - [int](($r[3] - $r[1]) / 2), $r[2], $r[3], "$(Split-Path $script:HLog)\none-$(Get-Date -Format HHmmss).png")
    $null
}
