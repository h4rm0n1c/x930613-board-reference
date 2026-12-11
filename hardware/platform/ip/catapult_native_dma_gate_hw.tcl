package require -exact qsys 12.0
set_module_property NAME catapult_native_dma_gate
set_module_property VERSION 0.1
set_module_property GROUP Catapult
set_module_property DISPLAY_NAME "Catapult native HIP DMA operation gate"
set_module_property INSTANTIATE_IN_SYSTEM_MODULE true
set_module_property EDITABLE false
add_parameter TIMEOUT_CYCLES INTEGER 25000000
set_parameter_property TIMEOUT_CYCLES HDL_PARAMETER true
set_parameter_property TIMEOUT_CYCLES ALLOWED_RANGES {8:2147483647}
add_fileset synthesis_fileset QUARTUS_SYNTH "" ""
set_fileset_property synthesis_fileset TOP_LEVEL dma_native_hip_gate
add_fileset_file dma_native_hip_gate.sv SYSTEM_VERILOG PATH ../rtl/dma_native_hip_gate.sv
add_fileset_file dma_operation_gate.sv SYSTEM_VERILOG PATH ../rtl/dma_operation_gate.sv
add_fileset_file dma_hip_status_normalizer.sv SYSTEM_VERILOG PATH ../rtl/dma_hip_status_normalizer.sv
add_fileset_file ddr_line_burst_port.sv SYSTEM_VERILOG PATH ../rtl/ddr_line_burst_port.sv
add_fileset_file ddr_aperture_table.sv SYSTEM_VERILOG PATH ../rtl/ddr_aperture_table.sv
add_fileset_file ddr_aperture_port.sv SYSTEM_VERILOG PATH ../rtl/ddr_aperture_port.sv
add_fileset_file sync_fifo.sv SYSTEM_VERILOG PATH ../rtl/sync_fifo.sv

add_interface clock clock end
add_interface_port clock clk clk Input 1
add_interface reset reset end
set_interface_property reset associatedClock clock
set_interface_property reset synchronousEdges DEASSERT
add_interface_port reset reset_n reset_n Input 1

foreach {interface orientation} {
    read_submit end
    write_submit end
    read_descriptor start
    write_descriptor start
    read_status end
    read_status_forward start
    write_status end
    write_status_forward start
} {
    add_interface $interface avalon_streaming $orientation
    set_interface_property $interface associatedClock clock
    set_interface_property $interface associatedReset reset
    set width 32
    if {[lsearch -exact {read_submit write_submit read_descriptor write_descriptor} $interface] >= 0} {set width 160}
    set_interface_property $interface dataBitsPerSymbol $width
    set_interface_property $interface symbolsPerBeat 1
    set_interface_property $interface beatsPerCycle 1
    set_interface_property $interface readyLatency 0
    set_interface_property $interface firstSymbolInHighOrderBits true
}

foreach {interface role direction width} {
    read_submit data Input 160 read_submit valid Input 1 read_submit ready Output 1
    write_submit data Input 160 write_submit valid Input 1 write_submit ready Output 1
    read_descriptor data Output 160 read_descriptor valid Output 1 read_descriptor ready Input 1
    write_descriptor data Output 160 write_descriptor valid Output 1 write_descriptor ready Input 1
    read_status data Input 32 read_status valid Input 1
    read_status_forward data Output 32 read_status_forward valid Output 1
    write_status data Input 32 write_status valid Input 1
    write_status_forward data Output 32 write_status_forward valid Output 1
} {
    add_interface_port $interface ${interface}_${role} $role $direction $width
}

