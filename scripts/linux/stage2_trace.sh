#!/bin/bash
# Linux mode, stage 2 (System Informer substitute; System Informer itself crashes under Wine):
# a Wine API trace of the sample, filtered to loaded DLLs, file/registry/network calls made from inside
# the exe image (return address 0x14000xxxx).
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")/../.."
ROOT=$PWD; W=$ROOT/sandbox/prefix; R=$ROOT/outputs/linux/trace; mkdir -p "$R"
export WINEPREFIX=$W WINEDLLOVERRIDES="mscoree,mshtml="
[ -d "$W/drive_c" ] || WINEDEBUG=-all wineboot -i >/dev/null 2>&1
cp samples/native/licensecheck.exe "$W/drive_c/licensecheck.exe"
python3 -c "import socket;s=socket.socket();s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1);s.bind(('127.0.0.1',8089));s.listen(1);s.settimeout(30);c,a=s.accept();print('TCP payload:',c.recv(200))" &
sleep 0.5
WINEDEBUG=+relay,+loaddll,+winsock,+reg wine 'C:\licensecheck.exe' 2ABC-1234-0F0F-91B6 60 > "$R/trace.stdout" 2> "$R/trace.log"
wait
echo "trace lines: $(wc -l < "$R/trace.log")"
echo "--- DLLs loaded"; grep -o 'Loaded L"[^"]*"' "$R/trace.log" | sort -u
echo "--- API calls returning into the exe image"
grep -E 'Call (KERNEL32|kernel32|advapi32|shell32|ws2_32)\.' "$R/trace.log" | grep -E 'ret=1400' | grep -E 'Reg|SHGetFolder|CreateFile|WriteFile|connect|send|socket|inet_addr|htons' | sed 's/^[0-9a-f]*://'
