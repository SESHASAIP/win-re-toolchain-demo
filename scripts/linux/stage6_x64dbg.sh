#!/bin/bash
# Linux mode, stage 6: x64dbg's headless.exe under Wine, fed by x64dbg_cmds.sh (log-only breakpoints).
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")/../.."
ROOT=$PWD; W=$ROOT/sandbox/prefix; X=${WIN_RE_TOOLS:-$ROOT/tools}/x64dbg/release/x64/headless.exe
[ -f "$X" ] || { echo "missing $X (official x64dbg snapshot zip -> tools/x64dbg)"; exit 1; }
export WINEPREFIX=$W WINEDEBUG=-all
[ -d "$W/drive_c" ] || wineboot -i >/dev/null 2>&1
cp samples/native/licensecheck.exe "$W/drive_c/licensecheck.exe"
bash scripts/linux/x64dbg_cmds.sh | wine "$X" 2>&1 | tr -d '\r' | grep -E '^\[bp|headless|License|Price|exited' 
