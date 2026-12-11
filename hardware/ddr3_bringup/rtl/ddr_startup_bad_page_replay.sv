`timescale 1ns/1ps
`default_nettype none

// Copy startup's measured bad-page bitmap into the runtime allocator's map.
// The allocator must remain unqualified until this replay has completed.
module ddr_startup_bad_page_replay #(
    parameter integer PAGE_COUNT = 1_048_576,
    parameter integer PAGE_ADDR_WIDTH = $clog2(PAGE_COUNT),
    parameter integer COUNT_WIDTH = $clog2(PAGE_COUNT + 1),
    parameter integer OP_TIMEOUT_CYCLES = 1024,
    parameter integer TIMER_WIDTH = $clog2(OP_TIMEOUT_CYCLES + 1)
) (
    input  wire                     clk,
    input  wire                     reset_n,
    input  wire                     start,
    input  wire                     target_map_ready,

    output wire                     source_lookup_valid,
    input  wire                     source_lookup_ready,
    output wire [PAGE_ADDR_WIDTH-1:0] source_lookup_page,
    input  wire                     source_lookup_response_valid,
    input  wire                     source_lookup_bad,

    output wire                     target_retire_valid,
    input  wire                     target_retire_ready,
    output wire [PAGE_ADDR_WIDTH-1:0] target_retire_page,
    input  wire                     target_retire_done_valid,
    input  wire [PAGE_ADDR_WIDTH-1:0] target_retire_done_page,

    output reg                      replay_done,
    output reg                      replay_error,
    output reg  [PAGE_ADDR_WIDTH-1:0] scan_page,
    output reg  [COUNT_WIDTH-1:0]   imported_bad_page_count
);
    localparam [2:0] WAIT_READY = 3'd0;
    localparam [2:0] ISSUE_LOOKUP = 3'd1;
    localparam [2:0] WAIT_LOOKUP = 3'd2;
    localparam [2:0] ISSUE_RETIRE = 3'd3;
    localparam [2:0] WAIT_RETIRE = 3'd4;
    localparam [2:0] DONE = 3'd5;
    localparam [2:0] ERROR = 3'd6;
    localparam [PAGE_ADDR_WIDTH-1:0] LAST_PAGE =
        PAGE_ADDR_WIDTH'(PAGE_COUNT - 1);
    localparam [TIMER_WIDTH-1:0] LAST_TIMEOUT =
        TIMER_WIDTH'(OP_TIMEOUT_CYCLES - 1);

    reg [2:0] state;
    reg [TIMER_WIDTH-1:0] operation_timer;

    assign source_lookup_valid = (state == ISSUE_LOOKUP);
    assign source_lookup_page = scan_page;
    assign target_retire_valid = (state == ISSUE_RETIRE);
    assign target_retire_page = scan_page;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= WAIT_READY;
            operation_timer <= {TIMER_WIDTH{1'b0}};
            replay_done <= 1'b0;
            replay_error <= 1'b0;
            scan_page <= {PAGE_ADDR_WIDTH{1'b0}};
            imported_bad_page_count <= {COUNT_WIDTH{1'b0}};
        end else begin
            case (state)
                WAIT_READY: begin
                    if (start && target_map_ready) begin
                        scan_page <= {PAGE_ADDR_WIDTH{1'b0}};
                        operation_timer <= {TIMER_WIDTH{1'b0}};
                        state <= ISSUE_LOOKUP;
                    end
                end
                ISSUE_LOOKUP: begin
                    if (source_lookup_ready) begin
                        operation_timer <= {TIMER_WIDTH{1'b0}};
                        state <= WAIT_LOOKUP;
                    end else if (operation_timer == LAST_TIMEOUT) begin
                        replay_error <= 1'b1;
                        state <= ERROR;
                    end else begin
                        operation_timer <= operation_timer + 1'b1;
                    end
                end
                WAIT_LOOKUP: begin
                    if (source_lookup_response_valid) begin
                        operation_timer <= {TIMER_WIDTH{1'b0}};
                        if (source_lookup_bad)
                            state <= ISSUE_RETIRE;
                        else if (scan_page == LAST_PAGE) begin
                            replay_done <= 1'b1;
                            state <= DONE;
                        end else begin
                            scan_page <= scan_page + 1'b1;
                            state <= ISSUE_LOOKUP;
                        end
                    end else if (operation_timer == LAST_TIMEOUT) begin
                        replay_error <= 1'b1;
                        state <= ERROR;
                    end else begin
                        operation_timer <= operation_timer + 1'b1;
                    end
                end
                ISSUE_RETIRE: begin
                    if (target_retire_ready) begin
                        operation_timer <= {TIMER_WIDTH{1'b0}};
                        state <= WAIT_RETIRE;
                    end else if (operation_timer == LAST_TIMEOUT) begin
                        replay_error <= 1'b1;
                        state <= ERROR;
                    end else begin
                        operation_timer <= operation_timer + 1'b1;
                    end
                end
                WAIT_RETIRE: begin
                    if (target_retire_done_valid) begin
                        operation_timer <= {TIMER_WIDTH{1'b0}};
                        if (target_retire_done_page != scan_page) begin
                            replay_error <= 1'b1;
                            state <= ERROR;
                        end else begin
                            imported_bad_page_count <=
                                imported_bad_page_count + 1'b1;
                            if (scan_page == LAST_PAGE) begin
                                replay_done <= 1'b1;
                                state <= DONE;
                            end else begin
                                scan_page <= scan_page + 1'b1;
                                state <= ISSUE_LOOKUP;
                            end
                        end
                    end else if (operation_timer == LAST_TIMEOUT) begin
                        replay_error <= 1'b1;
                        state <= ERROR;
                    end else begin
                        operation_timer <= operation_timer + 1'b1;
                    end
                end
                DONE: begin
                    replay_done <= 1'b1;
                end
                ERROR: begin
                    replay_error <= 1'b1;
                end
                default: begin
                    replay_error <= 1'b1;
                    state <= ERROR;
                end
            endcase
        end
    end
endmodule

`default_nettype wire
