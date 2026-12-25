# Frames, the library and Excalidraw files in a real window, through the real Windows dialogs.
param([string]$Keep)
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\measure.ps1" -Raw
$from = $src.IndexOf('Add-Type -AssemblyName'); $to = $src.IndexOf('$Exe = (Resolve-Path')
Invoke-Expression $src.Substring($from, $to - $from)
$src = Get-Content "$PSScriptRoot\export-test.ps1" -Raw
$from = $src.IndexOf("Add-Type @'"); $to = $src.IndexOf('$env:LYNE_DATA'); Invoke-Expression $src.Substring($from, $to - $from)
$from = $src.IndexOf('function Draw-Pdf'); $to = $src.IndexOf('# The share of sampled'); Invoke-Expression $src.Substring($from, $to - $from)
$root = Join-Path ([IO.Path]::GetTempPath()) "lyne-share-$PID"; $env:LYNE_DATA = "$root\data"
[void](New-Item -ItemType Directory $root)
$script:failed = 0
function Check($name, $ok) { '{0}  {1}' -f ($(if ($ok) { 'ok  ' } else { $script:failed++; 'FAIL' })), $name }
function Send($m, $w, $x, $y) { [void][LyneProbe]::PostMessage($h, $m, [IntPtr]$w, [IntPtr](([int]$y -shl 16) -bor [int]$x)) }
function Click($x, $y) { Send 0x201 1 $x $y; Send 0x202 0 $x $y; Start-Sleep -Milliseconds 60 }
function Drag($x, $y, $x1, $y1) { Send 0x201 1 $x $y; foreach ($i in 1..12) { Send 0x200 1 ($x + ($x1 - $x) * $i / 12) ($y + ($y1 - $y) * $i / 12) }; Send 0x202 0 $x1 $y1; Start-Sleep -Milliseconds 60 }
function Key($c) { Send 0x100 $c 0 0; Send 0x101 $c 0 0; Start-Sleep -Milliseconds 40 }
function Words($s) { foreach ($c in $s.ToCharArray()) { Send 0x102 ([int]$c) 0 0 }; Start-Sleep -Milliseconds 80 }
# Row `$n` of the list the right button opens at `$x`, `$y`; `$gaps` lines come before it.
function Choose($x, $y, $n, $gaps = 0) { Send 0x204 0 $x $y; Send 0x205 0 $x $y; Start-Sleep -Milliseconds 100; Click ($x + 40) ($y + 22 + 33 * $n + 11 * $gaps) }
function Menu($n) { Click 60 39; Click 90 (94 + 33 * $n); Start-Sleep -Milliseconds 100 }
function Wait-Dialog([bool]$Open = $true) { $t = [Diagnostics.Stopwatch]::StartNew(); do { Start-Sleep -Milliseconds 50; $d = [Dlg]::Dialog($p.Id) } while (($d -ne [IntPtr]::Zero) -ne $Open -and $t.ElapsedMilliseconds -lt 10000); $d }
function Answer($path) { $d = Wait-Dialog; if ($d -eq [IntPtr]::Zero) { throw 'no dialog' }; Start-Sleep -Milliseconds 700
  $e = [Dlg]::Edit($d); $script:first = [Dlg]::Text($e); [void][Dlg]::SendMessage($e, 0xC, [IntPtr]0, $path); [void][Dlg]::PostMessage($d, 0x111, [IntPtr]1, [IntPtr]0); Start-Sleep -Milliseconds 900 }
function Read-Message($button = 2) { $d = Wait-Dialog; if ($d -eq [IntPtr]::Zero) { return '(none)' }; $s = [Dlg]::Says($d); [void][Dlg]::PostMessage($d, 0x111, [IntPtr]$button, [IntPtr]0); [void](Wait-Dialog $false); $s }
function Get-Print { $b = [LyneProbe]::Grab($h); $s = [Text.StringBuilder]::new(); $n = 0
  for ($y = 80; $y -lt $b.Height - 90; $y += 3) { for ($x = 0; $x -lt $b.Width; $x += 3) { $g = $b.GetPixel($x, $y).G; if ($g -gt 150) { $n++; [void]$s.Append("$x,$y,$g;") } } }; $b.Dispose(); $script:lit = $n; $s.ToString() }
