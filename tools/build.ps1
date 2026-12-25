# Builds build\lyne.exe as a windowed app (no console).
param([string]$Version = '0.8.0')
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
  'delayimp.lib', '/DELAYLOAD:windowscodecs.dll', '/DELAYLOAD:ole32.dll', '/DELAYLOAD:oleaut32.dll'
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
# What Windows shows about the program under Properties, Details.
function Join-Info([string]$key, [byte[]]$value, [int]$length, [int]$text, [object[]]$inside) {
  $s = [IO.MemoryStream]::new(); $o = [IO.BinaryWriter]::new($s)
  $pad = { while ($s.Length % 4) { $o.Write([byte]0) } }
  $o.Write([uint16]0); $o.Write([uint16]$length); $o.Write([uint16]$text); $o.Write([Text.Encoding]::Unicode.GetBytes("$key`0")); & $pad
  if ($value.Length) { $o.Write($value) }
  foreach ($part in $inside) { & $pad; $o.Write([byte[]]$part) }
  $o.Flush(); $all = $s.ToArray(); [BitConverter]::GetBytes([uint16]$all.Length).CopyTo($all, 0); , $all
}
$v = [int[]]$Version.Split('.'); $parts = @([uint32]($v[0] * 65536 + $v[1]), [uint32]($v[2] * 65536))
$fixed = [byte[]](@([uint32]0xFEEF04BDL, [uint32]0x10000) + $parts + $parts + @([uint32]0x3F, [uint32]0, [uint32]0x40004, [uint32]1, [uint32]0, [uint32]0, [uint32]0) | % { [BitConverter]::GetBytes([uint32]$_) })
$facts = [ordered]@{ FileDescription = 'lyne whiteboard'; ProductName = 'lyne'; CompanyName = 'crz-dev'; FileVersion = $Version; ProductVersion = $Version; OriginalFilename = 'lyne.exe'; LegalCopyright = 'MIT License, github.com/crz-dev/lyne' }
$strings = foreach ($f in $facts.Keys) { , (Join-Info $f ([Text.Encoding]::Unicode.GetBytes("$($facts[$f])`0")) ($facts[$f].Length + 1) 1 @()) }
$table = Join-Info '040904B0' @() 0 1 $strings
$names = Join-Info 'StringFileInfo' @() 0 1 @(, $table)
$language = Join-Info 'VarFileInfo' @() 0 1 @(, (Join-Info 'Translation' ([byte[]](9, 4, 0xB0, 4)) 4 0 @()))
$info = Join-Info 'VS_VERSION_INFO' $fixed $fixed.Length 0 @($names, $language)
$good = $good -and [Lyne.Res]::UpdateResourceW($h, [IntPtr]16, [IntPtr]1, 0x409, $info, $info.Length)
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
