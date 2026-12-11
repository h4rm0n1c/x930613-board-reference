// PCIe1 PCIe endpoint with a single documented IDT clock-generator read.
// The separate monitor/FRU bus remains input-only; IDT pins use open-drain RTL.
module pcie_x8_pcie1_idt_read_top (
    input  wire       board_clk125,
    input  wire [7:0] pcie1_rx,
    output wire [7:0] pcie1_tx,
    input  wire       pcie1_refclk,
    input  wire       pcie1_perst_n,
    inout  wire       i2c_idt_scl,
    inout  wire       i2c_idt_sda,
    input  wire       i2c_mon_scl,
    input  wire       i2c_mon_sda
);
    localparam [31:0] PCIE_HIP_TEST_IN = 32'h00000088;
    localparam integer BOOT_RESET_CYCLES = 10_000_000; // 100 ms at 100 MHz
    reg [23:0] reset_count = 24'd0;

    always @(posedge pcie1_refclk) begin
        if (reset_count < BOOT_RESET_CYCLES)
            reset_count <= reset_count + 1'b1;
    end

    wire hip_npor_n = pcie1_perst_n &&
                      (reset_count == BOOT_RESET_CYCLES);
    wire [31:0] bar0_status;
    wire [0:0] bar0_i2c_start_export;
    wire idt_ctrl_clk_clk;
    idt8n4q001_read idt_reader (
        .clk(idt_ctrl_clk_clk), .reset_n(hip_npor_n),
        .launch(bar0_i2c_start_export[0]),
        .scl(i2c_idt_scl), .sda(i2c_idt_sda), .status(bar0_status)
    );

    // The low monitor/FRU pair remains input-only and is not connected to a
    // transaction engine. Status[1:0] reports IDT SDA/SCL after the read.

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
        .bar0_status_export(bar0_status),
        .bar0_i2c_start_export(bar0_i2c_start_export),
        .bar0_response_export(),
        .idt_ctrl_clk_clk(idt_ctrl_clk_clk),
        .hip_status_ltssmstate(),
        .hip_status_lane_act(),
        .hip_status_dlup(),
        .reconfig_xcvr_clk_clk(board_clk125),
        .reconfig_xcvr_reset_reset_n(1'b1),
        .refclk_clk(pcie1_refclk)
    );
endmodule
