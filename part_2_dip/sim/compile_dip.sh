#!/bin/bash
cd "$(dirname "$0")/.."
iverilog -g2012 -c sim/dip.f -o core_dip_tb.vvp
