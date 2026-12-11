create_clock -name board_clk125 -period 8.000 [get_ports {board_clk125}]
create_clock -name pcie1_refclk -period 10.000 [get_ports {pcie1_refclk}]

# Same treatment as hardware/platform/constraints/platform.sdc (whose builds
# meet timing): Intel's transceiver-reconfiguration constraints, and a cut from
# the registered boot reset flag to the HIP's own npor synchronizers only.
if {![info exists ::env(QUARTUS_ROOTDIR)]} { error "QUARTUS_ROOTDIR must identify the build toolchain" }
source [file normalize [file join $::env(QUARTUS_ROOTDIR) .. ip altera alt_xcvr_reconfig alt_xcvr_reconfig alt_xcvr_reconfig.sdc]]
set boot_source [get_registers {*boot_reset_done*}]
set boot_targets [get_registers {*altpcie_hip_256_pipen1b*|arst_r* *altpcie_rs_hip*|npor_core_r* *altpcie_rs_hip*|npor_sync *altpcie_rs_serdes*|any_rstn_r *altpcie_rs_serdes*|any_rstn_rr *stratixv_hssi_gen3_pcie_hip~SYNC_DATA_REG13 *stratixv_hssi_gen3_pcie_hip~SYNC_DATA_REG14}]
if {[get_collection_size $boot_source] == 0 || [get_collection_size $boot_targets] == 0} {
    error "Expected boot reset synchronization chain was not found"
}
set_false_path -from $boot_source -to $boot_targets

# Diagnostic probe only: refclk counter and status synchronizers cross between
# these two independent clocks through toggle/two-flop handshakes.
set_clock_groups -asynchronous -group [get_clocks pcie1_refclk] -group [get_clocks board_clk125]

# Diagnostic probe only: HIP status (coreclkout / transceiver domains) is
# sampled into board_clk125 through two-flop synchronizers. Status only.
set_false_path -to [get_registers {*ltssm_s1[*] *lane_s1[*] *dlup_s[0] *sd_s1[*] *lock_s1[*] *diag_s1[*] *rcfg_s[0]}]
