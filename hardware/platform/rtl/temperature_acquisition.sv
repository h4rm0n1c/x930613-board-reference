`default_nettype none
// Stratix V TSD acquisition service. Run this and the undivided TSD IP on
// the same constrained 1-MHz clock. No board pins or thermal policy are driven.
// Integration must independently expire data if this source clock stops;
// an age counter in a stopped domain cannot detect that failure itself.
module temperature_acquisition #(
    parameter integer CLEAR_CYCLES = 2,
    parameter integer CONVERSION_TIMEOUT_CYCLES = 200_000,
    parameter integer REFRESH_INTERVAL_CYCLES = 1_000_000,
    parameter integer STALE_CYCLES = 2_000_000
) (
    input wire clk,
    input wire reset_n,
    input wire sensor_done,
    input wire [7:0] sensor_raw,
    output wire sensor_ce,
    output wire sensor_clear,
    output wire busy,
    output reg sample_valid,
    output reg sample_update,
    output reg [7:0] sample_raw,
    output wire signed [8:0] temperature_c,
    output wire within_characterized_range,
    output reg [31:0] sample_sequence,
    output reg [31:0] sample_age_cycles,
    output reg timed_out,
    output reg [31:0] timeout_count
);
    localparam [1:0] CLEAR = 2'd0, WAIT_LOW = 2'd1,
                     WAIT_DONE = 2'd2, INTERVAL = 2'd3;
    localparam integer CLEAR_WIDTH = (CLEAR_CYCLES < 2) ? 1 : $clog2(CLEAR_CYCLES);
    localparam integer TIMEOUT_WIDTH = (CONVERSION_TIMEOUT_CYCLES < 2) ? 1 :
                                      $clog2(CONVERSION_TIMEOUT_CYCLES);
    localparam integer INTERVAL_WIDTH = (REFRESH_INTERVAL_CYCLES < 2) ? 1 :
                                       $clog2(REFRESH_INTERVAL_CYCLES);
    reg [1:0] state;
    reg [1:0] low_guard;
    reg [CLEAR_WIDTH-1:0] clear_count;
    reg [TIMEOUT_WIDTH-1:0] conversion_count;
    reg [INTERVAL_WIDTH-1:0] interval_count;
    // The generated primitive exposes completion with a held data result.
    // Synchronize completion; raw data is captured only after that delay.
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
    reg done_meta, done_sync;
    assign sensor_ce = 1'b1;
    assign sensor_clear = !reset_n || state == CLEAR;
    assign busy = state != INTERVAL;
    assign temperature_c = $signed({1'b0, sample_raw}) - 9'sd128;
    assign within_characterized_range = sample_valid && sample_raw >= 8'd88 &&
                                       sample_raw <= 8'd228;
    initial begin
        if (CLEAR_CYCLES < 1 || CONVERSION_TIMEOUT_CYCLES < CLEAR_CYCLES + 6 ||
            REFRESH_INTERVAL_CYCLES < 1 || STALE_CYCLES < 1)
            $fatal(1, "invalid temperature acquisition timing parameters");
    end
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            done_meta <= 1'b0;
            done_sync <= 1'b0;
        end else begin
            done_meta <= sensor_done;
            done_sync <= done_meta;
        end
    end
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= CLEAR;
            low_guard <= 0;
            clear_count <= 0;
            conversion_count <= 0;
            interval_count <= 0;
            sample_valid <= 1'b0;
            sample_update <= 1'b0;
            sample_raw <= 0;
            sample_sequence <= 0;
            sample_age_cycles <= 32'hffffffff;
            timed_out <= 1'b0;
            timeout_count <= 0;
        end else begin
            sample_update <= 1'b0;
            if (sample_age_cycles != 32'hffffffff)
                sample_age_cycles <= sample_age_cycles + 1'b1;
            if (sample_age_cycles >= 32'(STALE_CYCLES - 1))
                sample_valid <= 1'b0;
            if (state != INTERVAL) begin
                if (conversion_count == TIMEOUT_WIDTH'(CONVERSION_TIMEOUT_CYCLES - 1)) begin
                    state <= INTERVAL;
                    interval_count <= 0;
                    sample_valid <= 1'b0;
                    timed_out <= 1'b1;
                    if (timeout_count != 32'hffffffff)
                        timeout_count <= timeout_count + 1'b1;
                end else begin
                    conversion_count <= conversion_count + 1'b1;
                    case (state)
                        CLEAR: begin
                            low_guard <= 0;
                            if (clear_count == CLEAR_WIDTH'(CLEAR_CYCLES - 1)) begin
                                clear_count <= 0;
                                state <= WAIT_LOW;
                            end else clear_count <= clear_count + 1'b1;
                        end
                        WAIT_LOW: begin
                            // Flush initial/stale synchronizer values after clear;
                            // especially important when CLEAR_CYCLES is one.
                            low_guard <= {low_guard[0], 1'b1};
                            if (low_guard[1] && !done_sync) state <= WAIT_DONE;
                        end
                        WAIT_DONE: begin
                            if (done_sync) begin
                                sample_raw <= sensor_raw;
                                sample_valid <= 1'b1;
                                sample_update <= 1'b1;
                                sample_sequence <= sample_sequence + 1'b1;
                                sample_age_cycles <= 0;
                                timed_out <= 1'b0;
                                interval_count <= 0;
                                state <= INTERVAL;
                            end
                        end
                        default: state <= CLEAR;
                    endcase
                end
            end else if (interval_count == INTERVAL_WIDTH'(REFRESH_INTERVAL_CYCLES - 1)) begin
                state <= CLEAR;
                clear_count <= 0;
                conversion_count <= 0;
                interval_count <= 0;
            end else interval_count <= interval_count + 1'b1;
        end
    end
endmodule
`default_nettype wire
