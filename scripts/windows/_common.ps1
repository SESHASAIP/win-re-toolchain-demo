# Shared helpers for the Windows-mode scripts. Dot-source it:  . "$PSScriptRoot\_common.ps1"
# Works on Windows PowerShell 5.1 and PowerShell 7+. All paths are repo-relative.
Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest is ~10x faster without the progress bar on 5.1

$script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:ToolsDir = if ($env:WIN_RE_TOOLS) { $env:WIN_RE_TOOLS } else { Join-Path $RepoRoot 'tools' }
$script:OutDir   = Join-Path $RepoRoot 'outputs\windows'
$script:Sample   = Join-Path $RepoRoot 'samples\native\licensecheck.exe'
$script:SampleNet = Join-Path $RepoRoot 'samples\dotnet\bin\LicenseCheckNet.dll'
$script:SampleArgs = @('2ABC-1234-0F0F-91B6', '60')
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Write-Stage([string]$Text) { Write-Host ''; Write-Host "==== $Text" -ForegroundColor Cyan }
function Write-Note([string]$Text)  { Write-Host "  NOTE: $Text" -ForegroundColor Yellow }

# First existing path from a list of candidates (wildcards allowed), else the first command on PATH.
function Find-Tool {
    param([string[]]$Candidates = @(), [string[]]$Commands = @())
    foreach ($c in $Candidates) {
        if (-not $c) { continue }
        $hit = Get-Item -Path $c -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($hit) { return $hit.FullName }
    }
    foreach ($c in $Commands) {
        $cmd = Get-Command $c -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
    }
    return $null
}

function Get-WingetPackagesDir { Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages' }

function Find-Python {
    $p = Find-Tool -Commands @('python', 'python3', 'py')
    if ($p -and $p -like '*WindowsApps*') {   # the Store alias stub prints an ad instead of running
        $real = Get-Command python -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike '*WindowsApps*' } | Select-Object -First 1
        if ($real) { $p = $real.Source } else { $p = $null }
    }
    return $p
}

function Find-Gcc {
    Find-Tool -Candidates @(
        (Join-Path $ToolsDir 'mingw64\bin\gcc.exe'),
        (Join-Path (Get-WingetPackagesDir) 'BrechtSanders.WinLibs.POSIX.UCRT*\mingw64\bin\gcc.exe'),
        'C:\mingw64\bin\gcc.exe', 'C:\msys64\ucrt64\bin\gcc.exe', 'C:\msys64\mingw64\bin\gcc.exe',
        'C:\ProgramData\mingw64\mingw64\bin\gcc.exe'
    ) -Commands @('x86_64-w64-mingw32-gcc', 'gcc')
}

function Find-Dotnet {
    $c = @((Join-Path $ToolsDir 'dotnet\dotnet.exe'))
    if ($env:DOTNET_ROOT) { $c = @((Join-Path $env:DOTNET_ROOT 'dotnet.exe')) + $c }
    Find-Tool -Candidates $c -Commands @('dotnet')
}

# Runs a native command, streams its output, and throws on a non-zero exit code unless -AllowFail.
function Invoke-Native {
    param([Parameter(Mandatory)][string]$FilePath, [string[]]$ArgumentList = @(), [switch]$AllowFail)
    # Windows PowerShell 5.1 turns a native command's stderr into a terminating NativeCommandError under
    # 'Stop' when the host's streams are redirected (run.py, CI). Judge success by the exit code instead.
    $ErrorActionPreference = 'Continue'
    & $FilePath @ArgumentList
    $rc = $LASTEXITCODE
    if (-not $AllowFail -and $rc -ne 0) { throw "$FilePath exited with $rc" }
    return
}

# TCP listener for the "report activation" side effect on 127.0.0.1:8089. Once Listen() is called the
# kernel completes the handshake and buffers the payload, so the exe can run synchronously in between:
#   $l = Start-ActivationListener ; & $Sample ... ; Receive-Activation $l
function Start-ActivationListener([int]$Port = 8089) {
    $l = New-Object System.Net.Sockets.TcpListener ([System.Net.IPAddress]::Loopback), $Port
    $l.Start(); return $l
}
function Receive-Activation($Listener, [int]$TimeoutMs = 3000) {
    try {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while (-not $Listener.Pending() -and $sw.ElapsedMilliseconds -lt $TimeoutMs) { Start-Sleep -Milliseconds 50 }
        if (-not $Listener.Pending()) { return 'no connection' }
        $c = $Listener.AcceptTcpClient(); $s = $c.GetStream(); $s.ReadTimeout = 3000
        $buf = New-Object byte[] 200; $n = $s.Read($buf, 0, 200); $ep = $c.Client.RemoteEndPoint; $c.Close()
        return "connection from $ep -> '" + [Text.Encoding]::ASCII.GetString($buf, 0, $n).Replace("`n", '\n') + "'"
    } finally { $Listener.Stop() }
}

function Remove-DemoSideEffects {
    Remove-Item -Path 'HKCU:\Software\LicenseCheckDemo' -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -Path (Join-Path $env:APPDATA 'LicenseCheck') -Recurse -Force -ErrorAction SilentlyContinue
}
