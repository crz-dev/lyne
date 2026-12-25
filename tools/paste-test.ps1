# Pastes into a real lyne window. It runs in a window station of its own, which has its own
# clipboard, so the one you are using is never touched.
param([switch]$Inside)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Text; using System.Threading;
public static class Own {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Startup { public int cb; public string r, desktop, title; public int x, y, xs, ys, xc, yc, fill, flags; public short show, r2; public IntPtr r3, i, o, e; }
  [StructLayout(LayoutKind.Sequential)] struct Info { public IntPtr process, thread; public int pid, tid; }
  delegate bool Each(IntPtr h, IntPtr l);
  [DllImport("user32", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateWindowStationW(string n, uint f, uint a, IntPtr s);
  [DllImport("user32")] static extern bool SetProcessWindowStation(IntPtr h);
  [DllImport("user32")] static extern IntPtr GetProcessWindowStation();
  [DllImport("user32", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateDesktopW(string n, IntPtr d, IntPtr m, uint f, uint a, IntPtr s);
  [DllImport("user32")] static extern bool SetThreadDesktop(IntPtr h);
  [DllImport("user32")] static extern bool EnumDesktopWindows(IntPtr d, Each e, IntPtr l);
  [DllImport("user32", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32", CharSet = CharSet.Unicode)] static extern bool GetUserObjectInformationW(IntPtr h, int i, StringBuilder s, int n, out int need);
  [DllImport("kernel32", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CreateProcessW(string app, StringBuilder line, IntPtr a, IntPtr b, bool i, uint f, IntPtr env, string dir, ref Startup s, out Info p);
  [DllImport("user32")] static extern bool AttachThreadInput(uint a, uint b, bool on);
  [DllImport("kernel32")] static extern uint GetCurrentThreadId();
  [DllImport("user32")] static extern bool SetKeyboardState(byte[] keys);
  [DllImport("user32", EntryPoint = "PostMessageW")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32")] static extern bool OpenClipboard(IntPtr h); [DllImport("user32")] static extern bool EmptyClipboard(); [DllImport("user32")] static extern bool CloseClipboard();
  [DllImport("user32")] static extern IntPtr SetClipboardData(uint f, IntPtr m); [DllImport("user32", CharSet = CharSet.Unicode)] public static extern uint RegisterClipboardFormatW(string n);
  [DllImport("kernel32")] static extern IntPtr GlobalAlloc(uint f, IntPtr n); [DllImport("kernel32")] static extern IntPtr GlobalLock(IntPtr h); [DllImport("kernel32")] static extern bool GlobalUnlock(IntPtr h);
  // Makes the window station and a desktop in it, and returns the desktop's full name.
  public static string Make() {
    var station = CreateWindowStationW(null, 0, 0x37F, IntPtr.Zero);
    if (station == IntPtr.Zero || !SetProcessWindowStation(station)) throw new Exception("no window station: " + Marshal.GetLastWin32Error());
    if (CreateDesktopW("own", IntPtr.Zero, IntPtr.Zero, 0, 0x1FF, IntPtr.Zero) == IntPtr.Zero) throw new Exception("no desktop: " + Marshal.GetLastWin32Error());
    return Station() + "\\own"; }
  public static string Station() { var s = new StringBuilder(256); GetUserObjectInformationW(GetProcessWindowStation(), 2, s, 512, out _); return s.ToString(); }
  public static int Start(string line, string desktop) { var s = new Startup { desktop = desktop }; s.cb = Marshal.SizeOf(s); if (!CreateProcessW(null, new StringBuilder(line), IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, null, ref s, out Info p)) throw new Exception("start: " + Marshal.GetLastWin32Error()); return p.pid; }
  public static IntPtr Window(int pid) { var f = IntPtr.Zero; EnumDesktopWindows(IntPtr.Zero, (h, l) => { GetWindowThreadProcessId(h, out uint p); var s = new StringBuilder(99); GetClassNameW(h, s, 99); if (p == pid && s.ToString().StartsWith("lyne")) { f = h; return false; } return true; }, IntPtr.Zero); return f; }
  public static void Put(uint format, byte[] bytes, bool first) { for (int i = 0; !OpenClipboard(IntPtr.Zero); i++) { if (i > 50) throw new Exception("clipboard busy"); Thread.Sleep(20); } if (first) EmptyClipboard(); var h = GlobalAlloc(2, (IntPtr)bytes.Length); Marshal.Copy(bytes, 0, GlobalLock(h), bytes.Length); GlobalUnlock(h); if (SetClipboardData(format, h) == IntPtr.Zero) throw new Exception("clipboard"); CloseClipboard(); }
  [DllImport("user32")] static extern IntPtr GetClipboardData(uint f);
  public static string Read() { if (!OpenClipboard(IntPtr.Zero)) return null; var m = GetClipboardData(13); var s = m == IntPtr.Zero ? null : Marshal.PtrToStringUni(GlobalLock(m)); if (m != IntPtr.Zero) GlobalUnlock(m); CloseClipboard(); return s; }
  public static void Paste(IntPtr h) { WithCtrl(h, 0x56); }
  public static void WithCtrl(IntPtr h, int key) { var t = GetWindowThreadProcessId(h, out _); var me = GetCurrentThreadId(); AttachThreadInput(me, t, true); var k = new byte[256]; k[0x11] = 0x80; SetKeyboardState(k); PostMessage(h, 0x100, (IntPtr)key, IntPtr.Zero); Thread.Sleep(500); SetKeyboardState(new byte[256]); AttachThreadInput(me, t, false); }
}
'@
$exe = (Resolve-Path "$PSScriptRoot\..\build\lyne.exe").Path
if (-not $Inside) {
  $log = Join-Path ([IO.Path]::GetTempPath()) "lyne-paste-$PID.txt"; $desktop = [Own]::Make()
  $child = Get-Process -Id ([Own]::Start("cmd /d /c `"`"$((Get-Process -Id $PID).Path)`" -NoProfile -File `"$PSCommandPath`" -Inside > `"$log`" 2>&1`"", $desktop))
  [void]$child.Handle; if (-not $child.WaitForExit(60000)) { $child.Kill($true); 'took too long' }
  Get-Content $log; Remove-Item $log; exit $child.ExitCode
}
$root = Join-Path ([IO.Path]::GetTempPath()) "lyne-paste-$PID"; [void](New-Item -ItemType Directory $root); $env:LYNE_DATA = "$root\data"
$script:failed = 0; $script:out = @(); $script:app = 0
function Check($name, $ok) { $script:out += '{0}  {1}' -f ($(if ($ok) { 'ok  ' } else { $script:failed++; 'FAIL' })), $name }
# Every PNG or JPEG kept in the board's file, as "width x height".
function Get-Photos { $file = "$root\data\board.lyne"; if (-not (Test-Path $file)) { return }; $b = [IO.File]::ReadAllBytes($file)
  for ($i = 0; $i -lt $b.Length - 24; $i++) { if ($b[$i] -eq 0x89 -and $b[$i+1] -eq 0x50 -and $b[$i+2] -eq 0x4E -and $b[$i+3] -eq 0x47) { '{0}x{1}' -f ($b[$i+18] * 256 + $b[$i+19]), ($b[$i+22] * 256 + $b[$i+23]) } } }
function New-Png($w, $h) { $p = [Drawing.Bitmap]::new($w, $h); $g = [Drawing.Graphics]::FromImage($p); $g.Clear('Teal'); $g.Dispose(); $s = [IO.MemoryStream]::new(); $p.Save($s, [Drawing.Imaging.ImageFormat]::Png); $p.Dispose(); , $s.ToArray() }
function Join-Bytes([object[]]$parts) { $s = [IO.MemoryStream]::new(); foreach ($p in $parts) { $s.Write([byte[]]$p, 0, $p.Length) }; , $s.ToArray() }
function New-Dib($w, $h, $bits, $packing) { $row = [int]([math]::Floor(($w * $bits + 31) / 32) * 4); $head = [IO.MemoryStream]::new(); $o = [IO.BinaryWriter]::new($head)
  $o.Write([int]40); $o.Write([int]$w); $o.Write([int]$h); $o.Write([int16]1); $o.Write([int16]$bits); $o.Write([int]$packing); foreach ($i in 1..5) { $o.Write([int]0) }
  if ($packing -eq 3) { $o.Write([int]0xFF0000); $o.Write([int]0xFF00); $o.Write([int]0xFF) }; $o.Write([byte[]]::new($row * $h)); $o.Flush(); , $head.ToArray() }
try {
    $mine = [Own]::Station(); if ($mine -eq 'WinSta0') { throw 'this is the shared window station' }
    $script:app = [Own]::Start("`"$exe`"", "$mine\own"); $w = [Diagnostics.Stopwatch]::StartNew(); $h = [IntPtr]::Zero
    while ($h -eq [IntPtr]::Zero -and $w.ElapsedMilliseconds -lt 10000) { Start-Sleep -Milliseconds 50; $h = [Own]::Window($script:app) }
    if ($h -eq [IntPtr]::Zero) { throw 'no window' }; Start-Sleep -Milliseconds 400
    [Own]::Put([Own]::RegisterClipboardFormatW('PNG'), (New-Png 61 41), $true); [Own]::Paste($h)
    [Own]::Put(8, (New-Dib 50 30 32 0), $true); [Own]::Paste($h)
    [Own]::Put(8, (New-Dib 51 31 24 0), $true); [Own]::Paste($h)
    [Own]::Put(8, (New-Dib 52 32 32 3), $true); [Own]::Paste($h)
    [IO.File]::WriteAllBytes("$root\copied ü.png", (New-Png 70 20))
    [Own]::Put(15, (Join-Bytes @([byte[]](20,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,0,0,0), [Text.Encoding]::Unicode.GetBytes("$root\copied ü.png`0`0"))), $true); [Own]::Paste($h)
    # Words win over a picture of them, as spreadsheets offer both.
    [Own]::Put(13, [Text.Encoding]::Unicode.GetBytes("words`0"), $true); [Own]::Put(8, (New-Dib 90 90 32 0), $false); [Own]::Paste($h)
    [Own]::Put(8, [byte[]](1, 2, 3), $true); [Own]::Paste($h)
    # Emoji take two units each on the clipboard. Paste some, then edit that text and copy it back.
    $words = "go `u{1F680}`u{1F469}`u{200D}`u{1F4BB} caf`u{E9}"
    [Own]::Put(13, [Text.Encoding]::Unicode.GetBytes("$words`0"), $true); [Own]::Paste($h); [Own]::Put(13, [Text.Encoding]::Unicode.GetBytes("other`0"), $true)
    [void][Own]::PostMessage($h, 0x100, 0x0D, 0); Start-Sleep -Milliseconds 200; [Own]::WithCtrl($h, 0x43); $back = [Own]::Read(); [void][Own]::PostMessage($h, 0x100, 0x1B, 0)
    Check "emoji can be pasted and copied ($back)" ($back -ceq $words)
    # The same with the right mouse button: Paste on the board, then Copy on the words.
    function Send($m, $x, $y) { [void][Own]::PostMessage($h, $m, [IntPtr]0, [IntPtr](($y -shl 16) -bor $x)); Start-Sleep -Milliseconds 60 }
    [Own]::Put(13, [Text.Encoding]::Unicode.GetBytes("by menu`0"), $true); Send 0x204 150 150; Send 0x205 150 150; Send 0x201 180 172; Send 0x202 180 172; Start-Sleep -Milliseconds 300
    [Own]::Put(13, [Text.Encoding]::Unicode.GetBytes("other`0"), $true); [void][Own]::PostMessage($h, 0x100, 0x0D, 0); Start-Sleep -Milliseconds 200; [Own]::WithCtrl($h, 0x43); $back = [Own]::Read(); [void][Own]::PostMessage($h, 0x100, 0x1B, 0)
    Check "the right-click menu pastes ($back)" ($back -ceq 'by menu')
    Start-Sleep -Milliseconds 1200; [void][Own]::PostMessage($h, 0x10, 0, 0)
    Check 'lyne survives it all and closes' ((Get-Process -Id $script:app -ErrorAction Ignore | ForEach-Object { $_.WaitForExit(5000) }) -ne $false)
  $all = @(Get-Photos)
  foreach ($c in ('61x41', 'a picture from a browser'), ('50x30', 'a screenshot'), ('51x31', 'a picture without see-through parts'), ('52x32', 'one with colour masks'), ('70x20', 'a file copied in Explorer')) { Check "pasting $($c[1])" ($all -contains $c[0]) }
  Check "nothing else became a picture ($all)" ($all.Count -eq 5)
} finally {
  if ($script:app) { Get-Process -Id $script:app -ErrorAction Ignore | Stop-Process -Force }
  $out; if (Test-Path $root) { Start-Sleep -Milliseconds 200; Remove-Item -Recurse -Force $root }
}
if ($failed) { "$failed failed"; exit 1 } else { 'all passed' }
