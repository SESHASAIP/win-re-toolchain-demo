<#
.SYNOPSIS
  Stage 5 (Windows): Cutter 2.5.0. Text output from the same engine Cutter embeds: rizin + rz-ghidra
  from the official Cutter Windows zip (tools\cutter). Same commands as scripts/linux/stage5.sh.
#>
[CmdletBinding()] param([switch]$OpenGui)
. "$PSScriptRoot\_common.ps1"
$cut = Join-Path $ToolsDir 'cutter'
$rz = Join-Path $cut 'rizin.exe'
if (-not (Test-Path $rz)) { throw "missing $rz (setup.ps1 -Only cutter)" }
$sleigh = (Join-Path $cut 'lib\rizin\plugins\rz_ghidra_sleigh') -replace '\\', '/'
Write-Stage 'STAGE 5 - Cutter v2.5.0 (official Windows zip): rizin + rz-ghidra (Ghidra decompiler) text output'
Write-Host 'Target: samples\native\licensecheck.exe (STRIPPED - no function names). Functions located via string cross-references.'
$cmds = @('afl~?', 'axt @ str.4x__4x__4x__4x', 'axt @ str.Price_for__d_seats:__d_cents_n', 'axt @ str.Software_LicenseCheckDemo',
          'axt @ str.127.0.0.1', 'pdf @ 0x1400016d0', 'pdg @ 0x1400016d0', 'pdg @ 0x1400016f1', 'pdg @ 0x140001788',
          'pdg @ fcn.1400017cf', 'pdg @ fcn.140001600')
$ErrorActionPreference = 'Continue'   # rizin prints analysis warnings on stderr (discarded below)
foreach ($c in $cmds) {
    Write-Host ''; Write-Host "### rizin> $c"
    $o = & $rz -q -e scr.color=0 -e asm.bytes=false -c "e ghidra.sleighhome=$sleigh; aaa; $c" $Sample 2>$null
    $o | ForEach-Object { $_ -replace "$([char]27)\[[0-9;]*[mK]", '' }
}
if ($OpenGui) { Start-Process (Join-Path $cut 'cutter.exe') -ArgumentList "`"$Sample`"" }
