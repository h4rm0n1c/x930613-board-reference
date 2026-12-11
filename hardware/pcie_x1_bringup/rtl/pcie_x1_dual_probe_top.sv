// Two independent Gen1 x8 PCIe HIPs on the Catapult's two PCIe lane groups.
// Temporary reset probe: LED0 shows PCIe1 PERST# deassertion; LED1 shows lane-0 RX signal detect.
// Either HIP's BAR0 returns both HIPs' eight-lane RX CDR-lock and signal-detect bits.
module pcie_x1_dual_probe_top (
    input  wire board_clk125,
    input  wire [7:0] pcie1_rx,
    output wire [7:0] pcie1_tx,
    input  wire pcie1_refclk,
    input  wire pcie1_perst_n,
    output wire led0,
    input  wire [7:0] pcie2_rx,
    output wire [7:0] pcie2_tx,
    input  wire pcie2_refclk,
    input  wire pcie2_perst_n,
    output wire led1
);
    // Stratix V PCIe User Guide v1.5: reserved test_in bits must use 0x88.
    localparam [31:0] PCIE_HIP_TEST_IN = 32'h00000088;
    localparam integer BOOT_RESET_CYCLES = 10_000_000; // 100 ms at 100 MHz
    localparam integer CLK125_HZ = 125_000_000;
    reg [23:0] pcie1_reset_count = 24'd0;
    reg [23:0] pcie2_reset_count = 24'd0;

    // Measure each PCIe reference clock against the board's 125 MHz clock.
    // A one-second toggle is synchronized into each measured clock domain;
    // the captured count should be approximately 100,000,000 for a valid
    // 100 MHz PCIe reference clock, and remains zero if that clock is absent.
    reg [26:0] clk125_second_count = 27'd0;
    reg clk125_second_toggle = 1'b0;
    always @(posedge board_clk125) begin
        if (clk125_second_count == CLK125_HZ - 1) begin
            clk125_second_count <= 27'd0;
            clk125_second_toggle <= ~clk125_second_toggle;
        end else begin
            clk125_second_count <= clk125_second_count + 1'b1;
        end
    end

    reg [2:0] pcie1_second_sync = 3'b000;
    reg [2:0] pcie2_second_sync = 3'b000;
    reg [31:0] pcie1_refclk_counter = 32'd0;
    reg [31:0] pcie2_refclk_counter = 32'd0;
    reg [31:0] pcie1_refclk_hz = 32'd0;
    reg [31:0] pcie2_refclk_hz = 32'd0;

    always @(posedge pcie1_refclk) begin
        pcie1_second_sync <= {pcie1_second_sync[1:0], clk125_second_toggle};
        if (pcie1_second_sync[2] != pcie1_second_sync[1]) begin
            pcie1_refclk_hz <= pcie1_refclk_counter;
            pcie1_refclk_counter <= 32'd0;
        end else begin
            pcie1_refclk_counter <= pcie1_refclk_counter + 1'b1;
        end
    end

    always @(posedge pcie2_refclk) begin
        pcie2_second_sync <= {pcie2_second_sync[1:0], clk125_second_toggle};
        if (pcie2_second_sync[2] != pcie2_second_sync[1]) begin
            pcie2_refclk_hz <= pcie2_refclk_counter;
            pcie2_refclk_counter <= 32'd0;
        end else begin
            pcie2_refclk_counter <= pcie2_refclk_counter + 1'b1;
        end
    end

    always @(posedge pcie1_refclk) begin
        if (pcie1_reset_count < BOOT_RESET_CYCLES)
            pcie1_reset_count <= pcie1_reset_count + 1'b1;
    end

    always @(posedge pcie2_refclk) begin
        if (pcie2_reset_count < BOOT_RESET_CYCLES)
            pcie2_reset_count <= pcie2_reset_count + 1'b1;
    end

    wire pcie1_npor_n = pcie1_perst_n &&
                        (pcie1_reset_count == BOOT_RESET_CYCLES);
    wire pcie2_npor_n = pcie2_perst_n &&
                        (pcie2_reset_count == BOOT_RESET_CYCLES);

    wire [4:0] pcie1_ltssmstate;
    wire [3:0] pcie1_lane_act;
    wire pcie1_dlup;
    wire [4:0] pcie2_ltssmstate;
    wire [3:0] pcie2_lane_act;
    wire pcie2_dlup;
    wire [7:0] pcie1_rx_lock;
    wire [7:0] pcie1_rx_signal_detect;
    wire [7:0] pcie2_rx_lock;
    wire [7:0] pcie2_rx_signal_detect;
    assign led0 = pcie1_perst_n;
    assign led1 = pcie1_rx_signal_detect[0];

    // Read reset, RX, link-training and measured refclk status through JTAG.
    // Virtual IR 1 selects PCIe1; IR 2 selects PCIe2. The 64-bit DR is
    // {4'b0, refclk_hz[31:0], status[27:0]}, least-significant bit first.
    wire vjtag_tck;
    wire vjtag_tdi;
    wire [1:0] vjtag_ir_in;
    wire vjtag_cdr;
    wire vjtag_sdr;
    wire [27:0] pcie1_status_word =
        {pcie1_npor_n, pcie1_perst_n, pcie1_rx_signal_detect, pcie1_rx_lock,
         pcie1_lane_act, pcie1_ltssmstate, pcie1_dlup};
    wire [27:0] pcie2_status_word =
        {pcie2_npor_n, pcie2_perst_n, pcie2_rx_signal_detect, pcie2_rx_lock,
         pcie2_lane_act, pcie2_ltssmstate, pcie2_dlup};
    wire [63:0] vjtag_data_word = (vjtag_ir_in == 2'b01)
        ? {4'b0, pcie1_refclk_hz, pcie1_status_word}
        : {4'b0, pcie2_refclk_hz, pcie2_status_word};

    reg [63:0] vjtag_status_shift = 64'b0;
    wire vjtag_tdo = vjtag_status_shift[0];
    always @(posedge vjtag_tck) begin
        if (vjtag_cdr)
            vjtag_status_shift <= vjtag_data_word;
        else if (vjtag_sdr)
            vjtag_status_shift <= {vjtag_tdi, vjtag_status_shift[63:1]};
    end

    sld_virtual_jtag #(
        .sld_auto_instance_index("NO"),
        .sld_instance_index(0),
        .sld_ir_width(2)
    ) status_jtag (
        .tck(vjtag_tck),
        .tdi(vjtag_tdi),
        .ir_in(vjtag_ir_in),
        .tdo(vjtag_tdo),
        .ir_out(2'b00),
        .virtual_state_cdr(vjtag_cdr),
        .virtual_state_sdr(vjtag_sdr),
        .virtual_state_e1dr(),
        .virtual_state_pdr(),
        .virtual_state_e2dr(),
        .virtual_state_udr(),
        .virtual_state_cir(),
        .virtual_state_uir(),
        .tms(),
        .jtag_state_tlr(),
        .jtag_state_rti(),
        .jtag_state_sdrs(),
        .jtag_state_cdr(),
        .jtag_state_sdr(),
        .jtag_state_e1dr(),
        .jtag_state_pdr(),
        .jtag_state_e2dr(),
        .jtag_state_udr(),
        .jtag_state_sirs(),
        .jtag_state_cir(),
        .jtag_state_sir(),
        .jtag_state_e1ir(),
        .jtag_state_pir(),
        .jtag_state_e2ir(),
        .jtag_state_uir()
    );

    pcie_x1 ep_pcie1 (
        .dut_npor_npor(pcie1_npor_n),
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
        .hip_serial_rx_in0(pcie1_rx[0]), .hip_serial_rx_in1(pcie1_rx[1]),
        .hip_serial_rx_in2(pcie1_rx[2]), .hip_serial_rx_in3(pcie1_rx[3]),
        .hip_serial_rx_in4(pcie1_rx[4]), .hip_serial_rx_in5(pcie1_rx[5]),
        .hip_serial_rx_in6(pcie1_rx[6]), .hip_serial_rx_in7(pcie1_rx[7]),
        .hip_serial_tx_out0(pcie1_tx[0]), .hip_serial_tx_out1(pcie1_tx[1]),
        .hip_serial_tx_out2(pcie1_tx[2]), .hip_serial_tx_out3(pcie1_tx[3]),
        .hip_serial_tx_out4(pcie1_tx[4]), .hip_serial_tx_out5(pcie1_tx[5]),
        .hip_serial_tx_out6(pcie1_tx[6]), .hip_serial_tx_out7(pcie1_tx[7]),
        .pcie_sv_hip_avmm_0_reconfig_clk_locked_fixedclk_locked(),
        .bar0_status_export({pcie2_rx_signal_detect, pcie2_rx_lock,
                             pcie1_rx_signal_detect, pcie1_rx_lock}),
        .hip_status_ltssmstate(pcie1_ltssmstate),
        .hip_status_lane_act(pcie1_lane_act),
        .hip_status_dlup(pcie1_dlup),
        .hip_status_rx_lock_debug(pcie1_rx_lock),
        .hip_status_rx_signal_detect_debug(pcie1_rx_signal_detect),
        .reconfig_xcvr_clk_clk(board_clk125),
        .reconfig_xcvr_reset_reset_n(1'b1),
        .refclk_clk(pcie1_refclk)
    );

    pcie_x1 ep_pcie2 (
        .dut_npor_npor(pcie2_npor_n),
        .dut_npor_pin_perst(pcie2_perst_n),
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
        .hip_serial_rx_in0(pcie2_rx[0]), .hip_serial_rx_in1(pcie2_rx[1]),
        .hip_serial_rx_in2(pcie2_rx[2]), .hip_serial_rx_in3(pcie2_rx[3]),
        .hip_serial_rx_in4(pcie2_rx[4]), .hip_serial_rx_in5(pcie2_rx[5]),
        .hip_serial_rx_in6(pcie2_rx[6]), .hip_serial_rx_in7(pcie2_rx[7]),
        .hip_serial_tx_out0(pcie2_tx[0]), .hip_serial_tx_out1(pcie2_tx[1]),
        .hip_serial_tx_out2(pcie2_tx[2]), .hip_serial_tx_out3(pcie2_tx[3]),
        .hip_serial_tx_out4(pcie2_tx[4]), .hip_serial_tx_out5(pcie2_tx[5]),
        .hip_serial_tx_out6(pcie2_tx[6]), .hip_serial_tx_out7(pcie2_tx[7]),
        .pcie_sv_hip_avmm_0_reconfig_clk_locked_fixedclk_locked(),
        .bar0_status_export({pcie2_rx_signal_detect, pcie2_rx_lock,
                             pcie1_rx_signal_detect, pcie1_rx_lock}),
        .hip_status_ltssmstate(pcie2_ltssmstate),
        .hip_status_lane_act(pcie2_lane_act),
        .hip_status_dlup(pcie2_dlup),
        .hip_status_rx_lock_debug(pcie2_rx_lock),
        .hip_status_rx_signal_detect_debug(pcie2_rx_signal_detect),
        .reconfig_xcvr_clk_clk(board_clk125),
        .reconfig_xcvr_reset_reset_n(1'b1),
        .refclk_clk(pcie2_refclk)
    );
endmodule
