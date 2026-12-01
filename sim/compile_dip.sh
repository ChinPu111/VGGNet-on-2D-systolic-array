#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

echo "[compile_dip] iverilog -g2012 -c sim/dip.f -o core_dip_tb.vvp"
iverilog -g2012 -c sim/dip.f -o core_dip_tb.vvp
echo "[compile_dip] done"
