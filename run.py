#!/usr/bin/env python3
"""Single entry point for the Windows RE toolchain demo, in Linux mode or native Windows mode.

  python run.py                          # auto mode, default stages (build + both difftests + pe)
  python run.py --stage all              # every stage
  python run.py --stage 4,5,difftest     # pick stages by number or name
  python run.py --mode windows --setup   # install the Windows toolchain first (scripts/windows/setup.ps1)
  python run.py --list                   # show stages and what each mode runs

--mode auto picks windows on Windows and linux elsewhere. Linux mode = the original Wine-based run
(scripts/linux/*). Windows mode = native tools (scripts/windows/*.ps1, PowerShell 5.1+ or 7).
Each stage's console output is also saved to outputs/<mode>-run/<stage>.txt (gitignored).
"""
import argparse, os, platform, shutil, subprocess, sys, time

ROOT = os.path.dirname(os.path.abspath(__file__))
LIN = os.path.join(ROOT, "scripts", "linux")
WIN = os.path.join(ROOT, "scripts", "windows")
PY = sys.executable

# name: (number, description, linux command, windows script)
STAGES = {
    "build":      ("0", "build samples + rebuilds from source into localbuild/",
                   ["bash", f"{LIN}/build.sh"], "build.ps1"),
    "sandbox":    ("1", "Sandboxie Plus (Windows) / Wine-prefix diff substitute (Linux)",
                   ["bash", f"{LIN}/stage1_sandbox.sh"], "stage1_sandbox.ps1"),
    "process":    ("2", "System Informer view: modules/handles/network (Windows) / Wine API trace (Linux)",
                   ["bash", f"{LIN}/stage2_trace.sh"], "stage2_process.ps1"),
    "pe":         ("3", "PE-bear + pe_dump.py text dump",
                   [PY, os.path.join(ROOT, "scripts", "common", "pe_dump.py"), os.path.join(ROOT, "samples", "native", "licensecheck.exe")],
                   "stage3_pe.ps1"),
    "ilspy":      ("4", "ILSpy (ilspycmd) decompile of the .NET sample",
                   ["bash", f"{LIN}/stage4_ilspy.sh"], "stage4_ilspy.ps1"),
    "cutter":     ("5", "Cutter's rizin + rz-ghidra decompiler, text output",
                   ["bash", f"{LIN}/stage5.sh"], "stage5_cutter.ps1"),
    "x64dbg":     ("6", "x64dbg headless.exe with log-only breakpoints (native on Windows, Wine on Linux)",
                   ["bash", f"{LIN}/stage6_x64dbg.sh"], "stage6_x64dbg.ps1"),
    "rea":        ("7", "REA 7.0.0 + Ghidra 12.2 headless",
                   ["bash", os.path.join(ROOT, "rea-run", "run_rea.sh")], "stage7_rea.ps1"),
    "difftest-dotnet": ("R1", "ILSpy-rebuilt .NET app vs original, 56 inputs", None, None),
    "difftest-native": ("R2", "native rebuild vs stripped original, 56 inputs", None, None),
}
DEFAULT = ["build", "pe", "difftest-dotnet", "difftest-native"]
ALIASES = {"difftest": ["difftest-dotnet", "difftest-native"], "all": list(STAGES),
           "r1": ["difftest-dotnet"], "r2": ["difftest-native"]}
for n, (num, *_rest) in STAGES.items():
    ALIASES[num.lower()] = [n]


def find_powershell():
    for c in ("pwsh", "powershell"):
        p = shutil.which(c)
        if p: return p
    return None


def resolve(spec):
    out = []
    for tok in spec.split(","):
        tok = tok.strip().lower()
        if not tok: continue
        names = ALIASES.get(tok) or ([tok] if tok in STAGES else None)
        if not names: sys.exit(f"unknown stage '{tok}'. Use --list.")
        out += [n for n in names if n not in out]
    return out


