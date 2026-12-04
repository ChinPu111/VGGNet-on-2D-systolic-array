#!/bin/bash
cd "$(dirname "$0")/.."
iverilog -g2012 -c sim/part1.f -o core_tb.vvp
