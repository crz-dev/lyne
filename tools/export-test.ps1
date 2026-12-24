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
  [DllImport("user32")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  static string Class(IntPtr h) { var s = new StringBuilder(64); GetClassName(h, s, 64); return s.ToString(); }
  public static IntPtr Dialog(int pid) { var r = IntPtr.Zero; EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid && IsWindowVisible(h) && Class(h) == "#32770") { r = h; return false; } return true; }, IntPtr.Zero); return r; }
  public static IntPtr Edit(IntPtr d) { var r = IntPtr.Zero; EnumChildWindows(d, (h, l) => { if (r == IntPtr.Zero && Class(h) == "Edit" && IsWindowVisible(h)) r = h; return true; }, IntPtr.Zero); return r; }
  // Everything a message says.
  public static string Says(IntPtr d) { var r = Text(d); EnumChildWindows(d, (h, l) => { if (Class(h) == "Static" || Class(h) == "DirectUIHWND") r += " | " + Text(h); return true; }, IntPtr.Zero); return r; }
  public static string Text(IntPtr h) { var s = new StringBuilder(4096); SendMessage(h, 0xD, (IntPtr)4096, s); return s.ToString(); }
}
'@
$env:LYNE_DATA = Join-Path ([IO.Path]::GetTempPath()) "lyne-export-$PID"
[void](New-Item -ItemType Directory $env:LYNE_DATA)
$script:failed = 0
function Check($name, $ok) { '{0}  {1}' -f ($(if ($ok) { 'ok  ' } else { $script:failed++; 'FAIL' })), $name }
function Send($m, $w, $x, $y) { [void][LyneProbe]::PostMessage($h, $m, [IntPtr]$w, [IntPtr](([int]$y -shl 16) -bor [int]$x)) }
function Drag($x, $y, $x1, $y1) { Send 0x201 1 $x $y; foreach ($i in 1..12) { Send 0x200 1 ($x + ($x1 - $x) * $i / 12) ($y + ($y1 - $y) * $i / 12) }; Send 0x202 0 $x1 $y1; Start-Sleep -Milliseconds 60 }
function Key($c) { Send 0x100 $c 0 0; Send 0x101 $c 0 0; Start-Sleep -Milliseconds 30 }
function Wait-Dialog([bool]$Open = $true) { $t = [Diagnostics.Stopwatch]::StartNew(); do { Start-Sleep -Milliseconds 50; $d = [Dlg]::Dialog($p.Id) } while (($d -ne [IntPtr]::Zero) -ne $Open -and $t.ElapsedMilliseconds -lt 15000); $d }
function Save-As($path) {
  Send 0x201 1 $export 39; Send 0x202 0 $export 39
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
  Start-Sleep -Milliseconds 400; $b = [LyneProbe]::Grab($h); $w = $b.Width; $b.Dispose()
  $export = $w - 14 - 6 - 18 - 72
  # An empty board has nothing to save, and says so.
  Send 0x201 1 $export 39; Send 0x202 0 $export 39; $d = Wait-Dialog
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
  $n = @(Get-ChildItem $env:LYNE_DATA -Filter *.png).Count
  Save-As $null
  Check 'cancel writes nothing' (@(Get-ChildItem $env:LYNE_DATA -Filter *.png).Count -eq $n)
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
  if (Test-Path $env:LYNE_DATA) { Remove-Item -Recurse -Force $env:LYNE_DATA }
}
if ($failed) { "$failed failed"; exit 1 } else { 'all passed' }
