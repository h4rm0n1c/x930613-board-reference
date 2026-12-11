`default_nettype none
// Reusable raw parallel lane test service. Its TX output is only a pattern;
// the owning PHY reset policy must independently hold unwanted TX lanes reset.
// No Ethernet/PCS framing or physical bit-order/routing claim is implied.
// Snapshot format: [63:0] checked bits, [127:64] bit errors, [159:128]
// lost-lock count, bit160 PRBS lock, bit161 inverted, bit162 checker enabled.
// Remaining bits reserved zero. Counters retain across enable/lock changes;
// common reset clears them. Read counter deltas only within one reset session.
module qsfp_lane_diagnostics #(
    parameter integer DATA_BITS=40,
    parameter integer LOCK_WORDS=64,
    parameter integer SNAPSHOT_TIMEOUT_CYCLES=125000,
    parameter integer CLOCK_TIMEOUT_CYCLES=125000,
    parameter integer CLOCK_WINDOW_CYCLES=16777216
) (
    input wire reset_n,monitor_clk,
    input wire tx_clk,rx_clk,
    input wire tx_enable,rx_enable,
    output wire [DATA_BITS-1:0] tx_data,
    input wire [DATA_BITS-1:0] rx_data,
    input wire capture,
    output wire capture_ready,capture_busy,capture_done,capture_valid,
    output wire capture_timed_out,capture_rejected,
    output wire [191:0] snapshot,
    output wire rx_clock_live,tx_clock_live,
    output wire [31:0] rx_clock_age,tx_clock_age,
    output wire [31:0] rx_window_edges,tx_window_edges,
    output wire [31:0] rx_window_sequence,tx_window_sequence
);
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg tx_reset_sync1,tx_reset_sync2,rx_reset_sync1,rx_reset_sync2;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg tx_enable_sync1,tx_enable_sync2,rx_enable_sync1,rx_enable_sync2;
    always @(posedge tx_clk or negedge reset_n) begin
        if(!reset_n) begin tx_reset_sync1<=0;tx_reset_sync2<=0;end
        else begin tx_reset_sync1<=1;tx_reset_sync2<=tx_reset_sync1;end
    end
    always @(posedge rx_clk or negedge reset_n) begin
        if(!reset_n) begin rx_reset_sync1<=0;rx_reset_sync2<=0;end
        else begin rx_reset_sync1<=1;rx_reset_sync2<=rx_reset_sync1;end
    end
    always @(posedge tx_clk or negedge tx_reset_sync2) begin
        if(!tx_reset_sync2) begin tx_enable_sync1<=0;tx_enable_sync2<=0;end
        else begin tx_enable_sync1<=tx_enable;tx_enable_sync2<=tx_enable_sync1;end
    end
    always @(posedge rx_clk or negedge rx_reset_sync2) begin
        if(!rx_reset_sync2) begin rx_enable_sync1<=0;rx_enable_sync2<=0;end
        else begin rx_enable_sync1<=rx_enable;rx_enable_sync2<=rx_enable_sync1;end
    end
    // Keep the PMA boundary free of checker/generator combinational logic.
    // These are same-clock pipeline stages, not CDC synchronizers. Preserve
    // them so synthesis cannot fold the logic back onto the raw PMA interface.
    wire [DATA_BITS-1:0] generated_tx_data;
    (* preserve *) reg [DATA_BITS-1:0] tx_boundary_data,rx_boundary_data;
    always @(posedge tx_clk or negedge tx_reset_sync2) begin
        if(!tx_reset_sync2) tx_boundary_data<=0;
        else tx_boundary_data<=generated_tx_data;
    end
    always @(posedge rx_clk or negedge rx_reset_sync2) begin
        if(!rx_reset_sync2) rx_boundary_data<=0;
        else rx_boundary_data<=rx_data;
    end
    assign tx_data=tx_boundary_data;
    prbs31_parallel_generator #(.DATA_BITS(DATA_BITS)) generator(
        .clk(tx_clk),.reset_n(tx_reset_sync2),.enable(tx_enable_sync2),
        .inject_error(1'b0),.data(generated_tx_data));
    wire locked,inverted;
    wire [63:0] checked_bits,error_bits;
    wire [31:0] lost_lock_count;
    prbs31_parallel_checker #(.DATA_BITS(DATA_BITS),.LOCK_WORDS(LOCK_WORDS)) checker_core(
        .clk(rx_clk),.reset_n(rx_reset_sync2),.enable(rx_enable_sync2),
        .data(rx_boundary_data),.locked(locked),.inverted(inverted),
        .checked_bits(checked_bits),.error_bits(error_bits),.lost_lock_count(lost_lock_count));
    wire [191:0] sample={29'd0,rx_enable_sync2,inverted,locked,lost_lock_count,error_bits,checked_bits};
    clock_domain_snapshot #(.WIDTH(192),.TIMEOUT_CYCLES(SNAPSHOT_TIMEOUT_CYCLES)) capture_mailbox(
        .reset_n(reset_n),.monitor_clk(monitor_clk),.request(capture),
        .ready(capture_ready),.busy(capture_busy),.done(capture_done),
        .valid(capture_valid),.timed_out(capture_timed_out),.rejected(capture_rejected),
        .snapshot(snapshot),.sample_clk(rx_clk),.sample(sample));
    source_clock_monitor #(.WINDOW_CYCLES(CLOCK_WINDOW_CYCLES),.TIMEOUT_CYCLES(CLOCK_TIMEOUT_CYCLES)) rx_monitor(
        .reset_n(reset_n),.monitor_clk(monitor_clk),.sample_clk(rx_clk),
        .clock_live(rx_clock_live),.age_cycles(rx_clock_age),
        .window_edges(rx_window_edges),.window_sequence(rx_window_sequence));
    source_clock_monitor #(.WINDOW_CYCLES(CLOCK_WINDOW_CYCLES),.TIMEOUT_CYCLES(CLOCK_TIMEOUT_CYCLES)) tx_monitor(
        .reset_n(reset_n),.monitor_clk(monitor_clk),.sample_clk(tx_clk),
        .clock_live(tx_clock_live),.age_cycles(tx_clock_age),
        .window_edges(tx_window_edges),.window_sequence(tx_window_sequence));
endmodule
`default_nettype wire
