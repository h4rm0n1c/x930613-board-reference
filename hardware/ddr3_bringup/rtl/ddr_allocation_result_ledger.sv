`default_nettype none

// AFI-domain, one-command-at-a-time allocation ledger for a remote client.
// Results are retained across source/PCIe resets because this block resets
// only with the DDR service. A request ID is monotonic within a DDR session:
// replaying the most recently granted ID returns the same page, while an
// older ID is rejected instead of silently consuming another page.
module ddr_allocation_result_ledger #(
    parameter integer PAGE_ADDR_WIDTH = 20
) (
    input  wire                      clk,
    input  wire                      reset_n,
    input  wire                      memory_ready,

    input  wire                      request_valid,
    output wire                      request_ready,
    input  wire [31:0]               request_id,

    output wire                      allocate_valid,
    input  wire                      allocate_ready,
    output wire                      allocation_ready,
    input  wire                      allocation_valid,
    input  wire                      allocation_success,
    input  wire [PAGE_ADDR_WIDTH-1:0] allocation_page,

    output wire                      result_valid,
    input  wire                      result_ready,
    output reg  [31:0]               result_id,
    output reg  [1:0]                result_status,
    output reg  [PAGE_ADDR_WIDTH-1:0] result_page,
    output reg                       result_page_valid,
    output reg                       busy
);
    localparam [1:0] STATUS_GRANTED = 2'd0;
    localparam [1:0] STATUS_EXHAUSTED = 2'd1;
    localparam [1:0] STATUS_STALE_ID = 2'd2;
    localparam [1:0] STATUS_NOT_READY = 2'd3;

    localparam [1:0] IDLE = 2'd0;
    localparam [1:0] ISSUE = 2'd1;
    localparam [1:0] WAIT_GRANT = 2'd2;
    localparam [1:0] RESULT = 2'd3;
    reg [1:0] state;
    reg [31:0] last_request_id;
    reg last_request_valid;
    reg [1:0] last_result_status;
    reg [PAGE_ADDR_WIDTH-1:0] last_result_page;
    reg last_result_page_valid;
    reg [31:0] pending_request_id;

    assign request_ready = reset_n && state == IDLE;
    assign allocate_valid = state == ISSUE;
    assign allocation_ready = state == WAIT_GRANT;
    assign result_valid = state == RESULT;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= IDLE;
            last_request_id <= 32'd0;
            last_request_valid <= 1'b0;
            last_result_status <= STATUS_NOT_READY;
            last_result_page <= {PAGE_ADDR_WIDTH{1'b0}};
            last_result_page_valid <= 1'b0;
            pending_request_id <= 32'd0;
            result_id <= 32'd0;
            result_status <= STATUS_NOT_READY;
            result_page <= {PAGE_ADDR_WIDTH{1'b0}};
            result_page_valid <= 1'b0;
            busy <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    busy <= 1'b0;
                    if (request_valid && request_ready) begin
                        pending_request_id <= request_id;
                        result_id <= request_id;
                        result_page <= {PAGE_ADDR_WIDTH{1'b0}};
                        result_page_valid <= 1'b0;
                        if (!memory_ready) begin
                            result_status <= STATUS_NOT_READY;
                            state <= RESULT;
                        end else if (last_request_valid &&
                                     request_id == last_request_id) begin
                            // An acknowledged result remains cached, so a
                            // retry after PCIe reset is idempotent.
                            result_status <= last_result_status;
                            result_page <= last_result_page;
                            result_page_valid <= last_result_page_valid;
                            state <= RESULT;
                        end else if (last_request_valid &&
                                     request_id < last_request_id) begin
                            result_status <= STATUS_STALE_ID;
                            state <= RESULT;
                        end else begin
                            state <= ISSUE;
                            busy <= 1'b1;
                        end
                    end
                end
                ISSUE: begin
                    busy <= 1'b1;
                    // Once the command has been accepted, do not cancel it
                    // just because readiness changes. The allocator may
                    // already be accepting the same request this cycle.
                    if (allocate_valid && allocate_ready) begin
                        state <= WAIT_GRANT;
                    end
                end
                WAIT_GRANT: begin
                    busy <= 1'b1;
                    if (allocation_valid && allocation_ready) begin
                        result_id <= pending_request_id;
                        result_page <= allocation_page;
                        result_page_valid <= allocation_success;
                        result_status <= allocation_success ?
                                         STATUS_GRANTED : STATUS_EXHAUSTED;
                        last_request_id <= pending_request_id;
                        last_request_valid <= 1'b1;
                        last_result_status <= allocation_success ?
                                              STATUS_GRANTED : STATUS_EXHAUSTED;
                        last_result_page <= allocation_success ? allocation_page :
                                            {PAGE_ADDR_WIDTH{1'b0}};
                        last_result_page_valid <= allocation_success;
                        state <= RESULT;
                    end
                end
                RESULT: begin
                    busy <= 1'b0;
                    if (result_valid && result_ready)
                        state <= IDLE;
                end
                default: begin
                    state <= IDLE;
                    busy <= 1'b0;
                end
            endcase
        end
    end
endmodule

`default_nettype wire
