# Saves pictures through the real Windows dialog and compares them with what lyne shows.
param([string]$Keep)
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\measure.ps1" -Raw
$from = $src.IndexOf('Add-Type -AssemblyName'); $to = $src.IndexOf('$Exe = (Resolve-Path')
Invoke-Expression $src.Substring($from, $to - $from)
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class Dlg {
  public delegate bool Each(IntPtr h, IntPtr l);
  [DllImport("user32")] static extern bool EnumWindows(Each f, IntPtr l);
  [DllImport("user32")] static extern bool EnumChildWindows(IntPtr p, Each f, IntPtr l);
  [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, string l);
  [DllImport("user32", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, StringBuilder l);
  [DllImport("user32", EntryPoint = "PostMessageW")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  static string Class(IntPtr h) { var s = new StringBuilder(64); GetClassName(h, s, 64); return s.ToString(); }
  public static IntPtr Dialog(int pid) { var r = IntPtr.Zero; EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid && IsWindowVisible(h) && Class(h) == "#32770") { r = h; return false; } return true; }, IntPtr.Zero); return r; }
  public static IntPtr Edit(IntPtr d) { var r = IntPtr.Zero; EnumChildWindows(d, (h, l) => { if (r == IntPtr.Zero && Class(h) == "Edit" && IsWindowVisible(h)) r = h; return true; }, IntPtr.Zero); return r; }
  // Everything a message says.
  public static string Says(IntPtr d) { var r = Text(d); EnumChildWindows(d, (h, l) => { if (Class(h) == "Static" || Class(h) == "DirectUIHWND") r += " | " + Text(h); return true; }, IntPtr.Zero); return r; }
  public static string Text(IntPtr h) { var s = new StringBuilder(4096); SendMessage(h, 0xD, (IntPtr)4096, s); return s.ToString(); }
}
'@
$env:LYNE_DATA = Join-Path ([IO.Path]::GetTempPath()) "lyne-export-$PID"
$root = $env:LYNE_DATA
[void](New-Item -ItemType Directory $root)
$script:failed = 0
function Check($name, $ok) { '{0}  {1}' -f ($(if ($ok) { 'ok  ' } else { $script:failed++; 'FAIL' })), $name }
function Send($m, $w, $x, $y) { [void][LyneProbe]::PostMessage($h, $m, [IntPtr]$w, [IntPtr](([int]$y -shl 16) -bor [int]$x)) }
function Drag($x, $y, $x1, $y1) { Send 0x201 1 $x $y; foreach ($i in 1..12) { Send 0x200 1 ($x + ($x1 - $x) * $i / 12) ($y + ($y1 - $y) * $i / 12) }; Send 0x202 0 $x1 $y1; Start-Sleep -Milliseconds 60 }
function Key($c) { Send 0x100 $c 0 0; Send 0x101 $c 0 0; Start-Sleep -Milliseconds 30 }
function Wait-Dialog([bool]$Open = $true) { $t = [Diagnostics.Stopwatch]::StartNew(); do { Start-Sleep -Milliseconds 50; $d = [Dlg]::Dialog($p.Id) } while (($d -ne [IntPtr]::Zero) -ne $Open -and $t.ElapsedMilliseconds -lt 15000); $d }
# Draws an SVG with Edge, or a PDF with Windows' own reader, at the size of the PNG next to it.
function Draw-Svg($path, $png, $w, $h) {
  $edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"; if (-not (Test-Path $edge)) { return $false }
  $e = Start-Process $edge "--headless=new --disable-gpu --hide-scrollbars --no-first-run --force-device-scale-factor=2 --window-size=$([int]($w / 2)),$([int]($h / 2)) `"--user-data-dir=$root\edge`" `"--screenshot=$png`" `"$(([Uri]$path).AbsoluteUri)`"" -PassThru -WindowStyle Hidden
  if (-not $e.WaitForExit(30000)) { $e.Kill($true) }; Test-Path $png }
