`default_nettype none
// Physical sensor boundary, using the exact-part generated on_die_temperature
// QIP from create_on_die_temperature.tcl. No external board pin is consumed.
// The owning project must constrain divider|adc_clk and route it as a clock;
// see temperature_clock_divider. Outputs are synchronous to board_clk125.
module temperature_frontend #(
    parameter integer CONVERSION_TIMEOUT_CYCLES=200000,
    parameter integer REFRESH_INTERVAL_CYCLES=1000000,
    parameter integer POLL_CYCLES=1250000,
    parameter integer CAPTURE_TIMEOUT_CYCLES=125000,
    parameter integer STALE_CYCLES=250000000,
    parameter integer HEARTBEAT_BITS=8,
    parameter integer CLOCK_TIMEOUT_CYCLES=125000
) (
    input wire board_clk125,reset_n,
    output wire sample_valid,
    output wire [7:0] sample_raw,
    output wire signed [8:0] temperature_c,
    output wire within_characterized_range,
    output wire [31:0] sample_sequence,sample_age_cycles,
    output wire conversion_busy,conversion_timed_out,
    output wire [31:0] conversion_timeout_count,
    output wire clock_live,
    output wire [31:0] clock_age_cycles,
    output wire capture_pending,capture_timed_out,recovery_pending
);
    wire adc_clk,sensor_ce,sensor_clear,sensor_done;
    wire [7:0] sensor_raw;
    temperature_clock_divider divider(.board_clk(board_clk125),.reset_n(reset_n),.adc_clk(adc_clk));
    on_die_temperature sensor(.clk(adc_clk),.ce(sensor_ce),.clr(sensor_clear),
        .tsdcaldone(sensor_done),.tsdcalo(sensor_raw));
    temperature_service #(.CONVERSION_TIMEOUT_CYCLES(CONVERSION_TIMEOUT_CYCLES),
        .REFRESH_INTERVAL_CYCLES(REFRESH_INTERVAL_CYCLES),.POLL_CYCLES(POLL_CYCLES),
        .CAPTURE_TIMEOUT_CYCLES(CAPTURE_TIMEOUT_CYCLES),.STALE_CYCLES(STALE_CYCLES),
        .HEARTBEAT_BITS(HEARTBEAT_BITS),.CLOCK_TIMEOUT_CYCLES(CLOCK_TIMEOUT_CYCLES))
        service(.reset_n(reset_n),.monitor_clk(board_clk125),
        .sample_clk(adc_clk),.sensor_done(sensor_done),.sensor_raw(sensor_raw),
        .sensor_ce(sensor_ce),.sensor_clear(sensor_clear),.sample_valid(sample_valid),
        .sample_raw(sample_raw),.temperature_c(temperature_c),
        .within_characterized_range(within_characterized_range),
        .sample_sequence(sample_sequence),.sample_age_cycles(sample_age_cycles),
        .conversion_busy(conversion_busy),.conversion_timed_out(conversion_timed_out),
        .conversion_timeout_count(conversion_timeout_count),.clock_live(clock_live),
        .clock_age_cycles(clock_age_cycles),.capture_pending(capture_pending),
        .capture_timed_out(capture_timed_out),.recovery_pending(recovery_pending));
endmodule
`default_nettype wire
