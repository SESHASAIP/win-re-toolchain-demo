<#
.SYNOPSIS
  Stage 4 (Windows): ILSpy CLI decompile of the .NET sample (single file + full project),
  then build the decompiled project to prove it compiles unedited.
#>
[CmdletBinding()] param()
. "$PSScriptRoot\_common.ps1"
Write-Stage 'STAGE 4 - ILSpy (ilspycmd)'
$ilspy = Find-Tool -Candidates @((Join-Path $ToolsDir 'ilspycmd\ilspycmd.exe'), (Join-Path $env:USERPROFILE '.dotnet\tools\ilspycmd.exe')) -Commands @('ilspycmd')
if (-not $ilspy) { throw 'ilspycmd not found (setup.ps1 -Only dotnet,ilspycmd)' }
$dn = Find-Dotnet
if ($dn) { $env:DOTNET_ROOT = Split-Path $dn; $env:Path = "$(Split-Path $dn);$env:Path" }
Invoke-Native $ilspy @($SampleNet)
$proj = Join-Path $OutDir '04_ilspy\project'
Remove-Item $proj -Recurse -Force -ErrorAction SilentlyContinue
Invoke-Native $ilspy @('-p', '-o', $proj, $SampleNet) | Out-Null
Write-Host "`nproject written to $proj"
Get-ChildItem $proj -Recurse -File | ForEach-Object { '  ' + $_.FullName.Substring($proj.Length + 1) }
if ($dn) {
    Write-Host "`n--- dotnet build of the decompiled project (no edits)"
    Invoke-Native $dn @('build', '-c', 'Release', $proj, '-o', (Join-Path $OutDir 'scratch\ilspy_build'), '-nologo', '-v', 'q')
    Write-Host 'ILSPY_PROJECT_BUILD_OK'
}
