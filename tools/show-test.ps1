# Presents frames, replays a drawing, saves it as a video and draws over the screen, in real windows.
param([string]$Keep)
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\boards-test.ps1" -Raw
$from = $src.IndexOf('$src = Get-Content'); $to = $src.IndexOf("`ntry {")
Invoke-Expression $src.Substring($from, $to - $from).Replace('lyne-boards-', 'lyne-show-').Replace('$PSScriptRoot', $PSScriptRoot)
Add-Type -Name Glass -Namespace W -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, X, B; }
[StructLayout(LayoutKind.Sequential)] public struct M { public int Size; public R All, Free; public int Flags; }
[DllImport("user32", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowW(string c, string t);
[DllImport("user32")] public static extern bool GetWindowRect(IntPtr h, out R r);
[DllImport("user32")] public static extern bool ShowWindow(IntPtr h, int how);
[DllImport("user32")] public static extern bool IsZoomed(IntPtr h);
[DllImport("user32")] public static extern bool IsWindowVisible(IntPtr h);
[DllImport("user32")] public static extern IntPtr MonitorFromWindow(IntPtr h, int how);
[DllImport("user32")] public static extern bool GetMonitorInfoW(IntPtr m, ref M i);
[DllImport("user32")] public static extern IntPtr GetWindowLongPtrW(IntPtr h, int at);
[DllImport("user32")] public static extern IntPtr WindowFromPoint(long p);
[DllImport("user32")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
'@
[void][W.Glass]::SetThreadDpiAwarenessContext([IntPtr]-4)
function Get-Place { $r = [W.Glass+R]::new(); [void][W.Glass]::GetWindowRect($h, [ref]$r); "$($r.L),$($r.T) $($r.X - $r.L)x$($r.B - $r.T)" }
function Get-Display { $m = [W.Glass+M]::new(); $m.Size = 40; [void][W.Glass]::GetMonitorInfoW([W.Glass]::MonitorFromWindow($h, 2), [ref]$m); $a = $m.All; "$($a.L),$($a.T) $($a.X - $a.L)x$($a.B - $a.T)" }
# Every bright point, whatever its colour.
function Get-Print { $b = [LyneProbe]::Grab($h); $s = [Text.StringBuilder]::new(); $n = 0; $step = [math]::Ceiling($b.Width / 400)
  for ($y = 80; $y -lt $b.Height - 90; $y += $step) { for ($x = 0; $x -lt $b.Width; $x += $step) { $c = $b.GetPixel($x, $y); if ([math]::Max($c.R, $c.G) -gt 150) { $n++; [void]$s.Append("$x,$y,$($c.R);") } } }; $b.Dispose(); $script:lit = $n; $s.ToString() }
function Drag($x, $y, $x1, $y1) { Send 0x201 1 $x $y; foreach ($i in 1..12) { Send 0x200 1 ($x + ($x1 - $x) * $i / 12) ($y + ($y1 - $y) * $i / 12) }; Send 0x202 0 $x1 $y1; Start-Sleep -Milliseconds 60 }
function Click($x, $y) { Send 0x201 1 $x $y; Send 0x202 0 $x $y; Start-Sleep -Milliseconds 80 }
function Shoot($name) { if ($Keep) { $b = [LyneProbe]::Grab($h); $b.Save("$Keep\$name.png"); $b.Dispose() } }
function Get-Glass { [W.Glass]::FindWindowW('lyne-glass', [NullString]::Value) }
function Open-Glass { $script:p = Start-Process $exe '-over' -PassThru; $t = [Diagnostics.Stopwatch]::StartNew(); do { $script:h = Get-Glass } while ($h -eq [IntPtr]::Zero -and $t.ElapsedMilliseconds -lt 6000); $script:ms = $t.ElapsedMilliseconds; if ($h -eq [IntPtr]::Zero) { throw 'no glass' }; Start-Sleep -Milliseconds 500 }
# How many points of a small part of the real screen are red. Windows gives no picture of the glass by itself.
function Get-Red { $b = [Drawing.Bitmap]::new(9, 41); $g = [Drawing.Graphics]::FromImage($b); $g.CopyFromScreen($r.L + $x, $r.T + $y - 20, 0, 0, $b.Size); $g.Dispose(); $n = 0
  for ($i = 0; $i -lt 9; $i++) { for ($j = 0; $j -lt 41; $j++) { $c = $b.GetPixel($i, $j); if ($c.R -gt 200 -and $c.R - $c.G -gt 80 -and $c.R - $c.B -gt 80) { $n++ } } }; $b.Dispose(); $n }
# How long a video is and how big, and pictures from its start, middle and end.
function Read-Film($path) {
  $code = @'
param($path, $out)
Add-Type -AssemblyName System.Runtime.WindowsRuntime
[void][Windows.Media.Editing.MediaClip, Windows.Media.Editing, ContentType = WindowsRuntime]; [void][Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]; [void][Windows.Graphics.Imaging.ImageStream, Windows.Graphics.Imaging, ContentType = WindowsRuntime]
$typed = [WindowsRuntimeSystemExtensions].GetMethods() | ? { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.IsGenericMethod -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | select -First 1
function Await($op, $type) { $t = $typed.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(); $t.Result }
$file = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($path)) ([Windows.Storage.StorageFile])
$clip = Await ([Windows.Media.Editing.MediaClip]::CreateFromFileAsync($file)) ([Windows.Media.Editing.MediaClip])
$all = New-Object Windows.Media.Editing.MediaComposition; [Collections.Generic.ICollection[Windows.Media.Editing.MediaClip]].GetMethod('Add').Invoke($all.Clips, @($clip)); $v = $clip.GetVideoEncodingProperties(); $long = $clip.OriginalDuration.TotalSeconds
$i = 0; foreach ($at in 0, ($long * 0.4), ($long - 0.2)) {
  $s = Await ($all.GetThumbnailAsync([TimeSpan]::FromSeconds($at), $v.Width, $v.Height, 'NearestFrame')) ([Windows.Graphics.Imaging.ImageStream])
  $f = [IO.File]::Create("$out-$i.png"); [IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($s).CopyTo($f); $f.Close(); $i++ }
"$($v.Subtype) $($v.Width)x$($v.Height) $([math]::Round($v.FrameRate.Numerator / $v.FrameRate.Denominator)) $([math]::Round($long, 1))"
'@
  [IO.File]::WriteAllText("$root\film.ps1", $code); powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$root\film.ps1" $path "$root\film" }
# How many of a picture's points differ from its corner, and the colour of the brightest red one.
function Read-Marks($png) { $b = [Drawing.Bitmap]::new($png); $c = $b.GetPixel(4, 4); $n = 0; $script:red = $c
  for ($y = 0; $y -lt $b.Height; $y += 4) { for ($x = 0; $x -lt $b.Width; $x += 4) { $q = $b.GetPixel($x, $y); if ([math]::Abs($q.R - $c.R) + [math]::Abs($q.G - $c.G) + [math]::Abs($q.B - $c.B) -gt 60) { $n++; if ($q.R - $q.B -gt $red.R - $red.B) { $script:red = $q } } } }; $script:paper = $c; $b.Dispose(); $n }
try {
  Open-App; $b = [LyneProbe]::Grab($h); $w = $b.Width; $tall = $b.Height; $b.Dispose()
  Key 0x52; $x = [math]::Floor(($w - 334) / 2) + 6; Click ($x + 27 * 2 + 13) ($tall - 36)
  Drag 150 220 330 340; Key 27; Key 0x4F; Drag 620 220 800 340; Key 27; Key 0x46; Drag 100 140 480 420; Key 27; Key 27; Key 0x46; Drag 560 140 940 420; Key 27; Key 27; Start-Sleep -Milliseconds 900
  $place = Get-Place; $before = Get-Print; $file = (Get-FileHash "$data\board.lyne").Hash
  Key 0x74; Start-Sleep -Milliseconds 500; $one = Get-Print; Shoot show1
  Check "F5 fills the screen with the first frame ($(Get-Place))" ((Get-Place) -eq (Get-Display) -and $one -ne $before)
  Key 0x20; Start-Sleep -Milliseconds 800; $two = Get-Print; Shoot show2; Key 0x20; Start-Sleep -Milliseconds 300
  Check 'Space goes on to the second, which is the last' ($two -ne $one -and (Get-Print) -eq $two)
  Key 0x25; Start-Sleep -Milliseconds 800; Click 300 300; Start-Sleep -Milliseconds 800
  Check 'back again, and a click goes on too' ((Get-Print) -eq $two)
  Key 27; Start-Sleep -Milliseconds 700
  Check "Esc puts the window and the board back ($(Get-Place))" ((Get-Place) -eq $place -and (Get-Print) -eq $before)
  Start-Sleep -Milliseconds 900; Check 'the file is as it was' ((Get-FileHash "$data\board.lyne").Hash -eq $file)
  # The replay is in the menu under Present.
  Click 60 39; Shoot menu; Click 90 336; Start-Sleep -Milliseconds 350; $early = Get-Print; $a = $lit; Shoot replay; Start-Sleep -Milliseconds 5500; $late = Get-Print; $z = $lit; Shoot replayed
  Check "a replay draws it bit by bit ($a, then $z points)" ($a -lt $z -and $early -ne $late); Start-Sleep -Milliseconds 300; $cpu = $p.TotalProcessorTime; Start-Sleep -Milliseconds 700; $p.Refresh()
  Check 'and rests when it is done' ((Get-Print) -eq $late -and ($p.TotalProcessorTime - $cpu).TotalMilliseconds -lt 60)
  $film = { Click ([math]::Floor($w / 2) - 10) ($tall - 36) }
  & $film; Answer "$root\talk"; $t = [Diagnostics.Stopwatch]::StartNew(); Shoot filming; while (-not (Test-Path "$root\talk.mp4") -and $t.ElapsedMilliseconds -lt 60000) { Start-Sleep -Milliseconds 100 }; $took = $t.ElapsedMilliseconds
  Check "it becomes a video ($took ms, $([math]::Round((Get-Item "$root\talk.mp4" -ErrorAction Ignore).Length / 1KB)) KB)" ((Test-Path "$root\talk.mp4") -and -not (Get-ChildItem $root -Filter *unfinished*))
  $said = Read-Film "$root\talk.mp4"; $n = 0..2 | % { Read-Marks "$root\film-$_.png" }
  if ($Keep) { Copy-Item "$root\talk.mp4", "$root\film-*.png" $Keep }
  Check "which other programs can play ($said)" ($said -match '^H264 1920x1080 30 (\d+[.,]?\d*)$' -and [double]($Matches[1] -replace ',', '.') -gt 2)
  Check "from blank to finished ($($n -join ', ') points)" ($n[0] -eq 0 -and $n[1] -gt 0 -and $n[2] -gt $n[1])
  $b = [LyneProbe]::Grab($h); $own = $b.GetPixel(4, 300); $b.Dispose(); $off = [math]::Abs($own.R - $paper.R) + [math]::Abs($own.G - $paper.G) + [math]::Abs($own.B - $paper.B)
  Check "in the same colours (paper $($own.Name) and $($paper.Name), red $($red.Name))" ($off -le 6 -and $red.R -gt $red.B + 60)
  & $film; $d = Wait-Dialog; Start-Sleep -Milliseconds 700; [void][Dlg]::SendMessage([Dlg]::Edit($d), 0xC, [IntPtr]0, "$root\stop"); [void][Dlg]::PostMessage($d, 0x111, [IntPtr]1, [IntPtr]0)
  $t = [Diagnostics.Stopwatch]::StartNew(); while (-not ($seen = Test-Path "$root\stop.unfinished.mp4") -and $t.ElapsedMilliseconds -lt 5000) { }; Key 27; Start-Sleep -Milliseconds 800
  Check 'Esc stops a video and leaves nothing behind' ($seen -and -not (Get-ChildItem $root | ? Name -match 'stop|unfinished'))
  Key 27; Start-Sleep -Milliseconds 300; Check 'and then the board is back' ((Get-Print) -eq $before); Close-App
  # Glass over the screen.
  Open-Glass; $first = $ms; $look = [int64][W.Glass]::GetWindowLongPtrW($h, -20)
  Check "glass covers the screen, above all else and off the taskbar (ready in $first ms)" ((Get-Place) -eq (Get-Display) -and ($look -band 0x80088) -eq 0x80088)
  $r = [W.Glass+R]::new(); [void][W.Glass]::GetWindowRect($h, [ref]$r); $x = [math]::Floor(($r.X - $r.L) / 2); $y = [math]::Floor(($r.B - $r.T) / 2); $spot = ([long]($r.T + $y + 90) -shl 32) -bor [long]($r.L + $x)
  $was = Get-Red; Key 0x50; Drag ($x - 150) $y ($x + 150) $y; Start-Sleep -Milliseconds 300; $now = Get-Red; Check "it can be drawn on ($was, then $now red points)" ($now -ge $was + 18 -and [W.Glass]::WindowFromPoint($spot) -eq $h)
  Key 0x56; Start-Sleep -Milliseconds 300; Check 'and lets the mouse through to what is below' ([W.Glass]::WindowFromPoint($spot) -ne $h)
  $twice = Start-Process $exe '-over' -PassThru; Check 'asking twice brings only one' ($twice.WaitForExit(4000) -and -not $p.HasExited)
  $cpu = $p.TotalProcessorTime; Start-Sleep -Seconds 1; $p.Refresh(); Check 'it rests while nothing is drawn' (($p.TotalProcessorTime - $cpu).TotalMilliseconds -lt 60)
  $files = Names; Key 27; Check "Esc takes it away without a trace ($(Names))" ($p.WaitForExit(4000) -and $p.ExitCode -eq 0 -and (Names) -eq $files)
  Open-Glass; Key 0x50; Drag ($x - 150) $y ($x + 150) $y
  # The button before the last one of the bar keeps it.
  $n = @(Get-ChildItem $data -Filter *.lyne).Count
  Click ($x + 165) 39; Start-Sleep -Milliseconds 2500; $h = [LyneProbe]::Find($p.Id); Start-Sleep -Milliseconds 800
  Check "or keeps the screen with the drawing on a new board ($(Names))" (-not $p.HasExited -and @(Get-ChildItem $data -Filter *.lyne).Count -eq $n + 1)
  # From the menu, over a maximised window, onto the board that is open.
  $main = $h; [void][W.Glass]::ShowWindow($main, 3); Start-Sleep -Milliseconds 400; $place = Get-Place; $before = Get-Print; $size = (Get-Item "$data\board-2.lyne").Length
  Key 0x74; Start-Sleep -Milliseconds 500; $full = (Get-Place) -eq (Get-Display); Key 27; Start-Sleep -Milliseconds 500
  Check "a maximised window goes back to that too ($(Get-Place))" ($full -and (Get-Place) -eq $place -and [W.Glass]::IsZoomed($main) -and (Get-Print) -eq $before)
  $b = [LyneProbe]::Grab($h); $more = [math]::Floor(($b.Width - 342) / 2) + 317; $b.Dispose(); Click $more 39; Click $more 226; Start-Sleep -Milliseconds 700; $h = Get-Glass
  $away = $h -ne [IntPtr]::Zero -and -not [W.Glass]::IsWindowVisible($main); Click ($x + 165) 39; Start-Sleep -Milliseconds 2500; $h = $main
  Check "glass from the menu hides the board, which then gets the screen" ($away -and [W.Glass]::IsWindowVisible($main) -and [W.Glass]::IsZoomed($main) -and (Get-Item "$data\board-2.lyne").Length -gt $size * 1.5)
  Key 0x74; Start-Sleep -Milliseconds 400; Close-App; Check 'closing in the middle of a show is fine' ($p.ExitCode -eq 0 -and (Names) -notmatch 'unreadable')
} finally {
  if ($p -and -not $p.HasExited) { $p.Kill(); $p.WaitForExit() }
  if (Test-Path $root) { Start-Sleep -Milliseconds 300; Remove-Item -Recurse -Force $root }
}
if ($failed) { "$failed failed"; exit 1 } else { 'all passed' }
