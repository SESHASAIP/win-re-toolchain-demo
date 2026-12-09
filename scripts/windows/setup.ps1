<#
.SYNOPSIS
  Windows mode: install every toolchain the demo uses. Idempotent: anything already present is skipped.

.DESCRIPTION
  winget is used where a winget package exists and the tool is a normal system install
  (C compiler, .NET 10 SDK, JDK 25, Node 24, Python, Sandboxie Plus, System Informer, Process Monitor).
  Tools that the stage scripts call by a fixed repo-relative path are unpacked from their official
  GitHub release zips into tools\ (gitignored): Ghidra 12.2, Cutter 2.5.0 (bundles rizin + rz-ghidra),
  x64dbg snapshot (headless.exe), PE-bear 0.7.2. If winget is missing (or -NoWinget), the zip / script
  fallback listed for each item is used instead, also into tools\.

  Package IDs and asset names were checked against microsoft/winget-pkgs and the GitHub releases API
  on 2026-12-09.

.PARAMETER SkipGui
  Skip GUI-only tools: PE-bear, System Informer, Sandboxie Plus, Process Monitor.
  (Cutter and x64dbg are still installed: their zips provide the scripted rizin and headless.exe.)

.PARAMETER NoWinget
  Never call winget; use the portable zip / install-script fallbacks into tools\ only (no admin needed,
  except Sandboxie, which is skipped without winget because it needs its kernel driver installed).

.PARAMETER Only
  Install just the named items, e.g. -Only dotnet,ilspycmd,gcc
#>
[CmdletBinding()]
param([switch]$SkipGui, [switch]$NoWinget, [string[]]$Only)
. "$PSScriptRoot\_common.ps1"
New-Item -ItemType Directory -Force -Path $ToolsDir | Out-Null
$dl = Join-Path $ToolsDir '_downloads'; New-Item -ItemType Directory -Force -Path $dl | Out-Null
$haveWinget = (-not $NoWinget) -and [bool](Get-Command winget -ErrorAction SilentlyContinue)
$results = [ordered]@{}

function Want([string]$name) { return (-not $Only) -or ($Only -contains $name) }

function Get-File([string]$Url, [string]$Name) {
    $dest = Join-Path $dl $Name
    if (-not (Test-Path $dest)) {
        Write-Host "  downloading $Url"
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $Url -OutFile "$dest.part" -UseBasicParsing
        Move-Item "$dest.part" $dest -Force
    }
    return $dest
}

