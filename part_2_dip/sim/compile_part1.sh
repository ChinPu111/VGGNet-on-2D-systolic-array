#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

echo "[compile_part1] iverilog -g2012 -c sim/part1.f -o core_tb.vvp"
iverilog -g2012 -c sim/part1.f -o core_tb.vvp
echo "[compile_part1] done"
