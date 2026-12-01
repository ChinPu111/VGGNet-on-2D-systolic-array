#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f core_tb.vvp ]; then
  echo "[run_part1] core_tb.vvp not found, run sim/compile_part1.sh first"
  exit 1
fi

echo "[run_part1] vvp -n core_tb.vvp $*"
vvp -n core_tb.vvp "$@"
echo "[run_part1] waveform: core_tb.vcd (tracked by git, undo with: git restore core_tb.vcd)"
