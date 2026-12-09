<#
.SYNOPSIS
  Stage 2 (Windows): the evidence System Informer shows in its GUI, captured from a script.
.DESCRIPTION
  System Informer is a GUI (open it, find licensecheck.exe, see Modules / Handles / Network tabs).
  For a scripted, repeatable record this captures the same views with built-in PowerShell:
    - loaded modules (Get-Process .Modules) while the process is held at a point where all DLLs are loaded
    - its TCP connection to 127.0.0.1:8089 (Get-NetTCPConnection, netstat fallback)
    - its file + registry writes, from Process Monitor if Procmon64.exe is available (optional)
  To keep the short-lived process alive long enough to inspect, the listener accepts the connection and
  holds it open for a few seconds before reading, so the exe sits in connect/send.
#>
[CmdletBinding()]
param([int]$HoldSec = 4)
. "$PSScriptRoot\_common.ps1"
$scratch = Join-Path $OutDir 'scratch\stage2'; New-Item -ItemType Directory -Force $scratch | Out-Null
Write-Stage 'STAGE 2 - System Informer (GUI) / scripted process evidence'
$si = Find-Tool -Candidates @('C:\Program Files\SystemInformer\SystemInformer.exe', (Join-Path $ToolsDir 'si\amd64\SystemInformer.exe'), (Join-Path $ToolsDir 'si\SystemInformer.exe'))
Write-Host ("System Informer GUI: " + $(if ($si) { $si } else { 'not installed (setup.ps1 without -SkipGui)' }))
$procmon = Find-Tool -Candidates @((Join-Path (Get-WingetPackagesDir) 'Microsoft.Sysinternals.ProcessMonitor*\Procmon64.exe'), (Join-Path $ToolsDir 'procmon\Procmon64.exe')) -Commands @('Procmon64')
Remove-DemoSideEffects

$pml = Join-Path $scratch 'licensecheck.pml'
if ($procmon) {
    Write-Host "Process Monitor: $procmon (capturing to $pml)"
    Start-Process $procmon -ArgumentList '/AcceptEula', '/Quiet', '/Minimized', '/BackingFile', "`"$pml`"" | Out-Null
    Start-Sleep -Seconds 3
}

# listener that accepts, then holds the connection open so the process stays alive for inspection
$l = Start-ActivationListener
$p = Start-Process -FilePath $Sample -ArgumentList $SampleArgs -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $scratch 'stdout.txt')
$t = $l.AcceptTcpClientAsync(); $null = $t.Wait(15000)
Start-Sleep -Milliseconds 300
Write-Host "--- process: licensecheck.exe pid $($p.Id)"
try {
    $gp = Get-Process -Id $p.Id
    Write-Host '--- loaded modules (System Informer: Modules tab)'
    $gp.Modules | Sort-Object ModuleName | ForEach-Object { '  {0,-22} {1}' -f $_.ModuleName, $_.FileName }
    Write-Host "--- handle count (System Informer: Handles tab): $($gp.HandleCount)"
} catch { Write-Note "process already exited: $($_.Exception.Message)" }
Write-Host '--- network (System Informer: Network tab)'
$conn = Get-NetTCPConnection -OwningProcess $p.Id -ErrorAction SilentlyContinue
if ($conn) { $conn | ForEach-Object { '  {0}:{1} -> {2}:{3}  {4}' -f $_.LocalAddress, $_.LocalPort, $_.RemoteAddress, $_.RemotePort, $_.State } }
else { & netstat -ano | Select-String ":8089" | ForEach-Object { "  $($_.Line.Trim())" } }
Start-Sleep -Seconds $HoldSec
if ($t.IsCompleted) {
    $c = $t.Result; $s = $c.GetStream(); $buf = New-Object byte[] 200; $n = $s.Read($buf, 0, 200); $c.Close()
    Write-Host ("--- TCP payload: '" + [Text.Encoding]::ASCII.GetString($buf, 0, $n).Replace("`n", '\n') + "'")
}
$l.Stop(); $p.WaitForExit(10000) | Out-Null
Write-Host '--- stdout'; Get-Content (Join-Path $scratch 'stdout.txt') | ForEach-Object { "  $_" }
Write-Host '--- persistent side effects seen afterwards'
"  HKCU\Software\LicenseCheckDemo: " + ((Get-ItemProperty 'HKCU:\Software\LicenseCheckDemo' -ErrorAction SilentlyContinue | Select-Object Tier, Activated | Out-String).Trim())
"  config.ini: " + ((Get-Content (Join-Path $env:APPDATA 'LicenseCheck\config.ini') -ErrorAction SilentlyContinue) -join ' | ')

if ($procmon) {
    & $procmon /Terminate; Start-Sleep -Seconds 3
    $csv = Join-Path $scratch 'licensecheck.csv'
    Start-Process $procmon -ArgumentList '/AcceptEula', '/Quiet', '/OpenLog', "`"$pml`"", '/SaveAs', "`"$csv`"" -Wait
    if (Test-Path $csv) {
        Write-Host '--- Process Monitor: file / registry / network writes by licensecheck.exe'
        Import-Csv $csv | Where-Object { $_.'Process Name' -eq 'licensecheck.exe' -and $_.Operation -match 'CreateFile|WriteFile|RegCreateKey|RegSetValue|TCP (Connect|Send)' } |
            ForEach-Object { '  {0,-14} {1}  {2}' -f $_.Operation, $_.Path, $_.Result } | Select-Object -First 40
    }
} else {
    Write-Note 'Process Monitor not found: file/registry call order not captured (install with setup.ps1, item procmon).'
}
Remove-DemoSideEffects
