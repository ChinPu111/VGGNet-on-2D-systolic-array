#!/bin/bash
cd "$(dirname "$0")/.."
gtkwave core_dip_tb.vcd &
