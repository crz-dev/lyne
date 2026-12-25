# Installs lyne for the current user, so double-clicking a .lyne file opens it. Needs no admin rights.
#   pwsh tools/install.ps1              copies build\lyne.exe, or the lyne.exe next to this file, to %LOCALAPPDATA%\Programs\lyne and registers .lyne files
#   pwsh tools/install.ps1 -StartMenu   also adds lyne to the Start menu, with a shortcut key each for a new sketch, for drawing on a screenshot and for drawing over the screen
#   pwsh tools/install.ps1 -SketchKey 'Ctrl+Alt+J' -ScreenshotKey '' -OverKey ''   chooses those keys; '' is none
#   pwsh tools/install.ps1 -Remove      undoes all of it; boards are never touched
param([switch]$StartMenu, [switch]$Remove, [string]$SketchKey = 'Ctrl+Alt+D', [string]$ScreenshotKey = 'Ctrl+Alt+G', [string]$OverKey = 'Ctrl+Alt+F')
$ErrorActionPreference = 'Stop'
$dir = "$env:LOCALAPPDATA\Programs\lyne"; $exe = "$dir\lyne.exe"
$classes = 'HKCU:\Software\Classes'; $kind = 'lyne.board'
$menu = [Environment]::GetFolderPath('Programs')
$link = "$menu\lyne.lnk"; $sketch = "$menu\lyne sketch.lnk"; $shot = "$menu\lyne screenshot.lnk"; $over = "$menu\lyne over.lnk"
Add-Type -Name Shell -Namespace Lyne -MemberDefinition '[DllImport("shell32")] public static extern void SHChangeNotify(int what, uint how, IntPtr a, IntPtr b); [DllImport("user32")] public static extern int ToUnicodeEx(uint key, uint scan, byte[] state, byte[] text, int size, uint flags, IntPtr layout);'
function Get-Kind { if (Test-Path "$classes\.lyne") { (Get-Item "$classes\.lyne").GetValue('') } }
if (Get-Process lyne -ErrorAction Ignore | Where-Object Path -eq $exe) { throw 'lyne is open. Close it first.' }
if ($Remove) {
  if ((Get-Kind) -eq $kind) { Remove-Item -Recurse "$classes\.lyne" }
  if (Test-Path "$classes\$kind") { Remove-Item -Recurse "$classes\$kind" }
  foreach ($file in $link, $sketch, $shot, $over, $exe) { if (Test-Path $file) { Remove-Item $file } }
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
# On some keyboards Ctrl+Alt, which is AltGr, types a character with this key. That one has to go on working.
function Test-Types($key) {
  if ($key -notmatch '^Ctrl\+Alt\+([A-Z0-9])$') { return $false }
  $code = [uint32][char]$Matches[1].ToUpper(); $state = New-Object byte[] 256; foreach ($held in 0x11, 0x12, 0xA2, 0xA5) { $state[$held] = 0x80 }
  Add-Type -AssemblyName System.Windows.Forms
  foreach ($language in [Windows.Forms.InputLanguage]::InstalledInputLanguages) { if ([Lyne.Shell]::ToUnicodeEx($code, 0, $state, (New-Object byte[] 16), 8, 4, $language.Handle) -ne 0) { return $true } }
  $false
}
# Adds a shortcut. One that is there already keeps its key, also if you changed it, unless another is asked for.
function Set-Link($file, $arguments, $about, $key, $asked) {
  $there = Test-Path $file
  $s = (New-Object -ComObject WScript.Shell).CreateShortcut($file)
  $s.TargetPath = $exe; $s.Arguments = $arguments; $s.Description = $about
  if ($asked) { $s.Hotkey = $key } elseif (-not $there -and $key) { if (Test-Types $key) { "$key types a character on your keyboard, so it is left alone." } else { $s.Hotkey = $key } }
  $s.Save()
  if ($arguments) { '{0}: {1}' -f $about, $(if ($s.Hotkey) { $s.Hotkey } else { 'no shortcut key' }) }
}
$askedSketch = $PSBoundParameters.ContainsKey('SketchKey'); $askedShot = $PSBoundParameters.ContainsKey('ScreenshotKey'); $askedOver = $PSBoundParameters.ContainsKey('OverKey')
if ($StartMenu -or $askedSketch -or $askedShot -or $askedOver) {
  Set-Link $link '' 'A tiny whiteboard' '' $false
  Set-Link $sketch '-new' 'A new sketch' $SketchKey $askedSketch
  Set-Link $shot '-snip' 'Draw on a screenshot' $ScreenshotKey $askedShot
  Set-Link $over '-over' 'Draw over the screen' $OverKey $askedOver
}
[Lyne.Shell]::SHChangeNotify(0x08000000, 0, 0, 0)
"lyne is installed in $dir, and .lyne files open with it."
