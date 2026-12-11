# Optional reset-held QSFP diagnostic mailboxes. Keep both data clock domains
# timed; exempt only asynchronous toggle entries, not whole clock groups.
set qsfp_request_src [get_registers {*qsfp_diagnostics*mailbox*source_request_toggle}]
set qsfp_request_dst [get_registers {*qsfp_diagnostics*mailbox*destination_request_sync1}]
set qsfp_result_src [get_registers {*qsfp_diagnostics*mailbox*destination_result_toggle}]
set qsfp_result_dst [get_registers {*qsfp_diagnostics*mailbox*source_result_sync1}]
set_false_path -from $qsfp_request_src -to $qsfp_request_dst
set_false_path -from $qsfp_result_src -to $qsfp_result_dst

# The completion toggle crosses two flops before capture on the third source
# edge. With unrelated phase this gives only TWO full source periods, not
# three. Keep setup timed to that protocol window and cap the bundle to one
# nominal 125-MHz source period. The returned data is held until a later
# accepted request, so a same-edge hold check does not model its stability
# protocol; exempt only hold on this exact bundled-data path. The max-delay
# setup check remains active and post-fit review must verify the actual bundle
# datapath delay against 8 ns.
set qsfp_bundle_src [get_registers {*qsfp_diagnostics*mailbox*destination_snapshot_q* *qsfp_diagnostics*mailbox*destination_timed_out_q}]
set qsfp_bundle_dst [get_registers {*qsfp_diagnostics*mailbox*source_snapshot* *qsfp_diagnostics*mailbox*source_timed_out *qsfp_diagnostics*mailbox*source_valid}]
set_multicycle_path -setup -end 2 -from $qsfp_bundle_src -to $qsfp_bundle_dst
set_false_path -hold -from $qsfp_bundle_src -to $qsfp_bundle_dst
set_max_delay -from $qsfp_bundle_src -to $qsfp_bundle_dst 8.000

# Asynchronous assertion into the dedicated status-domain reset synchronizer;
# its synchronous stage-to-stage deassertion remains timed.
set qsfp_reset_dst [get_registers {*qsfp_diagnostics*mailbox*destination_reset_sync1 *qsfp_diagnostics*mailbox*destination_reset_sync2}]
# The mailbox uses the exact Qsys reset exported by platform_control, rather
# than the raw board/PERST gate. Only reset-controller register outputs drive
# these two asynchronous reset stages. Do not exempt stage1-to-stage2 data.
set qsfp_reset_src [get_registers {*pcie_status*ep_pcie1*rst_controller*}]
set_false_path -from $qsfp_reset_src -to $qsfp_reset_dst

# Restore the vendor's documented PMA-testbus clock intent for these exact
# reconfiguration blocks. Quartus 25.1's unescaped [0] filter misses them.
source [file join [file dirname [info script]] pcie_pma_testbus_review.sdc]
set qsfp_pma_count 0
foreach_in_collection qsfp_pma_clock [get_clocks *] {
    set qsfp_pma_name [get_clock_info -name $qsfp_pma_clock]
    if {![string match {qsfp_core|phy?|*hssi_avmm_interface_inst|pmatestbussel?0?} $qsfp_pma_name]} {
        continue
    }
    if {![regexp {^qsfp_core\|phy[01]\|.*\|pmatestbussel\[0\]$} $qsfp_pma_name]} {
        error "Unexpected QSFP PMA testbus clock: $qsfp_pma_name"
    }
    set qsfp_pma_filter [string map {[ \\[ ] \\]} $qsfp_pma_name]
    set qsfp_pma_selected [get_clocks $qsfp_pma_filter]
    if {[get_collection_size $qsfp_pma_selected] != 1} {
        error "QSFP PMA testbus clock did not resolve exactly once: $qsfp_pma_name"
    }
    set_clock_groups -asynchronous -group $qsfp_pma_selected
    incr qsfp_pma_count
}
if {$qsfp_pma_count != 3} {
    error "Expected exactly three QSFP PMA testbus clocks; got $qsfp_pma_count"
}
