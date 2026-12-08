#!/bin/bash
cd "$(dirname "$(readlink -f "$0")")"; . ./env.sh
ROOT="$(cd .. && pwd)"
E=$ROOT/samples/native/licensecheck.exe; O=$ROOT/outputs/07_rea
mkdir -p $O; SNAP=$ROOT/rea-run/licensecheck.snapshot
r(){ n=$1; shift; echo "### rea $*" > $O/$n.cmd; s=$(date +%s); timeout 600 rea "$@" --json > $O/$n.json 2> $O/$n.err; echo "$n rc=$? $(( $(date +%s)-s ))s"; }
r 01_inspect_pe_imports inspect-pe-imports $E
r 02_search_strings search $E LicenseCheck --provider ghidra --snapshot $SNAP
r 03_trace_keyformat trace $E "%4x-%4x-%4x-%4x" --provider ghidra --snapshot $SNAP
r 04_function_validate function $E 0x1400016f1 --provider ghidra --snapshot $SNAP
r 05_function_checksum function $E 0x1400016d0 --provider ghidra --snapshot $SNAP
r 06_function_discount function $E 0x140001788 --provider ghidra --snapshot $SNAP
r 07_trace_registry trace $E "Software\\LicenseCheckDemo" --provider ghidra --snapshot $SNAP
r 08_managed_members inspect-managed-members $ROOT/samples/dotnet/bin/LicenseCheckNet.dll
r 09_guided_workflows guided-workflows
echo ALL_DONE
