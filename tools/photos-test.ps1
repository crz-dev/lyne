# Adds pictures and opens Excalidraw files in real windows: through the dialogs, dropped, and at launch.
param([string]$Keep)
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\boards-test.ps1" -Raw
$from = $src.IndexOf('$src = Get-Content'); $to = $src.IndexOf('try {')
Invoke-Expression $src.Substring($from, $to - $from).Replace('lyne-boards-', 'lyne-photos-').Replace('$PSScriptRoot', $PSScriptRoot)
Add-Type -Name Drop -Namespace W -MemberDefinition @'
[DllImport("kernel32")] static extern IntPtr GlobalAlloc(uint f, IntPtr n);
[DllImport("kernel32")] static extern IntPtr GlobalLock(IntPtr h);
[DllImport("kernel32")] static extern bool GlobalUnlock(IntPtr h);
[DllImport("user32")] static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
public static bool Files(IntPtr to, int x, int y, string[] files) {
  var s = string.Join("\0", files) + "\0\0"; var h = GlobalAlloc(0x2042, (IntPtr)(20 + s.Length * 2)); var p = GlobalLock(h);
  Marshal.WriteInt32(p, 0, 20); Marshal.WriteInt32(p, 4, x); Marshal.WriteInt32(p, 8, y); Marshal.WriteInt32(p, 16, 1);
  Marshal.Copy(s.ToCharArray(), 0, p + 20, s.Length); GlobalUnlock(h); return PostMessage(to, 0x233, h, IntPtr.Zero); }
