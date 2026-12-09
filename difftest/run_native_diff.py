"""Differential test: stripped native licensecheck.exe vs the clean-C rebuild (rebuild/native).

Compares stdout, exit code, %APPDATA%\\LicenseCheck\\config.ini bytes, HKCU\\Software\\LicenseCheckDemo
values and the TCP payload sent to 127.0.0.1:8089, for every case in inputs.json.

Modes (--mode, default auto):
  linux    run both .exe files under Wine in a throwaway prefix (difftest/prefix, created on demand)
  windows  run both .exe files directly; registry via winreg, config via the real APPDATA folder
  auto     windows when Python itself runs on Windows (os.name == "nt"), else linux

Windows mode uses the real HKCU and APPDATA of the current user (the exe asks the shell for the
folder, so it cannot be redirected). Any pre-existing HKCU\\Software\\LicenseCheckDemo key or
config.ini is backed up first and restored at the end; the key is deleted between runs.
"""
import argparse, glob, json, os, shutil, socket, subprocess, sys, tempfile, threading, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HERE = os.path.dirname(os.path.abspath(__file__))
REG_PATH = r"Software\LicenseCheckDemo"
PORT = 8089

ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument("--mode", choices=["auto", "linux", "windows"], default="auto")
ap.add_argument("--built", action="store_true",
                help="test the binaries built from source by scripts/*/build (localbuild/native/) instead of the committed ones")
ap.add_argument("--out", help="result JSON path (default: outputs/R2_native_rebuild_difftest.json on linux, "
                              "outputs/windows/R2_native_rebuild_difftest.json on windows)")
args = ap.parse_args()
MODE = args.mode if args.mode != "auto" else ("windows" if os.name == "nt" else "linux")
if MODE == "windows" and os.name != "nt":
    sys.exit("--mode windows needs a Windows Python (winreg). Use --mode linux on Linux.")

if args.built:
    ORIG_EXE = os.path.join(ROOT, "localbuild", "native", "licensecheck.exe")
    REB_EXE = os.path.join(ROOT, "localbuild", "native", "licensecheck_rebuild.exe")
else:
    ORIG_EXE = os.path.join(ROOT, "samples", "native", "licensecheck.exe")
    REB_EXE = os.path.join(ROOT, "rebuild", "native", "licensecheck_rebuild.exe")
for p in (ORIG_EXE, REB_EXE):
    if not os.path.exists(p):
        sys.exit(f"missing {p} (run the build stage first, or drop --built)")
OUT = args.out or os.path.join(ROOT, "outputs", *([] if MODE == "linux" else ["windows"]), "R2_native_rebuild_difftest.json")
os.makedirs(os.path.dirname(OUT), exist_ok=True)


class R: pass


def capture(cmd, env=None, timeout=None, cwd=None):
    # stdout/stderr go to temp files (not pipes) so a child that keeps a handle open can't hang us.
    with tempfile.TemporaryFile() as o, tempfile.TemporaryFile() as e:
        p = subprocess.run(cmd, stdout=o, stderr=e, stdin=subprocess.DEVNULL, env=env, timeout=timeout, cwd=cwd)
        o.seek(0); r = R(); r.returncode = p.returncode; r.stdout = o.read(); return r


