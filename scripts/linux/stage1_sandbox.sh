#!/bin/bash
# Linux mode, stage 1 (Sandboxie substitute): run the sample in a throwaway Wine prefix and diff the
# prefix's files and registry before/after, with a listener on 127.0.0.1:8089 for the TCP side effect.
# Uses the gitignored sandbox/prefix, writes snapshots to outputs/linux/sandbox/ and prints the diff. The committed evidence in sandbox/ is
# from the original run.
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")/../.."
ROOT=$PWD; W=$ROOT/sandbox/prefix; R=$ROOT/outputs/linux/sandbox; mkdir -p "$R"
export WINEPREFIX=$W WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="
[ -d "$W/drive_c" ] || wineboot -i >/dev/null 2>&1
cp samples/native/licensecheck.exe "$W/drive_c/licensecheck.exe"
wineserver -w
snap(){ (cd "$W" && find drive_c -type f -printf '%P %s\n' | sort) > "$R/$1.files"; cp "$W/user.reg" "$R/$1.user.reg"; cp "$W/system.reg" "$R/$1.system.reg"; }
snap before
python3 - "$R/listener.log" <<'PY' &
import socket, sys
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", 8089)); s.listen(1); s.settimeout(30)
try:
    c, a = s.accept(); d = c.recv(200); open(sys.argv[1], "w").write(f"connection from {a[0]}:{a[1]} -> {d!r}\n")
except Exception as e:
    open(sys.argv[1], "w").write(f"no connection ({e})\n")
PY
sleep 0.5
wine 'C:\licensecheck.exe' 2ABC-1234-0F0F-91B6 60 | tee "$R/run.stdout"
wait; wineserver -w
snap after
echo "--- new/changed files"; diff "$R/before.files" "$R/after.files" | grep '^>' | grep -vi 'fonts\|\.cache'
echo "--- registry (HKCU) lines added"; diff "$R/before.user.reg" "$R/after.user.reg" | grep '^>' | grep -i -A0 'LicenseCheck\|Activated\|"Tier"'
echo "--- TCP"; cat "$R/listener.log"
