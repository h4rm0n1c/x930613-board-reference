// Supervises the fabric MII PLL using the stable board oscillator.
// Register initial values are loaded from FPGA configuration; no board reset
// or external pin is assumed. The PHYs remain independently reset until their
// operational sequencing is reviewed.
module qsfp_pll_supervisor #(
    parameter integer RESET_CYCLES = 16,
    parameter integer LOCK_TIMEOUT_CYCLES = 1000000
) (
    input  wire clk,
    input  wire pll_locked_async,
    output wire pll_areset,
    output reg  pll_ready
);
    localparam [1:0] ST_RESET_PULSE = 2'd0;
    localparam [1:0] ST_WAIT_LOCK   = 2'd1;
    localparam [1:0] ST_READY       = 2'd2;
    localparam integer COUNT_LIMIT =
        (RESET_CYCLES > LOCK_TIMEOUT_CYCLES) ? RESET_CYCLES : LOCK_TIMEOUT_CYCLES;
    localparam integer COUNT_WIDTH = (COUNT_LIMIT < 2) ? 1 : $clog2(COUNT_LIMIT + 1);
    localparam [COUNT_WIDTH-1:0] RESET_COUNT_LAST = COUNT_WIDTH'(RESET_CYCLES - 1);
    localparam [COUNT_WIDTH-1:0] LOCK_COUNT_LAST = COUNT_WIDTH'(LOCK_TIMEOUT_CYCLES - 1);

    reg [1:0] state = ST_RESET_PULSE;
    reg [COUNT_WIDTH-1:0] count = {COUNT_WIDTH{1'b0}};
    reg pll_locked_meta = 1'b0;
    reg pll_locked_sync = 1'b0;

    assign pll_areset = (state == ST_RESET_PULSE);

    initial pll_ready = 1'b0;

    always @(posedge clk) begin
        pll_locked_meta <= pll_locked_async;
        pll_locked_sync <= pll_locked_meta;

        case (state)
            ST_RESET_PULSE: begin
                pll_ready <= 1'b0;
                if (count == RESET_COUNT_LAST) begin
                    count <= {COUNT_WIDTH{1'b0}};
                    state <= ST_WAIT_LOCK;
                end else begin
                    count <= count + 1'b1;
                end
            end

            ST_WAIT_LOCK: begin
                if (pll_locked_sync) begin
                    count <= {COUNT_WIDTH{1'b0}};
                    pll_ready <= 1'b1;
                    state <= ST_READY;
                end else if (count == LOCK_COUNT_LAST) begin
                    count <= {COUNT_WIDTH{1'b0}};
                    state <= ST_RESET_PULSE;
                end else begin
                    count <= count + 1'b1;
                end
            end

            ST_READY: begin
                if (!pll_locked_sync) begin
                    count <= {COUNT_WIDTH{1'b0}};
                    pll_ready <= 1'b0;
                    state <= ST_RESET_PULSE;
                end
            end

            default: begin
                count <= {COUNT_WIDTH{1'b0}};
                pll_ready <= 1'b0;
                state <= ST_RESET_PULSE;
            end
        endcase
    end
endmodule