# Two independent 256-bit burst slaves on the 1-MiB multi-page DDR aperture
# (256 slots of 4 KiB, docs/MULTI_PAGE_DMA.md), one per data mover, so neither
# direction needs a width or burst adapter (docs/DDR_LINE_FABRIC.md).
#   data_write <- dma_rd_master (host -> DDR), write-only
#   data_read  <- dma_wr_master (DDR -> host), read-only, many bursts pending
foreach {interface pending} {data_write 0 data_read 16} {
    add_interface $interface avalon end
    set_interface_property $interface associatedClock clock
    set_interface_property $interface associatedReset reset
    set_interface_property $interface addressUnits SYMBOLS
    set_interface_property $interface bitsPerSymbol 8
    set_interface_property $interface addressAlignment DYNAMIC
    set_interface_property $interface explicitAddressSpan 1048576
    set_interface_property $interface burstOnBurstBoundariesOnly false
    set_interface_property $interface linewrapBursts false
    set_interface_property $interface maximumPendingReadTransactions $pending
    set_interface_property $interface readLatency 0
    set_interface_property $interface readWaitStates 0
    set_interface_property $interface writeWaitStates 0
}
foreach {port role direction width} {
    data_write_address address Input 20
    data_write_write write Input 1
    data_write_burstcount burstcount Input 5
    data_write_writedata writedata Input 256
    data_write_byteenable byteenable Input 32
    data_write_waitrequest waitrequest Output 1
} {
    add_interface_port data_write $port $role $direction $width
}
foreach {port role direction width} {
    data_read_address address Input 20
    data_read_read read Input 1
    data_read_burstcount burstcount Input 5
    data_read_readdata readdata Output 256
    data_read_readdatavalid readdatavalid Output 1
    data_read_waitrequest waitrequest Output 1
} {
    add_interface_port data_read $port $role $direction $width
}
add_interface control avalon end
set_interface_property control associatedClock clock
set_interface_property control associatedReset reset
set_interface_property control addressUnits SYMBOLS
set_interface_property control bitsPerSymbol 8
set_interface_property control addressAlignment DYNAMIC
set_interface_property control explicitAddressSpan 256
set_interface_property control maximumPendingReadTransactions 1
set_interface_property control readLatency 0
set_interface_property control readWaitStates 0
set_interface_property control writeWaitStates 0
foreach {port role direction width} {
    control_address address Input 8
    control_read read Input 1
    control_write write Input 1
    control_writedata writedata Input 32
    control_byteenable byteenable Input 4
    control_readdata readdata Output 32
    control_readdatavalid readdatavalid Output 1
    control_waitrequest waitrequest Output 1
} {
    add_interface_port control $port $role $direction $width
}

add_interface window conduit end
set_interface_property window associatedClock clock
set_interface_property window associatedReset reset
foreach {port role direction width} {
    window_page ddr_window_page Input 20
    window_valid ddr_window_valid Input 1
    window_busy ddr_window_busy Output 1
    lookup_selected_page lookup_selected_page Output 20
    lookup_selected_valid lookup_selected_valid Output 1
    page_owned_ok page_owned_ok Input 1
    lookup_result_current lookup_result_current Input 1
    lookup_result_page lookup_result_page Input 20
    lookup_generation_gray lookup_generation_gray Input 32
    lease_valid lease_valid Output 1
    lease_generation_gray lease_generation_gray Output 32
} {
    add_interface_port window $port $role $direction $width
}

add_interface ddr_path conduit end
set_interface_property ddr_path associatedClock clock
set_interface_property ddr_path associatedReset reset
foreach {port role direction width} {
    ddr_path_busy dma_host_busy Input 1
    ddr_path_fault dma_host_fault Input 1
} {
    add_interface_port ddr_path $port $role $direction $width
}

add_interface ddr_client conduit end
set_interface_property ddr_client associatedClock clock
set_interface_property ddr_client associatedReset reset
foreach {port role direction width} {
    ddr_request_valid request_valid Output 1
    ddr_request_write request_write Output 1
    ddr_request_address request_address Output 32
    ddr_request_writedata request_writedata Output 512
    ddr_request_byteenable request_byteenable Output 64
    ddr_request_ready request_ready Input 1
    ddr_response_valid response_valid Input 1
    ddr_response_readdata response_readdata Input 512
    ddr_response_error response_error Input 4
    ddr_response_ready response_ready Output 1
    ddr_write_complete_count write_complete_count Input 16
    ddr_write_error_count write_error_count Input 16
    ddr_write_error_code write_error_code Input 4
} {
    add_interface_port ddr_client $port $role $direction $width
}

add_interface recovery conduit end
set_interface_property recovery associatedClock clock
set_interface_property recovery associatedReset reset
add_interface_port recovery recovery_quiesced recovery_quiesced Input 1

add_interface completion conduit end
set_interface_property completion associatedClock clock
set_interface_property completion associatedReset reset
foreach {port role direction width} {
    session_generation session_generation Output 16
    completion_valid completion_valid Output 1
    completion_id completion_id Output 8
    completion_generation completion_generation Output 16
    completion_status completion_status Output 2
    completion_fault_source completion_fault_source Output 2
    completion_ddr_error_code completion_ddr_error_code Output 4
    operation_active operation_active Output 1
} {
    add_interface_port completion $port $role $direction $width
}

# Reserve the upper half of BAR2 so the HIP advertises the required 4-KiB BAR.
add_interface reserved avalon end
set_interface_property reserved associatedClock clock
set_interface_property reserved associatedReset reset
set_interface_property reserved addressUnits SYMBOLS
set_interface_property reserved bitsPerSymbol 8
set_interface_property reserved explicitAddressSpan 2048
set_interface_property reserved maximumPendingReadTransactions 1
set_interface_property reserved readLatency 0
foreach {port role direction width} {
    reserved_address address Input 11
    reserved_read read Input 1
    reserved_write write Input 1
    reserved_writedata writedata Input 32
    reserved_readdata readdata Output 32
    reserved_readdatavalid readdatavalid Output 1
    reserved_waitrequest waitrequest Output 1
} { add_interface_port reserved $port $role $direction $width }
