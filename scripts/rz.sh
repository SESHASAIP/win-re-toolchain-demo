#!/bin/sh
# Repo root = parent of this script's directory (symlinks resolved).
D="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)/tools/cutter-root"
export LD_LIBRARY_PATH=$D/usr/lib:$LD_LIBRARY_PATH
exec $D/usr/bin/$(basename $0 .sh | sed 's/^rzw-//') "$@"
