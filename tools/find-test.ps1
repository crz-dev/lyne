# Links between boards, old boards that come back, and the search through pictures and handwriting,
# in real windows and with the readers that come with Windows.
param([string]$Keep)
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\boards-test.ps1" -Raw
$from = $src.IndexOf('$src = Get-Content'); $to = $src.IndexOf('try {')
Invoke-Expression $src.Substring($from, $to - $from).Replace('lyne-boards-', 'lyne-find-').Replace('$PSScriptRoot', $PSScriptRoot)
function Shoot($name) { if ($Keep) { Start-Sleep -Milliseconds 200; $b = [LyneProbe]::Grab($h); $b.Save("$Keep\$name.png"); $b.Dispose() } }
function Type-Text($s) { foreach ($c in $s.ToCharArray()) { Send 0x102 ([int]$c) 0 0 }; Start-Sleep -Milliseconds 100 }
function Click($x, $y) { Send 0x201 1 $x $y; Send 0x202 0 $x $y; Start-Sleep -Milliseconds 80 }
function Wait-For([scriptblock]$is, $ms = 8000) { $t = [Diagnostics.Stopwatch]::StartNew(); while (-not (& $is) -and $t.ElapsedMilliseconds -lt $ms) { Start-Sleep -Milliseconds 40 }; $script:took = $t.ElapsedMilliseconds; [bool](& $is) }
function Read-Words { if (Test-Path "$data\words.txt") { Get-Content "$data\words.txt" -Raw } else { '' } }
function Wide { $b = [LyneProbe]::Grab($h); $script:w = $b.Width; $script:tall = $b.Height; $b.Dispose() }
# One-line letters, as strokes on a grid 10 high.
$script:pens = @{ a = '5,5 3,4.6 1,5.6 .4,7.5 1,9.5 2.6,10 4.4,8.8 5,6 5,5 5,8 5.4,10 6,9.8|6.6'; b = '1,0 1,10 1,6.5 2.6,5 4.4,5.4 5,7.5 4.4,9.6 2.6,10 1,9.2|6'; d = '4.8,5.6 3,4.8 1.1,5.6 .5,7.5 1.1,9.5 3,10 4.8,8.6 5,0 5,10|6.4'
  e = '.6,7.5 4.8,7 4.4,5.4 2.8,4.8 1.2,5.6 .5,7.5 1.2,9.4 3,10 5,9.2|5.8'; k = '1,0 1,10;4.4,5 1.2,7.6 4.8,10|5.8'; l = '1,0 1,10|2.4'; i = '1,5 1,10;1,2.6 1.1,2.9|2.6'; m = '1,5 1,10 1,7 2,5.2 3.2,5.2 3.8,6.6 3.8,10 3.8,7 4.9,5.2 6.2,5.2 6.8,6.6 6.8,10|8.2'
  n = '1,5 1,10 1,7 2.4,5.2 4,5.2 4.8,6.6 4.8,10|6.2'; r = '1,5 1,10 1,7.2 2.2,5.4 3.8,5|4.4'; u = '1,5 1,8.4 2,10 3.6,9.8 4.8,8 4.8,5 4.8,10|6.2'; p = '1,5 1,14 1,6.6 2.6,5 4.4,5.4 5,7.5 4.4,9.6 2.6,10 1,9|6' }
function Hand($text, $x, $y, $size) {
  foreach ($c in $text.ToCharArray()) { if ($c -eq ' ') { $x += 5 * $size; continue }
    $line, $wide = $pens["$c"].Split('|')
    foreach ($stroke in $line.Split(';')) { $q = @($stroke.Split(' ') | % { , [double[]]$_.Split(',') }); $down = 0x201
      for ($j = 0; $j -lt $q.Count; $j++) { $a = $q[[math]::Max($j - 1, 0)]; foreach ($t in 1..4) { Send $down 1 ([math]::Round($x + $size * ($a[0] + ($q[$j][0] - $a[0]) * $t / 4))) ([math]::Round($y + $size * ($a[1] + ($q[$j][1] - $a[1]) * $t / 4))); $down = 0x200 } }
      Send 0x202 0 ([math]::Round($x + $size * $q[-1][0])) ([math]::Round($y + $size * $q[-1][1])); Start-Sleep -Milliseconds 5 }
    $x += [double]$wide * $size }
  Start-Sleep -Milliseconds 80 }
