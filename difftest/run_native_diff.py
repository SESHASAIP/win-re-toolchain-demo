import json, subprocess, os, socket, threading, glob, shutil
# Repo root = parent of this script's directory. The Wine prefix is created on demand (not in git).
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
P = os.path.join(ROOT, "difftest", "prefix")
if not os.path.isdir(os.path.join(P, "drive_c")):
    subprocess.run(["wineboot", "-i"], env=dict(os.environ, WINEPREFIX=P, WINEDEBUG="-all"), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=300)
shutil.copy(os.path.join(ROOT, "samples/native/licensecheck.exe"), os.path.join(P, "drive_c", "orig.exe"))
shutil.copy(os.path.join(ROOT, "rebuild/native/licensecheck_rebuild.exe"), os.path.join(P, "drive_c", "rebuild.exe"))
env = dict(os.environ, WINEPREFIX=P, WINEDEBUG="-all", WINEDLLOVERRIDES="mscoree,mshtml=")
CFG = glob.glob(P + "/drive_c/users/*/AppData/Roaming")[0] + "/LicenseCheck/config.ini"
import tempfile
class R: pass
def wine(args, **kw):
    with tempfile.TemporaryFile() as o, tempfile.TemporaryFile() as e:
        p = subprocess.run(["wine"] + args, stdout=o, stderr=e, stdin=subprocess.DEVNULL, env=env, **kw)
        o.seek(0); r = R(); r.returncode = p.returncode; r.stdout = o.read(); return r
def listen(box):
    s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", 8089)); s.listen(1); s.settimeout(8)
    try:
        c, _ = s.accept(); c.settimeout(3); box["net"] = c.recv(200).decode(errors="replace"); c.close()
    except Exception: box["net"] = None
    s.close()
def run(exe, case):
    if os.path.exists(CFG): os.remove(CFG)
    wine(["reg", "delete", r"HKCU\Software\LicenseCheckDemo", "/f"])
    box = {}; t = threading.Thread(target=listen, args=(box,)); t.start()
    import time; time.sleep(0.2)
    args = [] if case[0] == "DEFAULT" else [case[0], case[1]]
    p = wine(["C:\\" + exe] + args, timeout=60)
    if box.get("net") is None:  # unblock listener if no connection
        try: socket.create_connection(("127.0.0.1", 8089), 1).close()
        except Exception: pass
    t.join()
    if box.get("net") == "": box["net"] = None
    q = wine(["reg", "query", r"HKCU\Software\LicenseCheckDemo"]).stdout.decode(errors="replace")
    reg = sorted(l.strip() for l in q.splitlines() if "REG_" in l)
    cfg = open(CFG, "rb").read().decode(errors="replace") if os.path.exists(CFG) else None
    return {"rc": p.returncode, "out": p.stdout.decode(errors="replace").replace("\r\n", "\n"), "file": cfg, "reg": reg, "net": box.get("net")}
subprocess.Popen(["wineserver", "-p60"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
cases = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "inputs.json"))); rows = []; ok = 0; fields = {"rc":0,"out":0,"file":0,"reg":0,"net":0}
for c in cases:
    a, b = run("orig.exe", c), run("rebuild.exe", c)
    m = a == b; ok += m
    for f in fields: fields[f] += a[f] == b[f]
    rows.append({"input": c, "match": m, "orig": a, "rebuild": b}); print(("PASS" if m else "FAIL"), c, repr(a["out"][:60]), flush=True)
json.dump({"pass": ok, "total": len(cases), "per_field": fields, "rows": rows}, open(os.path.join(ROOT, "outputs/R2_native_rebuild_difftest.json"), "w"), indent=1)
print(f"\n{ok}/{len(cases)} cases identical across stdout, exit code, config.ini, registry values, TCP payload. per-field: {fields}")
subprocess.run(["wineserver", "-k"], env=env)
