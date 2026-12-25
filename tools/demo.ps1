# Drives a real lyne window with mouse messages, checks the result, and saves a picture of it.
param([string]$Shot = "$PSScriptRoot\..\build\demo.png")
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\measure.ps1" -Raw
$from = $src.IndexOf('Add-Type -AssemblyName'); $to = $src.IndexOf('$Exe = (Resolve-Path')
Invoke-Expression $src.Substring($from, $to - $from)
# Keep away from the real saved board.
$env:LYNE_DATA = Join-Path ([IO.Path]::GetTempPath()) "lyne-demo-$PID"
$p = Start-Process "$PSScriptRoot\..\build\lyne.exe" -PassThru
trap { if ($p -and -not $p.HasExited) { $p.Kill() }; break }
$h = [IntPtr]::Zero; $sw = [Diagnostics.Stopwatch]::StartNew()
while ($h -eq [IntPtr]::Zero -and $sw.ElapsedMilliseconds -lt 15000) { $h = [LyneProbe]::Find($p.Id) }
if ($h -eq [IntPtr]::Zero) { throw 'no window' }
function At($x, $y) { [IntPtr](([int]$y -shl 16) -bor ([int]$x -band 0xFFFF)) }
function Send($m, $w, $x, $y) { [void][LyneProbe]::PostMessage($h, $m, [IntPtr]$w, (At $x $y)) }
function Click($x, $y) { Send 0x201 1 $x $y; Send 0x202 0 $x $y; Start-Sleep -Milliseconds 30 }
function Stroke([double[]]$xy, [double]$Step = 7) {
  Send 0x201 1 $xy[0] $xy[1]
  for ($i = 2; $i -lt $xy.Count; $i += 2) {
    $x0 = $xy[$i-2]; $y0 = $xy[$i-1]; $dx = $xy[$i] - $x0; $dy = $xy[$i+1] - $y0
    $n = [math]::Max(1, [int]([math]::Sqrt($dx*$dx + $dy*$dy) / $Step))
    foreach ($s in 1..$n) { Send 0x200 1 ($x0 + $dx*$s/$n) ($y0 + $dy*$s/$n); Start-Sleep -Milliseconds 1 }
  }
  Send 0x202 0 $xy[-2] $xy[-1]; Start-Sleep -Milliseconds 15
}
# A curve through a function of t from 0 to 1.
function Curve([scriptblock]$f, [int]$n = 60) { $xy = foreach ($i in 0..$n) { & $f ($i / $n) }; Stroke $xy 1000 }
function Key([int]$code) { Send 0x100 $code 0 0; Send 0x101 $code 0 0; Start-Sleep -Milliseconds 15 }
function Write-Text($text) { foreach ($c in $text.ToCharArray()) { if ($c -eq "`n") { Key 13 } else { [void][LyneProbe]::PostMessage($h, 0x102, [IntPtr][int]$c, [IntPtr]0) } }; Start-Sleep -Milliseconds 40 }
function Label($text) { Key 13; Write-Text $text; Key 27 }
# Chooses a style: 'ink' 0-7, 'size', 'line' or 'fill' 0-2. Shapes and lines have the last three behind a button.
function Look($what, [int]$n, [bool]$Lined = $true, [bool]$Closed = $true) {
  $x = [math]::Floor(($w - (241 + $(if ($Lined) { 66 } else { 96 }))) / 2) + 6
  if ($what -eq 'ink') { Click ($x + 27 * $n + 13) ($tall - 36); return }
  if (-not $Lined) { Click ($x + 229 + 32 * $n + 16) ($tall - 36); return }
  $x += 229 + 33; $rows = $(if ($Closed) { 3 } else { 2 }); $row = switch ($what) { 'size' { 0 } 'line' { 1 } 'fill' { 2 } }
  Click $x ($tall - 36); Click ($x + 112 - 10 - 38 * (3 - $n) + 19) ($tall - 52 - 14 - 16 - 38 * $rows + 8 + 38 * $row + 19); Click $x ($tall - 36)
}
# Picks one of the shapes, from left to right.
function Shape([int]$n) { Key 0x53; Click ([math]::Floor(($w - 342) / 2) - 76 + 38 * $n + 19) 97 }
function Shoot($path) { Start-Sleep -Milliseconds 250; $b = [LyneProbe]::Grab($h); $b.Save($path); $b.Dispose() }
Start-Sleep -Milliseconds 400
$b = [LyneProbe]::Grab($h); $w = $b.Width; $tall = $b.Height; $b.Dispose()
Shoot ($Shot -replace '\.png$', '-empty.png')
# Boxes with labels
Key 0x52; Look ink 6; Look fill 2
Stroke 150,190,350,300; Label 'Idea'
Key 0x4F; Look ink 5; Look fill 1
Stroke 500,170,720,310; Label 'Sketch it'
Key 0x44; Look ink 3; Look fill 2
Stroke 850,160,1050,330; Label 'Good?'
# Arrows that stick
Key 0x41; Look ink 0 $true $false
Stroke 340,245,515,240; Key 0x41; Stroke 705,240,870,245
Key 0x41; Stroke 950,325,610,300; Stroke 780,342,790,410
Key 0x1B; Key 0x54; Click 820 440; Write-Text 'not yet'; Key 27
# Extra shapes
Shape 6; Look ink 7; Look fill 2; Stroke 130,430,330,560; Label 'cloud'; Stroke 230,402,206,405
Shape 7; Look ink 4; Look fill 0; Stroke 400,430,520,570
Shape 5; Look ink 2; Look fill 2; Stroke 980,430,1090,540; Stroke 1035,402,1062,408
# Marker, then pen
Key 0x4D; Look ink 4 $false $false; Stroke 610,508,800,504
Key 0x50; Look ink 0 $false $false
Curve { param($t) (590 + 230 * $t); (505 + 22 * [math]::Sin($t * 19) * (1 - 0.4 * $t)) } 110
Curve { param($t) $a = $t * 6.28 * 2.6; (900 + $a * 2.6 * [math]::Cos($a)); (540 + $a * 2.6 * [math]::Sin($a)) } 130
# A post-it: its own colours sit where the others do.
Key 0x4E; Stroke 650,545,790,665; Write-Text "Ask Sam `u{1F44D}`u{2615}"; Key 27; Key 0x1B
Send 0x200 0 600 380
Shoot $Shot
# Undo everything from the toolbar, redo it all: the picture must come back exactly.
$a = [LyneProbe]::Grab($h)
$undo = 14 + 6 + 17
1..60 | % { Send 0x201 1 $undo ($tall - 36); Send 0x202 0 $undo ($tall - 36) }; Start-Sleep -Milliseconds 300; $u = [LyneProbe]::Grab($h)
1..60 | % { Send 0x201 1 ($undo + 34) ($tall - 36); Send 0x202 0 ($undo + 34) ($tall - 36) }; Key 0x1B; Send 0x200 0 600 380; Start-Sleep -Milliseconds 300; $r = [LyneProbe]::Grab($h)
function Compare-Shot($m, $n) { $c = 0; for ($y = 0; $y -lt $m.Height; $y += 2) { for ($x = 0; $x -lt $m.Width; $x += 2) { if ($m.GetPixel($x, $y) -ne $n.GetPixel($x, $y)) { $c++ } } }; $c }
"undo changed $(Compare-Shot $a $u) sampled pixels; undo + redo left $(Compare-Shot $a $r) different"
# Picked: a move takes the arrow along.
Key 0x56; Stroke 610,190,640,215; Send 0x200 0 600 390; Shoot ($Shot -replace '\.png$', '-picked.png')
Key 0x1B; Click 60 39; Click 90 303; Send 0x200 0 600 390; Shoot ($Shot -replace '\.png$', '-light.png'); Click 60 39; Click 90 303; Send 0x200 0 600 390
# Ctrl + wheel, both ways, over the middle of the window, then a plain scroll.
Add-Type -Name N -Namespace W -MemberDefinition '[StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; } [DllImport("user32")] public static extern bool ClientToScreen(IntPtr h, ref P p);'
$q = New-Object W.N+P; $q.X = 590; $q.Y = 480; [void][W.N]::ClientToScreen($h, [ref]$q)
1..4 | % { Send 0x20A 0x00780008 $q.X $q.Y }; Shoot ($Shot -replace '\.png$', '-zoomed.png')
1..9 | % { Send 0x20A 0xFF880008 $q.X $q.Y }; 1..2 | % { Send 0x20A 0xFF880000 $q.X $q.Y }; Shoot ($Shot -replace '\.png$', '-out.png')
$a.Dispose(); $u.Dispose(); $r.Dispose()
$p.Refresh(); 'running {0}, working set {1:n1} MB' -f (-not $p.HasExited), ($p.WorkingSet64 / 1MB)
[void][LyneProbe]::PostMessage($h, 0x10, 0, 0); if (-not $p.WaitForExit(2000)) { $p.Kill(); 'had to force-close' }; "exit code $($p.ExitCode)"
if (Test-Path $env:LYNE_DATA) { Remove-Item -Recurse $env:LYNE_DATA }
