// Explicit one-shot diagnostic capture of PCS lock/error offsets. Vendor
// documentation says several candidate status bits clear on read, so starting
// a capture consumes diagnostic state; this is not non-destructive telemetry.
// The exact generated protected CSR for the PHY-only ENA_KR4=0 variation is
// unverified. The upper 96 bits of the legacy 256-bit result are reserved zero.
// There is deliberately no write port and PRBS or MAC statistics are excluded.
module qsfp_status_snapshot #(
    parameter integer TIMEOUT_CYCLES = 1024
) (
    input  wire         clk,
    input  wire         reset,
    input  wire         start,
    output wire [15:0]  status_address,
    output wire         status_read,
    input  wire [31:0]  status_readdata,
    input  wire         status_readdata_valid,
    output reg          busy,
    output reg          snapshot_valid,
    output reg          timed_out,
    output reg  [255:0] snapshot
);
    localparam [1:0] ST_IDLE  = 2'd0;
    localparam [1:0] ST_ISSUE = 2'd1;
    localparam [1:0] ST_WAIT  = 2'd2;
    localparam [2:0] LAST_INDEX = 3'd4;
    localparam integer TIMEOUT_WIDTH = (TIMEOUT_CYCLES < 2) ? 1 :
                                       $clog2(TIMEOUT_CYCLES + 1);
    localparam [TIMEOUT_WIDTH-1:0] TIMEOUT_LAST = TIMEOUT_WIDTH'(TIMEOUT_CYCLES - 1);

    reg [1:0] state = ST_IDLE;
    reg [2:0] index = 3'd0;
    reg [TIMEOUT_WIDTH-1:0] timeout_count = {TIMEOUT_WIDTH{1'b0}};
    reg start_d = 1'b0;

    function [15:0] status_offset(input [2:0] item);
        begin
            case (item)
                3'd0: status_offset = 16'h0013;
                3'd1: status_offset = 16'h0014;
                3'd2: status_offset = 16'h0015;
                3'd3: status_offset = 16'h0016;
                3'd4: status_offset = 16'h0017;
                default: status_offset = 16'h0000;
            endcase
        end
    endfunction

    assign status_address = status_offset(index);
    assign status_read = (state == ST_ISSUE);

    initial begin
        busy = 1'b0;
        snapshot_valid = 1'b0;
        timed_out = 1'b0;
        snapshot = 256'd0;
    end

    always @(posedge clk) begin
        if (reset) begin
            state <= ST_IDLE;
            index <= 3'd0;
            timeout_count <= {TIMEOUT_WIDTH{1'b0}};
            start_d <= 1'b0;
            busy <= 1'b0;
            snapshot_valid <= 1'b0;
            timed_out <= 1'b0;
            snapshot <= 256'd0;
        end else begin
            start_d <= start;
            case (state)
                ST_IDLE: begin
                    busy <= 1'b0;
                    if (start && !start_d) begin
                        index <= 3'd0;
                        timeout_count <= {TIMEOUT_WIDTH{1'b0}};
                        snapshot_valid <= 1'b0;
                        timed_out <= 1'b0;
                        snapshot <= 256'd0;
                        busy <= 1'b1;
                        state <= ST_ISSUE;
                    end
                end

                ST_ISSUE: begin
                    // The generated PHY exposes readdatavalid, so allow a
                    // bounded response wait after each one-cycle read pulse.
                    timeout_count <= {TIMEOUT_WIDTH{1'b0}};
                    state <= ST_WAIT;
                end

                ST_WAIT: begin
                    if (status_readdata_valid) begin
                        snapshot[index * 32 +: 32] <= status_readdata;
                        if (index == LAST_INDEX) begin
                            busy <= 1'b0;
                            snapshot_valid <= 1'b1;
                            state <= ST_IDLE;
                        end else begin
                            index <= index + 1'b1;
                            state <= ST_ISSUE;
                        end
                    end else if (timeout_count == TIMEOUT_LAST) begin
                        busy <= 1'b0;
                        snapshot_valid <= 1'b0;
                        timed_out <= 1'b1;
                        snapshot <= 256'd0;
                        state <= ST_IDLE;
                    end else begin
                        timeout_count <= timeout_count + 1'b1;
                    end
                end

                default: begin
                    state <= ST_IDLE;
                    busy <= 1'b0;
                    snapshot_valid <= 1'b0;
                    timed_out <= 1'b0;
                    timeout_count <= {TIMEOUT_WIDTH{1'b0}};
                end
            endcase
        end
    end
endmodule
