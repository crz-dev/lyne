# Draws handwriting in a real window at different speeds and saves a picture, to judge the ink by eye.
param([string]$Shot = "$PSScriptRoot\..\build\ink.png", [int]$Notches = 0)
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\measure.ps1" -Raw
Invoke-Expression $src.Substring($src.IndexOf('Add-Type -AssemblyName'), $src.IndexOf('$Exe = (Resolve-Path') - $src.IndexOf('Add-Type -AssemblyName'))
$env:LYNE_DATA = Join-Path ([IO.Path]::GetTempPath()) "lyne-ink-$PID"
trap { if ($p -and -not $p.HasExited) { $p.Kill() }; break }
$p = $null; $h = [IntPtr]::Zero; [void][LyneProbe]::Launch("$PSScriptRoot\..\build\lyne.exe", [ref]$p, [ref]$h); Start-Sleep -Milliseconds 400
function Send($m, $w, $x, $y) { [void][LyneProbe]::PostMessage($h, $m, [IntPtr]$w, [IntPtr](([int][math]::Round($y) -shl 16) -bor ([int][math]::Round($x) -band 0xFFFF))) }
# Whole-pixel positions, one every 4 ms, like a real mouse.
function Ink($n, [scriptblock]$f) { $w = [Diagnostics.Stopwatch]::StartNew(); foreach ($i in 0..$n) { $xy = & $f ($i / $n); Send $(if ($i) { 0x200 } else { 0x201 }) 1 $xy[0] $xy[1]; while ($w.ElapsedMilliseconds -lt 4 * $i) { } }; Send 0x202 0 $xy[0] $xy[1]; Start-Sleep -Milliseconds 30 }
# Joined-up loops, slow to fast; a shallow line; a zigzag with sharp corners; quick dashes; dots.
Ink 420 { param($t) (150 + 330 * $t - 26 * [math]::Sin($t * 50)); (200 - 34 * [math]::Cos($t * 50)) }
Ink 110 { param($t) (560 + 430 * $t - 40 * [math]::Sin($t * 38)); (200 - 44 * [math]::Cos($t * 38)) }
Ink 300 { param($t) (150 + 330 * $t); (300 + 14 * $t) }
Ink 60 { param($t) $s = $t * 10; $q = $s - [math]::Floor($s); (560 + 430 * $t); (290 + 40 * [math]::Abs(2 * $q - 1)) }
foreach ($dash in 0..5) { Ink 9 { param($t) (150 + 45 * $dash + 34 * $t); (420 - 60 * $t * $t) } }
foreach ($dot in 0..3) { Ink 1 { param($t) (450 + 22 * $dot); 410 } }
Ink 260 { param($t) $a = $t * 6.2832; (680 + 90 * [math]::Pow([math]::Sin($a), 3)); (430 - 5.6 * (13 * [math]::Cos($a) - 5 * [math]::Cos(2 * $a) - 2 * [math]::Cos(3 * $a) - [math]::Cos(4 * $a))) }
Ink 200 { param($t) (830 + 170 * $t); (430 + 38 * [math]::Sin($t * 12.566) * (1 - $t)) }
if ($Notches) { Add-Type -Name N -Namespace W -MemberDefinition '[StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; } [DllImport("user32")] public static extern bool ClientToScreen(IntPtr h, ref P p);'
  $q = New-Object W.N+P; $q.X = 330; $q.Y = 230; [void][W.N]::ClientToScreen($h, [ref]$q); 1..$Notches | % { Send 0x20A 0x00780008 $q.X $q.Y } }
Send 0x200 0 600 600; Start-Sleep -Milliseconds 700
$b = [LyneProbe]::Grab($h); $b.Save($Shot); $b.Dispose()
[void][LyneProbe]::PostMessage($h, 0x10, 0, 0); if (-not $p.WaitForExit(3000)) { $p.Kill() }
if (Test-Path $env:LYNE_DATA) { Remove-Item -Recurse $env:LYNE_DATA }
