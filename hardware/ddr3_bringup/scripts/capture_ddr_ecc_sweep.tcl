# Capture the auto-started region-7 March scan. The BIST pauses after each
# sticky ECC interrupt; the host logs the stable CSR snapshot and clears only
# the documented volatile ECC clear bit so the scan can resume.
source [file join [file dirname [info script]] ddr_probe_codec.tcl]

proc read_march_probe {claimed_probes} {
    set value 0
    foreach {number shift} {0 0 1 511 2 1022 3 1533 4 2044} {
        set raw [issp_read_probe_data [dict get $claimed_probes $number]]
        set part [hex_to_bigint $raw]
        set value [expr {$value | ($part << $shift)}]
    }
    return $value
}

# Two-master images (calibration debug on): dmaster is first, if_csr_m0
# second. Images built with DDR_SEQ_DEBUG=0 have no dmaster, so the CSR master
# is the only one (that layout is UNVERIFIED on hardware until first read).
set master_paths [get_service_paths master]
switch -- [llength $master_paths] {
    1 { set csr_master [lindex $master_paths 0] }
    2 { set csr_master [lindex $master_paths 1]
        if {[string first "#1)/phy_1/master" $csr_master] < 0} {
            error "Second master path does not match the verified EMIF CSR master: $csr_master"
        } }
    default { error "Expected one or two DDR JTAG masters; found [llength $master_paths]" }
}
if {![regexp {/phy_[0-9]+/master} $csr_master]} {
    error "Master path is not an EMIF CSR master: $csr_master"
}

set march_claimed [dict create]
foreach path [get_service_paths issp] {
    set claimed [claim_service issp $path ecc_sweep]
    set info [issp_get_instance_info $claimed]
    if {[dict get $info source_width] == 1 &&
        [regexp {^be_([0-4])$} [dict get $info instance_name] -> number]} {
        set expected_width [expr {$number == 4 ? 301 : 511}]
        if {[dict get $info probe_width] != $expected_width} {
            close_service issp $claimed
            error "March probe $number width [dict get $info probe_width], expected $expected_width"
        }
        dict set march_claimed $number $claimed
    } else {
        close_service issp $claimed
    }
}
if {[dict size $march_claimed] != 5} {
    foreach claimed [dict values $march_claimed] { close_service issp $claimed }
    error "Expected five March diagnostic probes, found [dict size $march_claimed]"
}

