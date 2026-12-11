# Read the completed full-span address-signature/March C- report over Virtual JTAG.
# Run: make reference-ddr-comprehensive-read
package require ::quartus::jtag
package require ::quartus::insystem_source_probe
source [file join [file dirname [info script]] ddr_probe_codec.tcl]

set hardwares [get_hardware_names]
if {[llength $hardwares] == 0} { error "No JTAG hardware found" }
set hardware [lindex $hardwares 0]
set devices [get_device_names -hardware_name $hardware]
if {[llength $devices] == 0} { error "No JTAG device found on $hardware" }
set device [lindex $devices 0]

# Quartus 25.1 exposes source/probe inventory correctly before open_device;
# device_lock makes this inventory invalid on the FT232H MPSSE cable.
set instances [get_insystem_source_probe_instance_info \
    -hardware_name $hardware -device_name $device]
    set expected_widths [dict create 0 511 1 511 2 511 3 511 4 301]
set indices [dict create]
foreach instance $instances {
    set name [lindex $instance 3]
    if {[regexp {_(0|1|2|3|4)(?:_inst)?$} $name -> number] &&
        [dict exists $expected_widths $number]} {
        set width [dict get $expected_widths $number]
        if {[lindex $instance 2] != $width} {
            error "March probe $name width is [lindex $instance 2], expected $width"
        }
        dict set indices $number [lindex $instance 0]
    }
}
if {[dict size $indices] != 5} {
    error "Expected five March diagnostic probes, got [dict size $indices]: $instances"
}

