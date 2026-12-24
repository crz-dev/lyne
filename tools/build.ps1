# Builds build\lyne.exe as a windowed app (no console).
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$env:Path = "$env:LOCALAPPDATA\Programs\Blood\bin;$env:Path"
$llvm = "$env:LOCALAPPDATA\Programs\LLVM-23.1.7\bin\clang.exe"
if (-not $env:BLOOD_CC -and (Test-Path $llvm)) { $env:BLOOD_CC = $llvm }
New-Item -ItemType Directory -Force "$root\build" | Out-Null
$exe = "$root\build\lyne.exe"
Push-Location $root
try { blood build lyne.main --release -o $exe; if ($LASTEXITCODE) { throw 'build failed' } } finally { Pop-Location }
# Blood 0.0.22 only makes console programs, which open a terminal window beside the app.
# Set the PE header's Subsystem field from 3 (console) to 2 (windowed).
$b = [IO.File]::ReadAllBytes($exe)
$pe = [BitConverter]::ToInt32($b, 0x3C)
$at = $pe + 0x5C
if ([BitConverter]::ToUInt32($b, $pe) -ne 0x4550 -or [BitConverter]::ToUInt16($b, $at) -notin 2, 3) { throw 'unexpected executable layout' }
$b[$at] = 2
[IO.File]::WriteAllBytes($exe, $b)
'{0}: {1:n0} KB' -f $exe, ($b.Length / 1KB)
