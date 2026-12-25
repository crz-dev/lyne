# Installs lyne for the current user, so double-clicking a .lyne file opens it. Needs no admin rights.
#   pwsh tools/install.ps1              copies build\lyne.exe, or the lyne.exe next to this file, to %LOCALAPPDATA%\Programs\lyne and registers .lyne files
#   pwsh tools/install.ps1 -StartMenu   also adds lyne to the Start menu
#   pwsh tools/install.ps1 -Remove      undoes all of it; boards are never touched
param([switch]$StartMenu, [switch]$Remove)
$ErrorActionPreference = 'Stop'
$dir = "$env:LOCALAPPDATA\Programs\lyne"; $exe = "$dir\lyne.exe"
$classes = 'HKCU:\Software\Classes'; $kind = 'lyne.board'
$link = "$([Environment]::GetFolderPath('Programs'))\lyne.lnk"
Add-Type -Name Shell -Namespace Lyne -MemberDefinition '[DllImport("shell32")] public static extern void SHChangeNotify(int what, uint how, IntPtr a, IntPtr b);'
function Get-Kind { if (Test-Path "$classes\.lyne") { (Get-Item "$classes\.lyne").GetValue('') } }
if (Get-Process lyne -ErrorAction Ignore | Where-Object Path -eq $exe) { throw 'lyne is open. Close it first.' }
if ($Remove) {
  if ((Get-Kind) -eq $kind) { Remove-Item -Recurse "$classes\.lyne" }
  if (Test-Path "$classes\$kind") { Remove-Item -Recurse "$classes\$kind" }
  foreach ($file in $link, $exe) { if (Test-Path $file) { Remove-Item $file } }
  if ((Test-Path $dir) -and -not (Get-ChildItem -Force $dir)) { Remove-Item $dir }
  [Lyne.Shell]::SHChangeNotify(0x08000000, 0, 0, 0)
  'lyne is removed. Your boards are still where they were.'
  return
}
$other = Get-Kind
if ($other -and $other -ne $kind) { throw ".lyne files already belong to '$other'." }
$new = "$PSScriptRoot\lyne.exe"
if (-not (Test-Path $new)) { $new = "$PSScriptRoot\..\build\lyne.exe" }
if (-not (Test-Path $new)) { throw 'lyne.exe is missing. If you downloaded a zip, extract all of it first.' }
[void](New-Item -ItemType Directory -Force $dir)
Copy-Item $new $exe -Force
function Set-Default($key, $value) { [void](New-Item -Force "$classes\$key"); Set-Item "$classes\$key" $value }
Set-Default $kind 'lyne board'
Set-Default "$kind\DefaultIcon" "`"$exe`",0"
Set-Default "$kind\shell\open\command" "`"$exe`" `"%1`""
Set-Default '.lyne' $kind
if ($StartMenu) { $s = (New-Object -ComObject WScript.Shell).CreateShortcut($link); $s.TargetPath = $exe; $s.Description = 'A tiny whiteboard'; $s.Save() }
[Lyne.Shell]::SHChangeNotify(0x08000000, 0, 0, 0)
"lyne is installed in $dir, and .lyne files open with it."