open_device -hardware_name $hardware -device_name $device
set probe_started 0
if {[catch {
    start_insystem_source_probe -hardware_name $hardware -device_name $device
    set probe_started 1
    set value 0
    foreach {number shift} {0 0 1 511 2 1022 3 1533 4 2044} {
        set raw [read_probe_data -instance_index [dict get $indices $number] -value_in_hex]
        set part [hex_to_bigint $raw]
        set value [expr {$value | ($part << $shift)}]
    }

    set done [expr {$value & 1}]
    set fail [expr {($value >> 1) & 1}]
    set code [expr {($value >> 2) & 15}]
    set phase [expr {($value >> 6) & 7}]
    set current_word [expr {($value >> 9) & ((1 << 26) - 1)}]
    set event_valid [expr {($value >> 35) & 1}]
    set event_word [expr {($value >> 36) & ((1 << 26) - 1)}]
    set event_data_valid [expr {($value >> 62) & 1}]
    set mismatch_valid [expr {($value >> 63) & 1}]
    set mismatch_word [expr {($value >> 64) & ((1 << 26) - 1)}]
    set expected [expr {($value >> 90) & ((1 << 512) - 1)}]
    set observed [expr {($value >> 602) & ((1 << 512) - 1)}]
    set first_irq_valid [expr {($value >> 1114) & 1}]
    set first_irq_word [expr {($value >> 1115) & ((1 << 26) - 1)}]
    set mismatch_count [expr {($value >> 1141) & 0xffffffff}]
    set ecc_status_count [expr {($value >> 1173) & 0xffffffff}]
    set irq_count [expr {($value >> 1205) & 0xffffffff}]
    set phase_mask [expr {($value >> 1237) & 0xff}]
    set region_mask [expr {($value >> 1245) & 0xffff}]
    set init_done [expr {($value >> 1645) & 1}]
    set cal_success [expr {($value >> 1646) & 1}]
    set cal_fail [expr {($value >> 1647) & 1}]
    set fatal_code [expr {($value >> 1648) & 15}]
    set log_count [expr {($value >> 2180) & 31}]
    set log_overflow [expr {($value >> 2185) & 1}]
    set bad_map_ready [expr {($value >> 2323) & 1}]
    set bad_page_count [expr {($value >> 2324) & ((1 << 21) - 1)}]
    puts [format "done=%d fail=%d first_event_code=%d fatal_code=%d phase=%d current_byte=0x%08x" \
        $done $fail $code $fatal_code $phase [expr {$current_word << 6}]]
    puts [format "cal_init_done=%d cal_success=%d cal_fail=%d" \
        $init_done $cal_success $cal_fail]
    puts [format "mismatch_words=%u read_ecc_words=%u ecc_interrupt_edges=%u phase_error_mask=0x%02x region_error_mask=0x%04x" \
        $mismatch_count $ecc_status_count $irq_count $phase_mask $region_mask]
    puts [format "bad_page_map_ready=%d unique_bad_pages=%u" \
        $bad_map_ready $bad_page_count]
    if {$event_valid} {
        puts [format "first_event_byte=0x%08x event_read_data_valid=%d" \
            [expr {$event_word << 6}] $event_data_valid]
    }
    set last_irq_valid [expr {($value >> 2186) & 1}]
    if {$last_irq_valid} {
        set last_irq_word [expr {($value >> 2187) & ((1 << 26) - 1)}]
        set last_irq_phase [expr {($value >> 2213) & 7}]
        set last_irq_data_valid [expr {($value >> 2216) & 1}]
        set last_irq_ecc_status [expr {($value >> 2217) & 15}]
        puts [format "last_ecc_event_byte=0x%08x phase=%d read_data_valid=%d avl_error=0x%x" \
            [expr {$last_irq_word << 6}] $last_irq_phase $last_irq_data_valid \
            $last_irq_ecc_status]
    }
    set last_mismatch_valid [expr {($value >> 2221) & 1}]
    if {$last_mismatch_valid} {
        set last_mismatch_word [expr {($value >> 2222) & ((1 << 26) - 1)}]
        set last_mismatch_phase [expr {($value >> 2248) & 7}]
        set last_mismatch_mask [expr {($value >> 2251) & ((1 << 64) - 1)}]
        set last_mismatch_bits [expr {($value >> 2315) & 255}]
        puts [format "last_mismatch_byte=0x%08x phase=%d byte_mask=0x%s bit_mask=0x%02x" \
            [expr {$last_mismatch_word << 6}] $last_mismatch_phase \
            [bigint_to_hex $last_mismatch_mask 16] $last_mismatch_bits]
    }
    if {$first_irq_valid} {
        puts [format "first_ecc_interrupt_byte=0x%08x" [expr {$first_irq_word << 6}]]
    }
    if {$mismatch_valid} {
        puts [format "first_mismatch_byte=0x%08x" [expr {$mismatch_word << 6}]]
        puts "first_expected=0x[bigint_to_hex $expected 128]"
        puts "first_observed=0x[bigint_to_hex $observed 128]"
    }
    set phase_counts {}
    for {set i 0} {$i < 8} {incr i} {
        lappend phase_counts [expr {($value >> (1261 + 16*$i)) & 0xffff}]
    }
    set region_counts {}
    for {set i 0} {$i < 16} {incr i} {
        lappend region_counts [expr {($value >> (1389 + 16*$i)) & 0xffff}]
    }
    puts "mismatch_words_by_phase=$phase_counts"
    puts "mismatch_words_by_256MiB_region=$region_counts"
    puts [format "mismatch_log_entries=%d overflow=%d" $log_count $log_overflow]
    for {set i 0} {$i < $log_count && $i < 16} {incr i} {
        set entry [expr {($value >> (1652 + 33*$i)) & ((1 << 33) - 1)}]
        set log_status [expr {$entry & 15}]
        set log_word [expr {($entry >> 4) & ((1 << 26) - 1)}]
        set log_phase [expr {($entry >> 30) & 7}]
        puts [format "mismatch_log_%02d phase=%d word=0x%07x byte=0x%08x ecc=0x%x" \
            $i $log_phase $log_word [expr {$log_word << 6}] $log_status]
    }
} message options]} {
    if {$probe_started} { end_insystem_source_probe }
    close_device
    return -options $options $message
}
end_insystem_source_probe
close_device
