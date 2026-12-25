# Measures lyne's launch time, memory, and idle CPU. Only touches processes it starts itself.
param([string]$Exe = "$PSScriptRoot\..\build\lyne.exe", [int]$Runs = 15, [string]$Shot = "", [string]$Data = "")
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Diagnostics.Process,System.ComponentModel.Primitives,System.Collections,System.Runtime,Microsoft.Win32.Primitives,System.Private.Windows.GdiPlus,System.Private.Windows.Core -TypeDefinition @"
using System; using System.Diagnostics; using System.Drawing; using System.Runtime.InteropServices; using System.Threading;
public static class LyneProbe {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32")] static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32")] static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32", EntryPoint = "PostMessageW")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  public static IntPtr Find(int pid) { IntPtr f = IntPtr.Zero; EnumWindows((h, l) => { GetWindowThreadProcessId(h, out uint p); if (p == pid && IsWindowVisible(h)) { f = h; return false; } return true; }, IntPtr.Zero); return f; }
  public static Bitmap Grab(IntPtr h) { GetClientRect(h, out RECT r); var b = new Bitmap(Math.Max(1, r.R), Math.Max(1, r.B)); using (var g = Graphics.FromImage(b)) { var dc = g.GetHdc(); PrintWindow(h, dc, 3); g.ReleaseHdc(dc); } return b; }
  static bool Drawn(Bitmap b) { int n = 0; if (b.Width < 500 || b.GetPixel(b.Width / 2, b.Height - 20).G > 60) return false; for (int y = 0; y < b.Height; y += 2) for (int x = 0; x < b.Width; x += 5) { var c = b.GetPixel(x, y); if (c.B > 110 && c.B < 150 && c.R < 80 && ++n > 8) return true; } return false; }
  // Milliseconds from just before process creation to window visible, and to drawn content captured.
  public static double[] Launch(string exe, out Process p, out IntPtr h) {
    var sw = Stopwatch.StartNew(); p = Process.Start(new ProcessStartInfo(exe) { UseShellExecute = false }); h = IntPtr.Zero;
    while (h == IntPtr.Zero && sw.ElapsedMilliseconds < 10000 && !p.HasExited) { h = Find(p.Id); }
    double vis = sw.Elapsed.TotalMilliseconds, draw = -1;
    while (h != IntPtr.Zero && sw.ElapsedMilliseconds < 10000) { double t = sw.Elapsed.TotalMilliseconds; using (var b = Grab(h)) if (Drawn(b)) { draw = sw.Elapsed.TotalMilliseconds; break; } }
    return new[] { vis, draw };
  }
}
"@
$Exe = (Resolve-Path $Exe).Path
# Keep away from the real saved board. Pass -Data to measure opening a particular one.
$scratch = Join-Path ([IO.Path]::GetTempPath()) "lyne-measure-$PID"
$env:LYNE_DATA = if ($Data) { $Data } else { $scratch }
function Stop-Mine($p, $h) { if (!$p.HasExited) { [void][LyneProbe]::PostMessage($h, 0x10, 0, 0); if (!$p.WaitForExit(2000)) { $p.Kill() ; 'note: had to force-close' } } }
$vis = @(); $draw = @()
foreach ($i in 1..$Runs) { $p = $null; $h = [IntPtr]::Zero; $r = [LyneProbe]::Launch($Exe, [ref]$p, [ref]$h); $vis += $r[0]; $draw += $r[1]; Stop-Mine $p $h }
function Show-Stat($n, $a) { $s = $a | Sort-Object; '{0,-16} first {1,6:n0}  median {2,6:n0}  min {3,6:n0}  max {4,6:n0} ms' -f $n, $a[0], $s[[int][math]::Floor($s.Count/2)], $s[0], $s[-1] }
Show-Stat 'window visible' $vis; Show-Stat 'content drawn' $draw
$p = $null; $h = [IntPtr]::Zero; [void][LyneProbe]::Launch($Exe, [ref]$p, [ref]$h)
function Get-Cores($s) { $p.Refresh(); $a = $p.TotalProcessorTime; $w = [Diagnostics.Stopwatch]::StartNew(); Start-Sleep $s; $p.Refresh(); [math]::Round(($p.TotalProcessorTime - $a).TotalSeconds / $w.Elapsed.TotalSeconds, 2) }
Start-Sleep 2; "idle, untouched: $(Get-Cores 4) cores"
foreach ($x in 100,140,180,300) { [void][LyneProbe]::PostMessage($h, 0x200, 0, (($x -shl 16) -bor $x)); Start-Sleep -Milliseconds 60 }
Start-Sleep 1; "idle, after mouse moves: $(Get-Cores 4) cores"
$p.Refresh(); 'working set {0:n1} MB, private bytes {1:n1} MB' -f ($p.WorkingSet64/1MB), ($p.PrivateMemorySize64/1MB)
if ($Shot) { $b = [LyneProbe]::Grab($h); $b.Save($Shot); $b.Dispose() }
Stop-Mine $p $h
if (Test-Path $scratch) { Remove-Item -Recurse $scratch }
