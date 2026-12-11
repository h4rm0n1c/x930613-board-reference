// Minimal PCIe1 endpoint: one x8-capable Stratix V HIP (Intel ep_g1x1 example,
// legacy Avalon-MM, built at Gen2) with a one-bit BAR0 LED register, nothing
// else. Derived from pcie_x8_pcie1_top with two changes: Intel's test_in
// value, and a registered (glitch-free) HIP reset release with the platform's
// timing constraints. Purpose: check whether the link trains wide and stays
// stable.
//
// test_in = 0xA8 is Intel's documented hardware value (Stratix V devkit
// altera_pcie_sriov/hw_devkit/top_hw.v; V-series PCIe guide "Test Signals";
// Macnica FAQ 128221): bit 7 disables low-power negotiation, bits [4:3] must
// be 2'b01, and bit 5 = 1 keeps the LTSSM out of Polling.Compliance. Earlier
// images used 0x88 (bit 5 clear), which lets the LTSSM enter compliance.
module pcie1_minimal_top (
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
    wire hip_dlup;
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
        .reconfig_xcvr_clk_clk(board_clk125),
        .reconfig_xcvr_reset_reset_n(1'b1),
        .refclk_clk(pcie1_refclk)
    );
endmodule