def main():
    for st in (sys.stdout, sys.stderr):   # tool output contains box-drawing chars; never die on a cp1252 console
        try: st.reconfigure(errors="replace")
        except Exception: pass
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--mode", choices=["auto", "linux", "windows"], default="auto")
    ap.add_argument("--stage", default=",".join(DEFAULT), help="comma list of stage numbers/names, 'difftest' or 'all'")
    ap.add_argument("--setup", action="store_true", help="Windows: run scripts/windows/setup.ps1 first (add --skip-gui to skip GUI tools)")
    ap.add_argument("--skip-gui", action="store_true", help="with --setup: pass -SkipGui")
    ap.add_argument("--built", action="store_true", help="difftests use localbuild/ binaries (built by the build stage) instead of the committed ones")
    ap.add_argument("--keep-going", action="store_true", help="continue after a failing stage")
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()
    mode = a.mode if a.mode != "auto" else ("windows" if os.name == "nt" else "linux")

    if a.list:
        print(f"auto mode here = {('windows' if os.name == 'nt' else 'linux')}\n")
        for n, (num, desc, lc, ws) in STAGES.items():
            print(f"  {num:>3}  {n:16} {desc}")
            print(f"       {'':16} linux: {' '.join(os.path.relpath(x, ROOT) if x.startswith(ROOT) else os.path.basename(x) for x in lc) if lc else 'python difftest/...'}")
            print(f"       {'':16} windows: {'scripts/windows/' + ws if ws else 'python difftest/...'}")
        print(f"\ndefault --stage {','.join(DEFAULT)}")
        return 0

    if mode == "windows" and os.name != "nt":
        sys.exit("--mode windows must run on Windows (it drives native Windows tools). Use --mode linux here.")
    ps = find_powershell() if mode == "windows" else None
    if mode == "windows" and not ps:
        sys.exit("PowerShell not found")
    logdir = os.path.join(ROOT, "outputs", f"{mode}-run"); os.makedirs(logdir, exist_ok=True)
    print(f"mode={mode} ({platform.system()} {platform.release()}), python {platform.python_version()}" + (f", powershell={ps}" if ps else ""))

    def ps_cmd(script, *extra):
        return [ps, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", os.path.join(WIN, script), *extra]

    if a.setup:
        if mode != "windows": sys.exit("--setup is for Windows mode; for Linux see README 'Linux mode quickstart'.")
        r = subprocess.run(ps_cmd("setup.ps1", *(["-SkipGui"] if a.skip_gui else [])), cwd=ROOT)
        if r.returncode: print(f"setup.ps1 exit code {r.returncode}"); return r.returncode

    results = []
    for name in resolve(a.stage):
        num, desc, lc, ws = STAGES[name]
        if name.startswith("difftest"):
            script = "run_dotnet_diff.py" if name.endswith("dotnet") else "run_native_diff.py"
            cmd = [PY, os.path.join(ROOT, "difftest", script), "--mode", mode] + (["--built"] if a.built else [])
        elif mode == "linux":
            cmd = lc
        else:
            cmd = ps_cmd(ws)
        print(f"\n######## [{mode}] stage {num} {name}: {desc}\n$ {' '.join(cmd)}", flush=True)
        t0 = time.time()
        with open(os.path.join(logdir, f"{num}_{name}.txt"), "w", encoding="utf-8", errors="replace") as log:
            p = subprocess.Popen(cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            for raw in p.stdout:
                line = raw.decode("utf-8", errors="replace")
                sys.stdout.write(line); sys.stdout.flush(); log.write(line)
            rc = p.wait()
        results.append((num, name, rc, time.time() - t0))
        if rc and not a.keep_going:
            break
    print("\n######## summary")
    for num, name, rc, dt in results:
        print(f"  {num:>3} {name:16} {'OK' if rc == 0 else 'FAILED rc=' + str(rc):14} {dt:6.1f}s")
    print(f"logs: {os.path.relpath(logdir, ROOT)}/")
    return 0 if all(r[2] == 0 for r in results) else 1


if __name__ == "__main__":
    sys.exit(main())
