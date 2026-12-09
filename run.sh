#!/bin/sh
# Linux/macOS wrapper: ./run.sh [run.py options], e.g. ./run.sh --stage difftest
cd "$(dirname "$0")" && exec python3 run.py "$@"
