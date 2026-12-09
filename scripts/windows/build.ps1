<#
.SYNOPSIS
  Windows mode: build both sample apps and both rebuilds from source into localbuild\ (gitignored),
  natively with mingw-w64 gcc and the .NET SDK.
.DESCRIPTION
  The committed binaries in samples\ and rebuild\ stay untouched: they are the analysed targets whose
  addresses stages 5-7 refer to (a different gcc version moves functions). Test the fresh builds with
  `python difftest\run_native_diff.py --built` / `run_dotnet_diff.py --built` (run.py --built).
#>
[CmdletBinding()]
param([switch]$NativeOnly, [switch]$DotnetOnly)
. "$PSScriptRoot\_common.ps1"
$out = Join-Path $RepoRoot 'localbuild'
New-Item -ItemType Directory -Force -Path (Join-Path $out 'native'), (Join-Path $out 'dotnet') | Out-Null

if (-not $DotnetOnly) {
    $gcc = Find-Gcc
    if (-not $gcc) { throw 'gcc (mingw-w64) not found: run scripts\windows\setup.ps1 -Only gcc' }
    $bin = Split-Path $gcc
    $strip = Find-Tool -Candidates @((Join-Path $bin 'strip.exe'), (Join-Path $bin 'x86_64-w64-mingw32-strip.exe')) -Commands @('strip')
    $env:Path = "$bin;$env:Path"   # gcc needs its own bin dir (cc1, as, ld) first on PATH
    Write-Stage "native sample + rebuild ($gcc)"
    & $gcc --version | Select-Object -First 1
    $libs = @('-lws2_32', '-ladvapi32', '-lshell32')
    Invoke-Native $gcc (@('-O1', '-o', "$out\native\licensecheck_symbols.exe", "$RepoRoot\samples\native\licensecheck.c") + $libs)
    Invoke-Native $strip @('-o', "$out\native\licensecheck.exe", "$out\native\licensecheck_symbols.exe")
    Invoke-Native $gcc (@('-O1', '-o', "$out\native\licensecheck_rebuild.exe", "$RepoRoot\rebuild\native\licensecheck_rebuild.c") + $libs)
    Get-ChildItem "$out\native" | Format-Table Name, Length -AutoSize | Out-String | Write-Host
}

if (-not $NativeOnly) {
    $dn = Find-Dotnet
    if (-not $dn) { throw 'dotnet not found: run scripts\windows\setup.ps1 -Only dotnet' }
    $env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'; $env:DOTNET_NOLOGO = '1'
    Write-Stage ".NET sample (SDK $(& $dn --version))"
    Invoke-Native $dn @('build', '-c', 'Release', "$RepoRoot\samples\dotnet\LicenseCheckNet", '-o', "$out\dotnet\orig", '-nologo', '-v', 'q')
    Write-Stage ".NET rebuild from ILSpy's exported project (unedited)"
    Invoke-Native $dn @('build', '-c', 'Release', "$RepoRoot\rebuild\dotnet_from_ilspy", '-o', "$out\dotnet\rebuild", '-nologo', '-v', 'q')
}
Write-Host "BUILD_OK -> $out"