'@
function Shoot($name) { if ($Keep) { Start-Sleep -Milliseconds 200; $b = [LyneProbe]::Grab($h); $b.Save("$Keep\$name.png"); $b.Dispose() } }
function Pixel($x, $y) { $b = [LyneProbe]::Grab($h); $c = $b.GetPixel($x, $y); $b.Dispose(); '{0},{1},{2}' -f $c.R, $c.G, $c.B }
function New-Picture($path, $w, $height, $colour, $format) { $b = [Drawing.Bitmap]::new($w, $height); $g = [Drawing.Graphics]::FromImage($b); $g.Clear($colour); $g.Dispose(); $b.Save($path, $format); $b.Dispose() }
try {
  New-Picture "$mine\blue ünï.png" 300 200 ([Drawing.Color]::FromArgb(20, 90, 230)) ([Drawing.Imaging.ImageFormat]::Png)
  New-Picture "$mine\green.jpg" 200 200 ([Drawing.Color]::FromArgb(0, 200, 0)) ([Drawing.Imaging.ImageFormat]::Jpeg)
  $b = [Drawing.Bitmap]::new(400, 200); $g = [Drawing.Graphics]::FromImage($b); $g.Clear([Drawing.Color]::Red); $g.FillRectangle([Drawing.Brushes]::Blue, 200, 0, 200, 200); $g.Dispose(); $b.Save("$mine\halves.png"); $b.Dispose()
  'not a picture' | Set-Content "$mine\words.png"
  $box = '{"id":"ID","type":"rectangle","x":X,"y":0,"width":200,"height":120,"angle":0,"strokeColor":"#2f9e44","backgroundColor":"#b2f2bb","fillStyle":"solid","strokeWidth":2,"strokeStyle":"solid","roughness":1,"groupIds":[],"isDeleted":false}'
  $png = [Convert]::ToBase64String([IO.File]::ReadAllBytes("$mine\blue ünï.png"))
  '{"type":"excalidraw","version":2,"elements":[' + $box.Replace('ID', 'a').Replace('X', '0') + ',' + $box.Replace('ID', 'b').Replace('X', '400') +
    ',{"id":"i","type":"image","x":200,"y":300,"width":300,"height":200,"angle":0,"fileId":"f","groupIds":[],"isDeleted":false}],"appState":{},"files":{"f":{"id":"f","mimeType":"image/png","dataURL":"data:image/png;base64,' + $png + '"}}}' | Set-Content "$mine\old drawing.excalidraw"
  $before = (Get-FileHash "$mine\old drawing.excalidraw").Hash

  Open-App; $b = [LyneProbe]::Grab($h); $cx = [int]($b.Width / 2); $cy = [int]($b.Height / 2); $b.Dispose(); $paper = Pixel $cx $cy
  Send 0x100 0x49 0 0; Answer "$mine\blue ünï.png"
  Check "a chosen picture appears in the middle ($(Pixel $cx $cy))" ((Pixel $cx $cy) -eq '20,90,230')
  Check 'dropping works across programs here' ([W.Drop]::Files($h, 250, 300, @("$mine\green.jpg"))); Start-Sleep -Milliseconds 500
  $c = (Pixel 250 300) -split ','; Check "a dropped one appears where it was dropped ($c)" ([int]$c[1] -gt 190 -and [int]$c[0] -lt 12)
  Send 0x100 0x49 0 0; Answer "$mine\words.png"; $said = Read-Message
  Check 'a file that is no picture is refused with a message' ($said -match "isn't a picture")
  Shoot photos
  Start-Sleep -Milliseconds 1200; Close-App; Open-App; Start-Sleep -Milliseconds 300
  Check "both are back at the next launch, without any input ($(Pixel $cx $cy))" ((Pixel $cx $cy) -eq '20,90,230' -and (Pixel 250 300) -eq ($c -join ','))

  Press 1; Answer "$mine\old drawing.excalidraw"; $seen = Get-Print; $n = $lit; Shoot import
  Check "an Excalidraw file opens as a new board ($(Names))" ($n -gt 300 -and (Names) -eq 'board-2.lyne board.lyne current.txt' -and (Title) -eq 'lyne')
  Check 'and is itself unchanged' ((Get-FileHash "$mine\old drawing.excalidraw").Hash -eq $before)
  Close-App; Remove-Item -Recurse $data; Open-App "$mine\old drawing.excalidraw"; Start-Sleep -Milliseconds 500; [void](Get-Print)
  Check "it can be given at launch, without any input ($lit of $n)" ([math]::Abs($lit - $n) -lt $n * 0.05)
  Close-App; Remove-Item -Recurse $data; Open-App; [void][W.Drop]::Files($h, 250, 300, @("$mine\old drawing.excalidraw")); Start-Sleep -Milliseconds 700; [void](Get-Print)
  Check "and dropped ($lit of $n)" ([math]::Abs($lit - $n) -lt $n * 0.05)
  '{"type":"excalidraw","elements":[{"ty' | Set-Content "$mine\cut.excalidraw"; $was = Get-Print
  [void][W.Drop]::Files($h, 250, 300, @("$mine\cut.excalidraw")); $said = Read-Message
  Check "a damaged one is refused, and the board stays ($($said -replace '\s+', ' '))" ($said -ne '(none)' -and (Get-Print) -eq $was)
  # A picture 400 wide, dropped with its middle at 600,400: red on the left, blue on the right.
  Close-App; Remove-Item -Recurse $data; Open-App; [void][W.Drop]::Files($h, 600, 400, @("$mine\halves.png")); Start-Sleep -Milliseconds 500
  $was = "$(Pixel 500 400) $(Pixel 760 400)"; Send 0x100 0x43 0 0; Start-Sleep -Milliseconds 100; Shoot crop-start
  Send 0x201 1 800 400; foreach ($x in 780, 720, 640, 600) { Send 0x200 1 $x 400; Start-Sleep -Milliseconds 20 }; Shoot crop-drag; Send 0x202 0 600 400
  Send 0x100 0x0D 0 0; Start-Sleep -Milliseconds 150; Shoot crop-done
  Check "a picture can be cropped ($was, then $(Pixel 500 400) $(Pixel 760 400))" ($was -eq '255,0,0 0,0,255' -and (Pixel 500 400) -eq '255,0,0' -and (Pixel 760 400) -eq $paper)
  Close-App
} finally {
  if ($p -and -not $p.HasExited) { $p.Kill(); $p.WaitForExit() }
  if (Test-Path $root) { Remove-Item -Recurse -Force $root }
}
if ($failed) { "$failed failed"; exit 1 } else { 'all passed' }
