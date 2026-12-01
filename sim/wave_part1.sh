#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f core_tb.vcd ]; then
  echo "[wave_part1] core_tb.vcd not found, run sim/run_part1.sh first"
  exit 1
fi

echo "[wave_part1] gtkwave core_tb.vcd"
gtkwave core_tb.vcd > /dev/null 2>&1 &