function Size($path) { $i = [Drawing.Bitmap]::new($path); "$($i.Width)x$($i.Height)"; $i.Dispose() }
function Shelf { (@(Get-ChildItem "$env:LYNE_DATA\library" -Name -ErrorAction Ignore | Sort-Object) -join ', ') }
function Shoot($n) { if ($Keep) { Start-Sleep -Milliseconds 200; $b = [LyneProbe]::Grab($h); $b.Save("$Keep-$n.png"); $b.Dispose() } }
try {
  $p = Start-Process "$PSScriptRoot\..\build\lyne.exe" -PassThru; $h = [IntPtr]::Zero; $sw = [Diagnostics.Stopwatch]::StartNew()
  while ($h -eq [IntPtr]::Zero -and $sw.ElapsedMilliseconds -lt 15000) { $h = [LyneProbe]::Find($p.Id) }; if ($h -eq [IntPtr]::Zero) { throw 'no window' }; Start-Sleep -Milliseconds 400
  Key 0x52; Drag 130 200 270 280; Key 13; Words 'Phone'; Key 27; Key 0x4F; Drag 380 200 520 280; Key 0x41; Drag 260 240 390 240; Key 27
  Key 0x46; Drag 90 140 580 500; Words 'How: it works'; Key 13; Key 27
  Key 0x4E; Click 760 260; Words 'Later'; Key 27; Key 27; Key 0x46; Drag 640 140 1040 440; Key 27; Key 27
  # One frame by itself, from its own list.
  Choose 330 360 1; Answer "$root\one.png"
  Check "a frame is saved by itself, under its own name ($first, $(Size "$root\one.png"))" ($first -like 'How it works*' -and (Size "$root\one.png") -eq '980x720')
  Key 27; Key 27; Menu 5; Answer "$root\talk"; $made = (@(Get-ChildItem $root -Filter 'talk*' -Name | Sort-Object) -join ', ')
  Check "every frame becomes a picture ($made)" ($made -eq 'talk - Frame 1.png, talk - How it works.png' -and (Size "$root\talk - Frame 1.png") -eq '800x600')
  $was = (Get-Item "$root\talk - Frame 1.png").LastWriteTimeUtc; Menu 5; Answer "$root\talk"; $said = Read-Message 7
  Check 'and none is replaced without asking' ($said -match '2 of these pictures' -and (Get-Item "$root\talk - Frame 1.png").LastWriteTimeUtc -eq $was)
  Menu 5; Answer "$root\talk.pdf"; $said = Draw-Pdf "$root\talk.pdf" "$root\pdf.png" 980
  Check "or a PDF with a page for each ($said)" ($said -like '2 page, 490 x 360')
  # Excalidraw.
  Menu 4; Answer "$root\board.excalidraw"; $j = Get-Content "$root\board.excalidraw" -Raw | ConvertFrom-Json
  $kinds = ($j.elements.type | Sort-Object) -join ' '; $a = $j.elements | ? type -eq 'arrow'
  Check "the board is saved for Excalidraw ($kinds)" ($kinds -eq 'arrow ellipse frame frame rectangle rectangle text text' -and $a.startBinding.elementId -and $a.endBinding.elementId -and @($j.elements | ? frameId).Count -eq 6)
  if ($Keep) { Copy-Item "$root\board.excalidraw" "$Keep.excalidraw" }
  # The library.
  Shoot 'board'; $board = Get-Print; Key 0x42; Shoot 'empty'; Key 27
  Choose 132 215 6 1; Start-Sleep -Milliseconds 300; Shoot 'name'; Words 'My phone'; Key 13; Start-Sleep -Milliseconds 300; Key 27; Key 27
  Check "a shape goes into the library with a name ($(Shelf))" ((Shelf) -eq 'My phone.lyne' -and (Get-Print) -eq $board)
  Choose 382 240 6 1; Start-Sleep -Milliseconds 300; Key 13; Start-Sleep -Milliseconds 200; Key 27; Key 27
  Check "and one without words gets one ($(Shelf))" ((Shelf) -eq 'My phone.lyne, Shape.lyne' -and (Get-Print) -eq $board)
  Menu 0; Check 'a new board is empty' ((Get-Print) -ne $board); $blank = $lit
  Key 0x42; Start-Sleep -Milliseconds 500; Shoot 'shelf'; Words 'phone'; Key 13; Start-Sleep -Milliseconds 400; [void](Get-Print)
  Check "a shape from it can go on any board ($lit)" ($lit -gt 100 -and -not $p.HasExited); $one = $lit; Shoot 'placed'
  $box = '{"id":"r","type":"rectangle","x":0,"y":0,"width":80,"height":50,"strokeColor":"#1971c2"}'
  Set-Content "$root\parts & pieces.excalidrawlib" "{`"type`":`"excalidrawlib`",`"version`":2,`"libraryItems`":[{`"id`":`"a`",`"name`":`"Socket: A/B`",`"elements`":[$box]},{`"id`":`"b`",`"elements`":[$box]}]}"
  Menu 2; Answer "$root\parts & pieces.excalidrawlib"; Start-Sleep -Milliseconds 400; Shoot 'more'
  Check "a library from Excalidraw is added to it ($(Shelf))" ((Shelf) -eq 'My phone.lyne, parts & pieces.lyne, Shape.lyne, Socket A B.lyne')
  Key 0x2E; $said = Read-Message 7
  Check 'nothing is deleted without asking' ($said -match 'Recycle Bin' -and (Shelf) -like '*, *, *, *')
  # Damage does no harm.
  [IO.File]::WriteAllText("$env:LYNE_DATA\library\My phone.lyne", 'oops'); Words 'phone'; Key 13; $said = Read-Message; Key 27; [void](Get-Print)
  Check "a damaged one is mentioned and left alone" ($said -match "can't be read" -and [IO.File]::ReadAllText("$env:LYNE_DATA\library\My phone.lyne") -eq 'oops')
  [void][LyneProbe]::PostMessage($h, 0x10, 0, 0)
  Check 'lyne closes normally' ($p.WaitForExit(6000) -and $p.ExitCode -eq 0)
} finally {
  if ($p -and -not $p.HasExited) { $p.Kill(); $p.WaitForExit() }
  if (Test-Path $root) { Start-Sleep -Milliseconds 300; Remove-Item -Recurse -Force $root }
}
if ($failed) { "$failed failed"; exit 1 } else { 'all passed' }
