# Draws app\lyne.ico: one looping pen stroke, an "l", on lyne's dark indigo.
param([string]$Preview)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path $PSScriptRoot
# The stroke, as cubic curves on a 100-unit square.
$loop = [Drawing.PointF[]]@(@(22,66),@(44,64),@(69,42),@(66,24),@(64,12),@(47,14),@(44,34),@(41,56),@(42,82),@(58,81),@(67,80),@(74,72),@(79,63) | % { [Drawing.PointF]::new($_[0], $_[1]) })
function Draw([int]$size) {
  $big = [math]::Max(1024, $size * 4); $s = $big / 100
  $b = [Drawing.Bitmap]::new($big, $big); $g = [Drawing.Graphics]::FromImage($b); $g.SmoothingMode = 'AntiAlias'; $g.ScaleTransform($s, $s)
  # Small sizes fill more of the square and get a bolder line, so they stay readable.
  $edge = if ($size -le 24) { 0 } elseif ($size -le 48) { 2 } else { 5 }
  $side = 100 - 2 * $edge; $d = 46
  $shape = [Drawing.Drawing2D.GraphicsPath]::new()
  $shape.AddArc($edge, $edge, $d, $d, 180, 90); $shape.AddArc($edge + $side - $d, $edge, $d, $d, 270, 90); $shape.AddArc($edge + $side - $d, $edge + $side - $d, $d, $d, 0, 90); $shape.AddArc($edge, $edge + $side - $d, $d, $d, 90, 90); $shape.CloseFigure()
  $fill = [Drawing.Drawing2D.LinearGradientBrush]::new([Drawing.PointF]::new(0, 0), [Drawing.PointF]::new(0, 100), [Drawing.Color]::FromArgb(92, 99, 214), [Drawing.Color]::FromArgb(54, 56, 138))
  $g.FillPath($fill, $shape)
  # Like lyne's ink, the line swells and thins: circles along the curve.
  $wide = if ($size -le 16) { 12.5 } elseif ($size -le 24) { 11 } elseif ($size -le 48) { 9.5 } else { 8.5 }
  $swell = if ($size -le 24) { 0 } else { 0.42 }
  for ($c = 0; $c -lt 4; $c++) {
    $p = $loop[(3 * $c)..(3 * $c + 3)]
    for ($i = 0; $i -le 300; $i++) {
      $t = $i / 300; $u = 1 - $t; $all = ($c + $t) / 4
      $x = $u*$u*$u*$p[0].X + 3*$u*$u*$t*$p[1].X + 3*$u*$t*$t*$p[2].X + $t*$t*$t*$p[3].X
      $y = $u*$u*$u*$p[0].Y + 3*$u*$u*$t*$p[1].Y + 3*$u*$t*$t*$p[2].Y + $t*$t*$t*$p[3].Y
      $r = $wide / 2 * (1 - $swell * [math]::Pow([math]::Abs(2 * $all - 1), 2.5))
      $g.FillEllipse([Drawing.Brushes]::White, [single]($x - $r), [single]($y - $r), [single](2 * $r), [single](2 * $r))
    }
  }
  $g.Dispose()
  # Halve step by step: a plain average, so no detail is skipped.
  while ($b.Width -ge 2 * $size) { $n = [math]::Max($size, [int]($b.Width / 2)); $h = Shrink $b $n; $b.Dispose(); $b = $h }
  if ($b.Width -ne $size) { $h = Shrink $b $size; $b.Dispose(); $b = $h }
  $b
}
function Shrink($from, [int]$n) {
  $to = [Drawing.Bitmap]::new($n, $n); $g = [Drawing.Graphics]::FromImage($to); $g.InterpolationMode = 'HighQualityBicubic'; $g.PixelOffsetMode = 'HighQuality'
  $wrap = [Drawing.Imaging.ImageAttributes]::new(); $wrap.SetWrapMode('TileFlipXY')
  $g.DrawImage($from, [Drawing.Rectangle]::new(0, 0, $n, $n), 0, 0, $from.Width, $from.Height, 'Pixel', $wrap); $g.Dispose(); $to
}
$sizes = 16, 20, 24, 32, 40, 48, 64, 256
$images = foreach ($size in $sizes) { $b = Draw $size; $m = [IO.MemoryStream]::new(); $b.Save($m, [Drawing.Imaging.ImageFormat]::Png); $b.Dispose(); , $m.ToArray() }
# An icon file: a list of sizes, then a PNG for each.
$out = [IO.MemoryStream]::new(); $w = [IO.BinaryWriter]::new($out)
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count); $at = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
  $w.Write([byte]($sizes[$i] % 256)); $w.Write([byte]($sizes[$i] % 256)); $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]32)
  $w.Write([uint32]$images[$i].Length); $w.Write([uint32]$at); $at += $images[$i].Length
}
foreach ($m in $images) { $w.Write([byte[]]$m) }
[IO.File]::WriteAllBytes("$root\app\lyne.ico", $out.ToArray())
'app\lyne.ico: {0:n1} KB' -f ($out.Length / 1KB)
if ($Preview) {
  # Every size on light and dark, with the small ones also enlarged.
  $b = [Drawing.Bitmap]::new(1000, 560); $g = [Drawing.Graphics]::FromImage($b); $g.InterpolationMode = 'NearestNeighbor'; $g.PixelOffsetMode = 'Half'
  $g.Clear([Drawing.Color]::FromArgb(243, 243, 243)); $g.FillRectangle([Drawing.Brushes]::Black, 0, 280, 1000, 280)
  foreach ($y in 10, 290) { $x = 10
    for ($i = $sizes.Count - 1; $i -ge 0; $i--) { $p = [Drawing.Image]::FromStream([IO.MemoryStream]::new($images[$i])); $g.DrawImage($p, $x, $y, $sizes[$i], $sizes[$i]); $x += $sizes[$i] + 12; $p.Dispose() }
    $x = 290; foreach ($i in 0, 2, 3) { $p = [Drawing.Image]::FromStream([IO.MemoryStream]::new($images[$i])); $g.DrawImage($p, $x, $y + 85, 180, 180); $x += 200; $p.Dispose() } }
  $g.Dispose(); $b.Save($Preview); $b.Dispose()
}