set complete 0
open_service master $csr_master
if {[catch {
    set control [lindex [master_read_32 $csr_master 0x04c0 1] 0]
    if {$control != 0x13} { error "Unexpected ECC control value; refusing clear writes: $control" }
    set initial [master_read_32 $csr_master 0x04c4 3]
    puts "ECC_SWEEP_INITIAL status=[lindex $initial 0] address=[lindex $initial 1] dropped_address=[lindex $initial 2]"
    flush stdout

    set total_sbe 0
    set total_dbe 0
    set total_dropped 0
    set context_good 0
    set context_bad 0
    set dbe_mismatch_good 0
    set dbe_mismatch_bad 0
    set event_number 0
    set deadline [expr {[clock seconds] + 7200}]
    while {[clock seconds] < $deadline} {
        set snapshot [master_read_32 $csr_master 0x04c4 3]
        set status [lindex $snapshot 0]
        set address [lindex $snapshot 1]
        set dropped_address [lindex $snapshot 2]
        if {[expr {$status & 7}] != 0} {
            # The BIST enters ECC_PAUSED after consuming the outstanding read.
            # Confirm the sticky controller snapshot and its current address
            # remain unchanged while paused before issuing the clear pulse.
            after 20
            set stable [master_read_32 $csr_master 0x04c4 3]
            set probe [read_march_probe $march_claimed]
            set bist_phase [expr {($probe >> 6) & 7}]
            set bist_word [expr {($probe >> 9) & ((1 << 26) - 1)}]
            set last_irq_valid [expr {($probe >> 2186) & 1}]
            set last_irq_word [expr {($probe >> 2187) & ((1 << 26) - 1)}]
            set last_irq_phase [expr {($probe >> 2213) & 7}]
            set last_irq_data_valid [expr {($probe >> 2216) & 1}]
            set last_irq_ecc_status [expr {($probe >> 2217) & 15}]
            set last_mismatch_valid [expr {($probe >> 2221) & 1}]
            set last_mismatch_word [expr {($probe >> 2222) & ((1 << 26) - 1)}]
            set last_mismatch_phase [expr {($probe >> 2248) & 7}]
            set last_mismatch_mask [expr {($probe >> 2251) & ((1 << 64) - 1)}]
            set last_mismatch_bits [expr {($probe >> 2315) & 255}]
            after 20
            set stable_again [master_read_32 $csr_master 0x04c4 3]
            set probe_again [read_march_probe $march_claimed]
            set bist_phase_again [expr {($probe_again >> 6) & 7}]
            set bist_word_again [expr {($probe_again >> 9) & ((1 << 26) - 1)}]
            set last_irq_valid_again [expr {($probe_again >> 2186) & 1}]
            set last_irq_word_again [expr {($probe_again >> 2187) & ((1 << 26) - 1)}]
            set last_irq_phase_again [expr {($probe_again >> 2213) & 7}]
            set last_irq_data_valid_again [expr {($probe_again >> 2216) & 1}]
            set last_irq_ecc_status_again [expr {($probe_again >> 2217) & 15}]
            set last_mismatch_valid_again [expr {($probe_again >> 2221) & 1}]
            set last_mismatch_word_again [expr {($probe_again >> 2222) & ((1 << 26) - 1)}]
            set last_mismatch_phase_again [expr {($probe_again >> 2248) & 7}]
            set last_mismatch_mask_again [expr {($probe_again >> 2251) & ((1 << 64) - 1)}]
            set last_mismatch_bits_again [expr {($probe_again >> 2315) & 255}]
            if {$stable ne $stable_again || $bist_phase != $bist_phase_again ||
                $bist_word != $bist_word_again ||
                $last_irq_valid != $last_irq_valid_again ||
                $last_irq_word != $last_irq_word_again ||
                $last_irq_phase != $last_irq_phase_again ||
                $last_irq_data_valid != $last_irq_data_valid_again ||
                $last_irq_ecc_status != $last_irq_ecc_status_again ||
                $last_mismatch_valid != $last_mismatch_valid_again ||
                $last_mismatch_word != $last_mismatch_word_again ||
                $last_mismatch_phase != $last_mismatch_phase_again ||
                $last_mismatch_mask != $last_mismatch_mask_again ||
                $last_mismatch_bits != $last_mismatch_bits_again} {
                error "ECC snapshot/BIST address was not stable while paused"
            }
            incr event_number
            set sbe [expr {($status >> 8) & 0xff}]
            set dbe [expr {($status >> 16) & 0xff}]
            set dropped [expr {($status >> 24) & 0xff}]
            incr total_sbe $sbe
            incr total_dbe $dbe
            incr total_dropped $dropped
            set context_matches [expr {$last_irq_valid && $last_irq_data_valid &&
                $last_irq_word == $bist_word && $last_irq_word == $address &&
                $last_irq_phase == $bist_phase}]
            set mismatch_matches [expr {$last_mismatch_valid &&
                $last_mismatch_word == $bist_word &&
                $last_mismatch_phase == $bist_phase}]
            if {$context_matches} { incr context_good } else { incr context_bad }
            if {$dbe > 0} {
                if {$mismatch_matches} { incr dbe_mismatch_good } else { incr dbe_mismatch_bad }
            }
            puts [format "ECC_SWEEP_EVENT id=%d flags=0x%x sbe=%d dbe=%d dropped=%d controller_word=0x%08x byte=0x%08x dropped_word=0x%08x phase=%d bist_word=0x%07x bist_byte=0x%08x read_valid=%d event_word=0x%07x event_phase=%d event_valid=%d avl_error=0x%x context_match=%d mismatch_match=%d mismatch_byte=0x%07x mismatch_phase=%d mismatch_mask=0x%s mismatch_bits=0x%02x" \
                $event_number [expr {$status & 7}] $sbe $dbe $dropped $address \
                [expr {$address << 6}] $dropped_address $bist_phase $bist_word \
                [expr {$bist_word << 6}] $last_irq_data_valid $last_irq_word \
                $last_irq_phase $last_irq_valid $last_irq_ecc_status $context_matches \
                $mismatch_matches $last_mismatch_word $last_mismatch_phase \
                [bigint_to_hex $last_mismatch_mask 16] $last_mismatch_bits]
            flush stdout

            # Generated controller RTL defines bit 7 as a one-cycle ECC clear.
            # 0x93 preserves the verified ECC/auto-correct/interrupt settings.
            # At this clock, another SBE can arrive before the host observes
            # the cleared status. Accept that only after the BIST word has
            # advanced; otherwise we may relabel the old latch as a new event.
            master_write_32 $csr_master 0x04c0 0x93
            set cleared 0
            for {set retry 0} {$retry < 100} {incr retry} {
                after 2
                set cleared_status [lindex [master_read_32 $csr_master 0x04c4 1] 0]
                if {[expr {$cleared_status & 0xffffff07}] == 0} {
                    set cleared 1
                    break
                }
                set probe_after [read_march_probe $march_claimed]
                set phase_after [expr {($probe_after >> 6) & 7}]
                set word_after [expr {($probe_after >> 9) & ((1 << 26) - 1)}]
                if {$word_after != $bist_word || $phase_after != $bist_phase} {
                    after 20
                    set status_confirm [lindex [master_read_32 $csr_master 0x04c4 1] 0]
                    set probe_confirm [read_march_probe $march_claimed]
                    set phase_confirm [expr {($probe_confirm >> 6) & 7}]
                    set word_confirm [expr {($probe_confirm >> 9) & ((1 << 26) - 1)}]
                    if {[expr {$status_confirm & 7}] != 0 &&
                        ($word_confirm != $bist_word || $phase_confirm != $bist_phase)} {
                        set cleared 1
                        break
                    }
                }
            }
            if {!$cleared} { error "ECC clear did not clear the latch or advance the paused BIST" }
        } else {
            set probe [read_march_probe $march_claimed]
            if {[expr {$probe & 1}] != 0} {
                set complete 1
                break
            }
            after 20
        }
    }
    if {!$complete} { error "Timed out waiting for March completion after 120 minutes" }
    set final_status [lindex [master_read_32 $csr_master 0x04c4 1] 0]
    puts [format "ECC_SWEEP_FINAL sbe=%d dbe=%d dropped=%d events=%d context_good=%d context_bad=%d dbe_mismatch_good=%d dbe_mismatch_bad=%d residual_status=0x%08x" \
        $total_sbe $total_dbe $total_dropped $event_number $context_good $context_bad \
        $dbe_mismatch_good $dbe_mismatch_bad $final_status]
    puts "ECC_SWEEP_COMPLETE=1"
} message options]} {
    foreach claimed [dict values $march_claimed] { close_service issp $claimed }
    close_service master $csr_master
    return -options $options $message
}
foreach claimed [dict values $march_claimed] { close_service issp $claimed }
close_service master $csr_master
