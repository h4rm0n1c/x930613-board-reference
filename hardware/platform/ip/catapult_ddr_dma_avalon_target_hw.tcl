# Qsys component API version, matching the installed Quartus 25.1 IP metadata.
package require -exact qsys 12.0
set_module_property NAME catapult_ddr_dma_avalon_target
set_module_property VERSION 0.2
set_module_property GROUP Catapult
set_module_property DISPLAY_NAME "Catapult DDR DMA Avalon target"
set_module_property INSTANTIATE_IN_SYSTEM_MODULE true
set_module_property EDITABLE false
set_module_property ELABORATION_CALLBACK elaborate_host_path
add_parameter HOST_PIPELINE_PRESENT INTEGER 0
set_parameter_property HOST_PIPELINE_PRESENT HDL_PARAMETER true
set_parameter_property HOST_PIPELINE_PRESENT ALLOWED_RANGES {0 1}
add_parameter DDR_PIPELINE_PRESENT INTEGER 0
set_parameter_property DDR_PIPELINE_PRESENT HDL_PARAMETER true
set_parameter_property DDR_PIPELINE_PRESENT ALLOWED_RANGES {0 1}
add_fileset synthesis_fileset QUARTUS_SYNTH "" ""
set_fileset_property synthesis_fileset TOP_LEVEL ddr_dma_avalon_target
add_fileset_file ddr_dma_avalon_target.sv SYSTEM_VERILOG PATH ../rtl/ddr_dma_avalon_target.sv
add_fileset_file ddr_dma_avalon_bridge.sv SYSTEM_VERILOG PATH ../../pcie_x1_bringup/rtl/ddr_dma_avalon_bridge.sv

add_interface clock clock end
add_interface_port clock clk clk Input 1
add_interface reset reset end
set_interface_property reset associatedClock clock
set_interface_property reset synchronousEdges DEASSERT
add_interface_port reset reset_n reset_n Input 1

add_interface host_path conduit end
set_interface_property host_path associatedClock clock
set_interface_property host_path associatedReset reset
add_interface_port host_path host_path_busy dma_host_busy Input 1
add_interface_port host_path host_path_fault dma_host_fault Input 1
add_interface ddr_path conduit end
set_interface_property ddr_path associatedClock clock
set_interface_property ddr_path associatedReset reset
add_interface_port ddr_path ddr_path_busy dma_host_busy Input 1
add_interface_port ddr_path ddr_path_fault dma_host_fault Input 1
proc elaborate_host_path {} {
    set absent [expr {![get_parameter_value HOST_PIPELINE_PRESENT]}]
    foreach port {host_path_busy host_path_fault} {
        set_port_property $port TERMINATION $absent
        set_port_property $port TERMINATION_VALUE 0
    }
    set ddr_absent [expr {![get_parameter_value DDR_PIPELINE_PRESENT]}]
    foreach port {ddr_path_busy ddr_path_fault} {
        set_port_property $port TERMINATION $ddr_absent
        set_port_property $port TERMINATION_VALUE 0
    }
}

add_interface target avalon end
set_interface_property target associatedClock clock
set_interface_property target associatedReset reset
set_interface_property target addressUnits SYMBOLS
set_interface_property target bitsPerSymbol 8
set_interface_property target addressAlignment DYNAMIC
set_interface_property target explicitAddressSpan 4096
set_interface_property target maximumPendingReadTransactions 1
set_interface_property target readLatency 0
set_interface_property target readWaitStates 0
set_interface_property target writeWaitStates 0
foreach {port role direction width} {
    address address Input 12
    read read Input 1
    write write Input 1
    writedata writedata Input 64
    byteenable byteenable Input 8
    readdata readdata Output 64
    readdatavalid readdatavalid Output 1
    waitrequest waitrequest Output 1
} {
    add_interface_port target $port $role $direction $width
}

add_interface window conduit end
set_interface_property window associatedClock clock
set_interface_property window associatedReset reset
foreach {port role direction width} {
    window_page ddr_window_page Input 20
    window_valid ddr_window_valid Input 1
    window_busy ddr_window_busy Output 1
} {
    add_interface_port window $port $role $direction $width
}

add_interface ddr_client conduit end
set_interface_property ddr_client associatedClock clock
set_interface_property ddr_client associatedReset reset
foreach {port role direction width} {
    request_valid request_valid Output 1
    request_write request_write Output 1
    request_address request_address Output 32
    request_writedata request_writedata Output 64
    request_byteenable request_byteenable Output 8
    request_ready request_ready Input 1
    response_valid response_valid Input 1
    response_readdata response_readdata Input 64
    response_error response_error Input 4
    response_ready response_ready Output 1
    clear_error clear_error Input 1
    operation_error_valid operation_error_valid Output 1
    operation_error_code operation_error_code Output 4
} {
    add_interface_port ddr_client $port $role $direction $width
}
