# SPEC: licensecheck.exe (stripped) — reconstructed from reverse-engineering evidence only

Every rule below cites the artifact it came from. Sources:
[PE] outputs/03_pebear.txt (imports, strings) · [TR] outputs/02_systeminformer_substitute.txt (Wine relay trace) ·
[SB] outputs/01_sandbox_substitute.txt (prefix diff + listener) · [GH] outputs/05_cutter_rizin_ghidra.txt (rz-ghidra pseudo-C / disasm) ·
[DBG] outputs/06_x64dbg.txt (runtime args/returns) · [REA] outputs/07_rea/*.json

## 1. CLI
- `licensecheck.exe [KEY [SEATS]]`. KEY = argv[1] if argc>1 else default `"2ABC-1234-0F0F-91B6"`; SEATS = `atoi(argv[2])` if argc>2 else 10. [GH main fcn.1400017cf]
- Console subsystem (CUI), x64, msvcrt runtime. [PE]

## 2. Key validation — `validate(key, &tier)` (fcn.1400016f1)
1. `strlen(key) == 19` (0x13) else invalid. [GH]
2. `sscanf(key, "%4x-%4x-%4x-%4x", &a,&b,&c,&d)` must return 4. [GH, string @0x140011039 in PE; DBG shows sscanf input]
   (CRT `%x` semantics apply: leading whitespace, optional sign and `0x` prefix are accepted by msvcrt scanf.)
3. `checksum(a,b,c) == d` else invalid. [GH]
4. `tier = (a >> 12) & 0xF`; valid only if `tier-1 < 3` (unsigned) i.e. tier ∈ {1,2,3}. [GH]
5. Returns 1 and stores tier; else returns 0 (tier untouched = 0). [GH]

## 3. Checksum (fcn.1400016d0)
`checksum(a,b,c) = ((a*31 + b*17 + c*7) ^ 0x5A17) & 0xFFFF` in 32-bit unsigned arithmetic.
[GH pdg: `(arg2*0x11 + arg3*7 + arg1*0x1f ^ 0x5a17) & 0xffff`; disasm uses shl/lea/sub then `xor eax,0x5a17; movzx eax,ax`]
Runtime confirmation: checksum(0x2ABC,0x1234,0xF0F) returned 0x91B6 [DBG].

## 4. Price/discount (fcn.140001788) — all int32
- `pct = 15` if tier==2; `30` if tier==3; else `0`. [GH]
- if `seats > 49` (`cmp r8d,0x31; cmovnle`) `pct += 5`. [GH]
- if `pct > 32` (signed) `pct = 32`. [GH]
- `return price - (pct*price)/100` (signed 32-bit multiply, truncating division via magic 0x51eb851f). [GH disasm]
- Caller passes `price = seats * 9900` (0x26ac) as int32. [GH main]
- Runtime: discount(594000, 2, 60) = 475200. [DBG]

## 5. Output and exit code [GH main + PE strings + SB]
- invalid: `printf("Invalid license key: %s\n", key)`; exit 1.
- valid: `printf("License OK, tier=%d\n", tier)`; `printf("Price for %d seats: %d cents\n", seats, discounted)`; then side effects 6.1→6.3; exit 0.

## 6. Side effects (valid keys only, in this order) [TR call order]
6.1 **File**: `SHGetFolderPathA(NULL, CSIDL_APPDATA=0x1a, ...)`; `CreateDirectoryA("<APPDATA>\LicenseCheck")`;
    `CreateFileA("<APPDATA>\LicenseCheck\config.ini", GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, NORMAL)`;
    `WriteFile` 0x2c bytes = `"[license]\r\nkey=%s\r\ntier=%d\r\n"`. [TR, SB file content, PE strings]
6.2 **Registry**: `RegCreateKeyExA(HKCU, "Software\LicenseCheckDemo", 0,0,0, KEY_WRITE=0x20006, ...)`;
    `RegSetValueExA("Tier", REG_DWORD, tier)`; `RegSetValueExA("Activated", REG_SZ, "yes", 4)`; `RegCloseKey`. [TR, SB, GH]
6.3 **Network**: `WSAStartup(0x202)`; `socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)`; `connect(127.0.0.1:8089)` (htons(0x1f99));
    on success `send("ACTIVATE tier=%d\n")` (16 bytes for tier 2); `closesocket`; `WSACleanup`. [TR, SB listener got `b'ACTIVATE tier=2\n'`]

## 7. Known unknowns
- Exact buffer sizes (MAX_PATH-style 260 assumed for the path; 256/64 for format buffers inferred from stack frame sizes, not verified).
- Error handling when APPDATA lookup / file / registry fail: decompiler shows silent skip; not exercised at runtime.
