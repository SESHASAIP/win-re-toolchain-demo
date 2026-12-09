"""Differential test: original LicenseCheckNet.dll vs ILSpy's decompiled-and-rebuilt copy.

Compares stdout, exit code, first stderr line (exception type) and the config.ini side effect.

Modes (--mode, default auto):
  linux    each run gets a throwaway HOME / XDG_CONFIG_HOME, so config.ini lands in a temp folder
  windows  .NET resolves ApplicationData through the shell (real %APPDATA%), so the real
           %APPDATA%\\LicenseCheckNet\\config.ini is used; a pre-existing one is backed up and restored
  auto     windows when Python runs on Windows, else linux

dotnet is taken from DOTNET_ROOT, else tools/dotnet ($WIN_RE_TOOLS), else PATH.
"""
import argparse, json, os, shutil, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HERE = os.path.dirname(os.path.abspath(__file__))
ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument("--mode", choices=["auto", "linux", "windows"], default="auto")
ap.add_argument("--built", action="store_true",
                help="test the dlls built from source by scripts/*/build (localbuild/dotnet/) instead of the committed ones")
ap.add_argument("--out", help="result JSON path (default: outputs/R1_dotnet_ilspy_difftest.json on linux, "
                              "outputs/windows/R1_dotnet_ilspy_difftest.json on windows)")
args = ap.parse_args()
MODE = args.mode if args.mode != "auto" else ("windows" if os.name == "nt" else "linux")

TOOLS = os.environ.get("WIN_RE_TOOLS", os.path.join(ROOT, "tools"))
_exe = "dotnet.exe" if os.name == "nt" else "dotnet"
DOTNET = os.environ.get("DOTNET_ROOT", os.path.join(TOOLS, "dotnet"))
env0 = dict(os.environ, DOTNET_ROOT=DOTNET, DOTNET_CLI_TELEMETRY_OPTOUT="1", DOTNET_NOLOGO="1")
_local_dn = os.path.join(DOTNET, _exe)
DN = _local_dn if os.path.exists(_local_dn) else (shutil.which("dotnet") or _local_dn)

if args.built:
    ORIG = os.path.join(ROOT, "localbuild", "dotnet", "orig", "LicenseCheckNet.dll")
    REB = os.path.join(ROOT, "localbuild", "dotnet", "rebuild", "LicenseCheckNet.dll")
else:
    ORIG = os.path.join(ROOT, "samples", "dotnet", "bin", "LicenseCheckNet.dll")
    REB = os.path.join(ROOT, "rebuild", "dotnet_from_ilspy", "out", "LicenseCheckNet.dll")
for p in (ORIG, REB):
    if not os.path.exists(p):
        sys.exit(f"missing {p} (run the build stage first, or drop --built)")
OUT = args.out or os.path.join(ROOT, "outputs", *([] if MODE == "linux" else ["windows"]), "R1_dotnet_ilspy_difftest.json")
os.makedirs(os.path.dirname(OUT), exist_ok=True)

if MODE == "windows":
    APPDATA = os.environ.get("APPDATA") or os.path.expanduser(r"~\AppData\Roaming")
    try:
        import ctypes
        from ctypes import wintypes
        buf = ctypes.create_unicode_buffer(wintypes.MAX_PATH)
        if ctypes.windll.shell32.SHGetFolderPathW(None, 0x1A, None, 0, buf) == 0:
            APPDATA = buf.value
    except Exception:
        pass
    WIN_CFG = os.path.join(APPDATA, "LicenseCheckNet", "config.ini")
    _backup = open(WIN_CFG, "rb").read() if os.path.exists(WIN_CFG) else None
    _had_dir = os.path.isdir(os.path.dirname(WIN_CFG))


def run(dll, case):
    home = tempfile.mkdtemp()
    argv = [] if case[0] == "DEFAULT" else [case[0], case[1]]
    if MODE == "linux":
        os.makedirs(home + "/.config"); env = dict(env0, HOME=home, XDG_CONFIG_HOME=home + "/.config")
        cfg = os.path.join(home, ".config/LicenseCheckNet/config.ini")
    else:
        env = env0; cfg = WIN_CFG
        if os.path.exists(cfg): os.remove(cfg)
    p = subprocess.run([DN, dll] + argv, capture_output=True, text=True, env=env, cwd=home)
    # newline="" keeps the file's exact line endings so both sides compare byte-for-byte
    side = open(cfg, newline="").read() if os.path.exists(cfg) else None
    exc = p.stderr.strip().splitlines()[0] if p.stderr.strip() else ""
    if MODE == "windows" and os.path.exists(cfg): os.remove(cfg)
    shutil.rmtree(home, ignore_errors=True)
    return {"rc": p.returncode, "out": p.stdout.replace("\r\n", "\n"), "exc": exc, "file": side}


try:
    cases = json.load(open(os.path.join(HERE, "inputs.json"))); rows = []; ok = 0
    for c in cases:
        a, b = run(ORIG, c), run(REB, c); m = a == b; ok += m
        rows.append({"input": c, "match": m, "orig": a, "rebuild": b})
finally:
    if MODE == "windows" and _backup is not None:
        os.makedirs(os.path.dirname(WIN_CFG), exist_ok=True); open(WIN_CFG, "wb").write(_backup)
    elif MODE == "windows" and not _had_dir:
        try: os.rmdir(os.path.dirname(WIN_CFG))
        except OSError: pass
json.dump(rows, open(OUT, "w"), indent=1)
print(f"[{MODE}] {ok}/{len(cases)} identical (stdout + exit code + first stderr line + config.ini side effect)")
for r in rows[:3] + [x for x in rows if x['input'][1] in ('abc', '300000')]:
    print(r['input'], '->', repr(r['orig']['out'][:70]), r['orig']['rc'], r['orig']['exc'][:60], '| match', r['match'])
sys.exit(0 if ok == len(cases) else 1)
