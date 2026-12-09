#!/bin/bash
# Linux mode, stage 4: ILSpy CLI decompile of the .NET sample (single file + full project).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/../.."
export PATH="$HOME/.dotnet/tools:$PATH" DOTNET_CLI_TELEMETRY_OPTOUT=1
[ -x "${WIN_RE_TOOLS:-$PWD/tools}/dotnet/dotnet" ] && export DOTNET_ROOT="${WIN_RE_TOOLS:-$PWD/tools}/dotnet" PATH="${WIN_RE_TOOLS:-$PWD/tools}/dotnet:$PATH"
command -v ilspycmd >/dev/null || { echo "ilspycmd missing: dotnet tool install -g ilspycmd"; exit 1; }
O=outputs/linux/04_ilspy; mkdir -p "$O"
ilspycmd samples/dotnet/bin/LicenseCheckNet.dll
ilspycmd -p -o "$O/project" samples/dotnet/bin/LicenseCheckNet.dll >/dev/null && echo "project written to $O/project"
