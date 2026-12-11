// Two independent Gen1 x1 PCIe endpoints on the Catapult's two PCIe HIP groups.
// Each endpoint exposes its own BAR0 LED PIO and uses its own slot PERST#.
module pcie_x1_dual_top (
    input  wire pcie1_refclk,
    input  wire pcie1_perst_n,
    input  wire pcie1_rx,
    output wire pcie1_tx,
    output wire led0,
    input  wire pcie2_refclk,
    input  wire pcie2_perst_n,
    input  wire pcie2_rx,
    output wire pcie2_tx,
    output wire led1
);
    // Stratix V PCIe User Guide v1.5: reserved test_in bits must use 0x88.
    localparam [31:0] PCIE_HIP_TEST_IN = 32'h00000088;
    localparam integer BOOT_RESET_CYCLES = 10_000_000; // 100 ms at 100 MHz
    reg [23:0] pcie1_reset_count = 24'd0;
    reg [23:0] pcie2_reset_count = 24'd0;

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
        .hip_serial_rx_in0(pcie1_rx),
        .hip_serial_tx_out0(pcie1_tx),
        .pcie_sv_hip_avmm_0_reconfig_clk_locked_fixedclk_locked(),
        .bar0_led_export(led0),
        .reconfig_xcvr_clk_clk(pcie1_refclk),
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
        .hip_serial_rx_in0(pcie2_rx),
        .hip_serial_tx_out0(pcie2_tx),
        .pcie_sv_hip_avmm_0_reconfig_clk_locked_fixedclk_locked(),
        .bar0_led_export(led1),
        .reconfig_xcvr_clk_clk(pcie2_refclk),
        .reconfig_xcvr_reset_reset_n(1'b1),
        .refclk_clk(pcie2_refclk)
    );
endmodule
