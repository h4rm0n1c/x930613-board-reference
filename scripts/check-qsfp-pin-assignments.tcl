# Software-only assignment-database check, before the expensive compile.
# QSF's parser does not implement ordinary Tcl quoting: braces become part of
# a target name. Check real Quartus assignments, not a Tcl/shlex approximation.
package require ::quartus::project
if {[llength $argv] != 1} {error "usage: PROJECT"}
project_open [file normalize [lindex $argv 0]] -revision catapult_diag
set qsfp_location_count 0
foreach {qsfp_signal qsfp_positive qsfp_negative} {
    qsfp0_tx {U4 R4 N4 L4} {U3 R3 N3 L3}
    qsfp0_rx {V2 T2 P2 M2} {V1 T1 P1 M1}
    qsfp1_tx {J4 G4 E4 C4} {J3 G3 E3 C3}
    qsfp1_rx {K2 H2 F2 D2} {K1 H1 F1 D1}
} {
    for {set qsfp_index 0} {$qsfp_index < 4} {incr qsfp_index} {
        set qsfp_node [format {%s[%d]} $qsfp_signal $qsfp_index]
        foreach {qsfp_suffix qsfp_pins} [list "" $qsfp_positive "(n)" $qsfp_negative] {
            set qsfp_target "${qsfp_node}${qsfp_suffix}"
            set qsfp_expected "PIN_[lindex $qsfp_pins $qsfp_index]"
            set qsfp_actual [get_location_assignment -to $qsfp_target]
            if {$qsfp_actual ne $qsfp_expected} {
                error "QSFP assignment $qsfp_target expected $qsfp_expected, got '$qsfp_actual'"
            }
            incr qsfp_location_count
        }
        set qsfp_standard [get_instance_assignment -name IO_STANDARD -to $qsfp_node]
        if {$qsfp_standard ne "1.5-V PCML"} {
            error "QSFP I/O standard $qsfp_node expected 1.5-V PCML, got '$qsfp_standard'"
        }
    }
}
foreach {qsfp_target qsfp_expected} {qsfp_refclk PIN_T7 qsfp_refclk(n) PIN_T6} {
    if {[get_location_assignment -to $qsfp_target] ne $qsfp_expected} {
        error "QSFP reference-clock pin mismatch: $qsfp_target"
    }
    incr qsfp_location_count
}
if {[get_instance_assignment -name IO_STANDARD -to qsfp_refclk] ne "LVDS"} {
    error "QSFP reference-clock standard mismatch"
}
if {$qsfp_location_count != 34} {error "Expected 34 QSFP locations"}
project_close
puts "QSFP_PIN_ASSIGNMENTS_PASS locations=34 io_standards=17"
