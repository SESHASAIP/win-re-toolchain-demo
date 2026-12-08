# Paths are relative to the repo root (located from this file). Override GHIDRA_INSTALL_DIR / JAVA_HOME if installed elsewhere.
WIN_RE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GHIDRA_INSTALL_DIR="${GHIDRA_INSTALL_DIR:-$WIN_RE_ROOT/tools/ghidra/ghidra_12.2_PUBLIC}"
export JAVA_HOME="${JAVA_HOME:-$WIN_RE_ROOT/tools/jdk25}"
export PATH=$JAVA_HOME/bin:$PATH
export PATH="$WIN_RE_ROOT/rea-run/node_modules/.bin:$PATH"
