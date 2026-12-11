# Read the currently loaded dual-HIP probe over Quartus Virtual JTAG.
# Run: quartus_stp -t hardware/pcie_x1_bringup/scripts/read_dual_probe_status.tcl
package require ::quartus::jtag

set hardware [lindex [get_hardware_names] 0]
set device [lindex [get_device_names -hardware_name $hardware] 0]
open_device -hardware_name $hardware -device_name $device
device_lock -timeout 10000

after 1500
for {set sample 1} {$sample <= 5} {incr sample} {
    if {$sample > 1} { after 1100 }
    foreach {name instruction} {PCIe1 1 PCIe2 2} {
        device_virtual_ir_shift -instance_index 0 -ir_value $instruction -no_captured_ir_value
        set raw [device_virtual_dr_shift -instance_index 0 -length 64 -value_in_hex]
        if {[scan $raw %x status] != 1} {
            error "Could not parse $name virtual JTAG status: $raw"
        }
        set pcie_status [expr {$status & 0x0fffffff}]
        set refclk_hz [expr {($status >> 28) & 0xffffffff}]
        puts [format "sample=%d %s raw=0x%016s REFCLK_COUNT_1S=%u NPOR_N=%d PERST_N=%d RX_SIGNAL_DETECT=0x%02X RX_CDR_LOCK=0x%02X LANE_ACT=0x%X LTSSM=0x%02X DLUP=%d" \
            $sample $name $raw $refclk_hz [expr {($pcie_status >> 27) & 1}] [expr {($pcie_status >> 26) & 1}] \
            [expr {($pcie_status >> 18) & 255}] [expr {($pcie_status >> 10) & 255}] \
            [expr {($pcie_status >> 6) & 15}] [expr {($pcie_status >> 1) & 31}] [expr {$pcie_status & 1}]]
    }
}

device_unlock
close_device
