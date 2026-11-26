# ModelSim console: source {absolute/path/to/verification/run_part1.do}
# Production driver: compiles real basic RTL, never the self-test fixtures.
onerror {quit -code 1}
proc finish_part1 {} {
    set passed 0
    catch {set passed [examine -radix unsigned sim:/core_tb/completed]}
    if {$passed eq "1"} {quit -code 0} else {quit -code 1}
}
onbreak {finish_part1}
set here [file dirname [file normalize [info script]]]
if {![info exists REPO_ROOT]} {set REPO_ROOT [file normalize [file join $here .. .. ..]]}
if {![info exists DATA_DIR]} {set DATA_DIR [file join $REPO_ROOT tb core data]}
if {![info exists VECTOR_DIR]} {set VECTOR_DIR [file join $here generated]}
if {![info exists RESULT_DIR]} {set RESULT_DIR [file join $here simulation part1]}
if {![info exists EXTRA_ARGS]} {set EXTRA_ARGS [list]}
if {![info exists PARAMETERS]} {set PARAMETERS [list]}
set RESULT_DIR [file normalize $RESULT_DIR]
file mkdir $RESULT_DIR
cd $RESULT_DIR
if {![file isdirectory work]} {vlib work}
vmap work work
set sources [list [file join $REPO_ROOT tb core core_tb_v2.tb]]
foreach name {core.v corelet.v L0.v OFIFO.v mac_array.v sfp.v cell/mac.v cell/mac_row.v cell/mac_tile.v cell/fifo_depth64.v mem/sram_32b_w2048.v mem/sram_128b_w2048.v} {
    lappend sources [file join $REPO_ROOT rtl $name]
}
vlog -sv {*}$sources
vsim -onfinish stop -voptargs=+acc {*}$PARAMETERS work.core_tb \
    "+DATA_DIR=[file normalize $DATA_DIR]" "+VECTOR_DIR=[file normalize $VECTOR_DIR]" \
    "+OUTPUT_DIR=$RESULT_DIR" {*}$EXTRA_ARGS
run -all
finish_part1
