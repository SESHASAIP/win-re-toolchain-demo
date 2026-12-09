<#
.SYNOPSIS
  Stage 6 (Windows): REAL x64dbg, scripted. x64dbg's headless.exe (in the official snapshot zip) reads
  debugger commands from stdin (src/headless/headless.cpp: std::getline loop, `exit` quits), so the
  commands in x64dbg_checksum.txt are fed to it line by line with short pauses - the same commands the
  Linux mode pipes into headless.exe under Wine.
.DESCRIPTION
  GUI equivalent (x64dbg.exe): File > Open licensecheck.exe (arguments via File > Change Command Line),
  then in the command bar paste the bp / SetBreakpointLog lines from x64dbg_checksum.txt and press F9;
  the Log tab shows the same lines. Or save them as a .txt and load with the `scriptload` command.
  Slow machines: raise -StepSec / -RunSec.
#>
[CmdletBinding()]
param([double]$StartSec = 4, [double]$StepSec = 0.4, [double]$RunSec = 2, [switch]$Raw)
. "$PSScriptRoot\_common.ps1"
$hx = Join-Path $ToolsDir 'x64dbg\release\x64\headless.exe'
if (-not (Test-Path $hx)) { throw "missing $hx (setup.ps1 -Only x64dbg)" }
Write-Stage 'STAGE 6 - x64dbg headless.exe (real x64dbg, native Windows)'
Write-Host "Debugger: $hx"; Write-Host "Target  : $Sample $($SampleArgs -join ' ')"
$lines = Get-Content (Join-Path $PSScriptRoot 'x64dbg_checksum.txt') | Where-Object { $_ -and -not $_.StartsWith('#') } |
    ForEach-Object { $_.Replace('{EXE}', $Sample).Replace('{ARGS}', ($SampleArgs -join ' ')) }

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $hx; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
$psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
$psi.WorkingDirectory = Split-Path $hx
$p = [System.Diagnostics.Process]::Start($psi)
$outTask = $p.StandardOutput.ReadToEndAsync(); $errTask = $p.StandardError.ReadToEndAsync()
Start-Sleep -Seconds $StartSec
foreach ($l in $lines) {
    if ($p.HasExited) { break }
    $p.StandardInput.WriteLine($l); $p.StandardInput.Flush()
    if ($l -eq 'run') { Start-Sleep -Seconds $RunSec } elseif ($l -like 'init *') { Start-Sleep -Seconds $StartSec } else { Start-Sleep -Seconds $StepSec }
}
try { $p.StandardInput.Close() } catch { }
if (-not $p.WaitForExit(30000)) { Write-Note 'headless.exe did not exit in 30 s; killing it'; $p.Kill() }
$out = ($outTask.Result + "`n" + $errTask.Result) -split "`r?`n"
Set-Content -Path (Join-Path $OutDir '06_x64dbg_raw.log') -Value $out
if ($Raw) { $out } else { $out | Where-Object { $_ -match '^\[bp |\[headless\]|License|Price|exited|Process stopped|INIT' } }
$hits = @($out | Where-Object { $_ -match '^\[bp fcn\.1400016d0 ret\]' })
if ($hits.Count -gt 0) { Write-Host "`nX64DBG_BREAKPOINTS_HIT ($($hits.Count) checksum returns logged)" }
else { Write-Note 'no breakpoint log lines captured: see outputs\windows\06_x64dbg_raw.log, or raise -StepSec/-RunSec'; exit 1 }
