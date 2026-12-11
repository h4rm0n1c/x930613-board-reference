# Interface metadata API, not an older Quartus executable requirement.
package require -exact qsys 12.0
set_module_property NAME catapult_qsfp_native
set_module_property VERSION 0.1
set_module_property GROUP Catapult
set_module_property DISPLAY_NAME "Catapult raw QSFP lane qualification"
set_module_property INSTANTIATE_IN_SYSTEM_MODULE true
set_module_property EDITABLE false
add_parameter ROUTED_TX_MASK INTEGER 0
set_parameter_property ROUTED_TX_MASK HDL_PARAMETER true
set_parameter_property ROUTED_TX_MASK ALLOWED_RANGES {0:255}
add_fileset synthesis_fileset QUARTUS_SYNTH "" ""
set_fileset_property synthesis_fileset TOP_LEVEL qsfp_native_service
foreach file {qsfp_native_service.sv qsfp_native_frontend.sv qsfp_native_policy.sv qsfp_lane_diagnostics.sv prbs31_parallel.sv} {
    add_fileset_file $file SYSTEM_VERILOG PATH ../../qsfp_probe/rtl/$file
}
foreach file {clock_domain_snapshot.sv source_clock_monitor.sv} {
    add_fileset_file $file SYSTEM_VERILOG PATH ../rtl/$file
}
add_interface clock clock end
set_interface_property clock clockRate 125000000
add_interface_port clock clk clk Input 1
add_interface reset reset end
set_interface_property reset associatedClock clock
set_interface_property reset synchronousEdges DEASSERT
add_interface_port reset reset_n reset_n Input 1
add_interface control avalon end
set_interface_property control associatedClock clock
set_interface_property control associatedReset reset
set_interface_property control addressUnits SYMBOLS
set_interface_property control bitsPerSymbol 8
set_interface_property control maximumPendingReadTransactions 1
set_interface_property control readLatency 0
foreach {port role direction width} {
    address address Input 12
    read read Input 1
    write write Input 1
    writedata writedata Input 32
    byteenable byteenable Input 4
    readdata readdata Output 32
    readdatavalid readdatavalid Output 1
    waitrequest waitrequest Output 1
} { add_interface_port control $port $role $direction $width }
# Dedicated transceiver reference and serial pins have no synchronous fabric
# clock relationship to this conduit. Raw host presence is synchronized by RTL.
add_interface pins conduit end
foreach {port direction width} {
    host_present Input 1
    refclk Input 1
    serial_rx Input 8
    serial_tx Output 8
} { add_interface_port pins $port $port $direction $width }
