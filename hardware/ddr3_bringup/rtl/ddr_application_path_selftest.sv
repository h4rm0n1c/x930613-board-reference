`timescale 1ns/1ps
`default_nettype none

// Destructive, bounded smoke test for the post-qualification application path.
// It holds a healthy allocator candidate before grant and verifies that the
// access guard rejects it without issuing DDR traffic. It then accepts that
// page, writes all 64 512-bit words, reads them back, and withholds
// application-memory readiness until all checks succeed.
module ddr_application_path_selftest #(
    parameter integer PAGE_ADDR_WIDTH = 20,
    parameter integer TIMEOUT_CYCLES = 1_000_000
) (
    input  wire                         clk,
    input  wire                         reset_n,
    input  wire                         start,

    output wire                         allocate_valid,
    input  wire                         allocate_ready,
    input  wire                         allocation_valid,
    output wire                         allocation_ready,
    input  wire                         allocation_success,
    input  wire [PAGE_ADDR_WIDTH-1:0]   allocation_page,
    input  wire [PAGE_ADDR_WIDTH:0]     allocated_page_limit,

    output wire                         request_valid,
    input  wire                         request_ready,
    output wire                         request_write,
    output wire [PAGE_ADDR_WIDTH-1:0]   request_page,
    output wire [5:0]                   request_word_in_page,
    output wire [511:0]                 request_writedata,
    output wire [63:0]                  request_byteenable,
    input  wire                         response_valid,
    output wire                         response_ready,
    input  wire [511:0]                 response_readdata,
    input  wire [3:0]                   response_error,
    input  wire                         memory_command_issued,

    output wire                         done,
    output wire                         failed,
    output reg                          allocation_guard_test_passed,
    output wire [PAGE_ADDR_WIDTH-1:0]   tested_page,
    output wire [6:0]                   completed_words
);
    localparam [3:0] IDLE          = 4'd0;
    localparam [3:0] ALLOCATE      = 4'd1;
    localparam [3:0] ALLOC_WAIT    = 4'd2;
    localparam [3:0] WRITE_ISSUE   = 4'd3;
    localparam [3:0] WRITE_RESPONSE= 4'd4;
    localparam [3:0] READ_ISSUE    = 4'd5;
    localparam [3:0] READ_RESPONSE = 4'd6;
    localparam [3:0] UNALLOCATED_ISSUE    = 4'd7;
    localparam [3:0] UNALLOCATED_RESPONSE = 4'd8;
    localparam [3:0] ALLOCATION_ACCEPT    = 4'd9;
    localparam [3:0] COMPLETE             = 4'd10;
    localparam [3:0] FAILED               = 4'd11;

    reg [3:0] state;
    reg [PAGE_ADDR_WIDTH-1:0] page_q;
    reg [5:0] word_q;
    reg [6:0] completed_words_q;
    reg [31:0] watchdog;

    function automatic [511:0] test_pattern(input [5:0] word_index);
        integer lane;
        reg [31:0] word_pattern;
        begin
            // For a six-bit index, multiplication by 0x00010101 is
            // exactly three non-overlapping byte copies. Keep this wiring
            // out of a DSP: readback comparison feeds the word counter.
            word_pattern = 32'h9306_1301 ^
                {8'd0, {3{2'd0, word_index}}};
            for (lane = 0; lane < 16; lane = lane + 1) begin
                test_pattern[lane*32 +: 32] = word_pattern ^
                    (lane * 32'h0101_0101);
            end
        end
    endfunction

    assign allocate_valid = (state == ALLOCATE);
    assign allocation_ready = (state == ALLOCATION_ACCEPT);
    assign request_valid = (state == UNALLOCATED_ISSUE) ||
                           (state == WRITE_ISSUE) || (state == READ_ISSUE);
    assign request_write = (state == WRITE_ISSUE);
    assign request_page = page_q;
    assign request_word_in_page = word_q;
    assign request_writedata = test_pattern(word_q);
    assign request_byteenable = 64'hffff_ffff_ffff_ffff;
    assign response_ready = (state == UNALLOCATED_RESPONSE) ||
                            (state == WRITE_RESPONSE) ||
                            (state == READ_RESPONSE);
    assign done = (state == COMPLETE) || (state == FAILED);
    assign failed = (state == FAILED);
    assign tested_page = page_q;
    assign completed_words = completed_words_q;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= IDLE;
            page_q <= {PAGE_ADDR_WIDTH{1'b0}};
            word_q <= 6'd0;
            completed_words_q <= 7'd0;
            watchdog <= 32'd0;
            allocation_guard_test_passed <= 1'b0;
        end else begin
            if (state == IDLE || state == COMPLETE || state == FAILED) begin
                watchdog <= 32'd0;
                if (state == IDLE && start) begin
                    word_q <= 6'd0;
                    completed_words_q <= 7'd0;
                    allocation_guard_test_passed <= 1'b0;
                    state <= ALLOCATE;
                end
            end else if (watchdog >= TIMEOUT_CYCLES - 1) begin
                state <= FAILED;
                watchdog <= 32'd0;
            end else begin
                watchdog <= watchdog + 1'b1;
                if (memory_command_issued &&
                    (state == UNALLOCATED_ISSUE ||
                     state == UNALLOCATED_RESPONSE)) begin
                    state <= FAILED;
                end else case (state)
                    ALLOCATE: begin
                        if (allocate_valid && allocate_ready)
                            state <= ALLOC_WAIT;
                    end
                    ALLOC_WAIT: begin
                        if (allocation_valid) begin
                            if (allocation_success &&
                                allocated_page_limit == {1'b0, allocation_page}) begin
                                page_q <= allocation_page;
                                state <= UNALLOCATED_ISSUE;
                            end else begin
                                state <= FAILED;
                            end
                        end
                    end
                    UNALLOCATED_ISSUE: begin
                        if (request_valid && request_ready)
                            state <= UNALLOCATED_RESPONSE;
                    end
                    UNALLOCATED_RESPONSE: begin
                        if (response_valid) begin
                            if (response_error == 4'd4 && !memory_command_issued) begin
                                allocation_guard_test_passed <= 1'b1;
                                state <= ALLOCATION_ACCEPT;
                            end else begin
                                state <= FAILED;
                            end
                        end
                    end
                    ALLOCATION_ACCEPT: begin
                        if (allocation_valid && allocation_ready) begin
                            if (allocation_success && allocation_page == page_q) begin
                                word_q <= 6'd0;
                                state <= WRITE_ISSUE;
                            end else begin
                                state <= FAILED;
                            end
                        end
                    end
                    WRITE_ISSUE: begin
                        if (request_valid && request_ready)
                            state <= WRITE_RESPONSE;
                    end
                    WRITE_RESPONSE: begin
                        if (response_valid) begin
                            if (response_error != 4'd0) begin
                                state <= FAILED;
                            end else begin
                                if (word_q == 6'd63) begin
                                    word_q <= 6'd0;
                                    state <= READ_ISSUE;
                                end else begin
                                    word_q <= word_q + 1'b1;
                                    state <= WRITE_ISSUE;
                                end
                            end
                        end
                    end
                    READ_ISSUE: begin
                        if (request_valid && request_ready)
                            state <= READ_RESPONSE;
                    end
                    READ_RESPONSE: begin
                        if (response_valid) begin
                            if (response_error != 4'd0 ||
                                response_readdata !== test_pattern(word_q)) begin
                                state <= FAILED;
                            end else begin
                                completed_words_q <= completed_words_q + 1'b1;
                                if (word_q == 6'd63)
                                    state <= COMPLETE;
                                else begin
                                    word_q <= word_q + 1'b1;
                                    state <= READ_ISSUE;
                                end
                            end
                        end
                    end
                    default: state <= FAILED;
                endcase
            end
        end
    end
endmodule

`default_nettype wire
