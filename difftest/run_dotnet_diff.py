import json, subprocess, os, tempfile, shutil
# Repo root = parent of this script's directory. tools/ holds the installed toolchains (not in git).
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = os.environ.get("WIN_RE_TOOLS", os.path.join(ROOT, "tools"))
DOTNET = os.environ.get("DOTNET_ROOT", os.path.join(TOOLS, "dotnet"))
env0 = dict(os.environ, DOTNET_ROOT=DOTNET, DOTNET_CLI_TELEMETRY_OPTOUT="1", DOTNET_NOLOGO="1")
_local_dn = os.path.join(DOTNET, "dotnet")
DN = _local_dn if os.path.exists(_local_dn) else (shutil.which("dotnet") or _local_dn)
ORIG = os.path.join(ROOT, "samples/dotnet/bin/LicenseCheckNet.dll")
REB = os.path.join(ROOT, "rebuild/dotnet_from_ilspy/out/LicenseCheckNet.dll")
def run(dll, case):
    home = tempfile.mkdtemp(); os.makedirs(home+"/.config"); env = dict(env0, HOME=home, XDG_CONFIG_HOME=home+"/.config")
    args = [] if case[0] == "DEFAULT" else [case[0], case[1]]
    p = subprocess.run([DN, dll] + args, capture_output=True, text=True, env=env, cwd=home)
    cfg = os.path.join(home, ".config/LicenseCheckNet/config.ini")
    side = open(cfg).read() if os.path.exists(cfg) else None
    exc = p.stderr.strip().splitlines()[0] if p.stderr.strip() else ""
    shutil.rmtree(home); return {"rc": p.returncode, "out": p.stdout, "exc": exc, "file": side}
cases = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "inputs.json"))); rows = []; ok = 0
for c in cases:
    a, b = run(ORIG, c), run(REB, c); m = a == b; ok += m
    rows.append({"input": c, "match": m, "orig": a, "rebuild": b})
json.dump(rows, open(os.path.join(ROOT, "outputs/R1_dotnet_ilspy_difftest.json"),"w"), indent=1)
print(f"{ok}/{len(cases)} identical (stdout + exit code + first stderr line + config.ini side effect)")
for r in rows[:3] + [x for x in rows if x['input'][1] in ('abc','300000')]:
    print(r['input'], '->', repr(r['orig']['out'][:70]), r['orig']['rc'], r['orig']['exc'][:60], '| match', r['match'])
