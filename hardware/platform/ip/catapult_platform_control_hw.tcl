# Qsys component-description API version, not the Quartus executable version.
# Quartus 25.1's installed Avalon PIO uses this same supported API revision.
package require -exact qsys 12.0
set_module_property NAME catapult_platform_control
set_module_property VERSION 0.8
set_module_property GROUP Catapult
set_module_property DISPLAY_NAME "Catapult platform control and health events"
set_module_property INSTANTIATE_IN_SYSTEM_MODULE true
set_module_property EDITABLE false
add_parameter IMAGE_ID INTEGER 0
set_parameter_property IMAGE_ID HDL_PARAMETER true
add_parameter ALLOCATION_SERVICE_PRESENT BOOLEAN false
set_parameter_property ALLOCATION_SERVICE_PRESENT HDL_PARAMETER true
add_parameter DDR_DMA_SERVICE_PRESENT BOOLEAN false
set_parameter_property DDR_DMA_SERVICE_PRESENT HDL_PARAMETER true
add_parameter DDR_DMA_NATIVE_BEAT_BYTES INTEGER 0
set_parameter_property DDR_DMA_NATIVE_BEAT_BYTES HDL_PARAMETER true
set_parameter_property DDR_DMA_NATIVE_BEAT_BYTES ALLOWED_RANGES {0 8 16}
add_parameter QSFP_DIAGNOSTICS_PRESENT BOOLEAN false
set_parameter_property QSFP_DIAGNOSTICS_PRESENT HDL_PARAMETER true
add_parameter QSFP_NATIVE_PRESENT BOOLEAN false
set_parameter_property QSFP_NATIVE_PRESENT HDL_PARAMETER true
add_parameter QSFP_PACKETS_PRESENT BOOLEAN false
set_parameter_property QSFP_PACKETS_PRESENT HDL_PARAMETER true
add_parameter TEMPERATURE_PRESENT BOOLEAN false
set_parameter_property TEMPERATURE_PRESENT HDL_PARAMETER true
add_fileset synthesis_fileset QUARTUS_SYNTH "" ""
set_fileset_property synthesis_fileset TOP_LEVEL platform_control
foreach file {platform_supervisor.sv platform_events.sv platform_control.sv} {
    add_fileset_file $file SYSTEM_VERILOG PATH ../rtl/$file
}
add_interface clock clock end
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
# This is a variable-latency interface; RTL guarantees readdatavalid no sooner
# than two cycles after accepting a read. Qsys 25.1 exposes no minimum-response
# property for this component API, and readLatency is unused with readdatavalid.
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
} {
    add_interface_port control $port $role $direction $width
}
add_interface health conduit end
set_interface_property health associatedClock clock
set_interface_property health associatedReset reset
foreach {port width} {
    capability_present 9 capability_valid 9 capability_ready 9 capability_degraded 9
    clocks_ready 1 ddr_init_done 1 ddr_cal_success 1 ddr_cal_fail 1
    startup_test_done 1 startup_test_fatal 1 page_map_ready 1
    usable_page_count 21 bad_page_count 21 ddr_manager_fatal 1
    platform_fatal 1 capability_warning 1 thermal_inhibit 1
    external_event_valid 1 external_event_record 64
    map_probe_ready 1 map_probe_response_valid 1 map_probe_bad 1
} {
    add_interface_port health $port $port Input $width
}
foreach {port width} {
    control_plane_ready 1 application_ready 1 memory_access_enable 1
    degraded 1 event_pending 1 external_event_ready 1
    map_probe_valid 1 map_probe_page 20
} {
    add_interface_port health $port $port Output $width
}
add_interface event_interrupt interrupt sender
set_interface_property event_interrupt associatedClock clock
set_interface_property event_interrupt associatedReset reset
add_interface_port event_interrupt event_irq irq Output 1

add_interface ddr_dma_window conduit end
set_interface_property ddr_dma_window associatedClock clock
set_interface_property ddr_dma_window associatedReset reset
add_interface_port ddr_dma_window ddr_window_page ddr_window_page Output 20
add_interface_port ddr_dma_window ddr_window_valid ddr_window_valid Output 1
add_interface_port ddr_dma_window ddr_window_busy ddr_window_busy Input 1

add_interface allocation conduit end
set_interface_property allocation associatedClock clock
set_interface_property allocation associatedReset reset
foreach {port direction width} {
    allocation_request_valid Output 1
    allocation_request_ready Input 1
    allocation_request_id Output 32
    allocation_result_valid Input 1
    allocation_result_ready Output 1
    allocation_result_id Input 32
    allocation_result_status Input 2
    allocation_result_page Input 20
    allocation_result_page_valid Input 1
} {
    add_interface_port allocation $port $port $direction $width
}

add_interface dma_status conduit end
set_interface_property dma_status associatedClock clock
set_interface_property dma_status associatedReset reset
foreach {port direction width} {
    ddr_dma_error_valid Input 1
    ddr_dma_error_code Input 4
    ddr_dma_clear_error Output 1
} {
    add_interface_port dma_status $port $port $direction $width
}

add_interface qsfp_diagnostics conduit end
set_interface_property qsfp_diagnostics associatedClock clock
set_interface_property qsfp_diagnostics associatedReset reset
foreach {port direction width} {
    qsfp_reset_n Output 1
    qsfp_start Output 2
    qsfp_busy Input 2
    qsfp_valid Input 2
    qsfp_timed_out Input 2
    qsfp_snapshot Input 320
} {
    add_interface_port qsfp_diagnostics $port $port $direction $width
}
