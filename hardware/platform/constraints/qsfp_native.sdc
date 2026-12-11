# Native qualification service. Source AFTER generated/EMIF clock derivation.
# No blanket asynchronous groups for RX/TX/management or PCIe data clocks.
proc catapult_native_regs {label pattern} {
    set result [get_registers -nowarn $pattern]
    if {[get_collection_size $result] == 0} {
        error "Native QSFP constraint did not resolve $label ($pattern)"
    }
    return $result
}
# Physical optimization may duplicate a source register for fanout. Count
# logical mailbox sources, while cutting every returned physical source copy.
proc catapult_native_source_count {collection} {
    set names {}
    foreach_in_collection reg $collection {
        set name [get_register_info -name $reg]
        lappend names [regsub {~DUPLICATE$} $name {}]
    }
    return [llength [lsort -unique $names]]
}
set native_requests [catapult_native_regs requests {*qsfp_native*diagnostics*capture_mailbox*request_toggle}]
set native_request_entries [catapult_native_regs request_entries {*qsfp_native*diagnostics*capture_mailbox*request_sync1}]
set native_acks [catapult_native_regs acknowledgements {*qsfp_native*diagnostics*capture_mailbox*ack_toggle}]
set native_ack_entries [catapult_native_regs acknowledgement_entries {*qsfp_native*diagnostics*capture_mailbox*ack_sync1}]
foreach native_collection [list $native_request_entries $native_ack_entries] {
    if {[get_collection_size $native_collection] != 8} {
        error "Expected eight independent native lane mailbox control registers"
    }
}
if {[catapult_native_source_count $native_requests] != 8 ||
    [catapult_native_source_count $native_acks] != 8} {
    error "Expected eight independent logical native mailbox sources"
}
set_false_path -from $native_requests -to $native_request_entries
set_false_path -from $native_acks -to $native_ack_entries
set native_bundle_src [catapult_native_regs held_data {*qsfp_native*diagnostics*capture_mailbox*held_sample*}]
set native_bundle_dst [catapult_native_regs captured_data {*qsfp_native*diagnostics*capture_mailbox*snapshot*}]
# In addition to acknowledgement synchronization, the monitor waits four full
# 125-MHz periods. Constrain held-data routing to 24 ns, below that 32-ns extra
# settling interval. Published data stays held until a subsequent request.
set_multicycle_path -setup -end 4 -from $native_bundle_src -to $native_bundle_dst
set_false_path -hold -from $native_bundle_src -to $native_bundle_dst
set_max_delay -from $native_bundle_src -to $native_bundle_dst 24.000

foreach {native_label native_pattern} {
    source_enables {*qsfp_native*diagnostics*enable_sync1}
    heartbeat_entries {*qsfp_native*diagnostics*monitor*heartbeat_sync1}
    policy_pll_entries {*qsfp_native*policy*pll_sync1*}
    policy_calibration_entries {*qsfp_native*policy*cal_sync1*}
} {
    # These exact first stages take asynchronous single-bit status/controls.
    # Stage1-to-stage2 and all subsequent application/counter logic stay timed.
    set_false_path -to [catapult_native_regs $native_label $native_pattern]
}
# Health bits 0..5 in each lane are raw PHY status. Bits 6..11 are vendor
# reset/ready outputs already generated on the management clock: keep timed.
set native_raw_health_count 0
foreach_in_collection native_health_reg [catapult_native_regs health_first_stages {*qsfp_native*|health_sync1*}] {
    set native_health_name [get_register_info -name $native_health_reg]
    # Escaped per-bit filters matched none in the real post-map netlist.
    # Inspect real names instead of constructing per-bit filters.
    if {![regexp {\|health_sync1\[([0-9]+)\]$} $native_health_name -> native_health_index]} {
        error "Unexpected native health first-stage name: $native_health_name"
    }
    if {$native_health_index < 0 || $native_health_index >= 96} {
        error "Unexpected native health index: $native_health_index"
    }
    if {$native_health_index % 12 < 6} {
        set_false_path -to $native_health_reg
        incr native_raw_health_count
    }
}
if {$native_raw_health_count != 48} {
    error "Expected 48 raw PHY health first stages, found $native_raw_health_count"
}
# Reconfiguration busy is also management-clock synchronous and stays timed.
set native_reset_src [catapult_native_regs board_reset {*native_release*}]
set native_reset_entries [catapult_native_regs source_reset_entries {
    *qsfp_native*diagnostics*sample_reset_sync1 *qsfp_native*diagnostics*sample_reset_sync2
    *qsfp_native*diagnostics*tx_reset_sync1 *qsfp_native*diagnostics*tx_reset_sync2
    *qsfp_native*diagnostics*rx_reset_sync1 *qsfp_native*diagnostics*rx_reset_sync2
}]
set_false_path -from $native_reset_src -to $native_reset_entries
set native_host_entries [catapult_native_regs host_presence_reset {*qsfp_native*policy*host_sync1 *qsfp_native*policy*host_sync2}]
set_false_path -from [get_ports {pcie1_perst_n}] -to $native_host_entries
set_false_path -from $native_reset_src -to $native_host_entries
# Dedicated vendor reset synchronizers receive the asynchronous host gate.
# Match their async reset stages only, not TX timer/ready state registers.
set native_vendor_host_reset_entries [catapult_native_regs vendor_host_reset_entries {*qsfp_native*frontend*tx_reset*alt_xcvr_resync_reset*sync_r*}]
set_false_path -from [get_ports {pcie1_perst_n}] -to $native_vendor_host_reset_entries

# The real post-map netlist exposes clocks at HIP indices 0,1,2,3,5,6,7,8
# (not every potential interface has a clock). Prior post-fit evidence contains
# 0,3,6. Admit only these measured inventories, never arbitrary subsets.
set catapult_pma_allowed_inventories {{0 3 6} {0 1 2 3 5 6 7 8}}
source [file join [file dirname [info script]] pcie_pma_testbus_review.sdc]
unset catapult_pma_allowed_inventories
# Restore the installed vendor SDC's intended testbus-only isolation. The
# legacy supplement assumes three PHY testbus clocks; Native PHY/PLL placement
# must instead be counted and reviewed from this fit, without guessing it.
set native_pma_count 0
foreach_in_collection native_pma_clock [get_clocks *] {
    set native_pma_name [get_clock_info -name $native_pma_clock]
    if {![string match {*qsfp_native*|*pmatestbussel?0?} $native_pma_name]} { continue }
    if {![regexp {\|pmatestbussel\[0\]$} $native_pma_name]} {
        error "Unexpected native PMA testbus clock: $native_pma_name"
    }
    set native_pma_filter [string map {[ \\[ ] \\]} $native_pma_name]
    set native_pma_selected [get_clocks $native_pma_filter]
    if {[get_collection_size $native_pma_selected] != 1} {
        error "Native PMA testbus clock was not selected exactly once"
    }
    set_clock_groups -asynchronous -group $native_pma_selected
    incr native_pma_count
}
if {$native_pma_count == 0} { error "No native PMA testbus clocks found; review generated/vendor constraints" }
post_message -type info "Native qualification: isolated $native_pma_count vendor PMA testbus clocks; verify count against fit resources"
set catapult_native_sdc_complete 1
