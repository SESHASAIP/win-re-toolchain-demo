# Windows RE toolchain demo (run on a Linux box)

A demo of the 7-tool Windows reverse-engineering toolchain from [this X post](https://x.com/0xk7ro/status/2127487805043736883), run end to end on a Debian 13 **Linux** box against two small sample apps I wrote myself:

- a **stripped native x64 `.exe`** (`samples/native/licensecheck.exe`, mingw-w64)
- a **.NET 8 assembly** (`samples/dotnet/bin/LicenseCheckNet.dll`)

Both implement the same license-key check and tiered seat discount, plus three side effects (a config file, a registry key, a TCP message to localhost). Because I have the source, every tool's findings can be checked against the truth.

**Full results, stage by stage: [RESULTS.md](RESULTS.md)**

## The 7 tools and how each ran here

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
scripts/               stage scripts (pe_dump.py, stage5.sh, rz.sh + rzw-* wrappers, cutter_init.rz, x64dbg_cmds.sh)
repos/                 the 7 tool source repos, vendored (see below)
tools/                 (not in git) installed toolchains: Ghidra, JDK, .NET SDK, Cutter, PE-bear, x64dbg, System Informer
```

## Reproduce

Prerequisites (Debian/Ubuntu):

```bash
sudo apt-get install -y wine wine64 gcc-mingw-w64-x86-64 python3 python3-pefile git
# Wine 10.0 and mingw-w64 GCC 14 were used.
```

1. **Samples**
   ```bash
   (cd samples/native && ./build.sh)                                   # needs mingw-w64
   dotnet build -c Release samples/dotnet/LicenseCheckNet -o samples/dotnet/bin   # needs .NET SDK with net8.0 target
   ```
2. **.NET 10 SDK** (ILSpy's exported project uses `LangVersion 14.0`; the dll targets net8.0). Install into `tools/dotnet`, e.g. with Microsoft's `dotnet-install.sh --channel 10.0 --install-dir tools/dotnet`. The demo used SDK 10.0.405.
3. **ILSpy CLI**: `dotnet tool install -g ilspycmd` (11.2 used), then
   `ilspycmd -p -o outputs/04_ilspy/project samples/dotnet/bin/LicenseCheckNet.dll`.
4. **Cutter 2.5.0**: download the official AppImage into `tools/`, make it executable, extract it to `tools/cutter-root/` (`./Cutter.AppImage --appimage-extract && mv squashfs-root tools/cutter-root`). Then `scripts/stage5.sh`.
5. **PE-bear 0.7.2**: official Linux release into `tools/pebear/`. Text dump: `python3 scripts/pe_dump.py samples/native/licensecheck.exe`.
6. **x64dbg 2026.05.27**: official Windows snapshot into `tools/x64dbg/`, run with Wine:
   `scripts/x64dbg_cmds.sh | WINEPREFIX=... wine tools/x64dbg/release/x64/headless.exe`.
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
