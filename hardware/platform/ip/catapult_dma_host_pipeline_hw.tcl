package require -exact qsys 12.0
set_module_property NAME catapult_dma_host_pipeline
set_module_property VERSION 0.1
set_module_property GROUP Catapult
set_module_property DISPLAY_NAME "Catapult observed host DMA pipeline"
set_module_property INSTANTIATE_IN_SYSTEM_MODULE true
set_module_property EDITABLE false
set_module_property ELABORATION_CALLBACK elaborate_dma_path
foreach {name default allowed} {DATA_WIDTH 64 {64 128} ADDRESS_WIDTH 21 {12 21}} {
    add_parameter $name INTEGER $default
    set_parameter_property $name HDL_PARAMETER true
    set_parameter_property $name ALLOWED_RANGES $allowed
}
add_fileset synthesis_fileset QUARTUS_SYNTH "" ""
set_fileset_property synthesis_fileset TOP_LEVEL dma_host_pipeline
add_fileset_file dma_host_pipeline.sv SYSTEM_VERILOG PATH ../rtl/dma_host_pipeline.sv

add_interface clock clock end
add_interface_port clock clk clk Input 1
add_interface reset reset end
set_interface_property reset associatedClock clock
set_interface_property reset synchronousEdges DEASSERT
add_interface_port reset reset reset Input 1

foreach {side slave interface orientation} {s 1 s0 end m 0 m0 start} {
    add_interface $interface avalon $orientation
    set_interface_property $interface associatedClock clock
    set_interface_property $interface associatedReset reset
    set_interface_property $interface addressUnits SYMBOLS
    set_interface_property $interface burstOnBurstBoundariesOnly false
    set_interface_property $interface linewrapBursts false
    foreach {role width forward} {
        address ADDRESS_WIDTH 1 read 1 1 write 1 1 burstcount 8 1
        writedata DATA_WIDTH 1 byteenable DATA_WIDTH/8 1
        waitrequest 1 0 readdata DATA_WIDTH 0 readdatavalid 1 0
    } {
        set direction Output
        if {$slave == $forward} {set direction Input}
        add_interface_port $interface ${side}_${role} $role $direction $width
    }
}
set_interface_property s0 bridgesToMaster m0
set_interface_property s0 explicitAddressSpan 2097152
proc elaborate_dma_path {} {
    set span 4096
    if {[get_parameter_value ADDRESS_WIDTH] == 21} {set span 2097152}
    set_interface_property s0 explicitAddressSpan $span
}
set_interface_property s0 maximumPendingReadTransactions 8
set_interface_property s0 readLatency 0
set_interface_property s0 readWaitTime 0
set_interface_property s0 writeWaitTime 0
set_interface_property m0 doStreamReads false
set_interface_property m0 doStreamWrites false
add_interface health conduit end
set_interface_property health associatedClock clock
set_interface_property health associatedReset reset
add_interface_port health busy dma_host_busy Output 1
add_interface_port health fault dma_host_fault Output 1
