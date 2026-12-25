# Packs build\lyne.exe with its installer into build\lyne-<version>-windows-x64.zip.
param([Parameter(Mandatory)][string]$Version)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot\..").Path
& "$PSScriptRoot\imports.ps1"; if ($LASTEXITCODE) { throw 'lyne.exe needs files that Windows does not have.' }
$name = "lyne-$Version-windows-x64"; $dir = "$root\build\$name"; $zip = "$dir.zip"
foreach ($old in $dir, $zip) { if (Test-Path $old) { Remove-Item -Recurse $old } }
[void](New-Item -ItemType Directory $dir)
Copy-Item "$root\build\lyne.exe", "$PSScriptRoot\install.ps1" $dir
function Write-Lines($file, $text) { [IO.File]::WriteAllText("$dir\$file", ($text -replace "`r?`n", "`r`n")) }
Write-Lines 'LICENSE.txt' (Get-Content "$root\LICENSE" -Raw)
$run = "@echo off`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0install.ps1`" OPTION`nif not defined LYNE_QUIET pause`n"
Write-Lines 'Install.cmd' $run.Replace('OPTION', '-StartMenu')
Write-Lines 'Uninstall.cmd' $run.Replace('OPTION', '-Remove')
Write-Lines 'Read me.txt' @'
lyne - a tiny whiteboard for Windows 10 and 11 (x64)

lyne.exe is the whole program. Double-click it to start drawing.

To have .lyne files open with a double-click, and lyne in the Start menu, extract
everything from the zip and run Install.cmd. It also sets up three shortcut
keys: Ctrl+Alt+D for a new sketch, Ctrl+Alt+G to draw on a part of the screen, and
Ctrl+Alt+F to draw over whatever is on it. Change or turn them off in the properties
of "lyne sketch", "lyne screenshot" and "lyne over". It is for your user only and needs
no administrator rights. Uninstall.cmd undoes it and leaves your boards alone.

lyne isn't signed, so Windows may say it protected your PC the first time.
Choose "More info", then "Run anyway", if you trust where you got it from.

https://github.com/crz-dev/lyne
'@
Compress-Archive "$dir\*" $zip
Remove-Item -Recurse $dir
'{0}: {1:n0} KB, SHA-256 {2}' -f $zip, ((Get-Item $zip).Length / 1KB), (Get-FileHash $zip).Hash.ToLower()
