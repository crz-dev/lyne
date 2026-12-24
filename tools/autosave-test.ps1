# Checks autosave in real windows: after a crash, an instant close, with a damaged file, and more.
$ErrorActionPreference = 'Stop'
$src = Get-Content "$PSScriptRoot\measure.ps1" -Raw
$from = $src.IndexOf('Add-Type -AssemblyName'); $to = $src.IndexOf('$Exe = (Resolve-Path')
Invoke-Expression $src.Substring($from, $to - $from)
Add-Type -Name N -Namespace W -MemberDefinition '[DllImport("user32")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int w, int t, uint f); [DllImport("user32")] public static extern bool ShowWindow(IntPtr h, int n);'
$exe = (Resolve-Path "$PSScriptRoot\..\build\lyne.exe").Path
$env:LYNE_DATA = Join-Path ([IO.Path]::GetTempPath()) "lyne-autosave-$PID"
$file = "$env:LYNE_DATA\board.lyne"
$script:failed = 0
function Check($name, $ok) { '{0}  {1}' -f ($(if ($ok) { 'ok  ' } else { $script:failed++; 'FAIL' })), $name }
function Open-App { $script:p = Start-Process $exe -PassThru; $script:h = [IntPtr]::Zero; $w = [Diagnostics.Stopwatch]::StartNew()
  while ($script:h -eq [IntPtr]::Zero -and $w.ElapsedMilliseconds -lt 15000) { $script:h = [LyneProbe]::Find($script:p.Id) }; if ($script:h -eq [IntPtr]::Zero) { throw 'no window' }; Start-Sleep -Milliseconds 350 }
function Send($m, $w, $x, $y) { [void][LyneProbe]::PostMessage($h, $m, [IntPtr]$w, [IntPtr](($y -shl 16) -bor $x)) }
function Draw($x, $y) { Send 0x201 1 $x $y; foreach ($i in 1..12) { Send 0x200 1 ($x + $i * 12) ($y + ($i % 4) * 9) }; Send 0x202 0 ($x + 144) $y; Send 0x2A3 0 0 0 }
function Close-App { [void][LyneProbe]::PostMessage($h, 0x10, 0, 0); if (-not $p.WaitForExit(6000)) { $p.Kill(); throw 'did not close' } }
# Ignores the toolbar, where undo is rightly greyed out differently, and the zoom bar.
function Get-Print { $b = [LyneProbe]::Grab($h); $s = [Text.StringBuilder]::new(); [void]$s.Append("$($b.Width)x$($b.Height):"); $n = 0
  for ($y = 80; $y -lt $b.Height - 90; $y += 3) { for ($x = 0; $x -lt $b.Width; $x += 3) { $g = $b.GetPixel($x, $y).G; if ($g -gt 60) { $n++; [void]$s.Append("$x,$y,$g;") } } }; $b.Dispose(); $script:lit = $n; $s.ToString() }
try {
  Open-App; Draw 200 200; Draw 300 320; Start-Sleep -Milliseconds 900
  $before = Get-Print; $drawn = $lit
  Check "the drawing is on screen ($drawn lit samples)" ($drawn -gt 50)
  $p.Kill(); $p.WaitForExit(); Open-App
  Check 'a crash loses nothing once saved' ((Get-Print) -eq $before)
  Draw 500 420; Start-Sleep -Milliseconds 60; $before = Get-Print; Close-App; Open-App
  Check 'closing straight after a stroke keeps it' ((Get-Print) -eq $before -and $lit -gt $drawn)
  [void][W.N]::SetWindowPos($h, 0, 140, 90, 900, 640, 0x14); Start-Sleep -Milliseconds 200; $before = Get-Print; Close-App; Open-App
  Check 'the window size comes back' ((Get-Print) -eq $before)
  [void][W.N]::ShowWindow($h, 3); Start-Sleep -Milliseconds 300; $before = Get-Print; Close-App; Open-App
  Check 'a maximised window comes back maximised' ((Get-Print) -eq $before)
  Close-App
  $good = [IO.File]::ReadAllBytes($file); $bad = $good.Clone(); $bad[60] = $bad[60] -bxor 1; [IO.File]::WriteAllBytes($file, $bad)
  Open-App; [void](Get-Print); $aside = "$env:LYNE_DATA\board-unreadable-1.lyne"
  Draw 200 200; Start-Sleep -Milliseconds 900; Close-App
  Check 'a damaged file is set aside untouched, and lyne still works' ((Test-Path $aside) -and [Convert]::ToHexString([IO.File]::ReadAllBytes($aside)) -eq [Convert]::ToHexString($bad) -and (Test-Path $file))
  Check 'no leftover temporary files' (@(Get-ChildItem -Force $env:LYNE_DATA).Count -eq 2)
  # A file that cannot be replaced for a moment: saving is retried.
  Open-App; Draw 300 300; $lock = [IO.File]::Open($file, 'Open', 'Read', 'None'); Start-Sleep -Milliseconds 1200; $p.Refresh(); $title = $p.MainWindowTitle
  $lock.Dispose(); Start-Sleep -Milliseconds 1200; $p.Refresh(); $later = $p.MainWindowTitle; $before = Get-Print; $p.Kill(); $p.WaitForExit(); Open-App
  Check "a blocked save says so, then recovers ('$title' -> '$later')" ($title -match "couldn't save" -and $later -eq 'lyne' -and (Get-Print) -eq $before)
  # The same file held shut while lyne starts: it must be left alone, not moved or replaced.
  Close-App; $held = [IO.File]::ReadAllBytes($file); $lock = [IO.File]::Open($file, 'Open', 'Read', 'None')
  Open-App; $p.Refresh(); $title = $p.MainWindowTitle; Draw 300 300; $lock.Dispose(); Start-Sleep -Milliseconds 700; Close-App
  Check 'a file that cannot be read at launch is left alone, and lyne says so' ($title -match 'autosave is off' -and [Convert]::ToHexString([IO.File]::ReadAllBytes($file)) -eq [Convert]::ToHexString($held))
  # Without LYNE_DATA lyne allows one window. Point the normal location at the scratch folder.
  if (Get-Process lyne -ErrorAction Ignore) { 'skip  second launch: lyne is already open' } else {
    $data = $env:LYNE_DATA; $real = $env:LOCALAPPDATA; $env:LYNE_DATA = $null; $env:LOCALAPPDATA = $data
    try {
      Open-App; $first = $p; $second = Start-Process $exe -PassThru; $gone = $second.WaitForExit(4000)
      if (-not $gone) { $second.Kill() }
      Check 'a second launch hands over to the open window' ($gone -and $second.ExitCode -eq 0 -and -not $first.HasExited)
      Draw 300 300; Close-App; Open-App; [void](Get-Print)
      Check 'reopening right after closing shows the drawing' ($lit -gt 30)
    } finally { $env:LYNE_DATA = $data; $env:LOCALAPPDATA = $real }
  }
  Close-App
} finally {
  if ($p -and -not $p.HasExited) { $p.Kill(); $p.WaitForExit() }
  if (Test-Path $env:LYNE_DATA) { Remove-Item -Recurse -Force $env:LYNE_DATA }
}
if ($failed) { "$failed failed"; exit 1 } else { 'all passed' }
