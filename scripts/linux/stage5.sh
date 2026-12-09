#!/bin/bash
cd "$(dirname "$(readlink -f "$0")")/../.."
RZ=scripts/linux/rzw-rizin; E=samples/native/licensecheck.exe
run(){ echo; echo "### rizin> $1"; $RZ -q -e scr.color=0 -e asm.bytes=false -c "e ghidra.sleighhome=$PWD/tools/cutter-root/usr/lib/rizin/plugins/rz_ghidra_sleigh; aaa; $1" $E 2>/dev/null | sed 's/\x1b\[[0-9;]*[mK]//g'; }
echo "STAGE 5 - Cutter v2.5.0 (official AppImage). Text output from the SAME engine Cutter embeds: rizin 0.9.1 + rz-ghidra (Ghidra decompiler) extracted from the AppImage."
echo "Target: samples/native/licensecheck.exe (STRIPPED - no function names). Functions located via string cross-references."
run 'afl~?'
run 'axt @ str.4x__4x__4x__4x'
run 'axt @ str.Price_for__d_seats:__d_cents_n'
run 'axt @ str.Software_LicenseCheckDemo'
run 'axt @ str.127.0.0.1'
run 'pdf @ 0x1400016d0'
run 'pdg @ 0x1400016d0'
run 'pdg @ 0x1400016f1'
run 'pdg @ 0x140001788'
run 'pdg @ fcn.1400017cf'
run 'pdg @ fcn.140001600'
