// Diagnostic variant of pcie1_minimal_top: identical PCIe endpoint plus a
// JTAG In-System Sources & Probes instance (instance_id "PCIE") so the HIP's
// startup state can be read over JTAG while the host link is down.
// Probe map (LSB first), read by scripts/read-pcie1-probe.py:
//   [31:0]    pcie1_refclk cycles per 2^20 board_clk125 cycles (latched)
//   [32]      PERST# (synced)       [33]  boot_reset_done (synced)
//   [38:34]   LTSSM now             [42:39] lane_act now   [43] dlup now
//   [51:44]   RX signal detect now  [59:52] RX CDR lock now
//   [91:60]   LTSSM states seen (one-hot, sticky)
//   [99:92]   RX signal detect seen (sticky)  [107:100] RX lock seen (sticky)
//   [108]     dlup seen (sticky)    [109] PERST# seen low (sticky)
//   [141:110] board_clk125 heartbeat counter
//   [205:142] HIP transceiver diag now (map in scripts/patch-pcie-diag.py)
//   [269:206] same, OR of every value seen (sticky)
//   [270] alt_xcvr_reconfig busy now  [271] busy seen high  [272] busy seen low
// Source [0]: rising edge clears the sticky fields.
module pcie1_probe_top (
    input  wire       board_clk125,
    input  wire [7:0] pcie1_rx,
    output wire [7:0] pcie1_tx,
    input  wire       pcie1_refclk,
    input  wire       pcie1_perst_n,
    output wire       led0
);
    localparam [31:0] PCIE_HIP_TEST_IN = 32'h000000A8;
    localparam integer BOOT_RESET_CYCLES = 10_000_000; // 100 ms at 100 MHz
    reg [23:0] reset_count = 24'd0;
    // Registered terminal flag (same pattern as pcie1_inventory_top): a wide
    // combinational counter compare can glitch into the HIP's async npor.
    (* preserve *) reg boot_reset_done = 1'b0;

    always @(posedge pcie1_refclk) begin
        if (reset_count < BOOT_RESET_CYCLES)
            reset_count <= reset_count + 1'b1;
        if (reset_count == BOOT_RESET_CYCLES - 1)
            boot_reset_done <= 1'b1;
    end

    wire hip_npor_n = pcie1_perst_n && boot_reset_done;
    wire bar0_led;
    wire [4:0] hip_ltssmstate;
    wire [3:0] hip_lane_act;
    wire [63:0] hip_diag;      // see scripts/patch-pcie-diag.py
    wire       hip_reconfig_busy;
    wire hip_dlup;
    wire [7:0] hip_rx_lock;
    wire [7:0] hip_rx_sd;
    assign led0 = bar0_led;

    pcie_x1 ep_pcie1 (
        .dut_npor_npor(hip_npor_n),
        .dut_npor_pin_perst(pcie1_perst_n),
        .hip_ctrl_test_in(PCIE_HIP_TEST_IN),
        .hip_ctrl_simu_mode_pipe(1'b0),
        .hip_pipe_sim_pipe_pclk_in(1'b0),
        .hip_pipe_sim_pipe_rate(),
        .hip_pipe_sim_ltssmstate(),
        .hip_pipe_eidleinfersel0(),
        .hip_pipe_powerdown0(),
        .hip_pipe_rxpolarity0(),
        .hip_pipe_txcompl0(),
        .hip_pipe_txdata0(),
        .hip_pipe_txdatak0(),
        .hip_pipe_txdetectrx0(),
        .hip_pipe_txelecidle0(),
        .hip_pipe_txdeemph0(),
        .hip_pipe_txmargin0(),
        .hip_pipe_txswing0(),
        .hip_pipe_phystatus0(1'b0),
        .hip_pipe_rxdata0(8'b0),
        .hip_pipe_rxdatak0(1'b0),
        .hip_pipe_rxelecidle0(1'b0),
        .hip_pipe_rxstatus0(3'b0),
        .hip_pipe_rxvalid0(1'b0),
        .hip_serial_rx_in0(pcie1_rx[0]),
        .hip_serial_rx_in1(pcie1_rx[1]),
        .hip_serial_rx_in2(pcie1_rx[2]),
        .hip_serial_rx_in3(pcie1_rx[3]),
        .hip_serial_rx_in4(pcie1_rx[4]),
        .hip_serial_rx_in5(pcie1_rx[5]),
        .hip_serial_rx_in6(pcie1_rx[6]),
        .hip_serial_rx_in7(pcie1_rx[7]),
        .hip_serial_tx_out0(pcie1_tx[0]),
        .hip_serial_tx_out1(pcie1_tx[1]),
        .hip_serial_tx_out2(pcie1_tx[2]),
        .hip_serial_tx_out3(pcie1_tx[3]),
        .hip_serial_tx_out4(pcie1_tx[4]),
        .hip_serial_tx_out5(pcie1_tx[5]),
        .hip_serial_tx_out6(pcie1_tx[6]),
        .hip_serial_tx_out7(pcie1_tx[7]),
        .pcie_sv_hip_avmm_0_reconfig_clk_locked_fixedclk_locked(),
        .bar0_led_export(bar0_led),
        .hip_status_ltssmstate(hip_ltssmstate),
        .hip_status_lane_act(hip_lane_act),
        .hip_status_dlup(hip_dlup),
        .hip_status_rx_lock_debug(hip_rx_lock),
        .hip_status_rx_signal_detect_debug(hip_rx_sd),
        .hip_status_diag_debug(hip_diag),
        .hip_status_reconfig_busy(hip_reconfig_busy),
        .reconfig_xcvr_clk_clk(board_clk125),
        .reconfig_xcvr_reset_reset_n(1'b1),
        .refclk_clk(pcie1_refclk)
    );
    // ---- JTAG-readable startup diagnostics (board_clk125 domain) ----
    reg [19:0] window = 20'd0;
    reg        window_tick = 1'b0;
    always @(posedge board_clk125) begin
        window <= window + 1'b1;
        window_tick <= (window == 20'hFFFFF);
    end
    // Count refclk cycles; hand the count across with a toggle handshake.
    reg [31:0] ref_count = 32'd0;
    reg [31:0] ref_latched = 32'd0;
    reg [2:0]  tick_sync = 3'd0;
    reg        tick_toggle = 1'b0;
    always @(posedge board_clk125) if (window_tick) tick_toggle <= ~tick_toggle;
    always @(posedge pcie1_refclk) begin
        tick_sync <= {tick_sync[1:0], tick_toggle};
        if (tick_sync[2] ^ tick_sync[1]) begin
            ref_latched <= ref_count;
            ref_count <= 32'd1;
        end else begin
            ref_count <= ref_count + 1'b1;
        end
    end
    reg [31:0] ref_latched_s1 = 32'd0, ref_latched_s2 = 32'd0;
    reg [31:0] heartbeat = 32'd0;
    reg [1:0]  perst_s = 2'b00, done_s = 2'b00;
    reg [4:0]  ltssm_s1 = 5'd0, ltssm_s2 = 5'd0;
    reg [3:0]  lane_s1 = 4'd0, lane_s2 = 4'd0;
    reg [1:0]  dlup_s = 2'b00;
    reg [7:0]  sd_s1 = 8'd0, sd_s2 = 8'd0, lock_s1 = 8'd0, lock_s2 = 8'd0;
    reg [31:0] ltssm_seen = 32'd0;
    reg [7:0]  sd_seen = 8'd0, lock_seen = 8'd0;
    reg        dlup_seen = 1'b0, perst_low_seen = 1'b0;
    reg [63:0] diag_s1 = 64'd0, diag_s2 = 64'd0, diag_seen = 64'd0;
    reg [1:0]  rcfg_s = 2'b00;
    reg        rcfg_seen_hi = 1'b0, rcfg_seen_lo = 1'b0;
    wire [0:0] probe_source;
    reg  [1:0] clear_s = 2'b00;
    always @(posedge board_clk125) begin
        heartbeat <= heartbeat + 1'b1;
        ref_latched_s1 <= ref_latched; ref_latched_s2 <= ref_latched_s1;
        perst_s <= {perst_s[0], pcie1_perst_n};
        done_s  <= {done_s[0], boot_reset_done};
        ltssm_s1 <= hip_ltssmstate;  ltssm_s2 <= ltssm_s1;
        lane_s1  <= hip_lane_act;    lane_s2  <= lane_s1;
        dlup_s   <= {dlup_s[0], hip_dlup};
        sd_s1 <= hip_rx_sd;   sd_s2 <= sd_s1;
        lock_s1 <= hip_rx_lock; lock_s2 <= lock_s1;
        clear_s <= {clear_s[0], probe_source[0]};
        diag_s1 <= hip_diag; diag_s2 <= diag_s1;
        rcfg_s <= {rcfg_s[0], hip_reconfig_busy};
        if (clear_s == 2'b01) begin
            ltssm_seen <= 32'd0; sd_seen <= 8'd0; lock_seen <= 8'd0;
            dlup_seen <= 1'b0; perst_low_seen <= 1'b0;
            diag_seen <= 64'd0; rcfg_seen_hi <= 1'b0; rcfg_seen_lo <= 1'b0;
        end else begin
            ltssm_seen[ltssm_s2] <= 1'b1;
            sd_seen   <= sd_seen | sd_s2;
            lock_seen <= lock_seen | lock_s2;
            dlup_seen <= dlup_seen | dlup_s[1];
            perst_low_seen <= perst_low_seen | ~perst_s[1];
            diag_seen <= diag_seen | diag_s2;
            rcfg_seen_hi <= rcfg_seen_hi | rcfg_s[1];
            rcfg_seen_lo <= rcfg_seen_lo | ~rcfg_s[1];
        end
    end
    // [141:0] unchanged from the first probe; [272:142] added 2026-11-10.
    wire [272:0] probe_bus = {rcfg_seen_lo, rcfg_seen_hi, rcfg_s[1], diag_seen, diag_s2,
                              heartbeat, perst_low_seen, dlup_seen, lock_seen,
                              sd_seen, ltssm_seen, lock_s2, sd_s2, dlup_s[1],
                              lane_s2, ltssm_s2, done_s[1], perst_s[1],
                              ref_latched_s2};
    altsource_probe #(
        .sld_auto_instance_index("YES"), .sld_instance_index(0),
        .instance_id("PCIE"), .probe_width(273), .source_width(1),
        .source_initial_value("0"), .enable_metastability("YES")
    ) pcie_probe (
        .probe(probe_bus), .source(probe_source),
        .source_clk(board_clk125), .source_ena(1'b1)
    );
endmodule
