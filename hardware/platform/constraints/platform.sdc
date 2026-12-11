# Read after the generated HIP clocks. Reuse the installed vendor's PMA testbus
# asynchronous-clock treatment rather than inventing broad clock exclusions.
if {![info exists ::env(QUARTUS_ROOTDIR)]} { error "QUARTUS_ROOTDIR must identify the build toolchain" }
source [file normalize [file join $::env(QUARTUS_ROOTDIR) .. ip altera alt_xcvr_reconfig alt_xcvr_reconfig alt_xcvr_reconfig.sdc]]

# The reference-clock boot counter releases asynchronous npor. The generated
# HIP deasserts through its arst_r and npor synchronization chains.
# Cut only that reset source to those chains, leaving downstream logic timed.
set boot_source [get_registers {*boot_reset_done*}]
set boot_targets [get_registers {*altpcie_hip_256_pipen1b*|arst_r* *altpcie_rs_hip*|npor_core_r* *altpcie_rs_hip*|npor_sync *altpcie_rs_serdes*|any_rstn_r *altpcie_rs_serdes*|any_rstn_rr *stratixv_hssi_gen3_pcie_hip~SYNC_DATA_REG13 *stratixv_hssi_gen3_pcie_hip~SYNC_DATA_REG14}]
if {[get_collection_size $boot_source] == 0 || [get_collection_size $boot_targets] == 0} {
    error "Expected boot reset synchronization chain was not found"
}
set_false_path -from $boot_source -to $boot_targets