# ---------------------------------------------------------------- platform back ends
if MODE == "linux":
    P = os.path.join(ROOT, "difftest", "prefix")
    if not os.path.isdir(os.path.join(P, "drive_c")):
        subprocess.run(["wineboot", "-i"], env=dict(os.environ, WINEPREFIX=P, WINEDEBUG="-all"),
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=300)
    shutil.copy(ORIG_EXE, os.path.join(P, "drive_c", "orig.exe"))
    shutil.copy(REB_EXE, os.path.join(P, "drive_c", "rebuild.exe"))
    env = dict(os.environ, WINEPREFIX=P, WINEDEBUG="-all", WINEDLLOVERRIDES="mscoree,mshtml=")
    CFG = glob.glob(P + "/drive_c/users/*/AppData/Roaming")[0] + "/LicenseCheck/config.ini"
    EXES = {"orig.exe": "C:\\orig.exe", "rebuild.exe": "C:\\rebuild.exe"}

    def wine(a, **kw):
        return capture(["wine"] + a, env=env, **kw)

    def reg_reset():
        wine(["reg", "delete", "HKCU\\" + REG_PATH, "/f"])

    def reg_values():
        q = wine(["reg", "query", "HKCU\\" + REG_PATH]).stdout.decode(errors="replace")
        return sorted(l.strip() for l in q.splitlines() if "REG_" in l)

    def run_exe(exe, argv):
        return wine([EXES[exe]] + argv, timeout=60)

    def setup(): subprocess.Popen(["wineserver", "-p60"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    def teardown(): subprocess.run(["wineserver", "-k"], env=env)

else:  # windows
    import ctypes, winreg
    from ctypes import wintypes

    def appdata():
        # Same folder the exe gets from SHGetFolderPathA(CSIDL_APPDATA); fall back to %APPDATA%.
        try:
            buf = ctypes.create_unicode_buffer(wintypes.MAX_PATH)
            if ctypes.windll.shell32.SHGetFolderPathW(None, 0x1A, None, 0, buf) == 0:
                return buf.value
        except Exception:
            pass
        return os.environ["APPDATA"]

    CFG = os.path.join(appdata(), "LicenseCheck", "config.ini")
    EXES = {"orig.exe": ORIG_EXE, "rebuild.exe": REB_EXE}
    WORK = tempfile.mkdtemp(prefix="licdiff-")
    TYPES = {winreg.REG_SZ: "REG_SZ", winreg.REG_DWORD: "REG_DWORD", winreg.REG_BINARY: "REG_BINARY",
             winreg.REG_EXPAND_SZ: "REG_EXPAND_SZ", winreg.REG_MULTI_SZ: "REG_MULTI_SZ", winreg.REG_QWORD: "REG_QWORD"}

    def _read_key():
        try:
            k = winreg.OpenKey(winreg.HKEY_CURRENT_USER, REG_PATH)
        except FileNotFoundError:
            return None
        vals, i = [], 0
        with k:
            while True:
                try:
                    vals.append(winreg.EnumValue(k, i)); i += 1
                except OSError:
                    break
        return vals

    def reg_reset():
        try:
            winreg.DeleteKey(winreg.HKEY_CURRENT_USER, REG_PATH)
        except FileNotFoundError:
            pass

    def reg_values():
        out = []
        for name, data, typ in _read_key() or []:
            # Same shape as `reg query` lines: "Tier    REG_DWORD    0x2"
            shown = hex(data) if typ in (winreg.REG_DWORD, winreg.REG_QWORD) else data
            out.append(f"{name}    {TYPES.get(typ, typ)}    {shown}")
        return sorted(out)

    def run_exe(exe, argv):
        return capture([EXES[exe]] + argv, timeout=60, cwd=WORK)

    _backup = {}

    def setup():
        _backup["reg"] = _read_key()
        _backup["cfg"] = open(CFG, "rb").read() if os.path.exists(CFG) else None
        _backup["dir"] = os.path.isdir(os.path.dirname(CFG))

    def teardown():
        reg_reset()
        if _backup.get("reg") is not None:
            with winreg.CreateKey(winreg.HKEY_CURRENT_USER, REG_PATH) as k:
                for name, data, typ in _backup["reg"]:
                    winreg.SetValueEx(k, name, 0, typ, data)
        if os.path.exists(CFG): os.remove(CFG)
        if _backup.get("cfg") is not None:
            os.makedirs(os.path.dirname(CFG), exist_ok=True)
            open(CFG, "wb").write(_backup["cfg"])
        elif not _backup.get("dir"):
            try: os.rmdir(os.path.dirname(CFG))
            except OSError: pass
        shutil.rmtree(WORK, ignore_errors=True)


# ---------------------------------------------------------------- shared test logic
def listen(box, ready):
    s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", PORT)); s.listen(1); s.settimeout(8)
    ready.set()
    try:
        c, _ = s.accept(); c.settimeout(3); box["net"] = c.recv(200).decode(errors="replace"); c.close()
    except Exception:
        box["net"] = None
    s.close()


def run(exe, case):
    if os.path.exists(CFG): os.remove(CFG)
    reg_reset()
    box = {}; ready = threading.Event(); t = threading.Thread(target=listen, args=(box, ready)); t.start()
    ready.wait(5); time.sleep(0.2)
    argv = [] if case[0] == "DEFAULT" else [case[0], case[1]]
    p = run_exe(exe, argv)
    if box.get("net") is None:  # unblock listener if no connection
        try: socket.create_connection(("127.0.0.1", PORT), 1).close()
        except Exception: pass
    t.join()
    if box.get("net") == "": box["net"] = None
    reg = reg_values()
    cfg = open(CFG, "rb").read().decode(errors="replace") if os.path.exists(CFG) else None
    return {"rc": p.returncode, "out": p.stdout.decode(errors="replace").replace("\r\n", "\n"), "file": cfg, "reg": reg, "net": box.get("net")}


setup()
try:
    cases = json.load(open(os.path.join(HERE, "inputs.json"))); rows = []; ok = 0; fields = {"rc": 0, "out": 0, "file": 0, "reg": 0, "net": 0}
    for c in cases:
        a, b = run("orig.exe", c), run("rebuild.exe", c)
        m = a == b; ok += m
        for f in fields: fields[f] += a[f] == b[f]
        rows.append({"input": c, "match": m, "orig": a, "rebuild": b}); print(("PASS" if m else "FAIL"), c, repr(a["out"][:60]), flush=True)
    json.dump({"mode": MODE, "pass": ok, "total": len(cases), "per_field": fields, "rows": rows}, open(OUT, "w"), indent=1)
    print(f"\n[{MODE}] {ok}/{len(cases)} cases identical across stdout, exit code, config.ini, registry values, TCP payload. per-field: {fields}")
finally:
    teardown()
sys.exit(0 if ok == len(cases) else 1)
