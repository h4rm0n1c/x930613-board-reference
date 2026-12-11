`default_nettype none
// Lane-clock packet service around the externally pinned MIT 10G MAC.
// Clocks/reset/link qualification are supplied by the PCS integration, not
// inferred here. No DDR, host MMIO, GPIO, programming or clock crossings.
// Applications must treat rx_abort/tx_flush as frame cancellation, independent
// of ready. An interrupted TX input is drained to its old tlast after restart.
module ethernet_packet_lane #(
    parameter integer FRAME_SLOTS=4,
    parameter integer WORDS_PER_FRAME=256
)(
    input wire clk,reset_n,enable,link_up,
    input wire [63:0] tx_data,
    input wire [7:0] tx_keep,
    input wire tx_valid,tx_last,tx_error,
    output wire tx_ready,tx_flush,
    output wire [63:0] rx_data,
    output wire [7:0] rx_keep,
    output wire rx_valid,rx_last,rx_abort,
    input wire rx_ready,
    input wire [63:0] xgmii_rxd,
    input wire [7:0] xgmii_rxc,
    output wire [63:0] xgmii_txd,
    output wire [7:0] xgmii_txc,
    output wire [31:0] tx_queued_frames,tx_dropped_frames,
    output wire [31:0] rx_good_frames,rx_dropped_frames,rx_bad_frames,rx_overflow_frames,
    output reg [31:0] rx_bad_fcs_count,tx_underflow_count
);
    wire active=enable && link_up;
    wire flush=!active;
    wire mac_reset=!reset_n || flush;
    assign tx_flush=flush;
    wire [63:0] txq_data,rxmac_data;
    wire [7:0] txq_keep,rxmac_keep;
    wire txq_valid,txq_last,txq_ready,input_ready;
    wire rxmac_valid,rxmac_last,rxmac_error,rx_bad_fcs,tx_underflow;
    assign tx_ready=active && input_ready;
    packet_frame_queue #(.FRAME_SLOTS(FRAME_SLOTS),.WORDS_PER_FRAME(WORDS_PER_FRAME)) tx_queue(
        .clk(clk),.reset_n(reset_n),.flush(flush),
        .s_data(tx_data),.s_keep(tx_keep),.s_valid(tx_valid && active),.s_last(tx_last),.s_error(tx_error),.s_ready(input_ready),
        .m_data(txq_data),.m_keep(txq_keep),.m_valid(txq_valid),.m_last(txq_last),.m_abort(),.m_ready(txq_ready),
        .good_frames(tx_queued_frames),.dropped_frames(tx_dropped_frames),.bad_frames(),.overflow_frames(),.flushed_frames(),.queued_frames());
    packet_frame_queue #(.FRAME_SLOTS(FRAME_SLOTS),.WORDS_PER_FRAME(WORDS_PER_FRAME),
        .MIN_FRAME_BYTES(60),.DROP_WHEN_FULL(1)) rx_queue(
        .clk(clk),.reset_n(reset_n),.flush(flush),
        .s_data(rxmac_data),.s_keep(rxmac_keep),.s_valid(rxmac_valid),.s_last(rxmac_last),.s_error(rxmac_error),.s_ready(),
        .m_data(rx_data),.m_keep(rx_keep),.m_valid(rx_valid),.m_last(rx_last),.m_abort(rx_abort),.m_ready(rx_ready),
        .good_frames(rx_good_frames),.dropped_frames(rx_dropped_frames),.bad_frames(rx_bad_frames),
        .overflow_frames(rx_overflow_frames),.flushed_frames(),.queued_frames());
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n)begin rx_bad_fcs_count<=0;tx_underflow_count<=0;end
        else if(active)begin
            if(rx_bad_fcs && rx_bad_fcs_count!=32'hffffffff)rx_bad_fcs_count<=rx_bad_fcs_count+1'b1;
            if(tx_underflow && tx_underflow_count!=32'hffffffff)tx_underflow_count<=tx_underflow_count+1'b1;
        end
    end
    eth_mac_10g #(.DATA_WIDTH(64),.PTP_TS_ENABLE(0),.PFC_ENABLE(0),.PAUSE_ENABLE(0)) mac(
        .rx_clk(clk),
        .rx_rst(mac_reset),
        .tx_clk(clk),
        .tx_rst(mac_reset),
        .tx_axis_tdata(txq_data),
        .tx_axis_tkeep(txq_keep),
        .tx_axis_tvalid(txq_valid),
        .tx_axis_tlast(txq_last),
        .tx_axis_tuser('0),
        .xgmii_rxd(xgmii_rxd),
        .xgmii_rxc(xgmii_rxc),
        .tx_ptp_ts('0),
        .rx_ptp_ts('0),
        .tx_lfc_req('0),
        .tx_lfc_resend('0),
        .rx_lfc_en('0),
        .rx_lfc_ack('0),
        .tx_pfc_req('0),
        .tx_pfc_resend('0),
        .rx_pfc_en('0),
        .rx_pfc_ack('0),
        .tx_lfc_pause_en('0),
        .tx_pause_req('0),
        .cfg_ifg(8'd12),
        .cfg_tx_enable(active),
        .cfg_rx_enable(active),
        .cfg_mcf_rx_eth_dst_mcast('0),
        .cfg_mcf_rx_check_eth_dst_mcast('0),
        .cfg_mcf_rx_eth_dst_ucast('0),
        .cfg_mcf_rx_check_eth_dst_ucast('0),
        .cfg_mcf_rx_eth_src('0),
        .cfg_mcf_rx_check_eth_src('0),
        .cfg_mcf_rx_eth_type('0),
        .cfg_mcf_rx_opcode_lfc('0),
        .cfg_mcf_rx_check_opcode_lfc('0),
        .cfg_mcf_rx_opcode_pfc('0),
        .cfg_mcf_rx_check_opcode_pfc('0),
        .cfg_mcf_rx_forward('0),
        .cfg_mcf_rx_enable('0),
        .cfg_tx_lfc_eth_dst('0),
        .cfg_tx_lfc_eth_src('0),
        .cfg_tx_lfc_eth_type('0),
        .cfg_tx_lfc_opcode('0),
        .cfg_tx_lfc_en('0),
        .cfg_tx_lfc_quanta('0),
        .cfg_tx_lfc_refresh('0),
        .cfg_tx_pfc_eth_dst('0),
        .cfg_tx_pfc_eth_src('0),
        .cfg_tx_pfc_eth_type('0),
        .cfg_tx_pfc_opcode('0),
        .cfg_tx_pfc_en('0),
        .cfg_tx_pfc_quanta('0),
        .cfg_tx_pfc_refresh('0),
        .cfg_rx_lfc_opcode('0),
        .cfg_rx_lfc_en('0),
        .cfg_rx_pfc_opcode('0),
        .cfg_rx_pfc_en('0),
        .tx_axis_tready(txq_ready),
.rx_axis_tdata(rxmac_data),
.rx_axis_tkeep(rxmac_keep),
.rx_axis_tvalid(rxmac_valid),
.rx_axis_tlast(rxmac_last),
.rx_axis_tuser(rxmac_error),
.xgmii_txd(xgmii_txd),
.xgmii_txc(xgmii_txc),
.rx_error_bad_fcs(rx_bad_fcs),
.tx_error_underflow(tx_underflow),
        .tx_axis_ptp_ts(),
        .tx_axis_ptp_ts_tag(),
        .tx_axis_ptp_ts_valid(),
        .rx_lfc_req(),
        .rx_pfc_req(),
        .tx_pause_ack(),
        .tx_start_packet(),
        .rx_start_packet(),
        .rx_error_bad_frame(),
        .stat_tx_mcf(),
        .stat_rx_mcf(),
        .stat_tx_lfc_pkt(),
        .stat_tx_lfc_xon(),
        .stat_tx_lfc_xoff(),
        .stat_tx_lfc_paused(),
        .stat_tx_pfc_pkt(),
        .stat_tx_pfc_xon(),
        .stat_tx_pfc_xoff(),
        .stat_tx_pfc_paused(),
        .stat_rx_lfc_pkt(),
        .stat_rx_lfc_xon(),
        .stat_rx_lfc_xoff(),
        .stat_rx_lfc_paused(),
        .stat_rx_pfc_pkt(),
        .stat_rx_pfc_xon(),
        .stat_rx_pfc_xoff(),
        .stat_rx_pfc_paused()
    );
endmodule
`default_nettype wire
