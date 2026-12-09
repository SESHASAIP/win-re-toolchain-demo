<#
.SYNOPSIS
  Stage 3 (Windows): PE structure. Text dump with pefile (scripts\common\pe_dump.py); PE-bear is the GUI view.
#>
[CmdletBinding()] param([switch]$OpenGui)
. "$PSScriptRoot\_common.ps1"
Write-Stage 'STAGE 3 - PE-bear (GUI) + pe_dump.py (text)'
$py = Find-Python; if (-not $py) { throw 'python not found (setup.ps1 -Only python,pefile)' }
Invoke-Native $py @((Join-Path $RepoRoot 'scripts\common\pe_dump.py'), $Sample)
$pb = Find-Tool -Candidates @((Join-Path $ToolsDir 'pebear\PE-bear.exe'))
if ($pb) {
    Write-Host "`nPE-bear GUI: $pb  (Imports tab shows WS2_32 / ADVAPI32 / SHELL32 as above)"
    if ($OpenGui) { Start-Process $pb -ArgumentList "`"$Sample`"" }
} else { Write-Note 'PE-bear not installed (setup.ps1 without -SkipGui)' }