# The list of the right button: row `$n`, after `$gaps` lines.
function Choose($x, $y, $n, $gaps = 0) { Send 0x204 0 $x $y; Send 0x205 0 $x $y; Start-Sleep -Milliseconds 120; Shoot "menu-$n"; Click ($x + 40) ($y + 22 + 33 * $n + 11 * $gaps) }
try {
  # Links: a board with a name, then a second one that leads to it.
  Open-App; $blank = Get-Print; Draw 200 200; Press 2; Answer "$mine\Kitchen.lyne"; $one = Get-Print; Press 0
  Choose 500 300 3; Start-Sleep -Milliseconds 700; Shoot choosing; Key 0x0D; Start-Sleep -Milliseconds 300; Key 0x1B; $two = Get-Print; Shoot link
  Check 'a link from an empty spot makes a box' ($two -ne $blank)
  # Its button is just right of the top of the box, which is 150 wide and 76 high.
  $bx = 500 + 77 + 16; $by = 300 - 40 + 10
  Click $bx $by; Start-Sleep -Milliseconds 400; Check "a click on it opens the other board ($(Title))" ((Title) -eq 'Kitchen - lyne'); Shoot followed
  $there = Get-Print; Send 0x104 0x25 0 0; Start-Sleep -Milliseconds 400; Check "Alt and Left go back ($(Title))" ((Title) -eq 'lyne' -and (Get-Print) -eq $two)
  # A new name, given from All boards, and then another folder, which lyne only learns of by opening it.
  Press 3; Start-Sleep -Milliseconds 600; Key 0x27; Key 0x71; Type-Text 'Garden'; Key 0x0D; Start-Sleep -Milliseconds 400; Key 0x1B
  Click $bx $by; Start-Sleep -Milliseconds 400; Check "it still does under a new name ($(Title))" ((Title) -eq 'Garden - lyne'); Send 0x20B 0x10020 0 0; Start-Sleep -Milliseconds 400
  Check "the button on the mouse goes back too ($(Title))" ((Title) -eq 'lyne'); Close-App
  Check 'the link holds no folder' (-not [Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes("$data\board.lyne")).Contains('mine') -and [Text.Encoding]::UTF32.GetString([IO.File]::ReadAllBytes("$data\board.lyne")) -notmatch 'mine')
  Move-Item "$mine\Garden.lyne" "$root\Garden.lyne"; Open-App; Click $bx $by; $said = Read-Message; Check "one that is gone is said to be ($said)" ($said -match "can't be found" -and (Get-Print) -eq $two)
  Move-Item "$root\Garden.lyne" "$mine\Garden.lyne"; Click $bx $by; Start-Sleep -Milliseconds 400; Check 'and works again once it is back' ((Title) -eq 'Garden - lyne'); Close-App
  # Handwriting, and a picture with words in it.
  Remove-Item -Recurse $data; Open-App; Hand 'milk and bread' 200 200 5; Hand 'call the plumber'.Replace('call the ', '') 200 330 5; Start-Sleep -Milliseconds 700; Shoot hand; Press 0
  $pic = [Drawing.Bitmap]::new(520, 200); $g = [Drawing.Graphics]::FromImage($pic); $g.Clear([Drawing.Color]::White); $g.TextRenderingHint = 'ClearTypeGridFit'
  $g.DrawString("Invoice 2214`nTotal amount due: 148.50", [Drawing.Font]::new('Segoe UI', 11), [Drawing.Brushes]::Black, 20, 20); $g.DrawString('Payment within thirty days', [Drawing.Font]::new('Segoe UI', 9), [Drawing.Brushes]::DimGray, 20, 120); $g.Dispose(); $pic.Save("$root\shot.png"); $pic.Dispose()
  Key 0x49; Answer "$root\shot.png"; Start-Sleep -Milliseconds 700; Press 0; Draw 300 300; Start-Sleep -Milliseconds 700
  Press 3; $ok = Wait-For { (Read-Words) -match 'plumber' -and (Read-Words) -match 'Invoice' }; $w = Read-Words
  Check "handwriting is read (in $took ms)" ($w -match 'milk and bread' -and $w -match 'plumber'); Check 'so are the words in a picture' ($w -match 'Invoice 2214' -and $w -match '148.50' -and $w -match 'thirty days')
  Shoot cards; Type-Text 'plumb'; Start-Sleep -Milliseconds 200; Shoot found; Key 0x0D; Start-Sleep -Milliseconds 400; $hand = Get-Print
  Press 3; Start-Sleep -Milliseconds 400; Type-Text 'amount due'; Start-Sleep -Milliseconds 200; Shoot found-picture; Key 0x0D; Start-Sleep -Milliseconds 500; Shoot opened; $picture = Get-Print
  Check 'the search finds and opens both' ($hand -ne $picture -and $picture -ne $blank)
  $p.Refresh(); $a = $p.TotalProcessorTime; Start-Sleep -Milliseconds 2500; $p.Refresh(); $busy = ($p.TotalProcessorTime - $a).TotalMilliseconds; Check "nothing goes on afterwards ($busy ms of work in 2.5 s)" ($busy -lt 40)
  $p.Refresh(); "memory after reading: {0:n0} MB" -f ($p.PrivateMemorySize64 / 1MB)
  # Read once, then kept. Words of a board that is gone are forgotten.
  $was = (Get-Item "$data\words.txt").LastWriteTimeUtc; Press 3; Start-Sleep -Milliseconds 900; Key 0x1B; Check 'nothing is read twice' ((Get-Item "$data\words.txt").LastWriteTimeUtc -eq $was)
  Close-App; $gone = @(Get-ChildItem $data -Filter *.lyne | ? { $_.Length -lt 60000 -and $_.Name -eq 'board.lyne' }); Move-Item $gone[0].FullName "$root\aside.lyne"
  Open-App; Press 3; [void](Wait-For { (Read-Words) -notmatch 'plumber' } 4000); $w = Read-Words; Check 'words of a board that is gone are forgotten' ($w -notmatch 'plumber' -and $w -match 'Invoice'); Key 0x1B
  # An old board comes back to a blank one.
  Move-Item "$root\aside.lyne" "$data\board-9.lyne"; (Get-Item "$data\board-9.lyne").LastWriteTime = (Get-Date).AddDays(-24)
  Press 0; $early = Get-Print; Start-Sleep -Milliseconds 1300; $card = Get-Print; Shoot memory; Check 'an old board comes back to a blank one, after a moment' ($early -ne $card)
  Wide; $mx = [int]($w / 2); $my = [math]::Floor($tall / 2) + 120
  Draw ($mx - 60) $my; Check 'a stroke across it is only a stroke' ((Title) -eq 'lyne' -and (Get-Print) -ne $card); Send 0x100 0x1B 0 0; Send 0x201 1 45 ($tall - 36); Send 0x202 0 45 ($tall - 36); Start-Sleep -Milliseconds 200
  Click $mx $my; Start-Sleep -Milliseconds 500; Check 'and a click opens it' ((Get-Print) -eq $hand); Shoot recalled
  Close-App
} finally {
  if ($p -and -not $p.HasExited) { $p.Kill(); $p.WaitForExit() }
  if (Test-Path $root) { Remove-Item -Recurse -Force $root }
}
if ($failed) { "$failed failed"; exit 1 } else { 'all passed' }
