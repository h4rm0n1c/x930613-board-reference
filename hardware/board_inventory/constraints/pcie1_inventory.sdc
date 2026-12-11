create_clock -name board_clk125 -period 8.000 [get_ports {board_clk125}]
create_clock -name pcie1_refclk -period 10.000 [get_ports {pcie1_refclk}]

# These paths terminate at the first synchronizer stages only. The next-stage
# synchronizers and all inventory/readout logic remain timed.
set_false_path -from [get_ports {i2c_idt_scl i2c_idt_sda i2c_mon_scl i2c_mon_sda}] \
    -to [get_registers {*mgmt_meta*}]
set_false_path -from [get_registers {*board_counter_gray*}] \
    -to [get_registers {*board_gray_meta*}]
set_false_path -from [get_registers {*boot_reset_done*}] \
    -to [get_registers {*reset_done_sync[0]*}]

# The indexed DDR page query is a bundled-data handshake. The source holds the
# page stable from its request toggle until the returned response is consumed.
# The DDR side samples it only after the two-stage request synchronizer and
# request-state transition; the PCIe side samples the returned bit after its
# two-stage response synchronizer. Constrain those stable data paths to the
# protocol latency and cut only the toggle paths into first-stage flops.
set_false_path -from [get_registers {*ddr_page_probe_cdc*request_toggle}] \
    -to [get_registers {*ddr_page_probe_cdc*request_sync1}]
set_false_path -from [get_registers {*ddr_page_probe_cdc*response_toggle}] \
    -to [get_registers {*ddr_page_probe_cdc*response_sync1}]
set page_probe_source [get_registers {*ddr_page_probe_cdc*held_page*}]
set page_probe_capture [get_registers {*ddr_page_allocator*pending_page*}]
set_multicycle_path -setup -end 4 -from $page_probe_source -to $page_probe_capture
set_multicycle_path -hold -end 3 -from $page_probe_source -to $page_probe_capture
set response_probe_source [get_registers {*ddr_page_probe_cdc*held_response_bad}]
set response_probe_capture [get_registers {*platform_control*map_probe_response_bad}]
set_multicycle_path -setup -end 3 -from $response_probe_source -to $response_probe_capture
set_multicycle_path -hold -end 2 -from $response_probe_source -to $response_probe_capture

# Either side can asynchronously assert the page-probe reset. Release is
# synchronized by the source/destination release shift registers; exempt the
# raw asynchronous reset arcs into those flops while keeping the stage-to-stage
# clocked release paths timed.
# app_reset_release drives the PCIe-side reset since the reset-release
# synchronizers were added; its output is an asynchronous source here too.
set page_probe_reset_sources [get_registers {*boot_reset_done* *app_reset_release*release_pipe[1] *system_ddr3_mem_p0_reset*|reset_reg*}]
set page_probe_release_stages [get_registers {*ddr_page_probe_cdc*source_release* *ddr_page_probe_cdc*destination_release*}]
set_false_path -from $page_probe_reset_sources -to $page_probe_release_stages

# Quartus Prime 25.1's generated alt_xcvr_reconfig.sdc intends to isolate the
# HSSI PMA testbus clocks, but its unescaped [0] wildcard does not match the
# literal pmatestbussel[0] clock names. Match those clock names literally. The
# Intel IP describes these PMA testbus clocks as asynchronous to other clocks;
# keep every other reconfiguration and PCIe data path timed.
set pcie1_pmatestbus_clocks [get_clocks -nowarn {*hssi_avmm_interface_inst|pmatestbussel\[0\]}]
if {[get_collection_size $pcie1_pmatestbus_clocks] > 0} {
    set_clock_groups -asynchronous -group $pcie1_pmatestbus_clocks
}

# PERST can assert asynchronously. The 100 ms boot timer and first HIP reset
# release chain use pcie1_refclk, an independent clock that is available before
# coreclkout. Cut the asynchronous PERST assertion path only. Keep the
# boot-timer recovery path and both reference-clock release stages timed.
set hip_reset_release_stages [get_registers {*hip_reset_release*release_pipe*}]
set_false_path -from [get_ports {pcie1_perst_n}] -to $hip_reset_release_stages
# hip_npor_n asynchronously clears both app_reset_release stages. Stage 1
# shifts in stage 0's zero on release, so neither stage needs recovery timing
# (stage 1 surfaced at -2.2 ns on HIP X0, 2026-11-10).
set app_reset_release_stages [get_registers {*app_reset_release*release_pipe[*]}]
set_false_path -from [get_registers {*hip_reset_release*release_pipe[1]}] \
    -to $app_reset_release_stages

# HIP npor is an asynchronous reset input. Since 2026-11 it is driven by
# hip_reset_release (pcie1_refclk) rather than boot_reset_done; cut only its
# arcs into the HIP's own documented reset synchronizers, mirroring the
# boot_reset_done exceptions. Found when the HIP moved to X0 (2026-11-10).
set hip_npor_release [get_registers {*hip_reset_release*release_pipe[1]}]
set hip_npor_sync_targets [get_registers -nowarn {*altpcie_hip_256_pipen1b*|arst_r* *altpcie_rs_hip*|npor_core_r* *altpcie_rs_hip*|npor_sync *stratixv_hssi_gen3_pcie_hip~SYNC_DATA_REG13 *stratixv_hssi_gen3_pcie_hip~SYNC_DATA_REG14 *altpcie_rs_serdes*|any_rstn_r *altpcie_rs_serdes*|any_rstn_rr}]
if {[get_collection_size $hip_npor_release] > 0 && [get_collection_size $hip_npor_sync_targets] > 0} {
    set_false_path -from $hip_npor_release -to $hip_npor_sync_targets
}

# Intel's altpcie_reconfig_driver resets its pld_clk (coreclkout) logic through
# its own three-flop reset synchronizer, reset_sync_pldclk_r, cleared
# asynchronously by reconfig_xcvr_rst from the PCIe Qsys reset controller
# (board_clk125). Cut only that asynchronous clear into the synchronizer; its
# release is timed inside coreclkout. Unconstrained, the removal check across
# the two unrelated clocks passed or failed with placement alone (uNJ9VT:
# -0.070 ns with RTL identical to obpVMG; docs/TIMING_AUDIT.md).
set reconfig_driver_reset_source [get_registers -nowarn {*ep_pcie1*rst_controller*alt_rst_sync_uq1*altera_reset_synchronizer_int_chain_out}]
set reconfig_driver_reset_sync [get_registers -nowarn {*pcie_reconfig_driver_0*reset_sync_pldclk_r[*]}]
if {[get_collection_size $reconfig_driver_reset_source] > 0 && [get_collection_size $reconfig_driver_reset_sync] > 0} {
    set_false_path -from $reconfig_driver_reset_source -to $reconfig_driver_reset_sync
} else {
    post_message -type critical_warning "pcie1_inventory.sdc: reconfig driver reset synchronizer not found; its reset crossing is unconstrained"
}
