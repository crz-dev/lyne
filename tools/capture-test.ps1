# Picks a part of the screen, starts blank boards, and renames and deletes boards, in real windows.
# With -Bin it really deletes two small test boards, which stay in your Recycle Bin.
param([string]$Keep, [switch]$Bin)
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\boards-test.ps1" -Raw
$from = $src.IndexOf('$src = Get-Content'); $to = $src.IndexOf('try {')
Invoke-Expression $src.Substring($from, $to - $from).Replace('lyne-boards-', 'lyne-capture-').Replace('$PSScriptRoot', $PSScriptRoot)
Add-Type -Name Cover -Namespace W -MemberDefinition '[DllImport("user32", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowW(string c, string t); [DllImport("user32")] public static extern IntPtr PostMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);'
function Get-Cover { [W.Cover]::FindWindowW('lyne-snip', [NullString]::Value) }
function Wait-Cover { $t = [Diagnostics.Stopwatch]::StartNew(); do { $c = Get-Cover } while ($c -eq [IntPtr]::Zero -and $t.ElapsedMilliseconds -lt 6000); $script:ms = $t.ElapsedMilliseconds; Start-Sleep -Milliseconds 200; $c }
function To-Cover($m, $w, $x, $y) { [void][W.Cover]::PostMessageW($cover, $m, [IntPtr]$w, [IntPtr](([int]$y -shl 16) -bor [int]$x)); Start-Sleep -Milliseconds 25 }
function Find-App { $script:h = [IntPtr]::Zero; $t = [Diagnostics.Stopwatch]::StartNew(); while ($script:h -eq [IntPtr]::Zero -and $t.ElapsedMilliseconds -lt 6000) { if ((Get-Cover) -eq [IntPtr]::Zero) { $script:h = [LyneProbe]::Find($p.Id) } }; Start-Sleep -Milliseconds 400 }
# The sizes of the PNG pictures in a file.
function Get-Photos($file) { $b = [IO.File]::ReadAllBytes($file); for ($i = 0; $i -lt $b.Length - 24; $i++) { if ($b[$i] -eq 0x89 -and $b[$i+1] -eq 0x50 -and $b[$i+2] -eq 0x4E -and $b[$i+3] -eq 0x47) { '{0}x{1}' -f ($b[$i+18] * 256 + $b[$i+19]), ($b[$i+22] * 256 + $b[$i+23]) } } }
function Shoot($name) { if ($Keep) { Start-Sleep -Milliseconds 200; $b = [LyneProbe]::Grab($h); $b.Save("$Keep\$name.png"); $b.Dispose() } }
function Type-Text($s) { foreach ($c in $s.ToCharArray()) { Send 0x102 ([int]$c) 0 0 }; Start-Sleep -Milliseconds 100 }
function Reply([int]$button) { $d = Wait-Dialog; $s = [Dlg]::Says($d); [void][Dlg]::PostMessage($d, 0x111, [IntPtr]$button, [IntPtr]0); [void](Wait-Dialog $false); Start-Sleep -Milliseconds 500; $s }
try {
  Open-App; Draw 200 200; Start-Sleep -Milliseconds 700; $old = Get-Print; Close-App
  $p = Start-Process $exe '-snip' -PassThru; $cover = Wait-Cover; To-Cover 0x100 0x1B 0 0
  Check "Esc calls it off and changes nothing ($(Names))" ($p.WaitForExit(3000) -and (Names) -eq 'board.lyne')
  $p = Start-Process $exe '-snip' -PassThru; $cover = Wait-Cover; $took = $ms
  To-Cover 0x201 1 50 50; To-Cover 0x202 0 52 51; Check 'a click alone picks nothing' ((Get-Cover) -ne [IntPtr]::Zero)
  To-Cover 0x201 1 300 200; To-Cover 0x200 1 500 300; To-Cover 0x202 0 620 400; Find-App; Shoot snipped; Start-Sleep -Milliseconds 1200
  Check "a part of the screen lands on a new board at its own size (ready in $took ms, $(Names))" ((Names) -eq 'board-2.lyne board.lyne current.txt' -and (Get-Photos "$data\board-2.lyne") -eq '320x200')
  $was = Get-Print; Draw 400 300; Check 'the pen is ready' ((Get-Print) -ne $was)
  # From the menu, onto the board that is open.
  $b = [LyneProbe]::Grab($h); $more = [math]::Floor(($b.Width - 342) / 2) + 317; $b.Dispose()
  Send 0x201 1 $more 39; Send 0x202 0 $more 39; Send 0x201 1 $more 193; Send 0x202 0 $more 193; $cover = Wait-Cover
  To-Cover 0x201 1 100 100; To-Cover 0x200 1 200 180; To-Cover 0x202 0 250 190; Start-Sleep -Milliseconds 1500; $sizes = @(Get-Photos "$data\board-2.lyne") -join ' '
  Check "from the menu it joins the board that is open ($sizes)" ($sizes -match '150x90' -and $sizes -match '320x200' -and (Names) -eq 'board-2.lyne board.lyne current.txt'); Close-App
  $p = Start-Process $exe '-new' -PassThru; Find-App; $blank = Get-Print
  Check "-new starts a blank board and keeps the others ($(Names))" ((Names) -eq 'board-2.lyne board-3.lyne board.lyne current.txt'); Close-App
  $p = Start-Process $exe '-new' -PassThru; Find-App
  Check 'and blank ones do not pile up' ((Get-Print) -eq $blank -and (Names) -eq 'board-2.lyne board-3.lyne board.lyne current.txt')
  # Renaming, from the card of the first drawing, which is the oldest.
  Press 3; Start-Sleep -Milliseconds 700; Key 0x23; Shoot cards; Key 0x71; Type-Text 'Plän A'; Shoot naming; Key 0x0D; Start-Sleep -Milliseconds 400
  Check "a board can be given a name ($(Names))" ((Test-Path "$data\Plän A.lyne") -and -not (Test-Path "$data\board.lyne"))
  Key 0x71; Type-Text 'a:b'; Key 0x0D; $said = Read-Message; Check 'an impossible name is refused' ($said -match "can't have any of these" -and (Test-Path "$data\Plän A.lyne"))
  Key 0x0D; Start-Sleep -Milliseconds 500; Check "it opens under that name" ((Title) -eq 'Plän A - lyne' -and (Get-Print) -eq $old)
  Press 3; Start-Sleep -Milliseconds 700; Key 0x71; Type-Text 'Second'; Key 0x0D; Start-Sleep -Milliseconds 400; Key 0x1B; $t = Title; $size = (Get-Item "$data\Second.lyne").Length
  Draw 500 420; Start-Sleep -Milliseconds 900; Check "the board on screen too, and it goes on saving there ($t)" ($t -eq 'Second - lyne' -and -not (Test-Path "$data\Plän A.lyne") -and (Get-Item "$data\Second.lyne").Length -gt $size)
  Press 3; Start-Sleep -Milliseconds 700; Key 0x27; Key 0x71; Type-Text 'second'; Key 0x0D; $said = Read-Message; Check 'a name in use is refused' ($said -match 'already')
  $n = @(Get-ChildItem $data -Filter *.lyne).Count; Key 0x2E; $said = Reply 7
  Check 'deleting asks first, and saying no keeps the board' ($said -match 'Recycle Bin' -and @(Get-ChildItem $data -Filter *.lyne).Count -eq $n)
  if ($Bin) {
    Key 0x2E; [void](Reply 6); $m = @(Get-ChildItem $data -Filter *.lyne).Count
    $binned = @((New-Object -ComObject Shell.Application).Namespace(10).Items() | ? { "$($_.ExtendedProperty('System.Recycle.DeletedFrom'))" -like "*$(Split-Path $root -Leaf)*" }).Count
    Check "a deleted board goes to the Recycle Bin ($n boards, then $m; $binned in the bin)" ($m -eq $n - 1 -and $binned -eq 1)
    Key 0x24; Key 0x2E; [void](Reply 6); Check "so does the one on screen, and a blank one takes its place ($(Title))" (-not (Test-Path "$data\Second.lyne") -and (Title) -eq 'lyne'); Shoot after
  } else { 'skip  really deleting (add -Bin)' }
  Close-App
  # Without LYNE_DATA lyne allows one window. Point the normal location at the scratch folder.
  if (Get-Process lyne -ErrorAction Ignore) { 'skip  handing over to an open lyne: one is already open' } else {
    $real = $env:LOCALAPPDATA; $env:LYNE_DATA = $null; $env:LOCALAPPDATA = $root; $data = "$root\lyne"
    try {
      Open-App; $blank = Get-Print; Draw 200 200; $one = Get-Print
      $again = Start-Process $exe '-new' -PassThru; $gone = $again.WaitForExit(6000); Start-Sleep -Milliseconds 400
      Check "-new gives an open lyne a blank board ($(Names))" ($gone -and (Get-Print) -eq $blank -and (Names) -eq 'board-2.lyne board.lyne current.txt'); Draw 300 300
      $again = Start-Process $exe '-snip' -PassThru; $cover = Wait-Cover; $twice = Start-Process $exe '-snip' -PassThru
      Check 'asking twice covers the screen once' ($twice.WaitForExit(4000) -and -not $again.HasExited)
      To-Cover 0x201 1 300 200; To-Cover 0x200 1 500 300; To-Cover 0x202 0 620 400; $gone = $again.WaitForExit(6000); Start-Sleep -Milliseconds 1500
      Check "-snip gives it a board with the picture ($(Names))" ($gone -and (Names) -eq 'board-2.lyne board-3.lyne board.lyne current.txt' -and (Get-Photos "$data\board-3.lyne") -eq '320x200')
      Close-App
    } finally { $env:LYNE_DATA = "$root\data"; $env:LOCALAPPDATA = $real }
  }
} finally {
  if ($p -and -not $p.HasExited) { $p.Kill(); $p.WaitForExit() }
  if (Test-Path $root) { Remove-Item -Recurse -Force $root }
}
if ($failed) { "$failed failed"; exit 1 } else { 'all passed' }
