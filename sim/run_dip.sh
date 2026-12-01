#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f core_dip_tb.vvp ]; then
  echo "[run_dip] core_dip_tb.vvp not found, run sim/compile_dip.sh first"
  exit 1
fi
if [ ! -f tb/dip/data/Y3_golden.txt ]; then
  echo "[run_dip] tb/dip/data is empty, run sim/gen_dip.sh first"
  exit 1
fi

echo "[run_dip] vvp -n core_dip_tb.vvp $*"
vvp -n core_dip_tb.vvp "$@"
echo "[run_dip] waveform: core_dip_tb.vcd"
