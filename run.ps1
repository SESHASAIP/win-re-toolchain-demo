# Windows wrapper: .\run.ps1 [run.py options], e.g. .\run.ps1 --setup --skip-gui --stage all
# Finds a real Python (not the Microsoft Store alias); install one with scripts\windows\setup.ps1 -Only python.
. "$PSScriptRoot\scripts\windows\_common.ps1"
$py = Find-Python
if (-not $py) { Write-Error 'Python 3 not found. Run: powershell -ExecutionPolicy Bypass -File scripts\windows\setup.ps1 -Only python,pefile'; exit 1 }
& $py (Join-Path $PSScriptRoot 'run.py') @args
exit $LASTEXITCODE
