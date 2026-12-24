# Drives a real lyne window with mouse messages, checks the result, and saves a picture of it.
param([string]$Shot = "$PSScriptRoot\..\build\demo.png")
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\measure.ps1" -Raw
$from = $src.IndexOf('Add-Type -AssemblyName'); $to = $src.IndexOf('$Exe = (Resolve-Path')
Invoke-Expression $src.Substring($from, $to - $from)
# Keep away from the real saved board.
$env:LYNE_DATA = Join-Path ([IO.Path]::GetTempPath()) "lyne-demo-$PID"
$p = Start-Process "$PSScriptRoot\..\build\lyne.exe" -PassThru
$h = [IntPtr]::Zero; $sw = [Diagnostics.Stopwatch]::StartNew()
while ($h -eq [IntPtr]::Zero -and $sw.ElapsedMilliseconds -lt 15000) { $h = [LyneProbe]::Find($p.Id) }
if ($h -eq [IntPtr]::Zero) { throw 'no window' }
function At($x, $y) { [IntPtr](([int]$y -shl 16) -bor ([int]$x -band 0xFFFF)) }
function Send($m, $w, $x, $y) { [void][LyneProbe]::PostMessage($h, $m, [IntPtr]$w, (At $x $y)) }
function Click($x, $y) { Send 0x201 1 $x $y; Send 0x202 0 $x $y; Start-Sleep -Milliseconds 30 }
function Stroke([double[]]$xy) {
  Send 0x201 1 $xy[0] $xy[1]
  for ($i = 2; $i -lt $xy.Count; $i += 2) {
    $x0 = $xy[$i-2]; $y0 = $xy[$i-1]; $dx = $xy[$i] - $x0; $dy = $xy[$i+1] - $y0
    $n = [math]::Max(1, [int]([math]::Sqrt($dx*$dx + $dy*$dy) / 7))
    foreach ($s in 1..$n) { Send 0x200 1 ($x0 + $dx*$s/$n) ($y0 + $dy*$s/$n); Start-Sleep -Milliseconds 1 }
  }
  Send 0x202 0 $xy[-2] $xy[-1]; Start-Sleep -Milliseconds 15
}
function Shoot($path) { Start-Sleep -Milliseconds 250; $b = [LyneProbe]::Grab($h); $b.Save($path); $b.Dispose() }
Start-Sleep -Milliseconds 400
$b = [LyneProbe]::Grab($h); $w = $b.Width; $b.Dispose()
$bar = [math]::Floor(($w - 215) / 2)
Shoot ($Shot -replace '\.png$', '-empty.png')
# Rectangles
Click ($bar + 101) 39
Stroke 190,330,420,450; Stroke 760,330,990,450; Stroke 475,560,705,660
# Pen: arrows, then handwriting
Click ($bar + 63) 39
Stroke 432,388,500,376,590,374,680,380,746,390; Stroke 728,376,747,390,729,405
Stroke 872,462,870,486,862,512,848,538,828,560,802,580,772,595,746,603,722,606; Stroke 741,590,721,607,745,617
Stroke 306,462,308,486,316,512,330,538,350,560,376,580,406,595,432,603,458,606; Stroke 436,592,459,607,434,617
Stroke 262,372,262,400,264,414,272,416
Stroke 284,384,288,402,297,406,308,384; Stroke 309,384,304,412,294,430,280,428
Stroke 320,384,321,412; Stroke 321,396,329,386,338,390,339,412
Stroke 351,400,367,396,366,386,356,384,349,398,354,412,370,408
Stroke 846,392,847,414; Stroke 846,378,847,380
Stroke 862,390,863,414; Stroke 863,400,870,391,879,392,881,414
Stroke 897,370,898,414; Stroke 915,388,899,402,917,414
Stroke 562,610,582,632,622,588
Send 0x200 0 600 300
Shoot $Shot
# Undo twice from the toolbar, redo twice: the picture must come back exactly.
$a = [LyneProbe]::Grab($h)
1..2 | % { Click ($bar + 152) 39 }; Start-Sleep -Milliseconds 100; $u = [LyneProbe]::Grab($h)
1..2 | % { Click ($bar + 190) 39 }; Send 0x200 0 600 300; Start-Sleep -Milliseconds 150; $r = [LyneProbe]::Grab($h)
function Compare-Shot($m, $n) { $c = 0; for ($y = 0; $y -lt $m.Height; $y += 2) { for ($x = 0; $x -lt $m.Width; $x += 2) { if ($m.GetPixel($x, $y) -ne $n.GetPixel($x, $y)) { $c++ } } }; $c }
"undo changed $(Compare-Shot $a $u) sampled pixels; undo + redo left $(Compare-Shot $a $r) different"
# Ctrl + wheel, both ways, over the middle of the window, then a plain scroll.
Add-Type -Name N -Namespace W -MemberDefinition '[StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; } [DllImport("user32")] public static extern bool ClientToScreen(IntPtr h, ref P p);'
$q = New-Object W.N+P; $q.X = 590; $q.Y = 480; [void][W.N]::ClientToScreen($h, [ref]$q)
1..4 | % { Send 0x20A 0x00780008 $q.X $q.Y }; Shoot ($Shot -replace '\.png$', '-zoomed.png')
1..9 | % { Send 0x20A 0xFF880008 $q.X $q.Y }; 1..2 | % { Send 0x20A 0xFF880000 $q.X $q.Y }; Shoot ($Shot -replace '\.png$', '-out.png')
$a.Dispose(); $u.Dispose(); $r.Dispose()
$p.Refresh(); 'running {0}, working set {1:n1} MB' -f (-not $p.HasExited), ($p.WorkingSet64 / 1MB)
[void][LyneProbe]::PostMessage($h, 0x10, 0, 0); if (-not $p.WaitForExit(2000)) { $p.Kill(); 'had to force-close' }; "exit code $($p.ExitCode)"
if (Test-Path $env:LYNE_DATA) { Remove-Item -Recurse $env:LYNE_DATA }
