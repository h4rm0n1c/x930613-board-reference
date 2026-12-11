# Packet service: scoped control synchronizers and held-data snapshots.
# Resolve every required endpoint before fitting; never blanket-cut lane clocks.
proc catapult_packet_regs {label pattern} {
    set result [get_registers -nowarn $pattern]
    if {[get_collection_size $result] == 0} {error "Packet SDC missing $label ($pattern)"}
    return $result
}
foreach {label pattern} {
    heartbeat {*qsfp_packet*bank*clock_monitor*heartbeat_sync1}
    policy_pll {*qsfp_packet*policy*pll_sync1*}
    policy_cal {*qsfp_packet*policy*cal_sync1*}
    policy_reconfiguration {*qsfp_packet*policy*reconfig_sync1}
    test_request {*qsfp_packet*lanes*request_sync1}
    test_ack {*qsfp_packet*ack_sync1*}
    test_active {*qsfp_packet*active_sync1*}
    admission {*qsfp_packet*allowed_sync1*}
    bank_request {*qsfp_packet*bank*health*request_sync1}
    bank_ack {*qsfp_packet*bank*health*ack_sync1}
    test_capture_request {*qsfp_packet*test_health*request_sync1}
    test_capture_ack {*qsfp_packet*test_health*ack_sync1}
} {
    set packet_first [catapult_packet_regs $label $pattern]
    set_false_path -to $packet_first
}
foreach block {bank*health test_health} {
    set packet_held [catapult_packet_regs held_data "*qsfp_packet*$block*held_sample*"]
    set packet_captured [catapult_packet_regs snapshot_data "*qsfp_packet*$block*snapshot*"]
    # Same four monitor-clock settling cycles as clock_domain_snapshot.
    set_multicycle_path -setup -end 4 -from $packet_held -to $packet_captured
    set_false_path -hold -from $packet_held -to $packet_captured
    set_max_delay -from $packet_held -to $packet_captured 24.000
}
set packet_board_reset [catapult_packet_regs board_reset {*native_release*}]
set packet_reset_entries [catapult_packet_regs reset_entries {
    *qsfp_packet*reset_sync1 *qsfp_packet*reset_sync2
    *qsfp_packet*sample_reset_sync1 *qsfp_packet*sample_reset_sync2
    *qsfp_packet*policy*host_sync1 *qsfp_packet*policy*host_sync2
    *qsfp_packet*test_gate1 *qsfp_packet*test_gate2
}]
set_false_path -from $packet_board_reset -to $packet_reset_entries
# Monitor-domain permission, PHY readiness and watchdog state asynchronously
# clear the run synchronizers. Release then traverses both lane-clock stages.
# Keep stage1-to-stage2 and lane-local reset fanout timed; these are only the
# board-clock launches into the asynchronous inhibit entry registers.
set packet_run_entries [catapult_packet_regs run_reset_entries {
    *qsfp_packet*bank*guard*run_sync1 *qsfp_packet*bank*guard*run_sync2
}]
set_false_path -from [get_clocks {board_clk125}] -to $packet_run_entries
set packet_host_entries [catapult_packet_regs host_reset_entries {
    *qsfp_packet*policy*host_sync1 *qsfp_packet*policy*host_sync2
    *qsfp_packet*test_gate1 *qsfp_packet*test_gate2
    *qsfp_packet*bank*guard*run_sync1 *qsfp_packet*bank*guard*run_sync2
    *qsfp_packet*frontend*tx_reset*alt_xcvr_resync_reset*sync_r*
}]
set_false_path -from [get_ports {pcie1_perst_n}] -to $packet_host_entries
set packet_session [catapult_packet_regs test_session {*qsfp_packet*test_session}]
set packet_test_gate [catapult_packet_regs test_gate {*qsfp_packet*test_gate1 *qsfp_packet*test_gate2}]
set_false_path -from $packet_session -to $packet_test_gate

# The unchanged PCIe HIP's existing testbus selectors remain strictly inventoried.
set catapult_pma_allowed_inventories {{0 3 6} {0 1 2 3 5 6 7 8}}
source [file join [file dirname [info script]] pcie_pma_testbus_review.sdc]
unset catapult_pma_allowed_inventories
set packet_pma_count 0
foreach_in_collection packet_pma_clock [get_clocks *] {
    set packet_pma_name [get_clock_info -name $packet_pma_clock]
    if {![string match {*qsfp_packet*|*pmatestbussel?0?} $packet_pma_name]} {continue}
    if {![regexp {\|pmatestbussel\[0\]$} $packet_pma_name]} {error "Unexpected packet PMA clock"}
    set packet_filter [string map {[ \\[ ] \\]} $packet_pma_name]
    set packet_selected [get_clocks $packet_filter]
    if {[get_collection_size $packet_selected] != 1} {error "Ambiguous packet PMA clock"}
    set_clock_groups -asynchronous -group $packet_selected
    incr packet_pma_count
}
if {$packet_pma_count==0} {error "No packet PMA clocks; review generated constraints"}
post_message -type info "Packet qualification: $packet_pma_count vendor PMA testbus clocks; compare with fit resources"
set catapult_packet_sdc_complete 1
