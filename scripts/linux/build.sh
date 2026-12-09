#!/bin/bash
# Linux mode: build both sample apps and both rebuilds from source into localbuild/ (gitignored).
# The committed binaries in samples/ and rebuild/ are left untouched; they are the analysed targets
# whose addresses the stage 5/6 scripts refer to. Test the fresh builds with the difftests' --built flag.
#   needs: x86_64-w64-mingw32-gcc (apt: gcc-mingw-w64-x86-64), .NET 10 SDK (tools/dotnet or PATH)
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/../.."
ROOT=$PWD; OUT=$ROOT/localbuild
mkdir -p "$OUT/native" "$OUT/dotnet"
CC=${CC:-x86_64-w64-mingw32-gcc}; STRIP=${STRIP:-x86_64-w64-mingw32-strip}
echo "== native sample + rebuild ($CC)"
$CC -O1 -o "$OUT/native/licensecheck_symbols.exe" samples/native/licensecheck.c -lws2_32 -ladvapi32 -lshell32
$STRIP -o "$OUT/native/licensecheck.exe" "$OUT/native/licensecheck_symbols.exe"
$CC -O1 -o "$OUT/native/licensecheck_rebuild.exe" rebuild/native/licensecheck_rebuild.c -lws2_32 -ladvapi32 -lshell32
ls -l "$OUT/native"
DN=dotnet
[ -x "${WIN_RE_TOOLS:-$ROOT/tools}/dotnet/dotnet" ] && { export DOTNET_ROOT="${WIN_RE_TOOLS:-$ROOT/tools}/dotnet"; DN=$DOTNET_ROOT/dotnet; }
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
echo "== .NET sample ($($DN --version))"
$DN build -c Release samples/dotnet/LicenseCheckNet -o "$OUT/dotnet/orig" -nologo -v q
echo "== .NET rebuild from ILSpy's project (unedited)"
$DN build -c Release rebuild/dotnet_from_ilspy -o "$OUT/dotnet/rebuild" -nologo -v q
echo "BUILD_OK -> $OUT"
