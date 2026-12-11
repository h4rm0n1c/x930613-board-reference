# Read the frozen first-failure record over Quartus Virtual JTAG.
# Run: quartus_stp -t hardware/ddr3_bringup/scripts/read_ddr_diagnostic.tcl
package require ::quartus::jtag
package require ::quartus::insystem_source_probe
source [file join [file dirname [info script]] ddr_probe_codec.tcl]

set hardware_names [get_hardware_names]
if {[llength $hardware_names] == 0} { error "No JTAG hardware found" }
set hardware [lindex $hardware_names 0]
set devices [get_device_names -hardware_name $hardware]
if {[llength $devices] == 0} { error "No JTAG device found on $hardware" }
set device [lindex $devices 0]

set probe_started 0
set device_open 0
if {[catch {
    after 1000
    set instances [get_insystem_source_probe_instance_info \
        -hardware_name $hardware -device_name $device]
    set indices [dict create]
    # Quartus exposes these instance IDs as the final hierarchy suffixes
    # (_low, _mid, high), not the RTL instance_id parameter strings.
    set expected_widths [dict create _low 511 _mid 511 high 68]
    foreach instance $instances {
        set name [lindex $instance 3]
        if {[dict exists $expected_widths $name]} {
            set width [dict get $expected_widths $name]
            if {[lindex $instance 2] != $width} {
                error "Diagnostic probe $name width is [lindex $instance 2], expected $width"
            }
            dict set indices $name [lindex $instance 0]
        }
    }
    if {[dict size $indices] != 3} { error "All three DDR diagnostic probes are not present" }

    open_device -hardware_name $hardware -device_name $device
    set device_open 1
    start_insystem_source_probe -hardware_name $hardware -device_name $device
    set probe_started 1
    set value 0
    foreach {name shift} {_low 0 _mid 511 high 1022} {
        set raw [read_probe_data -instance_index [dict get $indices $name] -value_in_hex]
        set part [hex_to_bigint $raw]
        set value [expr {$value | ($part << $shift)}]
    }
    set mask26 [expr {(1 << 26) - 1}]
    set mask512 [expr {(1 << 512) - 1}]
    set done [expr {$value & 1}]
    set fail [expr {($value >> 1) & 1}]
    set code [expr {($value >> 2) & 15}]
    set progress [expr {($value >> 6) & $mask26}]
    set address [expr {($value >> 32) & $mask26}]
    set expected [expr {($value >> 58) & $mask512}]
    set observed [expr {($value >> 570) & $mask512}]
    set ecc [expr {($value >> 1082) & 15}]
    set ecc_interrupt [expr {($value >> 1086) & 1}]
    set init_done [expr {($value >> 1087) & 1}]
    set cal_success [expr {($value >> 1088) & 1}]
    set cal_fail [expr {($value >> 1089) & 1}]
    set reasons [dict create 0 none 1 compare_mismatch 2 ecc 3 calibration 4 write_timeout 5 read_timeout]
    set reason [expr {[dict exists $reasons $code] ? [dict get $reasons $code] : "reserved"}]
    puts [format "done=%d fail=%d reason=%s code=%d progress_word=0x%07x failure_word=0x%07x failure_byte=0x%08x" \
        $done $fail $reason $code $progress $address [expr {$address << 6}]]
    puts "expected=0x[bigint_to_hex $expected 128]"
    puts "observed=0x[bigint_to_hex $observed 128]"
    puts [format "ecc_error=0x%x ecc_interrupt=%d init_done=%d cal_success=%d cal_fail=%d" \
        $ecc $ecc_interrupt $init_done $cal_success $cal_fail]
} message options]} {
    if {$probe_started} { end_insystem_source_probe }
    if {$device_open} { close_device }
    return -options $options $message
}
end_insystem_source_probe
set probe_started 0
close_device
