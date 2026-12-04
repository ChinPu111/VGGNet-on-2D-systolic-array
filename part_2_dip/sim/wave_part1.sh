#!/bin/bash
cd "$(dirname "$0")/.."
gtkwave core_tb.vcd &
