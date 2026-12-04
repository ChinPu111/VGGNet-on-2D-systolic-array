#!/bin/bash
cd "$(dirname "$0")/.."
vvp -n core_dip_tb.vvp "$@"
