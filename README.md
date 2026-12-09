# Windows RE toolchain demo: Linux mode and native Windows mode

A demo of the 7-tool Windows reverse-engineering toolchain from [this X post](https://x.com/0xk7ro/status/2127487805043736883), run end to end against two small sample apps I wrote myself:

- a **stripped native x64 `.exe`** (`samples/native/licensecheck.exe`, mingw-w64)
- a **.NET 8 assembly** (`samples/dotnet/bin/LicenseCheckNet.dll`)

Both implement the same license-key check and tiered seat discount, plus three side effects (a config file, a registry key, a TCP message to localhost). Because I have the source, every tool's findings can be checked against the truth.

It runs in two modes, picked automatically by `run.py`:

- **Linux mode** (the original run, Debian 13): Windows binaries run under Wine; Sandboxie and System Informer are substituted.
- **Windows mode** (new): every tool runs natively on Windows 10/11, driven by PowerShell scripts (Windows PowerShell 5.1 or PowerShell 7).

**Full results of the original Linux run, stage by stage: [RESULTS.md](RESULTS.md)**

## Quickstart

One entry point for both modes: `run.py` (`--mode auto|linux|windows`, auto = the OS you are on), with thin wrappers `run.sh` and `run.ps1`.

```text
python run.py --list                     # stages and what each mode runs for them
python run.py                            # default: build, pe, difftest-dotnet, difftest-native
python run.py --stage all                # every stage
python run.py --stage 4,5,difftest       # by number or name; 'difftest' = R1 + R2
python run.py --stage difftest --built   # difftests on the binaries just built from source
```

Each stage's console output is also saved to `outputs/<mode>-run/` (gitignored).

### Linux mode quickstart (Debian/Ubuntu)

```bash
sudo dpkg --add-architecture i386 && sudo apt-get update
sudo apt-get install -y wine wine64 gcc-mingw-w64-x86-64 python3 python3-pefile git
# .NET 10 SDK (+ .NET 8 runtime) into tools/dotnet, or system-wide; see "Linux mode: tool details" below
./run.sh --stage build,difftest          # expect 56/56 twice
./run.sh --stage all                     # needs the GUI-tool downloads in tools/ (Cutter, x64dbg, Ghidra, JDK 25, REA)
```

### Windows mode quickstart (Windows 10/11 x64)

```powershell
# 1. toolchain into tools\ (gitignored) + winget installs; idempotent. -SkipGui skips PE-bear, System Informer,
#    Process Monitor and Sandboxie. Sandboxie Plus installs a kernel driver: run from an elevated shell.
powershell -ExecutionPolicy Bypass -File scripts\windows\setup.ps1            # or: -SkipGui, -NoWinget, -Only gcc,dotnet
# 2. run
.\run.ps1 --stage build,difftest                                               # expect 56/56 twice
.\run.ps1 --stage all
```

`run.ps1` needs Python 3.10+ (`setup.ps1 -Only python,pefile` installs it with winget). Without Python, every stage script can also be run directly, e.g. `powershell -ExecutionPolicy Bypass -File scripts\windows\stage6_x64dbg.ps1`.

The Windows difftests use the real `HKCU` and `%APPDATA%` of the current user (the sample asks the shell for the folder, so it cannot be redirected). A pre-existing `HKCU\Software\LicenseCheckDemo` key or `config.ini` is backed up and restored, the key is deleted between runs, and folders the test created are removed.

## Which tools are real in each mode

| # | Tool | Linux mode | Windows mode | Windows script |
|---|------|-----------|--------------|----------------|
| 1 | Sandboxie Plus | **Substituted**: throwaway Wine prefix, files + registry diffed before/after | **Real** when Sandboxie Plus is installed and `SbieSvc` runs: `Start.exe /box:LicenseCheckDemo /wait`, then the box folder and its `RegHive` (via `reg load`, elevated) are listed and the host is checked clean. **Fallback** (labelled SUBSTITUTE, not isolated): before/after diff of `%APPDATA%` and `reg export HKCU\Software` | `stage1_sandbox.ps1` |
| 2 | System Informer | **Substituted**: crashes under Wine; Wine API trace (`WINEDEBUG=+relay,...`) instead | **Real GUI** (installed by setup). Scripted evidence of the same views: loaded modules (`Get-Process`), handle count, TCP connection (`Get-NetTCPConnection`), plus Process Monitor file/registry/network events if installed | `stage2_process.ps1` |
| 3 | PE-bear | Real (Linux build, GUI) + `pe_dump.py` text | Real (Windows build, GUI) + `pe_dump.py` text | `stage3_pe.ps1` |
| 4 | ILSpy | Real `ilspycmd` | Real `ilspycmd` (repo-local tool path), and the decompiled project is built | `stage4_ilspy.ps1` |
| 5 | Cutter | Real AppImage GUI; text from its bundled rizin + rz-ghidra | Real Windows zip GUI; text from its bundled `rizin.exe` + rz-ghidra | `stage5_cutter.ps1` |
| 6 | x64dbg | Under Wine (GUI laggy; `headless.exe` scripted) | **Real, native**: `headless.exe` fed the commands in `x64dbg_checksum.txt` on stdin (log-only breakpoints); GUI steps documented in the script | `stage6_x64dbg.ps1` |
| 7 | REA 7.0.0 | Real CLI, Ghidra 12.2 headless, JDK 25 | Real CLI, Ghidra 12.2 headless, JDK 25. REA lists its Windows Ghidra host lane as controlled/experimental, so each command's exit code is reported | `stage7_rea.ps1` |
| R1 | .NET difftest | `dotnet` with a temp `HOME` per run | `dotnet` with real `%APPDATA%` (backed up / restored) | `difftest/run_dotnet_diff.py` |
| R2 | native difftest | both exes under Wine, registry via `wine reg` | both exes run directly, registry via `winreg`, config via `SHGetFolderPath(CSIDL_APPDATA)` | `difftest/run_native_diff.py` |

Both modes compare the same 56 inputs (`difftest/inputs.json`) and the same fields. On Windows, results go to `outputs/windows/`, so the committed Linux evidence in `outputs/` is not overwritten.

### Where the Windows toolchain comes from (`scripts/windows/setup.ps1`)

winget package IDs and release asset names were checked against `microsoft/winget-pkgs` and the GitHub releases API on 2026-12-09. Tools the stage scripts call by a fixed repo-relative path come from official release zips into `tools\`; system-wide tools use winget, with a zip/script fallback (`-NoWinget`).

| Item | winget ID | Fallback / source | Lands in |
|------|-----------|-------------------|----------|
| mingw-w64 gcc | `BrechtSanders.WinLibs.POSIX.UCRT` | WinLibs `winlibs-x86_64-posix-seh-gcc-16.2.0-mingw-w64ucrt-14.0.0-r3.zip` (an existing `C:\mingw64`, MSYS2 or PATH gcc is used if present) | winget / `tools\mingw64` |
| .NET 10 SDK + .NET 8 runtime | `Microsoft.DotNet.SDK.10`, `Microsoft.DotNet.Runtime.8` | `dotnet-install.ps1 -Channel 10.0` / `-Channel 8.0 -Runtime dotnet` | winget / `tools\dotnet` |
| ilspycmd 11.2 | (dotnet tool) | `dotnet tool install ilspycmd --tool-path tools\ilspycmd` | `tools\ilspycmd` |
| Python 3.12 + pefile | `Python.Python.3.12` | python.org | winget |
| Temurin JDK 25 | `EclipseAdoptium.Temurin.25.JDK` | `OpenJDK25U-jdk_x64_windows_hotspot_25.0.5.1_2.zip` | winget / `tools\jdk25` |
| Node 24 | `OpenJS.NodeJS.24` | nodejs.org `node-v24.x-win-x64.zip` | winget / `tools\node` |
| Ghidra 12.2 | - | `ghidra_12.2_PUBLIC_20261016.zip` | `tools\ghidra\ghidra_12.2_PUBLIC` |
| REA 7.0.0 | - | `npm ci` in `rea-run/` (`rea-agents` from `package-lock.json`) | `rea-run\node_modules` |
| Cutter 2.5.0 (+ rizin, rz-ghidra) | - | `Cutter-v2.5.0-Windows-x86_64.zip` | `tools\cutter` |
| x64dbg 2026.05.27 | (`x64dbg.x64dbg` exists; zip used for a fixed `headless.exe` path) | `snapshot_2026-05-27_12-11.zip` | `tools\x64dbg` |
| PE-bear 0.7.2 (GUI) | (`hasherezade.PE-bear` exists; zip used for a fixed path) | `PE-bear_0.7.2_qt6_x64_win_vs22.zip` | `tools\pebear` |
| System Informer (GUI) | `WinsiderSS.SystemInformer` | si-builds `systeminformer-build-win64-bin.zip` | winget / `tools\si` |
| Process Monitor (optional) | `Microsoft.Sysinternals.ProcessMonitor` | `ProcessMonitor.zip` | winget / `tools\procmon` |
| Sandboxie Plus 1.19.1 (GUI + driver) | `Sandboxie.Plus` | none (needs an elevated install) | Program Files |

### What has and has not been verified on Windows

- Verified (Linux box, 2026-12-09): the Windows code paths of both difftests, run with the **Windows** build of Python 3.12 under Wine 10 (so `os.name == "nt"`, `winreg`, `ctypes`/`SHGetFolderPathW`, direct exe launch): **56/56 native** and **56/56 .NET** (with the Windows .NET 8 runtime). The backup/restore of a pre-existing registry key and `config.ini` was checked too. The x64dbg stdin-feeding logic of `stage6_x64dbg.ps1` was run with PowerShell 7 against `headless.exe` and logged all five breakpoints. All `.ps1` files parse and pass PSScriptAnalyzer, including its PowerShell 5.1/7 syntax-compatibility rule.
- Not verified on real Windows yet: `setup.ps1` installs, Sandboxie's real mode (needs its driver; impossible on hosted CI), the System Informer / PE-bear / Cutter / x64dbg GUIs, Process Monitor export, and REA's Windows Ghidra host. The CI definition `ci/github-actions-ci.yml` runs the scripted parts on `windows-latest` and `ubuntu-latest` (GUI tools and the Sandboxie driver are skipped there with notes). It is **not active yet**: GitHub only accepts files under `.github/workflows/` from a token with the `workflow` scope, so it is staged under `ci/`. Enable it with `git mv ci/github-actions-ci.yml .github/workflows/ci.yml` and push from an account/token that has that scope.

## Linux mode: the 7 tools and how each ran (original run)

| # | Tool | How it ran on Linux | Output |
|---|------|---------------------|--------|
| 1 | Sandboxie Plus | **Substituted.** Needs a Windows kernel driver, so I used a throwaway Wine prefix and diffed files and registry before/after | `outputs/01_sandbox_substitute.txt`, `sandbox/` |
| 2 | System Informer | **Crashed under Wine**, substituted with a Wine API trace (`WINEDEBUG=+relay,+loaddll,+winsock,+reg`) | `outputs/02_systeminformer_substitute.txt` |
| 3 | PE-bear | Native Linux build (GUI) + python `pefile` / `rz-bin` for text | `outputs/03_pebear*.txt/png` |
| 4 | ILSpy (`ilspycmd`) | Native, .NET 10 SDK | `outputs/04_ilspy.txt`, `outputs/04_ilspy/project/` |
| 5 | Cutter | Native AppImage (GUI, Ghidra decompiler) + bundled rizin/rz-ghidra for text | `outputs/05_cutter_*.txt/png` |
| 6 | x64dbg | Ran under Wine (GUI and `headless.exe`) | `outputs/06_x64dbg*.txt/png` |
| 7 | REA 7.0.0 | Native CLI with headless Ghidra 12.2 + JDK 25 (no AI agent attached) | `outputs/07_rea.txt`, `outputs/07_rea/*.json` |

## Runnable rebuild results

| Target | Source of the rebuild | Build | Differential test |
|--------|----------------------|-------|-------------------|
| .NET `LicenseCheckNet.dll` | ILSpy's decompiled C# project, **unedited** | 0 errors, 0 warnings | **56/56** identical (stdout, exit code, exception type, `config.ini`) |
| Native `licensecheck.exe` (stripped) | Clean C written from `rebuild/native/SPEC.md`, which cites only tool evidence (Ghidra pseudo-C as-is fails with 18 errors) | OK with mingw-w64 | **56/56** identical on stdout, exit code, `config.ini` bytes, registry values and TCP payload |

Caveat: the same author wrote the samples and the native rebuild, so the native 56/56 is not a blind clean-room test. Real packed or obfuscated binaries are much harder.

## Layout

```
README.md              this file
RESULTS.md             detailed write-up of all 7 stages + runnable rebuilds
samples/
  native/              licensecheck.c, build.sh, licensecheck.exe (stripped), licensecheck_symbols.exe (for grading)
  dotnet/              C# source + built bin/ (LicenseCheckNet.dll and apphost)
rebuild/
  dotnet_from_ilspy/   ILSpy's C# project as exported, builds unmodified; out/ = built dll
  native/              SPEC.md, licensecheck_rebuild.c/.exe, raw_pseudoc/ (as-is pseudo-C + its 18 compile errors)
difftest/              gen_inputs.py, inputs.json (56 cases), run_dotnet_diff.py, run_native_diff.py
outputs/               text/JSON/PNG output of each stage; 07_rea/ = REA JSON per command; R1/R2 = differential-test results
rea-run/               env.sh, run_rea.sh, package.json (+lock) for rea-agents 7.0.0, saved Ghidra snapshot
sandbox/               Sandboxie-substitute evidence: before/after file lists and registry, filtered exe API calls, trace.log.gz
run.py, run.sh, run.ps1 single entry point (--mode auto|linux|windows, --stage ...)
scripts/
  common/pe_dump.py    PE text dump used by both modes
  linux/               build.sh, stage1_sandbox.sh, stage2_trace.sh, stage4_ilspy.sh, stage5.sh (+ rz.sh, rzw-*,
                       cutter_init.rz), stage6_x64dbg.sh (+ x64dbg_cmds.sh)
  windows/             setup.ps1, build.ps1, stage1_sandbox.ps1 ... stage7_rea.ps1, x64dbg_checksum.txt, _common.ps1
ci/github-actions-ci.yml  CI workflow (Linux-mode + Windows-mode jobs), staged; move to .github/workflows/ to enable
repos/                 the 7 tool source repos, vendored (see below)
tools/                 (not in git) installed toolchains: Ghidra, JDK, .NET SDK, Cutter, PE-bear, x64dbg, System Informer
localbuild/            (not in git) binaries built from source by the build stage; the committed ones stay the analysed targets
```

## Linux mode: tool details

`./run.sh --stage <n>` runs each step below; the manual commands are listed for reference.

Prerequisites (Debian/Ubuntu):

```bash
sudo apt-get install -y wine wine64 gcc-mingw-w64-x86-64 python3 python3-pefile git
# Wine 10.0 and mingw-w64 GCC 14 were used.
```

1. **Samples**
   ```bash
   scripts/linux/build.sh      # builds both samples and both rebuilds into localbuild/ (mingw-w64 + .NET SDK)
   # the original in-place builds: (cd samples/native && ./build.sh); dotnet build -c Release samples/dotnet/LicenseCheckNet -o samples/dotnet/bin
   ```
2. **.NET 10 SDK** (ILSpy's exported project uses `LangVersion 14.0`; the dll targets net8.0). Install into `tools/dotnet`, e.g. with Microsoft's `dotnet-install.sh --channel 10.0 --install-dir tools/dotnet`. The demo used SDK 10.0.405.
3. **ILSpy CLI**: `dotnet tool install -g ilspycmd` (11.2 used), then
   `ilspycmd -p -o outputs/04_ilspy/project samples/dotnet/bin/LicenseCheckNet.dll`.
4. **Cutter 2.5.0**: download the official AppImage into `tools/`, make it executable, extract it to `tools/cutter-root/` (`./Cutter.AppImage --appimage-extract && mv squashfs-root tools/cutter-root`). Then `scripts/linux/stage5.sh`.
5. **PE-bear 0.7.2**: official Linux release into `tools/pebear/`. Text dump: `python3 scripts/common/pe_dump.py samples/native/licensecheck.exe`.
6. **x64dbg 2026.05.27**: official Windows snapshot into `tools/x64dbg/`, run with Wine:
   `scripts/linux/stage6_x64dbg.sh` (= `scripts/linux/x64dbg_cmds.sh | WINEPREFIX=... wine tools/x64dbg/release/x64/headless.exe`).
7. **System Informer**: official bin zip into `tools/si/` (crashes under Wine; substitute trace described in RESULTS.md).
8. **REA 7.0.0 + Ghidra 12.2 + JDK 25**
   - Ghidra 12.2 PUBLIC release → `tools/ghidra/ghidra_12.2_PUBLIC`
   - Eclipse Temurin **JDK 25** (25.0.5 used) → `tools/jdk25`. REA 7.0.0 requires JDK 25+; JDK 21 is rejected.
   - Node 24 (24.22.1 used), then `cd rea-run && npm ci` to install `rea-agents@7.0.0`.
   - `rea-run/run_rea.sh` runs the 9 REA commands and writes `outputs/07_rea/`.
9. **Differential tests (runnable proof)**
   ```bash
   cd difftest
   python3 gen_inputs.py            # regenerates inputs.json (seeded)
   python3 run_dotnet_diff.py       # uses tools/dotnet, or dotnet on PATH / DOTNET_ROOT
   python3 run_native_diff.py       # needs Wine; creates difftest/prefix and copies the two exes into it
   # both accept --built (test localbuild/ binaries) and --mode auto|linux|windows
   ```

All scripts locate the repo root from their own location, so the clone can live anywhere. Recorded outputs in `outputs/` still contain the original absolute path `/workspace/win-re-demo/...` from the run; they are evidence and were left unchanged.

## Vendored third-party tools (`repos/`)

Shallow clones of the upstream repos, with their `.git` directories and `.gitmodules` files removed so this is **one flat repository**. Upstream submodule folders were never checked out (empty). Each tool keeps its own license files.

| Tool | Upstream | Upstream commit (shallow) | License file |
|------|----------|---------------------------|--------------|
| Sandboxie Plus | https://github.com/sandboxie-plus/Sandboxie | `f26b4fd` (2026-12-08) | `LICENSE.Classic` (GPL-3.0), `LICENSE.Plus` |
| System Informer | https://github.com/winsiderss/systeminformer | `e140da3` (2026-12-07) | `LICENSE.txt` (MIT) |
| PE-bear | https://github.com/hasherezade/pe-bear | `6a672e0` (2026-11-30) | `LICENSE` (GPL-2.0) |
| ILSpy | https://github.com/icsharpcode/ILSpy | `d4dcec5` (2026-12-08) | `LICENSE` (MIT) |
| Cutter | https://github.com/rizinorg/cutter | `ea893cf` (2026-12-08) | `COPYING` (GPL-3.0) |
| x64dbg | https://github.com/x64dbg/x64dbg | `e77968e` (2026-12-05) | `LICENSE` (GPL-3.0) |
| REA | https://github.com/morluto/rea | `1dec02a` (2026-12-09) | `LICENSE` (MIT), `licenses/` |

Use these tools only on software you own or are allowed to examine.
