# Read the DDR controller's ECC CSRs through its embedded JTAG Avalon master.
# This script issues Avalon reads only; it never writes a CSR or DDR memory.
# Two-master images (calibration debug on): dmaster is first, if_csr_m0
# second. Images built with DDR_SEQ_DEBUG=0 have no dmaster, so the CSR master
# is the only one (that layout is UNVERIFIED on hardware until first read).
set master_paths [get_service_paths master]
switch -- [llength $master_paths] {
    1 { set csr_master [lindex $master_paths 0] }
    2 { set csr_master [lindex $master_paths 1]
        if {[string first "#1)/phy_1/master" $csr_master] < 0} {
            error "Second master path does not match the verified EMIF CSR master: $csr_master"
        } }
    default { error "Expected one or two DDR JTAG masters; found [llength $master_paths]" }
}
if {![regexp {/phy_[0-9]+/master} $csr_master]} {
    error "Master path is not an EMIF CSR master: $csr_master"
}

# Generated Qsys map: p0 CSR at 0x0000, c0 controller CSR at 0x0400.
# The CSR register indices 0x130..0x134 are 32-bit words, so c0 ECC regs
# occupy byte addresses 0x04c0..0x04d0.
open_service master $csr_master
set failed [catch {master_read_32 $csr_master 0x04c0 5} registers]
close_service master $csr_master
if {$failed} {
    error "Read-only ECC CSR transaction failed: $registers"
}
if {[llength $registers] != 5} {
    error "Expected five ECC CSR words; received: $registers"
}

set control [lindex $registers 0]
if {[expr {$control & 0x13}] != 0x13} {
    error "Controller ECC/auto-correction/interrupt-enable bits unexpected: $control"
}

set report [list "timestamp=[clock format [clock seconds] -format %Y-%m-%dT%H:%M:%S%z]" "service=$csr_master"]
foreach {name address value} {
    control 0x04c0 0
    status 0x04c4 1
    error_address 0x04c8 2
    correction_dropped_address 0x04cc 3
    controller_config 0x04d0 4
} {
    lappend report [format "ECC_CSR_%s address=%s value=%s" $name $address [lindex $registers $value]]
}
foreach line $report { puts $line }

set repo_root [file normalize [file join [file dirname [info script]] .. .. ..]]
set log_path [file join $repo_root build ecc-csr-investigation hardware-readback.log]
file mkdir [file dirname $log_path]
set log [open $log_path a]
foreach line $report { puts $log $line }
close $log
puts "ECC_CSR_READBACK_LOG=$log_path"
