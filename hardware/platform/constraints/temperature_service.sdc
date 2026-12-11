# Source after defining board_clk125. The caller supplies the common board
# reset's registered sources as catapult_temperature_reset_sources. No PERST
# or source-only reset is permitted by the mailbox contract.
proc catapult_temperature_regs {label pattern} {
    set regs [get_registers -nowarn $pattern]
    if {[get_collection_size $regs] == 0} {error "Temperature selector missing $label ($pattern)"}
    return $regs
}
if {![info exists catapult_temperature_reset_sources] ||
    [get_collection_size $catapult_temperature_reset_sources] == 0} {
    error "Supply registered common board-reset sources before temperature SDC"
}
set temperature_adc_clock [catapult_temperature_regs divided_clock {*temperature_frontend*|adc_clk}]
if {[get_collection_size $temperature_adc_clock] != 1} {error "Expected one temperature ADC clock divider"}
create_generated_clock -name catapult_temperature_adc -edges {1 127 251} \
    -source [get_ports {board_clk125}] $temperature_adc_clock
proc catapult_temperature_source_count {collection} {
    set names {}
    foreach_in_collection reg $collection {
        set name [get_register_info -name $reg]
        lappend names [regsub {~DUPLICATE$} $name {}]
    }
    return [llength [lsort -unique $names]]
}
set temperature_requests [catapult_temperature_regs request {*temperature_frontend*publication*request_toggle}]
set temperature_request_entries [catapult_temperature_regs request_entry {*temperature_frontend*publication*request_sync1}]
set temperature_acks [catapult_temperature_regs ack {*temperature_frontend*publication*ack_toggle}]
set temperature_ack_entries [catapult_temperature_regs ack_entry {*temperature_frontend*publication*ack_sync1}]
foreach collection [list $temperature_request_entries $temperature_ack_entries] {
    if {[get_collection_size $collection] != 1} {error "Expected one temperature mailbox control register per role"}
}
if {[catapult_temperature_source_count $temperature_requests] != 1 ||
    [catapult_temperature_source_count $temperature_acks] != 1} {
    error "Expected one logical temperature mailbox source per role"
}
set_false_path -from $temperature_requests -to $temperature_request_entries
set_false_path -from $temperature_acks -to $temperature_ack_entries
set temperature_bundle_src [catapult_temperature_regs held_sample {*temperature_frontend*publication*held_sample*}]
set temperature_bundle_dst [catapult_temperature_regs snapshot {*temperature_frontend*publication*snapshot*}]
set_multicycle_path -setup -end 4 -from $temperature_bundle_src -to $temperature_bundle_dst
set_false_path -hold -from $temperature_bundle_src -to $temperature_bundle_dst
set_max_delay -from $temperature_bundle_src -to $temperature_bundle_dst 24.000
set_false_path -to [catapult_temperature_regs heartbeat_entry {*temperature_frontend*activity*heartbeat_sync1}]
set temperature_reset_entries [catapult_temperature_regs source_reset_entries {
    *temperature_frontend*source_reset_sync1 *temperature_frontend*source_reset_sync2
    *temperature_frontend*sample_reset_sync1 *temperature_frontend*sample_reset_sync2
}]
set_false_path -from $catapult_temperature_reset_sources -to $temperature_reset_entries
derive_clock_uncertainty
set catapult_temperature_sdc_complete 1
