`default_nettype none
// Board-clock sensor and read-only Avalon slave. PCIe crosses into this
// domain through Qsys; PERST must not reset the sensor's in-flight mailbox.
module temperature_peripheral #(
    parameter integer CONVERSION_TIMEOUT_CYCLES=200000,
    parameter integer REFRESH_INTERVAL_CYCLES=1000000,
    parameter integer POLL_CYCLES=1250000,
    parameter integer CAPTURE_TIMEOUT_CYCLES=125000,
    parameter integer STALE_CYCLES=250000000,
    parameter integer HEARTBEAT_BITS=8,
    parameter integer CLOCK_TIMEOUT_CYCLES=125000
) (
    input wire clk,reset_n,
    input wire [5:0] address,
    input wire read,write,
    input wire [31:0] writedata, // Accepted and ignored: the peripheral is read-only.
    output wire [31:0] readdata,
    output wire readdatavalid,waitrequest,
    output wire sample_valid
);
    wire [7:0] sample_raw;
    wire signed [8:0] temperature_c;
    wire within_characterized_range,conversion_busy,conversion_timed_out;
    wire clock_live,capture_pending,capture_timed_out,recovery_pending;
    wire [31:0] sample_sequence,sample_age_cycles,conversion_timeout_count,clock_age_cycles;
    temperature_frontend #(.CONVERSION_TIMEOUT_CYCLES(CONVERSION_TIMEOUT_CYCLES),
        .REFRESH_INTERVAL_CYCLES(REFRESH_INTERVAL_CYCLES),.POLL_CYCLES(POLL_CYCLES),
        .CAPTURE_TIMEOUT_CYCLES(CAPTURE_TIMEOUT_CYCLES),.STALE_CYCLES(STALE_CYCLES),
        .HEARTBEAT_BITS(HEARTBEAT_BITS),.CLOCK_TIMEOUT_CYCLES(CLOCK_TIMEOUT_CYCLES))
        temperature_frontend (
        .board_clk125(clk),.reset_n(reset_n),.sample_valid(sample_valid),
        .sample_raw(sample_raw),.temperature_c(temperature_c),
        .within_characterized_range(within_characterized_range),
        .sample_sequence(sample_sequence),.sample_age_cycles(sample_age_cycles),
        .conversion_busy(conversion_busy),.conversion_timed_out(conversion_timed_out),
        .conversion_timeout_count(conversion_timeout_count),.clock_live(clock_live),
        .clock_age_cycles(clock_age_cycles),.capture_pending(capture_pending),
        .capture_timed_out(capture_timed_out),.recovery_pending(recovery_pending));
    temperature_registers #(.STALE_CYCLES(STALE_CYCLES),
        .CAPTURE_ALLOWANCE_CYCLES(CAPTURE_TIMEOUT_CYCLES)) registers (
        .clk(clk),.reset_n(reset_n),.address(address),.read(read),.write(write),
        .readdata(readdata),.readdatavalid(readdatavalid),.waitrequest(waitrequest),
        .sample_valid(sample_valid),.sample_raw(sample_raw),.temperature_c(temperature_c),
        .within_characterized_range(within_characterized_range),
        .sample_sequence(sample_sequence),.sample_age_cycles(sample_age_cycles),
        .conversion_busy(conversion_busy),.conversion_timed_out(conversion_timed_out),
        .conversion_timeout_count(conversion_timeout_count),.clock_live(clock_live),
        .clock_age_cycles(clock_age_cycles),.capture_pending(capture_pending),
        .capture_timed_out(capture_timed_out),.recovery_pending(recovery_pending));
endmodule
`default_nettype wire
