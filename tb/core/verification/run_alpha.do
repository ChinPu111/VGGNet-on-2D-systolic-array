# ModelSim: source {absolute/path/to/verification/run_alpha.do}
# Real start/done RTL sources must be supplied in RTL_SOURCES. Basic core ports
# do not match. Set DATA_CHECK_ONLY=1 for standalone structural file validation.
# No reference-core or fault fixture is ever included by this production script.
onerror {quit -code 1}
proc finish_alpha {} {
    set passed 0
    catch {set passed [examine -radix unsigned sim:/core_alpha_tb/completed]}
    if {$passed eq "1"} {quit -code 0} else {quit -code 1}
}
onbreak {finish_alpha}
set here [file dirname [file normalize [info script]]]
if {![info exists REPO_ROOT]} {set REPO_ROOT [file normalize [file join $here .. .. ..]]}
if {![info exists DATA_DIR]} {set DATA_DIR [file join $REPO_ROOT tb core data]}
if {![info exists VECTOR_DIR]} {set VECTOR_DIR [file join $here generated]}
if {![info exists RESULT_DIR]} {set RESULT_DIR [file join $here simulation alpha]}
if {![info exists DATA_CHECK_ONLY]} {set DATA_CHECK_ONLY 0}
if {![info exists EXTRA_ARGS]} {set EXTRA_ARGS [list]}
if {![info exists PARAMETERS]} {set PARAMETERS [list]}
if {![info exists VLOG_ARGS]} {set VLOG_ARGS [list]}
if {!$DATA_CHECK_ONLY && (![info exists RTL_SOURCES] || ![llength $RTL_SOURCES])} {
    puts stderr "ALPHA_RTL_SOURCES_REQUIRED: set RTL_SOURCES to the verified start/done RTL file list; basic instruction RTL is incompatible. Or set DATA_CHECK_ONLY 1."
    quit -code 1
}
set RESULT_DIR [file normalize $RESULT_DIR]
file mkdir $RESULT_DIR
cd $RESULT_DIR
if {![file isdirectory work]} {vlib work}
vmap work work
set tb_file [file join $REPO_ROOT tb core core_alpha.tb]
if {$DATA_CHECK_ONLY} {
    vlog -sv $tb_file
    lappend EXTRA_ARGS +DATA_CHECK_ONLY
} else {
    vlog -sv +define+ALPHA_TEAM_CORE {*}$VLOG_ARGS $tb_file {*}$RTL_SOURCES
}
vsim -onfinish stop -voptargs=+acc {*}$PARAMETERS work.core_alpha_tb \
    "+DATA_DIR=[file normalize $DATA_DIR]" "+VECTOR_DIR=[file normalize $VECTOR_DIR]" \
    "+OUTPUT_DIR=$RESULT_DIR" {*}$EXTRA_ARGS
run -all
finish_alpha
