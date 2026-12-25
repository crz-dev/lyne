# Lists the DLLs lyne.exe needs at launch, and those it loads later. Fails if one isn't part of Windows.
param([string]$Exe = "$PSScriptRoot\..\build\lyne.exe")
$b = [IO.File]::ReadAllBytes((Resolve-Path $Exe)); $pe = [BitConverter]::ToInt32($b, 0x3C)
$n = [BitConverter]::ToUInt16($b, $pe + 6); $opt = $pe + 24; $table = $opt + [BitConverter]::ToUInt16($b, $pe + 20)
function At([uint32]$rva) { for ($i = 0; $i -lt $n; $i++) { $s = $table + 40 * $i; $va = [BitConverter]::ToUInt32($b, $s + 12); if ($rva -ge $va -and $rva -lt $va + [BitConverter]::ToUInt32($b, $s + 16)) { return $rva - $va + [BitConverter]::ToUInt32($b, $s + 20) } } }
function Names([int]$entry, [int]$size, [int]$name) {
  $rva = [BitConverter]::ToUInt32($b, $opt + 112 + 8 * $entry); if (-not $rva) { return }
  for ($p = At $rva; ($r = [BitConverter]::ToUInt32($b, $p + $name)); $p += $size) { $q = At $r; $e = [Array]::IndexOf($b, [byte]0, [int]$q); [Text.Encoding]::ASCII.GetString($b, $q, $e - $q) }
}
$now = @(Names 1 20 12); $later = @(Names 13 32 4)
"at launch: $($now -join ', ')"; "later:     $($later -join ', ')"
$foreign = @($now + $later | Where-Object { $_ -match '^(vcruntime|msvcp|concrt|vcomp)' })
if ($foreign) { "not part of Windows: $($foreign -join ', ')"; exit 1 } else { 'everything it needs is part of Windows' }