function Draw-Pdf($path, $png, $w) {
  $code = @'
param($path, $png, $w)
Add-Type -AssemblyName System.Runtime.WindowsRuntime
[void][Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType = WindowsRuntime]; [void][Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
$ops = [WindowsRuntimeSystemExtensions].GetMethods() | ? { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 }
$typed = $ops | ? { $_.IsGenericMethod -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | select -First 1; $plain = $ops | ? { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' } | select -First 1
function Await($op, $type) { $t = $typed.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(); $t.Result }
$file = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($path)) ([Windows.Storage.StorageFile])
$doc = Await ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync($file)) ([Windows.Data.Pdf.PdfDocument])
$page = $doc.GetPage(0); $how = New-Object Windows.Data.Pdf.PdfPageRenderOptions; $how.DestinationWidth = $w
$out = [IO.File]::Create($png); $plain.Invoke($null, @($page.RenderToStreamAsync([IO.WindowsRuntimeStreamExtensions]::AsRandomAccessStream($out), $how))).Wait(); $out.Close()
"$($doc.PageCount) page, $($page.Size.Width) x $($page.Size.Height)"
'@
  [IO.File]::WriteAllText("$root\pdf.ps1", $code); powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$root\pdf.ps1" $path $png $w }
# The share of sampled pixels that clearly differ, in percent.
function Compare-Picture($a, $b) { $m = [Drawing.Bitmap]::new($a); $n = [Drawing.Bitmap]::new($b); $off = 0; $all = 0
  if ([math]::Abs($m.Width - $n.Width) -gt 2 -or [math]::Abs($m.Height - $n.Height) -gt 2) { "sizes: $($m.Size) $($n.Size)" | Write-Host; return 100 }
  for ($y = 0; $y -lt [math]::Min($m.Height, $n.Height); $y += 3) { for ($x = 0; $x -lt [math]::Min($m.Width, $n.Width); $x += 3) { $p = $m.GetPixel($x, $y); $q = $n.GetPixel($x, $y); $all++; if ([math]::Abs($p.R - $q.R) + [math]::Abs($p.G - $q.G) + [math]::Abs($p.B - $q.B) -gt 150) { $off++ } } }
  $m.Dispose(); $n.Dispose(); [math]::Round(100 * $off / $all, 2) }
function Save-As($path) {
  Send 0x201 1 60 39; Send 0x202 0 60 39; Send 0x201 1 90 226; Send 0x202 0 90 226
  $d = Wait-Dialog; if ($d -eq [IntPtr]::Zero) { throw 'no dialog' }
  Start-Sleep -Milliseconds 700; $e = [Dlg]::Edit($d); $script:first = [Dlg]::Text($e)
  if ($path) { [void][Dlg]::SendMessage($e, 0xC, [IntPtr]0, $path) }
  [void][Dlg]::PostMessage($d, 0x111, [IntPtr]$(if ($path) { 1 } else { 2 }), [IntPtr]0)
  Start-Sleep -Milliseconds 700
}
try {
  $p = Start-Process "$PSScriptRoot\..\build\lyne.exe" -PassThru
  $h = [IntPtr]::Zero; $sw = [Diagnostics.Stopwatch]::StartNew()
  while ($h -eq [IntPtr]::Zero -and $sw.ElapsedMilliseconds -lt 15000) { $h = [LyneProbe]::Find($p.Id) }
  if ($h -eq [IntPtr]::Zero) { throw 'no window' }
  Start-Sleep -Milliseconds 400; $b = [LyneProbe]::Grab($h); $w = $b.Width; $tall = $b.Height; $b.Dispose()
  # An empty board has nothing to save, and says so.
  Send 0x201 1 60 39; Send 0x202 0 60 39; Send 0x201 1 90 226; Send 0x202 0 90 226; $d = Wait-Dialog
  Check 'an empty board gets a message' ($d -ne [IntPtr]::Zero -and [Dlg]::Edit($d) -eq [IntPtr]::Zero)
  [void][Dlg]::PostMessage($d, 0x111, [IntPtr]2, [IntPtr]0); [void](Wait-Dialog $false)
  # A box, turned with its handle.
  Key 0x52; Drag 300 260 540 380
  Drag 420 232 520 260
  $path = "$env:LYNE_DATA\ünï 图.png"
  Save-As $path
  Check "the dialog suggests a name ($first)" ($first -like 'lyne*')
  Check 'the file is there' (Test-Path $path)
  $img = [Drawing.Bitmap]::new($path); $size = "$($img.Width)x$($img.Height)"
  $lit = 0; for ($y = 0; $y -lt $img.Height; $y += 2) { for ($x = 0; $x -lt $img.Width; $x += 2) { if ($img.GetPixel($x, $y).G -gt 120) { $lit++ } } }
  Check "Windows reads it as a picture ($size, $lit lit samples)" ($img.Width -gt 480 -and $img.Height -gt 300 -and $lit -gt 300)
  if ($Keep) { $img.Save($Keep) }; $img.Dispose()
  Save-As "$env:LYNE_DATA\plain"
  Check 'a name without an ending gets .png' (Test-Path "$env:LYNE_DATA\plain.png")
  # Typed again without one, lyne has to ask by itself. Say no.
  $was = (Get-Item "$root\plain.png").LastWriteTimeUtc; Save-As "$root\plain"; $d = Wait-Dialog; $said = [Dlg]::Says($d); [void][Dlg]::PostMessage($d, 0x111, [IntPtr]7, [IntPtr]0); [void](Wait-Dialog $false)
  Check 'and is not replaced without asking' ($said -match 'Replace it' -and (Get-Item "$root\plain.png").LastWriteTimeUtc -eq $was)
  $n = @(Get-ChildItem $env:LYNE_DATA -Filter *.png).Count
  Save-As $null
  Check 'cancel writes nothing' (@(Get-ChildItem $env:LYNE_DATA -Filter *.png).Count -eq $n)
  # A cropped photo, a post-it with emoji, a marker: all of it as SVG and PDF.
  $jpg = [Drawing.Bitmap]::new(300, 200); $g = [Drawing.Graphics]::FromImage($jpg); $g.Clear('Teal'); $g.FillEllipse([Drawing.Brushes]::Gold, 90, 40, 140, 120); $g.FillRectangle([Drawing.Brushes]::Crimson, 0, 0, 70, 50); $g.Dispose(); $jpg.Save("$root\photo.jpg", [Drawing.Imaging.ImageFormat]::Jpeg); $jpg.Dispose()
  Key 0x1B; Key 0x49; $d = Wait-Dialog; Start-Sleep -Milliseconds 700; [void][Dlg]::SendMessage([Dlg]::Edit($d), 0xC, [IntPtr]0, "$root\photo.jpg"); [void][Dlg]::PostMessage($d, 0x111, [IntPtr]1, [IntPtr]0); Start-Sleep -Milliseconds 900
  $x = [math]::Floor($w / 2) - 150; $y = [math]::Floor($tall / 2) - 100
  Key 0x43; Drag $x $y ($x + 60) ($y + 30); Key 13; Key 0x1B
  Key 0x4E; Send 0x201 1 850 250; Send 0x202 0 850 250; foreach ($c in "Ship it `u{1F680}".ToCharArray()) { Send 0x102 ([int]$c) 0 0 }; Key 27; Key 0x1B
  Key 0x4D; Drag 760 420 980 470; Key 0x50; foreach ($i in 0..5) { Drag (300 + 30 * $i) 440 (320 + 30 * $i) (470 + 5 * $i) }; Key 0x56
  Save-As "$root\all.png"; Save-As "$root\all.svg"; Save-As "$root\all.pdf"
  $img = [Drawing.Bitmap]::new("$root\all.png"); $iw = $img.Width; $ih = $img.Height; $img.Dispose()
  if (Draw-Svg "$root\all.svg" "$root\svg.png" $iw $ih) { $off = Compare-Picture "$root\all.png" "$root\svg.png"; Check "a browser shows the SVG as lyne does ($off% differs, $((Get-Item "$root\all.svg").Length) bytes)" ($off -lt 0.6) } else { 'skip  the SVG: Edge is not here to draw it' }
  $said = Draw-Pdf "$root\all.pdf" "$root\pdf.png" $iw; $off = Compare-Picture "$root\all.png" "$root\pdf.png"
  Check "Windows shows the PDF as lyne does ($said, $off% differs, $((Get-Item "$root\all.pdf").Length) bytes)" ($said -like '1 page*' -and $off -lt 0.6)
  if ($Keep) { foreach ($n in 'all', 'svg', 'pdf') { Copy-Item "$root\$n.png" ($Keep -replace '\.png$', "-$n.png") } }
  # A file held open by something else cannot be replaced: lyne says so and carries on.
  $lock = [IO.File]::Open("$env:LYNE_DATA\plain.png", 'Open', 'Read', 'None'); $held = $lock.Length
  Save-As "$env:LYNE_DATA\plain.png"
  # Windows asks about replacing it or says it is in use; answer yes once, then dismiss the rest.
  $seen = @(); while (($d = [Dlg]::Dialog($p.Id)) -ne [IntPtr]::Zero -and $seen.Count -lt 6) { $seen += [Dlg]::Says($d); if ($seen[-1] -like 'Confirm*') { [void][Dlg]::PostMessage($d, 0x466, [IntPtr]6, [IntPtr]0) } else { [void][Dlg]::PostMessage($d, 0x111, [IntPtr]2, [IntPtr]0) }; Start-Sleep -Milliseconds 800 }
  $seen | % { "      saw: $_" }
  $lock.Dispose(); $p.Refresh()
  Check "a locked file is left alone and lyne keeps running" (($seen -match "couldn't be saved|in use") -and -not $p.HasExited -and (Get-Item "$env:LYNE_DATA\plain.png").Length -eq $held)
  $b = [LyneProbe]::Grab($h); if ($Keep) { $b.Save(($Keep -replace '\.png$', '-window.png')) }; $b.Dispose()
  [void][LyneProbe]::PostMessage($h, 0x10, 0, 0)
  Check 'lyne closes normally' ($p.WaitForExit(6000) -and $p.ExitCode -eq 0)
} finally {
  if ($p -and -not $p.HasExited) { $p.Kill(); $p.WaitForExit() }
  if (Test-Path $env:LYNE_DATA) { Start-Sleep -Milliseconds 300; Remove-Item -Recurse -Force $env:LYNE_DATA }
}
if ($failed) { "$failed failed"; exit 1 } else { 'all passed' }
