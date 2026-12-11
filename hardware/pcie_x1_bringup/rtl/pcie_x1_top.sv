// Wrapper around the Quartus 25.1-generated Stratix V PCIe x1 system.
// BAR0 offset 0 is a writable PIO register connected to board LED0.
module pcie_x1_top (
    input  wire refclk,
    input  wire perst_n,
    input  wire pcie_rx,
    output wire pcie_tx,
    output wire led0
);
    // Stratix V PCIe User Guide v1.5: reserved test_in bits must use 0x88.
    localparam [31:0] PCIE_HIP_TEST_IN = 32'h00000088;

    // Give the Stratix V PCIe HIP a full-core reset after configuration, then
    // keep it tied to the slot's PERST# for host warm resets. The reference
    // design also exposes npor as a resettable signal; leaving it tied high
    // prevents its transceiver from receiving the reset sequence.
    localparam integer BOOT_RESET_CYCLES = 10_000_000; // 100 ms at 100 MHz
    reg [23:0] boot_reset_count = 24'd0;

    always @(posedge refclk) begin
        if (boot_reset_count < BOOT_RESET_CYCLES)
            boot_reset_count <= boot_reset_count + 1'b1;
    end

    wire hip_npor_n = perst_n && (boot_reset_count == BOOT_RESET_CYCLES);

    pcie_x1 u_ep (
        .dut_npor_npor(hip_npor_n),
        .dut_npor_pin_perst(perst_n),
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
        .hip_serial_rx_in0(pcie_rx),
        .hip_serial_tx_out0(pcie_tx),
        .pcie_sv_hip_avmm_0_reconfig_clk_locked_fixedclk_locked(),
        .bar0_led_export(led0),
        .reconfig_xcvr_clk_clk(refclk),
        .reconfig_xcvr_reset_reset_n(1'b1),
        .refclk_clk(refclk)
    );
endmodule
