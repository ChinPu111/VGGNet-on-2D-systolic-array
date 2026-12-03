#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

echo "[gen_dip] python3 python/dip/gen_dip_data.py"
python3 python/dip/gen_dip_data.py > /dev/null
echo "[gen_dip] stimulus and golden files written to tb/dip/data"
