# Windows reverse-engineering chain: results on two sample apps

> These are the results of the original **Linux-mode** run. The repo now also has a native **Windows mode** (`run.py --mode windows`, `scripts/windows/`); see [README.md](README.md#which-tools-are-real-in-each-mode) for what is real vs substituted in each mode.

**Box:** Debian 13 Linux. No Windows anywhere, so every Windows-only tool either ran under **Wine 10.0** or was **replaced by a substitute**, and each one is labelled below.
**Targets** (I wrote these as ground truth, in `samples/`):
- `samples/native/licensecheck.exe`: x64 Win32 console app built with mingw-w64 -O1, **stripped** (no symbols). `licensecheck_symbols.exe` is the same build with symbols, used only for grading.
  - Feature: a license-key check `AAAA-BBBB-CCCC-DDDD` (D = checksum of A, B, C; the top nibble of A is the tier) and a tiered seat discount.
  - Side effects: it writes `%APPDATA%\LicenseCheck\config.ini` and `HKCU\Software\LicenseCheckDemo`, and opens a TCP connection to `127.0.0.1:8089`.
- `samples/dotnet/bin/LicenseCheckNet.dll`: the same feature in C# (.NET 8, Release, no PDB).

Repos are shallow-cloned in `repos/`: Sandboxie, systeminformer, pe-bear, ILSpy, cutter, x64dbg, rea. Runnable builds are in `tools/` and come from official release binaries.

| # | Tool | How it ran | Output |
|---|------|------------|--------|
| 1 | Sandboxie Plus | **SUBSTITUTED.** It needs a Windows kernel driver. I used a throwaway Wine prefix and diffed its files and registry before and after the run, plus a local TCP listener. | `outputs/01_sandbox_substitute.txt` |
| 2 | System Informer v4.0.26241 | **FAILED under Wine** (`Unimplemented function ntdll.dll.RtlGetFullPathName_UEx`). **SUBSTITUTED** with Wine debug channels `+relay,+loaddll,+winsock,+reg`. | `outputs/02_systeminformer_substitute.txt` |
| 3 | PE-bear v0.7.2 | **Native Linux build**, GUI. Text output from python `pefile` and `rz-bin`. | `outputs/03_pebear.txt`, `03_pebear_imports.png`, `03_pebear_sections.png` |
| 4 | ILSpy (`ilspycmd` 11.2) | **Native** (.NET 10 SDK). | `outputs/04_ilspy.txt`, `outputs/04_ilspy/project/` |
| 5 | Cutter v2.5.0 | **Native AppImage**, GUI with the Ghidra decompiler. Text output from the rizin 0.9.1 + rz-ghidra bundled inside that AppImage. | `outputs/05_cutter_rizin_ghidra.txt`, `05_cutter_ghidra_validate.png` |
| 6 | x64dbg 2026.05.27 | **Ran under Wine**: the GUI, and the bundled `headless.exe` driven from stdin. | `outputs/06_x64dbg.txt`, `06_x64dbg_wine_breakpoint.png` |
| 7 | REA (rea-agents 7.0.0) | **Native CLI**, with headless Ghidra 12.2 and JDK 25. No AI client was attached. | `outputs/07_rea.txt`, `outputs/07_rea/*.json` |

---

## 1. Sandboxie Plus: SUBSTITUTE (Wine prefix diff)
- **Input:** `licensecheck.exe 2ABC-1234-0F0F-91B6 60`, run inside `sandbox/prefix` (throwaway). A Python listener was bound to 127.0.0.1:8089.
- **Output excerpt:**
```
License OK, tier=2
Price for 60 seats: 475200 cents
> drive_c/users/box/AppData/Roaming/LicenseCheck/config.ini     ([license] key=2ABC-1234-0F0F-91B6 tier=2)
> [Software\\LicenseCheckDemo]  "Activated"="yes"  "Tier"=dword:00000002
connection from 127.0.0.1:54074 -> b'ACTIVATE tier=2\n'
```
- **What it showed:** the complete set of persistent side effects: one file, one registry key with 2 values, and one TCP payload. The rest of the diff is Wine's own font and device timestamp noise.
- **Against the source:** all 3 side effects match exactly.
- **Caveat:** this isolates only as well as a Wine prefix does, which is not a security sandbox. It's fine for a sample I built myself; I would not use it on real malware.

## 2. System Informer: FAILED under Wine, SUBSTITUTED with a Wine API trace
- **Attempt:** `wine SystemInformer.exe` aborted with `Call ... to unimplemented function ntdll.dll.RtlGetFullPathName_UEx`. Its kernel driver (`SystemInformer.sys`) could not load under Wine in any case.
- **Substitute:** `WINEDEBUG=+relay,+loaddll,+winsock,+reg`. That produced 1.1M trace lines (all Wine processes), which I filtered to the sample's thread and to call sites inside the exe image. That left **158 API calls made by the exe itself**.
- **Output excerpt:**
```
Call shell32.SHGetFolderPathA(00000000,0000001a,...)                                  ret=14000150a
Call KERNEL32.CreateFileA("C:\\users\\box\\AppData\\Roaming\\LicenseCheck\\config.ini",40000000,...,2,80) ret=1400015a8
Call advapi32.RegCreateKeyExA(ffffffff80000001,"Software\\LicenseCheckDemo",...,00020006,...) ret=1400018a5
Call advapi32.RegSetValueExA(58,"Tier",0,4,...,4)   /  RegSetValueExA(58,"Activated",0,1,...,4)
Call ws2_32.htons(00001f99)  ws2_32.inet_addr("127.0.0.1")  ws2_32.connect(...)  ws2_32.send(58,...,00000010,0)
trace:winsock:connect socket 0x58, addr { family AF_INET, address 127.0.0.1, port 8089 }
```
- **What it showed:** loaded DLLs, the exact order of file, registry and network calls, and their parameters. The `ret=` **addresses inside the stripped exe** (0x14000150a, 0x1400018a5, ...) point straight at the code that makes each call, which is a big shortcut for stages 5 and 6.
- **Against the source:** matches `write_config`, `write_registry` and `report_activation` call for call. What a trace like this can't give you is a live GUI process view (handles, threads and memory map) like System Informer's.

## 3. PE-bear: native GUI, plus pefile and rz-bin for text
- **Input:** the stripped `licensecheck.exe`.
- **Output excerpt:** PE32+ AMD64, CUI subsystem, ImageBase 0x140000000, ASLR/NX/HighEntropyVA, COFF symbols 0 (**stripped**), 9 sections (.text with entropy 6.19, so not packed).
```
ADVAPI32.dll: RegCloseKey, RegCreateKeyExA, RegSetValueExA
SHELL32.dll : SHGetFolderPathA
WS2_32.dll  : WSACleanup, WSAStartup, closesocket, connect, htons, inet_addr, send, socket
Exports     : (none)
Strings     : "%4x-%4x-%4x-%4x"  "Invalid license key: %s"  "License OK, tier=%d"  "Price for %d seats: %d cents"
              "Software\LicenseCheckDemo"  "127.0.0.1"  "ACTIVATE tier=%d"  "[license]" "key=%s" "tier=%d"
```
- **What it showed:** without running anything, the imports already say "writes the registry, writes a file under a shell folder, opens a TCP socket". The strings give away the key format and the output messages.
- **Against the source:** correct and complete. One miss: `\LicenseCheck` and `\config.ini` **don't appear as strings** because the compiler folded them into immediate `mov` constants. Static string search missed them, and only the stage 1 and 2 runtime views showed the path.
- **Screenshots:** `outputs/03_pebear_imports.png` (WS2_32 imports selected) and `outputs/03_pebear_sections.png`.

## 4. ILSpy (`ilspycmd`): native
- **Commands:** `ilspycmd samples/dotnet/bin/LicenseCheckNet.dll` (single file) and `ilspycmd -p -o outputs/04_ilspy/project ...` (a full .csproj project).
- **Output excerpt:**
```csharp
public static uint ComputeChecksum(uint a, uint b, uint c)
{   return ((a * 31 + b * 17 + c * 7) ^ 0x5A17) & 0xFFFF; }
...
int num = tier switch { Tier.Pro => 15, Tier.Enterprise => 30, _ => 0, };
if (seats >= 50) { num += 5; }
num = Math.Min(num, 32);
```
- **Against the source:** **nearly verbatim.** Class, method, enum and field names are all recovered (`LicenseValidator.Validate`, `Pricing.ApplyDiscount`, `Tier.Enterprise`, `SecretSalt = 23063u`, i.e. 0x5A17). The only losses are local variable names (`parts` became `array`, `v` became `array2`, `key` became `text`) and comments. Interpolated strings, `out var` and the switch expression came back intact.

## 5. Cutter: native AppImage, with rizin + rz-ghidra for text
- **Input:** the stripped exe. Analysis was `aaa`, which found 136 functions. The key functions were found by string cross-reference: `axt @ str.4x__4x__4x__4x` points to `fcn.1400016f1`, which calls `fcn.1400016d0`; main is `fcn.1400017cf`.
- **Output excerpt (rz-ghidra `pdg`):**
```c
uint32_t fcn.1400016d0(int64_t arg1, int64_t arg2, int64_t arg3)
{   return ((int32_t)arg2 * 0x11 + (int32_t)arg3 * 7 + (int32_t)arg1 * 0x1f ^ 0x5a17U) & 0xffff; }

    if (iVar2 == 0x13) {
        iVar1 = fcn.140001450(arg1, "%4x-%4x-%4x-%4x", (int64_t)var_1ch, (int64_t)&var_20h);
        if (iVar1 == 4) {
            iVar1 = fcn.1400016d0((uint64_t)var_1ch[0], (uint64_t)var_20h, (uint64_t)var_28h._4_4_);
            if ((iVar1 == (int32_t)var_28h) && (uVar4 = var_1ch[0] >> 0xc & 0xf, uVar4 - 1 < 3)) {

int32_t fcn.140001788(int64_t arg1, ...)   // uVar1 = 0xf / 0 / 0x1e ; if (0x31 < seats) +5 ; cap 0x20
    return (int32_t)arg1 - (int32_t)(uVar1 * (int32_t)arg1) / 100;
```
- **Against the source:** **the algorithm was fully recovered**: the checksum constants (31, 17, 7, 0x5A17, the 16-bit mask), length 19, the tier nibble and its 1..3 range, the discount table 15/30/+5/cap 32, and the 9900 (`0x26ac`) unit price in main.
- **What was lost:** every name, the "stripped" types (`undefined8`, `int64_t` for ints), and readability around sscanf's stack outputs. The `var_28h._4_4_` overlap makes it ambiguous which local is b, c or d unless you also read the format string. Imported calls in main show up as raw IAT pointers (`(*(code *)0x16576)(...)`) rather than `RegCreateKeyExA`.
- **Screenshot:** `outputs/05_cutter_ghidra_validate.png`, the Cutter GUI with the Ghidra decompiler on the function I renamed `validate_license_guess`.

## 6. x64dbg: ran under Wine (GUI and headless)
- **GUI:** x64dbg attached to `C:\licensecheck.exe` and **stopped at breakpoint `checksum_fn` @ 0x1400016D0** with `RCX=2ABC RDX=1234 R8=F0F`. The key string is visible on the stack (`outputs/06_x64dbg_wine_breakpoint.png`). It works but is laggy under Wine, with 2-10 s input delay and unreliable window geometry and clicks.
- **Headless:** `tools/x64dbg_cmds.sh | wine tools/x64dbg/release/x64/headless.exe`, using log-only breakpoints at the addresses from stages 2 and 5.
```
[bp validate+0x44] sscanf about to parse key string at rcx: "2ABC-1234-0F0F-91B6"
[bp fcn.1400016d0 entry] checksum(a=2ABC, b=1234, c=F0F)
[bp fcn.1400016d0 ret]   rax=91B6  (expected key block D)
[bp fcn.140001788 entry] discount(price_cents=594000, tier=2, seats=60)
[bp fcn.140001788 ret]   rax=475200 cents
```
- **What it showed:** runtime proof of the static reading. The checksum of (2ABC, 1234, F0F) is 91B6, which equals block D of the key. Price = seats × 9900 is passed in, and 20% comes off for tier 2 with ≥50 seats.
- **Against the source:** exact.

## 7. REA: native CLI with headless Ghidra
- **Setup:** `rea doctor --provider ghidra --json` reported **healthy** only after installing JDK 25. REA 7.0.0 rejects JDK 21 ("accepted a 64-bit full JDK 25 or newer").
- **Commands run** (full JSON in `outputs/07_rea/`, readable digest in `outputs/07_rea.txt`):
  - `inspect-pe-imports`
  - `search ... LicenseCheck`
  - `trace ... "%4x-%4x-%4x-%4x"`
  - `function ... 0x1400016f1 / 0x1400016d0 / 0x140001788`
  - `trace ... "Software\LicenseCheckDemo"`
  - `inspect-managed-members` (on the .NET dll)
  - `guided-workflows` (list and render `investigate_feature`)
- **Output excerpt:**
```
string '%4x-%4x-%4x-%4x' @ 0x140011039 referenced from 0x140001735 inside FUN_1400016f1
string 'Software\\LicenseCheckDemo' @ 0x1400110a9 referenced from 0x140001891 inside FUN_1400017cf
ushort FUN_1400016d0(short param_1,short param_2,short param_3)
{ return param_2 * 0x11 + param_3 * 7 + param_1 * 0x1f ^ 0x5a17; }
int FUN_140001788(int param_1,int param_2,int param_3) { ... 0xf / 0x1e / +5 if 0x31<param_3 / cap 0x20 ... }
```
  Every result carries an evidence ID, a SHA-256 of the artifact, limitations and unknowns.
- **Against the source:** same recovery as stage 5, plus caller and callee graphs and xrefs as structured JSON. Ghidra typed the checksum as `ushort`/`short`. That is equivalent here because only the low 16 bits matter, but it's a narrower type than the source's `unsigned int`.
- **Not done headless:** `investigate_feature` (the "investigate, write SPEC.md, rebuild, test" loop the X post describes) is a **prompt for an AI agent connected over MCP**. REA renders that prompt but does not execute it by itself. I ran its tool steps individually, then wrote the spec and rebuild myself (see the "Runnable output" section below).

---

## Runnable output

### (a) .NET: does ILSpy's decompiled project build and run as-is?
- `cp -r outputs/04_ilspy/project rebuild/dotnet_from_ilspy && dotnet build -c Release`: **Build succeeded, 0 warnings, 0 errors, no edits.** ILSpy emits `LangVersion 14.0`, so it needs a .NET 10 SDK; it targets net8.0.
- **Differential test** (`difftest/run_dotnet_diff.py`): 56 inputs, each run against the original dll and the rebuilt dll in a fresh HOME. It compares stdout, exit code, the first stderr line (exception type) and the `config.ini` contents.
- **Result: 56/56 identical.** 35 of those cases wrote `config.ini`, and both crash identically on `seats="abc"` (`System.FormatException`, exit -6 / SIGABRT).

### (b) Native: rebuild from RE evidence only
- **Raw pseudo-C as-is:** `rebuild/native/raw_pseudoc/decompiled_asis.c` is the rz-ghidra output concatenated with no edits. `x86_64-w64-mingw32-gcc -c` gives **18 errors**:
  - Ghidra pseudo-types (`undefined8`, `uint32_t` without headers)
  - dotted names like `fcn.1400016d0` (parsed as floats)
  - calls through raw IAT addresses `(*(code *)0x16576)`
  - `CONCAT44`/`._4_4_` pseudo-ops
  - undeclared `sub.msvcrt.dll_strlen`

  Full log is in `compile_errors.txt`. **Not compilable without rewriting.**
- **SPEC.md:** `rebuild/native/SPEC.md` covers the CLI, the validation steps, the checksum, the discount, the output strings and the side-effect order. Each rule cites the stage output it came from ([PE] [TR] [SB] [GH] [DBG] [REA]), and there is a "known unknowns" list.
- **Clean rebuild:** `rebuild/native/licensecheck_rebuild.c`, compiled to `licensecheck_rebuild.exe` with mingw-w64.
- **Differential test** (`difftest/run_native_diff.py`): the original vs the rebuild under Wine.
  - **Inputs:** 56 inputs: 24 random valid keys across 3 tiers, invalid tiers, wrong checksums, lowercase, wrong length, separators, non-hex, `+`/space prefixes, seats 0/-5/abc/49/50/100000/300000 (int32 overflow), and no args.
  - **Per case:** the config.ini and the registry key are deleted, a listener runs on 8089, and the test compares stdout, exit code, `config.ini` bytes, the `HKCU\Software\LicenseCheckDemo` values and the TCP payload.
  - **Result: 56/56 identical on all five checks** (stdout 56/56, exit code 56/56, config.ini 56/56, registry 56/56, TCP payload 56/56). 36 cases were valid and produced all three side effects; 20 were rejected with exit 1. The rebuild also reproduces the original's int32 overflow bug, e.g. 300000 seats gives `-1317671875 cents`.
- **Honesty caveat:** the same agent wrote the sample source and the rebuild. I wrote SPEC.md and the rebuild citing only RE artifacts, but this is **not a blind clean-room test**. A real target, where nobody has seen the source, would be harder, especially for the CRT/`sscanf` edge semantics and error paths.

---

## What the chain recovered vs missed

**Recovered** (and checked against the source):
- **Full behaviour of the stripped native exe:** the key format, the checksum formula and constants, the tier encoding, the discount table and cap, the unit price, the output strings and the exit codes.
- **Every side effect:** the file path and contents, the registry key, the value names and types, the network endpoint and payload, all in the order they happen.
- **The .NET app came back almost as source:** names, types and logic. It rebuilds unmodified and behaves identically on 56/56 inputs.
- **The native app** was re-implemented from the spec and matched the original on 56/56 inputs, including the file, registry and network side effects.

**Missed or limited:**
- **Names in the native binary:** function and variable names are gone (stripped). I had to name them myself (`validate_license_guess`).
- **Decompiler output is not source.** It doesn't compile, uses Ghidra pseudo-types, has stack-variable overlaps (which sscanf output is which) and shows import calls as raw pointers in rz-ghidra.
- **Path strings built from immediates** (`\LicenseCheck`, `\config.ini`) are invisible to static string search. Only runtime tracing showed them.
- **Error paths** (APPDATA, file or registry failures, network refused) weren't exercised. The spec infers "silently skip" from pseudo-C only.
- **Tooling gaps on Linux:**
  - Sandboxie: impossible (kernel driver).
  - System Informer: crashes under Wine.
  - x64dbg under Wine: works but laggy.
  - REA's agent workflows: these need an MCP AI client. Only the CLI building blocks run headless.
- **Scale:** this is a 75 KB toy. On a real, obfuscated or packed binary (VMProtect, .NET obfuscators such as ConfuserEx), ILSpy and Ghidra output degrades sharply.
