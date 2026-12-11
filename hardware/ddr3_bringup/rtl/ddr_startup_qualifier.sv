`timescale 1ns/1ps
`default_nettype none

// Destructive power-on DDR qualification followed by a card-resident bad-page
// map. Application memory must remain gated until the full March test ends
// and every accepted mismatch has completed its map retirement transaction.
//
// EXTERNAL_MAP = 0: the qualifier keeps its own 1M x 1 bitmap, read back over
// the bad_page_lookup port (ddr_startup_bad_page_replay copies it into the
// runtime allocator).
// EXTERNAL_MAP = 1: no bitmap here. Each fault goes straight to an external
// map's retire port (the runtime allocator's, through ext_retire_*), which
// already ignores a page it holds; ext_map_ready and ext_unique_bad_pages come
// from that map. This saves a 64-M20K copy of the same bitmap. The lookup port is unused in this mode.
module ddr_startup_qualifier #(
    parameter integer EXTERNAL_MAP = 0,
    parameter integer PAGE_COUNT = 1_048_576,
    parameter integer WORD_COUNT = 67_108_864,
    parameter integer TIMEOUT_CYCLES = 200_000_000,
    parameter integer PAGE_ADDR_WIDTH = $clog2(PAGE_COUNT),
    parameter integer COUNT_WIDTH = $clog2(PAGE_COUNT + 1)
) (
    input  wire                     clk,
    input  wire                     reset_n,
    input  wire                     init_done,
    input  wire                     cal_success,
    input  wire                     cal_fail,
    input  wire                     avl_waitrequest_n,
    input  wire [511:0]             avl_readdata,
    input  wire                     avl_readdatavalid,
    input  wire [3:0]               avl_rdata_error,
    input  wire                     ecc_interrupt,
    output wire                     avl_beginbursttransfer,
    output wire [25:0]              avl_address,
    output wire [6:0]               avl_burstcount,
    output wire                     avl_read,
    output wire                     avl_write,
    output wire [511:0]             avl_writedata,
    output wire [63:0]              avl_byteenable,
    output wire                     qualification_done,
    output wire                     qualification_fatal,
    output wire                     qualification_degraded,
    output wire                     qualified_page_map_ready,
    output wire [COUNT_WIDTH-1:0]   usable_page_count,
    output wire [COUNT_WIDTH-1:0]   bad_page_count,
    output wire [3:0]               result_code,
    output wire [3:0]               fatal_code,
    output wire [31:0]              mismatch_count,
    output wire [31:0]              ecc_status_count,
    output wire [31:0]              ecc_interrupt_count,
    output wire [25:0]              last_mismatch_address,
    input  wire                     bad_page_lookup_valid,
    output wire                     bad_page_lookup_ready,
    input  wire [PAGE_ADDR_WIDTH-1:0] bad_page_lookup_page,
    output wire                     bad_page_lookup_response_valid,
    output wire                     bad_page_lookup,
    input  wire                     ext_map_ready,
    output wire                     ext_retire_valid,
    input  wire                     ext_retire_ready,
    output wire [PAGE_ADDR_WIDTH-1:0] ext_retire_page,
    input  wire                     ext_retire_done_valid,
    input  wire [COUNT_WIDTH-1:0]   ext_unique_bad_pages
);
    wire map_ready;
    wire fault_valid;
    wire fault_ready;
    wire [25:0] fault_word_address;
    wire [PAGE_ADDR_WIDTH-1:0] retire_page =
        fault_word_address[6 +: PAGE_ADDR_WIDTH];
    wire map_retire_response_valid;
    wire [PAGE_ADDR_WIDTH-1:0] map_retire_response_page;
    wire [COUNT_WIDTH-1:0] unique_bad_pages;
    wire bist_done;
    wire bist_fail;
    wire map_retire_ready;
    reg retirement_pending;

    // The full-page bitmap is cleared before the destructive March scan.
    // The generated Catapult EMIF maps avl_rdata_error to DBE. SBE details are
    // available through its interrupt/CSR path, not this autonomous wrapper.
    // Retire DBEs and data mismatches, but not an SBE-only corrected response.
    // Backpressure the BIST until the map confirms acceptance.
    assign fault_ready = map_ready && map_retire_ready;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            retirement_pending <= 1'b0;
        end else begin
            case ({fault_valid && fault_ready,
                   map_retire_response_valid})
                2'b10: retirement_pending <= 1'b1;
                2'b01: retirement_pending <= 1'b0;
                default: retirement_pending <= retirement_pending;
            endcase
        end
    end

    ddr3_comprehensive_bist #(
        .TIMEOUT_CYCLES(TIMEOUT_CYCLES),
        .WORD_COUNT(WORD_COUNT),
        .START_WORD(26'd0),
        .CAPTURE_ECC_EVENT_DATA(1'b0)
    ) qualification_bist (
        .clk(clk), .reset_n(reset_n), .init_done(init_done),
        .cal_success(cal_success), .cal_fail(cal_fail),
        // The EMIF ECC interrupt is sticky until its CSR is explicitly cleared.
        // This autonomous path has no CSR clear master, so do not pause on it.
        .test_enable(map_ready), .ecc_pause_enable(1'b0),
        .avl_beginbursttransfer(avl_beginbursttransfer),
        .avl_address(avl_address), .avl_burstcount(avl_burstcount),
        .avl_read(avl_read), .avl_write(avl_write),
        .avl_writedata(avl_writedata), .avl_byteenable(avl_byteenable),
        .avl_waitrequest_n(avl_waitrequest_n), .avl_readdata(avl_readdata),
        .avl_readdatavalid(avl_readdatavalid),
        .avl_rdata_error(avl_rdata_error), .ecc_interrupt(ecc_interrupt),
        .qualification_fault_ready(fault_ready),
        .qualification_fault_valid(fault_valid),
        .qualification_fault_word_address(fault_word_address),
        .event_valid(), .event_address(), .event_data_valid(),
        .last_irq_valid(), .last_irq_address(), .last_irq_phase(),
        .last_irq_data_valid(), .last_irq_ecc_status(),
        .event_expected(), .event_observed(), .event_ecc_status(),
        .event_ecc_interrupt(), .mismatch_valid(), .mismatch_address(),
        .mismatch_expected(), .mismatch_observed(), .last_mismatch_valid(),
        .last_mismatch_phase(), .last_mismatch_byte_mask(),
        .last_mismatch_bit_mask(), .first_irq_valid(), .first_irq_address(),
        .bist_done(bist_done), .bist_fail(bist_fail),
        .result_code(result_code), .fatal_code(fatal_code),
        .mismatch_count(mismatch_count),
        .ecc_status_count(ecc_status_count),
        .ecc_interrupt_count(ecc_interrupt_count),
        .phase_error_mask(), .region_error_mask(), .mismatch_log(),
        .mismatch_log_count(), .mismatch_log_overflow(), .current_phase(),
        .current_address(), .last_mismatch_address(last_mismatch_address),
        .phase_mismatch_counts(), .region_mismatch_counts()
    );

    generate if (EXTERNAL_MAP != 0) begin : g_external_map
        assign map_ready = ext_map_ready;
        assign map_retire_ready = ext_retire_ready;
        assign ext_retire_valid = fault_valid && map_ready;
        assign ext_retire_page = retire_page;
        assign map_retire_response_valid = ext_retire_done_valid;
        assign map_retire_response_page = {PAGE_ADDR_WIDTH{1'b0}};
        assign unique_bad_pages = ext_unique_bad_pages;
        assign bad_page_lookup_ready = 1'b0;
        assign bad_page_lookup_response_valid = 1'b0;
        assign bad_page_lookup = 1'b0;
    end else begin : g_internal_map
        assign ext_retire_valid = 1'b0;
        assign ext_retire_page = {PAGE_ADDR_WIDTH{1'b0}};
        ddr_bad_page_map #(
            .PAGE_COUNT(PAGE_COUNT),
            .PAGE_ADDR_WIDTH(PAGE_ADDR_WIDTH),
            .COUNT_WIDTH(COUNT_WIDTH)
        ) page_map (
            .clk(clk), .reset_n(reset_n), .map_ready(map_ready),
            .retire_valid(fault_valid), .retire_ready(map_retire_ready),
            .retire_page(retire_page),
            .retire_response_valid(map_retire_response_valid),
            .retire_response_page(map_retire_response_page),
            .lookup_valid(bad_page_lookup_valid),
            .lookup_ready(bad_page_lookup_ready),
            .lookup_page(bad_page_lookup_page),
            .lookup_response_valid(bad_page_lookup_response_valid),
            .lookup_bad(bad_page_lookup),
            .unique_bad_pages(unique_bad_pages)
        );
    end endgenerate

    assign qualification_done = bist_done && !retirement_pending;
    assign qualification_fatal = (fatal_code != 4'd0);
    assign qualified_page_map_ready = qualification_done && !qualification_fatal;
    assign bad_page_count = unique_bad_pages;
    assign usable_page_count = qualified_page_map_ready ?
        COUNT_WIDTH'(PAGE_COUNT) - unique_bad_pages : {COUNT_WIDTH{1'b0}};
    assign qualification_degraded = bist_fail || qualification_fatal ||
                                    (unique_bad_pages != {COUNT_WIDTH{1'b0}});
endmodule

`default_nettype wire
