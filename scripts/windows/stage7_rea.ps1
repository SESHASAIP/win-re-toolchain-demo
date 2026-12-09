<#
.SYNOPSIS
  Stage 7 (Windows): REA 7.0.0 CLI with the Ghidra 12.2 provider and JDK 25 - the same 9 commands as
  rea-run/run_rea.sh. REA documents its Windows Ghidra host lane (npm run verify:ghidra:windows) as a
  controlled/experimental lane, so each command's exit code is reported rather than assumed.
#>
[CmdletBinding()] param([int]$TimeoutSec = 600)
. "$PSScriptRoot\_common.ps1"
# Call node on REA's entry script directly (not the rea.cmd shim): cmd.exe would mangle the
# '%4x-%4x-%4x-%4x' argument as %-variables.
$reaJs = Join-Path $RepoRoot 'rea-run\node_modules\rea-agents\scripts\rea.mjs'
if (-not (Test-Path $reaJs)) { throw "missing $reaJs (setup.ps1 -Only node24,rea)" }
if (-not $env:GHIDRA_INSTALL_DIR) { $env:GHIDRA_INSTALL_DIR = Join-Path $ToolsDir 'ghidra\ghidra_12.2_PUBLIC' }
if (-not $env:JAVA_HOME) {
    $j = Find-Tool -Candidates @((Join-Path $ToolsDir 'jdk25\bin\java.exe'), 'C:\Program Files\Eclipse Adoptium\jdk-25*\bin\java.exe')
    if ($j) { $env:JAVA_HOME = Split-Path (Split-Path $j) }
}
$node = Find-Tool -Candidates @((Join-Path $ToolsDir 'node\node.exe')) -Commands @('node')
if (-not $node) { throw 'node not found (setup.ps1 -Only node24)' }
$env:Path = "$(Split-Path $node);$env:Path"
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
$O = Join-Path $OutDir '07_rea'; New-Item -ItemType Directory -Force $O | Out-Null
$snap = Join-Path $OutDir 'scratch\licensecheck.snapshot'; New-Item -ItemType Directory -Force (Split-Path $snap) | Out-Null
Write-Stage 'STAGE 7 - REA (rea-agents 7.0.0) + Ghidra 12.2 headless + JDK 25, no AI client attached'
Write-Host "GHIDRA_INSTALL_DIR=$env:GHIDRA_INSTALL_DIR"; Write-Host "JAVA_HOME=$env:JAVA_HOME"

function Invoke-Rea([string]$Name, [string[]]$A) {
    "### rea $($A -join ' ')" | Set-Content (Join-Path $O "$Name.cmd")
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process -FilePath $node -ArgumentList ((@($reaJs) + $A + '--json') | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) `
        -RedirectStandardOutput (Join-Path $O "$Name.json") -RedirectStandardError (Join-Path $O "$Name.err") -NoNewWindow -PassThru
    if (-not $p.WaitForExit($TimeoutSec * 1000)) { $p.Kill(); $rc = 'timeout' } else { $rc = $p.ExitCode }
    $script:rcs[$Name] = $rc
    '{0,-24} rc={1} {2}s' -f $Name, $rc, [int]$sw.Elapsed.TotalSeconds
}
$script:rcs = [ordered]@{}
$E = $Sample
Invoke-Rea '00_doctor' @('doctor', '--provider', 'ghidra')
Invoke-Rea '01_inspect_pe_imports' @('inspect-pe-imports', $E)
Invoke-Rea '02_search_strings' @('search', $E, 'LicenseCheck', '--provider', 'ghidra', '--snapshot', $snap)
Invoke-Rea '03_trace_keyformat' @('trace', $E, '%4x-%4x-%4x-%4x', '--provider', 'ghidra', '--snapshot', $snap)
Invoke-Rea '04_function_validate' @('function', $E, '0x1400016f1', '--provider', 'ghidra', '--snapshot', $snap)
Invoke-Rea '05_function_checksum' @('function', $E, '0x1400016d0', '--provider', 'ghidra', '--snapshot', $snap)
Invoke-Rea '06_function_discount' @('function', $E, '0x140001788', '--provider', 'ghidra', '--snapshot', $snap)
Invoke-Rea '07_trace_registry' @('trace', $E, 'Software\LicenseCheckDemo', '--provider', 'ghidra', '--snapshot', $snap)
Invoke-Rea '08_managed_members' @('inspect-managed-members', $SampleNet)
Invoke-Rea '09_guided_workflows' @('guided-workflows')
$bad = @($rcs.GetEnumerator() | Where-Object { "$($_.Value)" -ne '0' })
Write-Host ''
if ($bad.Count) { Write-Note ("non-zero: " + (($bad | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ') + " - see $O\*.err") ; exit 1 }
Write-Host "REA_ALL_OK -> $O"
