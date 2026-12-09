<#
.SYNOPSIS
  Stage 1 (Windows): run licensecheck.exe inside a Sandboxie Plus box and list what it wrote there.
.DESCRIPTION
  REAL mode (Sandboxie Plus installed, SbieSvc running):
    1. SbieIni.exe set <Box> Enabled y ; Start.exe /reload ; Start.exe /box:<Box> delete_sandbox_silent
    2. Start.exe /box:<Box> /wait /silent licensecheck.exe 2ABC-1234-0F0F-91B6 60   (listener on 127.0.0.1:8089)
    3. Start.exe /box:<Box> /terminate, then list every file under the box's FileRootPath and
       load the box's RegHive with `reg load` (needs an elevated shell) to show the registry it wrote.
    4. Check the host's real HKCU / %APPDATA% stayed clean (proof of isolation).
  SUBSTITUTE mode (Sandboxie missing, its service not running, or -ForceSnapshot): a before/after snapshot
  diff of %APPDATA% files and `reg export HKCU\Software`, with the exe run directly. This is NOT isolated:
  the side effects are removed again afterwards. The output is labelled SUBSTITUTE.
#>
[CmdletBinding()]
param([string]$Box = 'LicenseCheckDemo', [switch]$ForceSnapshot)
. "$PSScriptRoot\_common.ps1"
$scratch = Join-Path $OutDir 'scratch\stage1'; New-Item -ItemType Directory -Force $scratch | Out-Null
$sbieDir = Join-Path $env:ProgramFiles 'Sandboxie-Plus'
$start = Join-Path $sbieDir 'Start.exe'; $ini = Join-Path $sbieDir 'SbieIni.exe'
$svc = Get-Service -Name SbieSvc -ErrorAction SilentlyContinue
$real = (-not $ForceSnapshot) -and (Test-Path $start) -and $svc -and $svc.Status -eq 'Running'

Write-Stage 'STAGE 1 - Sandboxie Plus'
Write-Host "Target: samples\native\licensecheck.exe $($SampleArgs -join ' ')"
Remove-DemoSideEffects

if ($real) {
    Write-Host "Mode: REAL Sandboxie Plus ($start), box '$Box'"
    & $ini set $Box Enabled y | Out-Null
    & $start /reload | Out-Null
    & $start "/box:$Box" delete_sandbox_silent | Out-Null
    $lis = Start-ActivationListener
    $p = Start-Process -FilePath $start -ArgumentList (@("/box:$Box", '/wait', '/silent', "`"$Sample`"") + $SampleArgs) -PassThru -Wait -NoNewWindow
    Write-Host "Start.exe exit code: $($p.ExitCode)"
    & $start "/box:$Box" /terminate | Out-Null
    Start-Sleep -Seconds 1
    $net = Receive-Activation $lis
    $root = (& $ini queryex $Box FileRootPath | Select-Object -First 1)
    if (-not $root) { $root = Join-Path $env:SystemDrive "Sandbox\$env:USERNAME\$Box" }
    $root = $root -replace '^\\\?\?\\', ''
    Write-Host "Box root: $root"
    Write-Host '--- files written inside the box'
    Get-ChildItem -Path $root -Recurse -File -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike 'RegHive*' } |
        ForEach-Object { '  {0}  ({1} bytes)' -f $_.FullName.Substring($root.Length), $_.Length; if ($_.Name -eq 'config.ini') { Get-Content $_.FullName | ForEach-Object { "      $_" } } }
    Write-Host '--- registry written inside the box (box RegHive)'
    $hive = Join-Path $root 'RegHive'
    $mount = "HKU\SbieDemo_$Box"
    $ErrorActionPreference = 'Continue'   # reg.exe stderr is redirected below; don't let PS 5.1 turn it into a terminating error
    & reg load $mount $hive 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) {
        & reg query $mount /s /f LicenseCheckDemo /k 2>$null | Where-Object { $_ -match 'LicenseCheckDemo' } | ForEach-Object {
            "  $_"; & reg query $_ 2>$null | Where-Object { $_ -match 'REG_' } | ForEach-Object { "      $($_.Trim())" } }
        [gc]::Collect(); & reg unload $mount | Out-Null
    } else {
        Write-Note "reg load of $hive failed (needs an elevated shell); open the box in Sandboxie Plus > Explore Contents / registry view instead."
    }
    Write-Host '--- TCP'; Write-Host "  $net"
    Write-Host '--- host check (should be untouched by the sandboxed run)'
    "  HKCU\Software\LicenseCheckDemo on host : " + [bool](Test-Path 'HKCU:\Software\LicenseCheckDemo')
    "  %APPDATA%\LicenseCheck on host         : " + [bool](Test-Path (Join-Path $env:APPDATA 'LicenseCheck'))
    Write-Note 'Sandboxie redirects files and registry, but not loopback TCP by default, so the listener still sees the payload.'
    exit 0
}

Write-Host 'Mode: SUBSTITUTE - before/after snapshot diff (Sandboxie Plus not installed or SbieSvc not running). NOT isolated.'
function Snap([string]$tag) {
    Get-ChildItem -Path $env:APPDATA -Recurse -File -Force -ErrorAction SilentlyContinue |
        ForEach-Object { '{0}|{1}|{2}' -f $_.FullName, $_.Length, $_.LastWriteTimeUtc.Ticks } | Set-Content (Join-Path $scratch "$tag.files")
    & reg export 'HKCU\Software' (Join-Path $scratch "$tag.hkcu.reg") /y | Out-Null
}
Snap 'before'
$lis = Start-ActivationListener
$o = & $Sample @SampleArgs; $rc = $LASTEXITCODE
$o | ForEach-Object { "  $_" }; Write-Host "  exit code $rc"
$net = Receive-Activation $lis
Snap 'after'
Write-Host '--- files added/changed under %APPDATA%'
Compare-Object (Get-Content (Join-Path $scratch 'before.files')) (Get-Content (Join-Path $scratch 'after.files')) |
    Where-Object SideIndicator -eq '=>' | ForEach-Object { '  > ' + ($_.InputObject -split '\|')[0] } |
    Where-Object { $_ -notmatch '\\Microsoft\\|\\Mozilla\\|\\Code\\' }
$cfg = Join-Path $env:APPDATA 'LicenseCheck\config.ini'
if (Test-Path $cfg) { Get-Content $cfg | ForEach-Object { "      $_" } }
Write-Host '--- HKCU\Software lines added'
Compare-Object (Get-Content (Join-Path $scratch 'before.hkcu.reg')) (Get-Content (Join-Path $scratch 'after.hkcu.reg')) |
    Where-Object SideIndicator -eq '=>' | ForEach-Object { '  > ' + $_.InputObject } | Select-Object -First 20
Write-Host '--- TCP'; Write-Host "  $net"
Remove-DemoSideEffects
Write-Host '(side effects removed again: HKCU\Software\LicenseCheckDemo, %APPDATA%\LicenseCheck)'