# Unzip into tools\<Target>; when the zip has a single top-level folder, its contents become <Target>.
function Expand-To([string]$Zip, [string]$Target) {
    $dest = Join-Path $ToolsDir $Target
    $tmp = Join-Path $ToolsDir "_x_$Target"
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive -Path $Zip -DestinationPath $tmp -Force
    $kids = @(Get-ChildItem $tmp)
    $src = if ($kids.Count -eq 1 -and $kids[0].PSIsContainer) { $kids[0].FullName } else { $tmp }
    Remove-Item $dest -Recurse -Force -ErrorAction SilentlyContinue
    Move-Item $src $dest
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

function Install-Winget([string]$Id, [string]$Version) {
    if (-not $haveWinget) { return $false }
    $a = @('install', '--id', $Id, '-e', '--silent', '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity')
    if ($Version) { $a += @('--version', $Version) }
    Write-Host "  winget $($a -join ' ')"
    Invoke-Native winget $a -AllowFail | Out-Host
    # 0 = installed, -1978335189 (0x8A15002B) = already installed / no applicable upgrade
    return ($LASTEXITCODE -eq 0 -or $LASTEXITCODE -eq -1978335189)
}

function Update-SessionPath {
    $m = [Environment]::GetEnvironmentVariable('Path', 'Machine'); $u = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = ($m, $u, $env:Path -join ';')
}

function Step([string]$Name, [scriptblock]$Present, [scriptblock]$Install) {
    if (-not (Want $Name)) { return }
    Write-Stage $Name
    $p = & $Present
    if ($p) { Write-Host "  present: $p"; $results[$Name] = "present ($p)"; return }
    try {
        & $Install; Update-SessionPath
        $p = & $Present
        $results[$Name] = if ($p) { "installed ($p)" } else { 'INSTALL RAN BUT NOT FOUND - open a new shell or check the log above' }
    } catch {
        $results[$Name] = "FAILED: $($_.Exception.Message)"
        Write-Warning $results[$Name]
    }
}

# ---------------------------------------------------------------- C compiler (mingw-w64 gcc)
Step 'gcc' { Find-Gcc } {
    if (-not (Install-Winget 'BrechtSanders.WinLibs.POSIX.UCRT')) {
        # official WinLibs release zip (GCC 16.2.0 + mingw-w64 14.0.0, UCRT)
        $z = Get-File 'https://github.com/brechtsanders/winlibs_mingw/releases/download/16.2.0posix-23.1.3-14.0.0-ucrt-r3/winlibs-x86_64-posix-seh-gcc-16.2.0-mingw-w64ucrt-14.0.0-r3.zip' 'winlibs-gcc16.zip'
        Expand-To $z 'mingw64'
    }
}

# ---------------------------------------------------------------- .NET 10 SDK (ILSpy's exported project needs LangVersion 14)
Step 'dotnet' {
    $ErrorActionPreference = 'Continue'   # probes: PS 5.1 turns redirected native stderr into errors under 'Stop'
    $d = Find-Dotnet
    if ($d -and ((& $d --list-sdks 2>$null) -match '^10\.')) { $d } else { $null }
} {
    if (-not (Install-Winget 'Microsoft.DotNet.SDK.10')) {
        $s = Get-File 'https://dot.net/v1/dotnet-install.ps1' 'dotnet-install.ps1'
        & $s -Channel 10.0 -InstallDir (Join-Path $ToolsDir 'dotnet')
    }
    # the .NET 8 sample targets net8.0: the runtime is needed to run it (the SDK alone does not include it)
}
Step 'dotnet8-runtime' {
    $ErrorActionPreference = 'Continue'
    $d = Find-Dotnet
    if ($d -and ((& $d --list-runtimes 2>$null) -match 'Microsoft\.NETCore\.App 8\.')) { 'Microsoft.NETCore.App 8.x' } else { $null }
} {
    if (-not (Install-Winget 'Microsoft.DotNet.Runtime.8')) {
        $s = Get-File 'https://dot.net/v1/dotnet-install.ps1' 'dotnet-install.ps1'
        & $s -Channel 8.0 -Runtime dotnet -InstallDir (Join-Path $ToolsDir 'dotnet')
    }
}

# ---------------------------------------------------------------- ILSpy CLI (repo-local tool path)
Step 'ilspycmd' { Find-Tool -Candidates @((Join-Path $ToolsDir 'ilspycmd\ilspycmd.exe')) -Commands @('ilspycmd') } {
    $d = Find-Dotnet; if (-not $d) { throw 'dotnet not found' }
    Invoke-Native $d @('tool', 'install', 'ilspycmd', '--version', '11.2.0.10050', '--tool-path', (Join-Path $ToolsDir 'ilspycmd'))
}

# ---------------------------------------------------------------- Python + pefile (difftests, pe_dump.py)
Step 'python' { Find-Python } {
    if (-not (Install-Winget 'Python.Python.3.12')) { throw 'install Python 3.10+ from python.org (winget unavailable)' }
}
Step 'pefile' {
    $ErrorActionPreference = 'Continue'
    $py = Find-Python; if ($py) { & $py -c "import pefile; print('pefile', pefile.__version__)" 2>$null } else { $null }
} {
    $py = Find-Python; if (-not $py) { throw 'python not found' }
    Invoke-Native $py @('-m', 'pip', 'install', '--user', '--quiet', 'pefile')
}

# ---------------------------------------------------------------- JDK 25 (REA 7 rejects JDK 21), Node 24, Ghidra 12.2, REA
Step 'jdk25' {
    Find-Tool -Candidates @((Join-Path $ToolsDir 'jdk25\bin\java.exe'), 'C:\Program Files\Eclipse Adoptium\jdk-25*\bin\java.exe')
} {
    if (-not (Install-Winget 'EclipseAdoptium.Temurin.25.JDK')) {
        $z = Get-File 'https://github.com/adoptium/temurin25-binaries/releases/download/jdk-25.0.5.1%2B2/OpenJDK25U-jdk_x64_windows_hotspot_25.0.5.1_2.zip' 'jdk25.zip'
        Expand-To $z 'jdk25'
    }
}
Step 'node24' {
    $n = Find-Tool -Candidates @((Join-Path $ToolsDir 'node\node.exe')) -Commands @('node')
    if ($n -and ((& $n --version) -match '^v2[4-9]\.')) { $n } else { $null }
} {
    if (-not (Install-Winget 'OpenJS.NodeJS.24')) {
        $idx = Invoke-RestMethod 'https://nodejs.org/dist/index.json' -UseBasicParsing
        $v = ($idx | Where-Object { $_.version -like 'v24.*' } | Select-Object -First 1).version
        $z = Get-File "https://nodejs.org/dist/$v/node-$v-win-x64.zip" "node-$v-win-x64.zip"
        Expand-To $z 'node'
    }
}
Step 'ghidra' { Find-Tool -Candidates @((Join-Path $ToolsDir 'ghidra\ghidra_12.2_PUBLIC\ghidraRun.bat')) } {
    $z = Get-File 'https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.2_build/ghidra_12.2_PUBLIC_20261016.zip' 'ghidra_12.2.zip'
    New-Item -ItemType Directory -Force (Join-Path $ToolsDir 'ghidra') | Out-Null
    Expand-Archive -Path $z -DestinationPath (Join-Path $ToolsDir 'ghidra') -Force   # -> tools\ghidra\ghidra_12.2_PUBLIC
}
Step 'rea' { Find-Tool -Candidates @((Join-Path $RepoRoot 'rea-run\node_modules\rea-agents\scripts\rea.mjs')) } {
    $npm = Find-Tool -Candidates @((Join-Path $ToolsDir 'node\npm.cmd')) -Commands @('npm.cmd', 'npm')
    if (-not $npm) { throw 'npm not found (node24 step)' }
    Push-Location (Join-Path $RepoRoot 'rea-run')
    try { Invoke-Native $npm @('ci', '--no-audit', '--no-fund') } finally { Pop-Location }   # rea-agents 7.0.0 from package-lock.json
}

# ---------------------------------------------------------------- Cutter (rizin + rz-ghidra) and x64dbg: needed for scripted stages 5/6
Step 'cutter' { Find-Tool -Candidates @((Join-Path $ToolsDir 'cutter\rizin.exe')) } {
    $z = Get-File 'https://github.com/rizinorg/cutter/releases/download/v2.5.0/Cutter-v2.5.0-Windows-x86_64.zip' 'Cutter-v2.5.0-Windows-x86_64.zip'
    Expand-To $z 'cutter'
}
Step 'x64dbg' { Find-Tool -Candidates @((Join-Path $ToolsDir 'x64dbg\release\x64\headless.exe')) } {
    $z = Get-File 'https://github.com/x64dbg/x64dbg/releases/download/2026.05.27/snapshot_2026-05-27_12-11.zip' 'x64dbg_snapshot_2026-05-27.zip'
    Expand-To $z 'x64dbg'
}

# ---------------------------------------------------------------- GUI-only tools
if (-not $SkipGui) {
    Step 'pebear' { Find-Tool -Candidates @((Join-Path $ToolsDir 'pebear\PE-bear.exe')) } {
        $z = Get-File 'https://github.com/hasherezade/pe-bear/releases/download/v0.7.2/PE-bear_0.7.2_qt6_x64_win_vs22.zip' 'PE-bear_0.7.2_qt6_x64_win_vs22.zip'
        Expand-To $z 'pebear'
    }
    Step 'systeminformer' {
        Find-Tool -Candidates @('C:\Program Files\SystemInformer\SystemInformer.exe', (Join-Path $ToolsDir 'si\amd64\SystemInformer.exe'), (Join-Path $ToolsDir 'si\SystemInformer.exe'))
    } {
        if (-not (Install-Winget 'WinsiderSS.SystemInformer')) {
            $z = Get-File 'https://github.com/winsiderss/si-builds/releases/download/4.0.26343.209/systeminformer-build-win64-bin.zip' 'systeminformer-build-win64-bin.zip'
            Expand-To $z 'si'
        }
    }
    Step 'procmon' {
        Find-Tool -Candidates @((Join-Path (Get-WingetPackagesDir) 'Microsoft.Sysinternals.ProcessMonitor*\Procmon64.exe'), (Join-Path $ToolsDir 'procmon\Procmon64.exe')) -Commands @('Procmon64', 'Procmon')
    } {
        if (-not (Install-Winget 'Microsoft.Sysinternals.ProcessMonitor')) {
            $z = Get-File 'https://download.sysinternals.com/files/ProcessMonitor.zip' 'ProcessMonitor.zip'
            Expand-To $z 'procmon'
        }
    }
    Step 'sandboxie' { Find-Tool -Candidates @("$env:ProgramFiles\Sandboxie-Plus\Start.exe") } {
        # Installs a kernel driver + service: needs an elevated shell and is not possible on hosted CI runners.
        if (-not $haveWinget) { throw 'Sandboxie Plus needs winget (or run Sandboxie-Plus-x64-v1.19.1.exe from its GitHub release as admin)' }
        if (-not (Install-Winget 'Sandboxie.Plus')) { throw 'winget install Sandboxie.Plus failed (run from an elevated shell)' }
    }
} else {
    Write-Note '-SkipGui: PE-bear, System Informer, Process Monitor and Sandboxie Plus were not installed.'
}

Write-Stage 'summary'
$results.GetEnumerator() | ForEach-Object { '{0,-16} {1}' -f $_.Key, $_.Value }
if (@($results.Values) -match '^FAILED') { exit 1 }
