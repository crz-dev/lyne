# Builds build\lyne.exe as a windowed app (no console).
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$env:Path = "$env:LOCALAPPDATA\Programs\Blood\bin;$env:Path"
$llvm = "$env:LOCALAPPDATA\Programs\LLVM-23.1.7\bin\clang.exe"
if (-not $env:BLOOD_CC -and (Test-Path $llvm)) { $env:BLOOD_CC = $llvm }
New-Item -ItemType Directory -Force "$root\build" | Out-Null
$exe = "$root\build\lyne.exe"
# Extra linker options, which Blood's package file has no place for.
$env:LINK = @(
  # Windows' picture decoders load with the first picture, so launching never waits for them.
  'delayimp.lib', '/DELAYLOAD:windowscodecs.dll', '/DELAYLOAD:ole32.dll'
  # Microsoft's C++ runtime goes into the program, as not every PC has it. The rest of the C
  # library is part of Windows 10 and later.
  '/NODEFAULTLIB', 'libcmt.lib', 'libvcruntime.lib', 'ucrt.lib', 'legacy_stdio_definitions.lib', 'legacy_stdio_wide_specifiers.lib', 'kernel32.lib'
) -join ' '
Push-Location $root
try { blood build lyne.main --release -o $exe; if ($LASTEXITCODE) { throw 'build failed' } } finally { Pop-Location }
# Put the icon in: each size as its own resource, then the list Windows picks from.
Add-Type -Name Res -Namespace Lyne -MemberDefinition @'
[DllImport("kernel32", CharSet = CharSet.Unicode, SetLastError = true)] public static extern IntPtr BeginUpdateResourceW(string file, bool clear);
[DllImport("kernel32", SetLastError = true)] public static extern bool UpdateResourceW(IntPtr h, IntPtr type, IntPtr name, ushort language, byte[] data, int size);
[DllImport("kernel32", SetLastError = true)] public static extern bool EndUpdateResourceW(IntPtr h, bool discard);
'@
$ico = [IO.File]::ReadAllBytes("$root\app\lyne.ico"); $n = [BitConverter]::ToUInt16($ico, 4)
$h = [Lyne.Res]::BeginUpdateResourceW($exe, $false); if ($h -eq [IntPtr]::Zero) { throw 'could not open the program to add its icon' }
$list = [Collections.Generic.List[byte]]::new([byte[]]$ico[0..5]); $good = $true
for ($i = 0; $i -lt $n; $i++) {
  $e = 6 + 16 * $i; $size = [BitConverter]::ToInt32($ico, $e + 8); $image = [byte[]]::new($size)
  [Array]::Copy($ico, [BitConverter]::ToInt32($ico, $e + 12), $image, 0, $size)
  $good = $good -and [Lyne.Res]::UpdateResourceW($h, [IntPtr]3, [IntPtr]($i + 1), 0, $image, $size)
  $list.AddRange([byte[]]$ico[$e..($e + 11)]); $list.AddRange([BitConverter]::GetBytes([uint16]($i + 1)))
}
$good = $good -and [Lyne.Res]::UpdateResourceW($h, [IntPtr]14, [IntPtr]1, 0, $list.ToArray(), $list.Count)
if (-not [Lyne.Res]::EndUpdateResourceW($h, -not $good) -or -not $good) { throw 'could not add the icon' }
# Blood 0.0.22 only makes console programs, which open a terminal window beside the app.
# Set the PE header's Subsystem field from 3 (console) to 2 (windowed).
$b = [IO.File]::ReadAllBytes($exe)
$pe = [BitConverter]::ToInt32($b, 0x3C)
$at = $pe + 0x5C
if ([BitConverter]::ToUInt32($b, $pe) -ne 0x4550 -or [BitConverter]::ToUInt16($b, $at) -notin 2, 3) { throw 'unexpected executable layout' }
$b[$at] = 2
[IO.File]::WriteAllBytes($exe, $b)
'{0}: {1:n0} KB' -f $exe, ($b.Length / 1KB)
