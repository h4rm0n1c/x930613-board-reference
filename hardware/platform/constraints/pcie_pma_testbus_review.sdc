# Post-fit supplement for the composite diagnostic's nine-channel PCIe1 PHY.
# Source after read_sdc/derive_pll_clocks. Quartus 25.1's installed
# alt_xcvr_reconfig.sdc:102 intends these clocks to be asynchronous, but its
# unescaped [0] filter matches none. Post-fit inventory normally contains three
# clocks; native preflight also reviews its measured post-map clock inventory.
# Do not change their waveforms or exempt any RX/TX data clocks.
if {![info exists catapult_pma_allowed_inventories]} {
    set catapult_pma_allowed_inventories {{0 3 6}}
    set catapult_pma_default_inventory 1
} else {set catapult_pma_default_inventory 0}
set catapult_pma_instances {}
foreach_in_collection catapult_pma_clock [get_clocks *] {
    set catapult_pma_name [get_clock_info -name $catapult_pma_clock]
    # Native QSFP is another child of ep_pcie1 in the combined Qsys system.
    # Scope this supplement to the HIP's owning DUT, not every child service.
    if {![string match {pcie_status|ep_pcie1|dut|*hssi_avmm_interface_inst|pmatestbussel?0?} $catapult_pma_name]} {
        continue
    }
    if {![regexp {avmm_interface_insts\[([0-8])\]\.stratixv_hssi_avmm_interface_inst\|pmatestbussel\[0\]$} $catapult_pma_name -> catapult_pma_index]} {
        error "Unexpected PCIe PMA testbus clock: $catapult_pma_name"
    }
    set catapult_pma_filter [string map {[ \\[ ] \\]} $catapult_pma_name]
    set catapult_pma_selected [get_clocks $catapult_pma_filter]
    if {[get_collection_size $catapult_pma_selected] != 1} {
        error "PMA testbus clock did not resolve exactly once: $catapult_pma_name"
    }
    set_clock_groups -asynchronous -group $catapult_pma_selected
    lappend catapult_pma_instances $catapult_pma_index
}
if {[lsearch -exact $catapult_pma_allowed_inventories [lsort -integer $catapult_pma_instances]] < 0} {
    error "Unexpected PCIe PMA testbus inventory: $catapult_pma_instances; expected $catapult_pma_allowed_inventories"
}
post_message -type info "Catapult review: isolated PCIe vendor PMA testbus instances [lsort -integer $catapult_pma_instances]"
if {$catapult_pma_default_inventory} {unset catapult_pma_allowed_inventories}
