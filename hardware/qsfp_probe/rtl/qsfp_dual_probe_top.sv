// Fitter-only shell for checking both recovered QSFP lane groups, the common
// on-card reference clock, and a generated 315-MHz MII clock. All PHY resets
// stay asserted, so this image cannot transmit. This is not a load candidate.
module qsfp_dual_probe_top (
    input  wire       board_clk125,
    input  wire       qsfp_refclk,
    input  wire [3:0] qsfp0_rx,
    output wire [3:0] qsfp0_tx,
    input  wire [3:0] qsfp1_rx,
    output wire [3:0] qsfp1_tx
);
    wire [1119:0] reconfig_to_xcvr;
    wire [735:0] reconfig_from_xcvr;
    wire mii_clk315;
    wire mii_pll_locked;
    wire mii_pll_reset;
    wire mii_pll_ready;

    qsfp_pll_supervisor mii_pll_supervisor (
        .clk(board_clk125),
        .pll_locked_async(mii_pll_locked),
        .pll_areset(mii_pll_reset),
        .pll_ready(mii_pll_ready)
    );

    qsfp_dual_reconfig core (
        .mii_pll_refclk(board_clk125),
        .mii_pll_rst(mii_pll_reset),
        .mii_pll_locked(mii_pll_locked),
        .mii_pll_outclk_0(mii_clk315),
        .phy0_clk_ref(qsfp_refclk),
        .phy0_clk_rxmac(mii_clk315),
        .phy0_clk_txmac(mii_clk315),
        .phy0_pcs_rx_arst_ST(1'b1),
        .phy0_pcs_tx_arst_ST(1'b1),
        .phy0_pma_arst_ST(1'b1),
        .phy0_rx_serial(qsfp0_rx),
        .phy0_clk_status(board_clk125),
        .phy0_status_addr(16'b0),
        .phy0_status_read(1'b0),
        .phy0_status_write(1'b0),
        .phy0_status_writedata(32'b0),
        .phy0_tx_mii_c(16'b0),
        .phy0_tx_mii_d(128'b0),
        .phy0_tx_mii_valid(1'b0),
        .phy0_reconfig_to_xcvr(reconfig_to_xcvr[559:0]),
        .phy0_reconfig_from_xcvr(reconfig_from_xcvr[367:0]),
        .phy0_tx_serial(qsfp0_tx),
        .phy1_clk_ref(qsfp_refclk),
        .phy1_clk_rxmac(mii_clk315),
        .phy1_clk_txmac(mii_clk315),
        .phy1_pcs_rx_arst_ST(1'b1),
        .phy1_pcs_tx_arst_ST(1'b1),
        .phy1_pma_arst_ST(1'b1),
        .phy1_rx_serial(qsfp1_rx),
        .phy1_clk_status(board_clk125),
        .phy1_status_addr(16'b0),
        .phy1_status_read(1'b0),
        .phy1_status_write(1'b0),
        .phy1_status_writedata(32'b0),
        .phy1_tx_mii_c(16'b0),
        .phy1_tx_mii_d(128'b0),
        .phy1_tx_mii_valid(1'b0),
        .phy1_reconfig_to_xcvr(reconfig_to_xcvr[1119:560]),
        .phy1_reconfig_from_xcvr(reconfig_from_xcvr[735:368]),
        .phy1_tx_serial(qsfp1_tx),
        .xcvr_reconfig_mgmt_clk_clk(board_clk125),
        .xcvr_reconfig_mgmt_rst_reset(1'b0),
        .xcvr_reconfig_reconfig_mgmt_address(7'b0),
        .xcvr_reconfig_reconfig_mgmt_read(1'b0),
        .xcvr_reconfig_reconfig_mgmt_write(1'b0),
        .xcvr_reconfig_reconfig_mgmt_writedata(32'b0),
        .xcvr_reconfig_reconfig_to_xcvr(reconfig_to_xcvr),
        .xcvr_reconfig_reconfig_from_xcvr(reconfig_from_xcvr)
    );
endmodule
