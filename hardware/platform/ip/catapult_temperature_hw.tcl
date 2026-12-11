package require -exact qsys 12.0
set_module_property NAME catapult_temperature
set_module_property VERSION 0.1
set_module_property GROUP Catapult
set_module_property DISPLAY_NAME "Catapult read-only on-die temperature"
set_module_property INSTANTIATE_IN_SYSTEM_MODULE true
set_module_property EDITABLE false
add_fileset synthesis_fileset QUARTUS_SYNTH "" ""
set_fileset_property synthesis_fileset TOP_LEVEL temperature_peripheral
foreach file {temperature_peripheral.sv temperature_frontend.sv temperature_clock_divider.sv temperature_service.sv temperature_acquisition.sv temperature_registers.sv clock_domain_snapshot.sv source_clock_monitor.sv} {
    add_fileset_file $file SYSTEM_VERILOG PATH ../rtl/$file
}
# The owning project adds the generated on_die_temperature QIP separately.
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
    address address Input 6
    read read Input 1
    write write Input 1
    writedata writedata Input 32
    readdata readdata Output 32
    readdatavalid readdatavalid Output 1
    waitrequest waitrequest Output 1
} {add_interface_port control $port $role $direction $width}
add_interface health conduit end
set_interface_property health associatedClock clock
set_interface_property health associatedReset reset
add_interface_port health sample_valid sample_valid Output 1
