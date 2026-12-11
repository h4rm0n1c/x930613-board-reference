`default_nettype none
// Packet-side composition for up to eight independent 10GBASE-R lanes.
// No serial pins, board controls or host MMIO: connect only to the reviewed
// frontend/policy. Each application stream belongs to its own lane_clk.
// Common reset only: host/link/PCS faults flush queues, not health counters.
module ethernet_packet_bank #(
    parameter integer LANES=8,
    parameter integer FRAME_SLOTS=4,
    parameter integer WORDS_PER_FRAME=256,
    parameter integer LOCK_CYCLES=64,
    parameter integer HEARTBEAT_BITS=8,
    parameter integer CLOCK_TIMEOUT_CYCLES=125000,
    parameter integer CLOCK_WINDOW_CYCLES=16777216,
    parameter integer SNAPSHOT_TIMEOUT_CYCLES=125000
)(
    input wire reset_n,monitor_clk,
    input wire [LANES-1:0] lane_clk,permission_async,phy_ready_async,block_lock,
    input wire [LANES*64-1:0] tx_data,
    input wire [LANES*8-1:0] tx_keep,
    input wire [LANES-1:0] tx_valid,tx_last,tx_error,
    output wire [LANES-1:0] tx_ready,tx_flush,
    output wire [LANES*64-1:0] rx_data,
    output wire [LANES*8-1:0] rx_keep,
    output wire [LANES-1:0] rx_valid,rx_last,rx_abort,
    input wire [LANES-1:0] rx_ready,
    input wire [LANES*64-1:0] xgmii_rxd,
    input wire [LANES*8-1:0] xgmii_rxc,
    output wire [LANES*64-1:0] xgmii_txd,
    output wire [LANES*8-1:0] xgmii_txc,
    output wire [LANES-1:0] traffic_allowed,clock_live,
    output wire [LANES*32-1:0] clock_age,clock_edges,clock_sequence,
    input wire [LANES-1:0] capture,
    output wire [LANES-1:0] capture_ready,capture_busy,capture_done,
    output wire [LANES-1:0] capture_valid,capture_timeout,capture_rejected,
    output wire [LANES*352-1:0] snapshot
);
    initial if(LANES<1 || LANES>8) $fatal(1,"Invalid packet lane count");
    genvar lane;
    generate for(lane=0;lane<LANES;lane=lane+1) begin: lanes
        wire lane_reset_n,permission_ready;
        wire [31:0] up_events,down_events;
        wire [31:0] tx_good,tx_drop,rx_good,rx_drop,rx_bad,rx_overflow,bad_fcs,underflows;
        wire [351:0] sample={down_events,up_events,underflows,bad_fcs,rx_overflow,
            rx_bad,rx_drop,rx_good,tx_drop,tx_good,
            29'd0,permission_ready,block_lock[lane],traffic_allowed[lane]};
        source_clock_monitor #(.HEARTBEAT_BITS(HEARTBEAT_BITS),
            .WINDOW_CYCLES(CLOCK_WINDOW_CYCLES),.TIMEOUT_CYCLES(CLOCK_TIMEOUT_CYCLES)) clock_monitor(
            .reset_n(reset_n),.monitor_clk(monitor_clk),.sample_clk(lane_clk[lane]),
            .clock_live(clock_live[lane]),.age_cycles(clock_age[lane*32+:32]),
            .window_edges(clock_edges[lane*32+:32]),.window_sequence(clock_sequence[lane*32+:32]));
        ethernet_lane_guard #(.LOCK_CYCLES(LOCK_CYCLES)) guard(
            .clk(lane_clk[lane]),.reset_n(reset_n),.permission_async(permission_async[lane]),
            .phy_ready_async(phy_ready_async[lane]),.clock_live_async(clock_live[lane]),
            .block_lock(block_lock[lane]),.lane_reset_n(lane_reset_n),
            .permission_ready(permission_ready),.traffic_allowed(traffic_allowed[lane]),
            .link_up_events(up_events),.link_down_events(down_events));
        ethernet_packet_lane #(.FRAME_SLOTS(FRAME_SLOTS),.WORDS_PER_FRAME(WORDS_PER_FRAME)) packets(
            .clk(lane_clk[lane]),.reset_n(lane_reset_n),.enable(traffic_allowed[lane]),.link_up(1'b1),
            .tx_data(tx_data[lane*64+:64]),.tx_keep(tx_keep[lane*8+:8]),
            .tx_valid(tx_valid[lane]),.tx_last(tx_last[lane]),.tx_error(tx_error[lane]),
            .tx_ready(tx_ready[lane]),.tx_flush(tx_flush[lane]),
            .rx_data(rx_data[lane*64+:64]),.rx_keep(rx_keep[lane*8+:8]),
            .rx_valid(rx_valid[lane]),.rx_last(rx_last[lane]),.rx_abort(rx_abort[lane]),.rx_ready(rx_ready[lane]),
            .xgmii_rxd(xgmii_rxd[lane*64+:64]),.xgmii_rxc(xgmii_rxc[lane*8+:8]),
            .xgmii_txd(xgmii_txd[lane*64+:64]),.xgmii_txc(xgmii_txc[lane*8+:8]),
            .tx_queued_frames(tx_good),.tx_dropped_frames(tx_drop),
            .rx_good_frames(rx_good),.rx_dropped_frames(rx_drop),.rx_bad_frames(rx_bad),
            .rx_overflow_frames(rx_overflow),.rx_bad_fcs_count(bad_fcs),.tx_underflow_count(underflows));
        clock_domain_snapshot #(.WIDTH(352),.TIMEOUT_CYCLES(SNAPSHOT_TIMEOUT_CYCLES)) health(
            .reset_n(reset_n),.monitor_clk(monitor_clk),.request(capture[lane]),
            .ready(capture_ready[lane]),.busy(capture_busy[lane]),.done(capture_done[lane]),
            .valid(capture_valid[lane]),.timed_out(capture_timeout[lane]),.rejected(capture_rejected[lane]),
            .snapshot(snapshot[lane*352+:352]),.sample_clk(lane_clk[lane]),.sample(sample));
    end endgenerate
endmodule
`default_nettype wire
