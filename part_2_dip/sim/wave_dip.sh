#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f core_dip_tb.vcd ]; then
  echo "[wave_dip] core_dip_tb.vcd not found, run sim/run_dip.sh first"
  exit 1
fi

echo "[wave_dip] gtkwave core_dip_tb.vcd"
gtkwave core_dip_tb.vcd > /dev/null 2>&1 &
