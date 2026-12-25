# Draws rough shapes in a real window, with and without holding the pen still at the end.
param([string]$Keep)
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\ink.ps1" -Raw
$from = $src.IndexOf('$src = Get-Content'); $to = $src.IndexOf('# Joined-up loops')
Invoke-Expression $src.Substring($from, $to - $from).Replace('$PSScriptRoot', $PSScriptRoot).Replace('lyne-ink-', 'lyne-hold-').Replace('Send 0x202 0 $xy[0] $xy[1]; Start-Sleep -Milliseconds 30', 'Start-Sleep -Milliseconds $script:hold; Send 0x202 0 $xy[0] $xy[1]; Start-Sleep -Milliseconds 30')
$script:hold = 0; $script:failed = 0; $script:n = 0
function Check($name, $ok) { '{0}  {1}' -f ($(if ($ok) { 'ok  ' } else { $script:failed++; 'FAIL' })), $name }
# Along straight lines between corners, with a slow wobble like a hand's.
function Rough([double[]]$corner, $wobble = 5) {
  $script:n++; $k = $script:n; $len = @(0); for ($i = 2; $i -lt $corner.Count; $i += 2) { $len += $len[-1] + [math]::Sqrt([math]::Pow($corner[$i] - $corner[$i-2], 2) + [math]::Pow($corner[$i+1] - $corner[$i-1], 2)) }
  Ink ([int]($len[-1] / 5)) { param($t) $s = $t * $len[-1]; $j = 1; while ($j + 1 -lt $len.Count -and $len[$j] -lt $s) { $j++ }; $u = ($s - $len[$j-1]) / ($len[$j] - $len[$j-1])
    ($corner[2*$j-2] + ($corner[2*$j] - $corner[2*$j-2]) * $u + $wobble * [math]::Sin($s / 31 + $k)); ($corner[2*$j-1] + ($corner[2*$j+1] - $corner[2*$j-1]) * $u + $wobble * [math]::Cos($s / 27 + $k)) } }
function Round($x, $y, $rx, $ry) { $script:n++; $k = $script:n; Ink 110 { param($t) $a = $t * 6.6 - 1.7; ($x + ($rx + 6 * [math]::Sin($a * 2 + $k)) * [math]::Cos($a)); ($y + ($ry + 5 * [math]::Cos($a * 3 + $k)) * [math]::Sin($a)) } }
function Draw-All {
  $script:n = 0
  Rough 120,130,330,125,335,245,122,250,118,124
  Round 520 190 85 80
  Rough 800,110,900,190,805,270,700,192,803,112
  Rough 1010,115,1100,265,920,262,1008,118
  Rough 130,420,430,425,392,398,431,426,390,455
  Ink 60 { param($t) (520 + 230 * $t); (470 - 340 * $t * (1 - $t) + 3 * [math]::Sin($t * 11)) }
  Rough 850,390,1060,440,1035,560,825,508,851,388
}
function Grab { Start-Sleep -Milliseconds 200; [LyneProbe]::Grab($h) }
function Compare-Shot($m, $o) { $c = 0; for ($y = 80; $y -lt $m.Height - 90; $y += 2) { for ($x = 0; $x -lt $m.Width; $x += 2) { if ($m.GetPixel($x, $y) -ne $o.GetPixel($x, $y)) { $c++ } } }; $c }
$undo = 14 + 6 + 32 + 54 + 32 + 13 + 16; $b = Grab; $low = $b.Height - 36; $b.Dispose()
function Undo($times) { foreach ($i in 1..$times) { Send 0x201 1 $undo $low; Send 0x202 0 $undo $low }; Send 0x200 0 600 640 }
Draw-All; Send 0x200 0 600 640; $rough = Grab; Undo 7; $blank = Grab
$script:hold = 720; Draw-All; Send 0x200 0 600 640; $tidy = Grab
Check 'holding still changes the drawing' ((Compare-Shot $rough $tidy) -gt 2000)
# Undoing the last shape's tidying brings back its own ink, which the first round also has.
Undo 14; $end = Grab; Check 'two undos for each shape clear it all' ((Compare-Shot $blank $end) -eq 0)
$script:hold = 0; Rough 300,200,600,200; Undo 1; $script:hold = 720; Rough 300,300,600,300; $a = Grab; Undo 1; $b = Grab; $c = (Compare-Shot $a $b), (Compare-Shot $b $blank); Check "one undo brings the ink back ($c)" ($c[0] -gt 20 -and $c[1] -gt 20)
if ($Keep) { $a.Save("$Keep\hold-a.png"); $b.Save("$Keep\hold-b.png") }
Undo 1
# A pen resting on something that is no shape must not keep the program busy.
Send 0x201 1 300 300; foreach ($i in 1..60) { Send 0x200 1 (300 + 3 * $i) (300 + 40 * [math]::Sin($i / 4)); Start-Sleep -Milliseconds 4 }; Start-Sleep -Milliseconds 900
$p.Refresh(); $was = $p.TotalProcessorTime; Start-Sleep 2; $p.Refresh(); Check 'resting costs nothing' (($p.TotalProcessorTime - $was).TotalMilliseconds -lt 16); Send 0x202 0 480 300
if ($Keep) { $rough.Save("$Keep\hold-rough.png"); $tidy.Save("$Keep\hold-tidy.png") }
[void][LyneProbe]::PostMessage($h, 0x10, 0, 0); if (-not $p.WaitForExit(3000)) { $p.Kill(); $script:failed++; 'FAIL  did not close' }
if (Test-Path $env:LYNE_DATA) { Remove-Item -Recurse $env:LYNE_DATA }
if ($failed) { "$failed failed"; exit 1 } else { 'all passed' }
