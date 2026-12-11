`default_nettype none

// PCIe1 inventory image, first read-only phase. Only PCIe TX and the known LED
// are outputs. Management pins remain passive inputs. USB/JTAG/UART pins are
// absent from this top-level and its QSF.
// Gen3 DMA moves one 64-byte DDR line per clock-crossing transaction.
`ifndef CATAPULT_DMA_DATA_WIDTH
`ifdef CATAPULT_GEN3_DMA
`define CATAPULT_DMA_DATA_WIDTH 512
`else
`define CATAPULT_DMA_DATA_WIDTH 64
`endif
`endif
module pcie1_inventory_top #(
    parameter HYBRID_DIAGNOSTICS = 1'b0
) (
    input  wire       board_clk125,
`ifdef CATAPULT_PCIE1_X1
    input  wire [0:0] pcie1_rx,
    output wire [0:0] pcie1_tx,
`else
    input  wire [7:0] pcie1_rx,
    output wire [7:0] pcie1_tx,
`endif
    input  wire       pcie1_refclk,
    input  wire       pcie1_perst_n,
    input  wire       i2c_idt_scl,
    input  wire       i2c_idt_sda,
    input  wire       i2c_mon_scl,
    input  wire       i2c_mon_sda,
    // Composite image feeds these from the local DDR test and QSFP PHYs.
    // Standalone inventory keeps them unconnected and invalid.
`ifdef CATAPULT_HYBRID_PORTS
    input  wire [79:0] diag_ddr_status,
    input  wire [31:0] diag_qsfp_status,
`endif
`ifdef CATAPULT_RUNTIME_EVENT_PORTS
    input  wire        diag_runtime_event_clk,
    input  wire        diag_runtime_event_reset_n,
    input  wire        diag_runtime_event_valid,
    output wire        diag_runtime_event_ready,
    input  wire [63:0] diag_runtime_event_record,
`endif
`ifdef CATAPULT_HYBRID_PORTS
    input  wire        diag_map_probe_clk,
    input  wire        diag_map_probe_reset_n,
    output wire        diag_map_probe_valid,
    input  wire        diag_map_probe_ready,
    output wire [19:0] diag_map_probe_page,
    input  wire        diag_map_probe_response_valid,
    input  wire        diag_map_probe_bad,
`endif
`ifdef CATAPULT_ALLOCATION_API
    input  wire        diag_allocation_afi_clk,
    input  wire        diag_allocation_afi_reset_n,
    output wire        diag_allocation_request_valid,
    input  wire        diag_allocation_request_ready,
    output wire [31:0] diag_allocation_request_id,
    input  wire        diag_allocation_result_valid,
    output wire        diag_allocation_result_ready,
    input  wire [31:0] diag_allocation_result_id,
    input  wire [1:0]  diag_allocation_result_status,
    input  wire [19:0] diag_allocation_result_page,
    input  wire        diag_allocation_result_page_valid,
`endif
`ifdef CATAPULT_DDR_DMA_TARGET
`ifdef CATAPULT_GEN3_DMA
    // DDR line fabric, AFI side (ddr_line_cdc destination). See
    // docs/DDR_LINE_FABRIC.md.
    output wire         diag_dma_request_valid,
    input  wire         diag_dma_request_ready,
    output wire         diag_dma_request_write,
    output wire         diag_dma_request_lease_ok,
    output wire [31:0]  diag_dma_request_generation_gray,
    output wire [19:0]  diag_dma_request_page,
    output wire [5:0]   diag_dma_request_line,
    output wire [511:0] diag_dma_request_writedata,
    output wire [63:0]  diag_dma_request_byteenable,
    input  wire         diag_dma_response_valid,
    output wire         diag_dma_response_ready,
    input  wire [511:0] diag_dma_response_readdata,
    input  wire [3:0]   diag_dma_response_error,
    input  wire         diag_dma_write_complete,
    input  wire         diag_dma_write_error,
    input  wire [3:0]   diag_dma_write_error_code,
`else
    output wire        diag_dma_request_valid,
    input  wire        diag_dma_request_ready,
    output wire        diag_dma_request_write,
    output wire [31:0] diag_dma_request_address,
    output wire [`CATAPULT_DMA_DATA_WIDTH-1:0]   diag_dma_request_writedata,
    output wire [`CATAPULT_DMA_DATA_WIDTH/8-1:0] diag_dma_request_byteenable,
    input  wire        diag_dma_response_valid,
    output wire        diag_dma_response_ready,
    input  wire [`CATAPULT_DMA_DATA_WIDTH-1:0] diag_dma_response_readdata,
    input  wire [3:0]  diag_dma_response_error,
`endif
`ifdef CATAPULT_GEN3_DMA
    // Page admission lookup, memory-service (AFI) side.
    output wire        diag_admission_valid,
    input  wire        diag_admission_ready,
    output wire [19:0] diag_admission_page,
    output wire [15:0] diag_admission_id,
    input  wire        diag_admission_response_valid,
    input  wire [19:0] diag_admission_response_page,
    input  wire [15:0] diag_admission_response_id,
    input  wire        diag_admission_response_ok,
    input  wire [31:0] diag_admission_response_generation_gray,
    input  wire [31:0] diag_admission_generation_gray,
    // DDR controller ECC CSR snapshot (ddr_ecc_csr_reader, AFI domain); the
    // GoblinDMA status mirror carries it to BAR2 0x054..0x068.
    input  wire [191:0] diag_ddr_ecc_snapshot,
`endif
`endif
`ifdef CATAPULT_PCIE_LINK_PROBE
    output wire       led1,
    output wire       led2,
    output wire       led3,
    output wire       led4,
    output wire       led5,
    output wire       led6,
    output wire       led7,
`endif
`ifdef CATAPULT_QSFP_DIAGNOSTICS
    output wire [31:0] diag_qsfp_address,
    output wire [1:0] diag_qsfp_read,
    input wire [63:0] diag_qsfp_readdata,
    input wire [1:0] diag_qsfp_readdata_valid,
`endif
`ifdef CATAPULT_QSFP_NATIVE
    input wire diag_native_refclk,
    input wire [7:0] diag_native_rx,
    output wire [7:0] diag_native_tx,
`endif
    output wire       led0
);
`ifndef CATAPULT_HYBRID_PORTS
    // Keep the standalone PCIe inventory build source-compatible while the
    // composite-only status inputs are absent from its port list.
    wire [79:0] diag_ddr_status = 80'b0;
    wire [31:0] diag_qsfp_status = 32'b0;
`endif
`ifdef CATAPULT_PCIE_GEN3
    localparam [31:0] PCIE_HIP_TEST_IN = 32'h000000A8;
`else
    localparam [31:0] PCIE_HIP_TEST_IN = 32'h00000088;
`endif
    localparam integer BOOT_RESET_CYCLES = 10_000_000; // 100 ms at 100 MHz
    reg [23:0] reset_count = 24'd0;
    // Register the terminal event on the same edge as the final increment.
    // Do not send a wide, routed counter comparison into HIP corepor.
    (* preserve *) reg boot_reset_done = 1'b0;
    always @(posedge pcie1_refclk) begin
        if (reset_count < BOOT_RESET_CYCLES)
            reset_count <= reset_count + 1'b1;
        if (reset_count == BOOT_RESET_CYCLES - 1)
            boot_reset_done <= 1'b1;
    end

`ifdef CATAPULT_QSFP_NATIVE
    // Independent board-clock power-up reset; PHY/PCIe clock loss and PERST
    // must not reset an in-flight lane snapshot or its reconfiguration CPU.
    (* preserve *) reg [3:0] native_release = 4'b0000;
    always @(posedge board_clk125) native_release <= {native_release[2:0],1'b1};
`endif
`ifdef CATAPULT_TEMPERATURE
    // Configuration-time board reset, independent of the host's PERST/link.
`ifdef CATAPULT_QSFP_NATIVE
    wire [3:0] temperature_release = native_release;
`else
    (* preserve *) reg [3:0] temperature_release = 4'b0000;
    always @(posedge board_clk125) temperature_release <= {temperature_release[2:0],1'b1};
`endif
    wire temperature_sample_valid;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
    reg [1:0] temperature_valid_sync = 2'b00;
    always @(posedge ctrl_clk or negedge ctrl_reset_n) begin
        if(!ctrl_reset_n) temperature_valid_sync<=0;
        else temperature_valid_sync<={temperature_valid_sync[0],temperature_sample_valid};
    end
    wire [8:0] temperature_present_mask = 9'h010;
    wire [8:0] temperature_valid_mask = temperature_valid_sync[1] ? 9'h010 : 9'h000;
`else
    wire [8:0] temperature_present_mask = 9'h000;
    wire [8:0] temperature_valid_mask = 9'h000;
`endif
    wire hip_npor_async_n = pcie1_perst_n && boot_reset_done;
    (* keep *) wire hip_npor_n; // Preserve the fabric-to-HIP reset SignalTap node.
`ifdef CATAPULT_GEN3_OMIT_HIP_RESET_SYNC
    // Diagnostic bisection: match the probe's direct npor wiring.
    assign hip_npor_n = hip_npor_async_n;
`else
    pcie_reset_release_sync hip_reset_release (
        // coreclkout may remain stopped while the HIP is held in npor reset.
        // Use the independent reference clock to avoid a reset/clock loop.
        .clk(pcie1_refclk),
        .async_reset_n(hip_npor_async_n),
        .reset_n(hip_npor_n)
    );
`endif
    wire app_reset_n;
    pcie_reset_release_sync app_reset_release (
        .clk(idt_ctrl_clk_clk),
        .async_reset_n(hip_npor_n),
        .reset_n(app_reset_n)
    );
    // Control-plane domain: platform_control, its event log, the health
    // registers and the control ends of every mailbox. CATAPULT_CONTROL_CLOCK_SPLIT
    // keeps this logic off the HIP clock, on the 125-MHz board clock.
    wire ctrl_clk;
    wire ctrl_reset_n;
`ifdef CATAPULT_CONTROL_CLOCK_SPLIT
    assign ctrl_clk = board_clk125;
    pcie_reset_release_sync ctrl_reset_release (
        .clk(board_clk125),
        .async_reset_n(hip_npor_n),
        .reset_n(ctrl_reset_n)
    );
`else
    assign ctrl_clk = idt_ctrl_clk_clk;
    assign ctrl_reset_n = app_reset_n;
`endif
    wire [4:0] hip_ltssmstate;
    wire [3:0] hip_lane_act;
    wire hip_dlup;
    // The fitted HIP reports LTSSM=L0 and lane_act=1 on the live x1 link,
    // while its dlup output is low. Use the documented L0+active-lane state
    // for PCIe capability readiness and expose the disagreement as degraded.
    wire platform_pcie1_ready =
        (hip_ltssmstate == 5'b01111) && (|hip_lane_act);
    // Synchronizer flops, never a RAM: the three-deep 80-bit chain was
    // inferred as altshift_taps (2026-11-12 build), whose slow RAM output
    // then missed 250-MHz setup into the DMA clock-crossing enables.
    (* preserve, altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *)
    reg [79:0] ddr_status_meta = 80'd0;
    (* preserve, altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *)
    reg [79:0] ddr_status_sync_raw = 80'd0;
    // One extra stage after the synchronizer, applied to the whole word so it
    // stays coherent; keeps the high-fanout status off the 250-MHz paths.
    (* preserve, altera_attribute = "-name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *)
    reg [79:0] ddr_status_sync = 80'd0;
    wire [47:0] ddr_health_sync = ddr_status_sync[79:32];
    // Health inputs to platform_control are registered once more: they are
    // quasi-static status, and the decode (bad-page compare, OR terms) plus the
    // event recorder's edge logic otherwise share one 250-MHz cycle with the
    // status register (seed sweep 2026-11-13: ddr_status_sync[36] -> events).
    reg [8:0] platform_capability_degraded = 9'd0;
    reg platform_ddr_init_done = 1'b0;
    reg platform_ddr_cal_success = 1'b0;
    reg platform_ddr_cal_fail = 1'b0;
    reg platform_ddr_test_done = 1'b0;
    reg platform_ddr_test_fatal = 1'b0;
    reg platform_ddr_map_ready = 1'b0;
    reg [20:0] platform_ddr_usable_pages = 21'd0;
    reg [20:0] platform_ddr_bad_pages = 21'd0;
    wire platform_ddr_memory_ready;
    // platform_control's event-queue level (control clock); GoblinDMA turns
    // it into an MSI when the host enables EVENT_MSI (2.5 step 6).
    wire platform_event_pending;
    // keep on a clock net inserts a fabric LUT buffer: its 600+ loads then see
    // ~1.6 ns of skew against the global coreclkout tree, which fails Gen3
    // 250-MHz timing. Only the old SignalTap capture flow needs the node.
`ifdef CATAPULT_KEEP_CORECLK_TAP
    (* keep *) wire idt_ctrl_clk_clk; // Preserve the HIP core-clock SignalTap node.
`else
    wire idt_ctrl_clk_clk;
`endif
`ifdef CATAPULT_RUNTIME_EVENT_PORTS
    wire platform_external_event_valid;
    wire platform_external_event_ready;
    wire [63:0] platform_external_event_record;
    platform_event_cdc ddr_retirement_event_cdc (
        .source_clk(diag_runtime_event_clk),
        .source_reset_n(diag_runtime_event_reset_n),
        .source_valid(diag_runtime_event_valid),
        .source_ready(diag_runtime_event_ready),
        .source_record(diag_runtime_event_record),
        .destination_clk(ctrl_clk),
        .destination_reset_n(ctrl_reset_n),
        .destination_valid(platform_external_event_valid),
        .destination_ready(platform_external_event_ready),
        .destination_record(platform_external_event_record)
    );
`endif
`ifdef CATAPULT_HYBRID_PORTS
    wire platform_map_probe_valid;
    wire platform_map_probe_ready;
    wire [19:0] platform_map_probe_page;
    wire platform_map_probe_response_valid;
    wire platform_map_probe_bad;
    ddr_page_probe_cdc page_map_probe_cdc (
        .source_clk(ctrl_clk), .source_reset_n(ctrl_reset_n),
        .source_valid(platform_map_probe_valid),
        .source_ready(platform_map_probe_ready),
        .source_page(platform_map_probe_page),
        .source_response_valid(platform_map_probe_response_valid),
        .source_response_ready(1'b1),
        .source_response_bad(platform_map_probe_bad),
        .destination_clk(diag_map_probe_clk),
        .destination_reset_n(diag_map_probe_reset_n),
        .destination_valid(diag_map_probe_valid),
        .destination_ready(diag_map_probe_ready),
        .destination_page(diag_map_probe_page),
        .destination_response_valid(diag_map_probe_response_valid),
        .destination_response_bad(diag_map_probe_bad)
    );
`endif
    wire qsfp_reset_n_pcie;
    wire [1:0] qsfp_start_pcie, qsfp_busy_pcie, qsfp_valid_pcie, qsfp_timeout_pcie;
    wire [319:0] qsfp_snapshot_pcie;
`ifdef CATAPULT_QSFP_DIAGNOSTICS
    genvar qi;
    generate for (qi = 0; qi < 2; qi = qi + 1) begin : qsfp_diagnostics
        qsfp_diagnostic_cdc mailbox (
            .source_clk(ctrl_clk), .source_reset_n(qsfp_reset_n_pcie),
            .source_start(qsfp_start_pcie[qi]),
            .source_busy(qsfp_busy_pcie[qi]), .source_valid(qsfp_valid_pcie[qi]),
            .source_timed_out(qsfp_timeout_pcie[qi]),
            .source_snapshot(qsfp_snapshot_pcie[qi * 160 +: 160]),
            .destination_clk(board_clk125),
            .status_address(diag_qsfp_address[qi * 16 +: 16]),
            .status_read(diag_qsfp_read[qi]),
            .status_readdata(diag_qsfp_readdata[qi * 32 +: 32]),
            .status_readdata_valid(diag_qsfp_readdata_valid[qi])
        );
    end endgenerate
`else
    assign qsfp_busy_pcie = 0;
    assign qsfp_valid_pcie = 0;
    assign qsfp_timeout_pcie = 0;
    assign qsfp_snapshot_pcie = 0;
`endif
    wire [31:0] bar0_status;
    wire [255:0] inventory_words;
`ifdef CATAPULT_PLATFORM_CONTROL
    wire allocation_request_valid_pcie;
    wire allocation_request_ready_pcie;
    wire [31:0] allocation_request_id_pcie;
    wire allocation_result_valid_pcie;
    wire allocation_result_ready_pcie;
    wire [31:0] allocation_result_id_pcie;
    wire [1:0] allocation_result_status_pcie;
    wire [19:0] allocation_result_page_pcie;
    wire allocation_result_page_valid_pcie;
    wire ddr_dma_error_valid_pcie;
    wire [3:0] ddr_dma_error_code_pcie;
    wire ddr_dma_clear_error_pcie;
`endif
`ifdef CATAPULT_DDR_DMA_TARGET
    wire dma_pcie_request_valid;
    wire dma_pcie_request_ready;
    wire dma_pcie_request_write;
    wire [31:0] dma_pcie_request_address;
    wire [`CATAPULT_DMA_DATA_WIDTH-1:0] dma_pcie_request_writedata;
    wire [`CATAPULT_DMA_DATA_WIDTH/8-1:0] dma_pcie_request_byteenable;
    wire dma_pcie_response_valid;
    wire dma_pcie_response_ready;
    wire [`CATAPULT_DMA_DATA_WIDTH-1:0] dma_pcie_response_readdata;
    wire [3:0] dma_pcie_response_error;
`ifdef CATAPULT_GEN3_DMA
`ifdef CATAPULT_GOBLINDMA
    // goblindma: no BAR0 page window and no BAR0 DMA error status.
    assign ddr_dma_error_valid_pcie = 1'b0;
    assign ddr_dma_error_code_pcie = 4'd0;
    wire [19:0] ctrl_window_page;
    wire ctrl_window_valid;
    wire ctrl_window_busy = 1'b0;
    // Avalon-ST 256 HIP application interface (coreclkout_hip domain).
    wire [255:0] hip_rx_st_data, hip_tx_st_data;
    wire hip_rx_st_sop, hip_rx_st_eop, hip_rx_st_valid, hip_rx_st_err, hip_rx_st_ready, hip_rx_st_mask;
    wire [1:0] hip_rx_st_empty, hip_tx_st_empty;
    wire [7:0] hip_rx_st_bar;
    wire hip_tx_st_sop, hip_tx_st_eop, hip_tx_st_valid, hip_tx_st_err, hip_tx_st_ready;
    wire [3:0] hip_tl_cfg_add;
    wire [31:0] hip_tl_cfg_ctl;
    wire [11:0] hip_tx_cred_datafcp, hip_tx_cred_datafcnp, hip_tx_cred_datafccp;
    wire [7:0] hip_tx_cred_hdrfcp, hip_tx_cred_hdrfcnp, hip_tx_cred_hdrfccp;
    wire [5:0] hip_tx_cred_fchipcons, hip_tx_cred_fcinfinite;
    wire [7:0] hip_ko_cpl_spc_header;
    wire [11:0] hip_ko_cpl_spc_data;
    wire hip_cpl_pending, hip_app_msi_req, hip_app_msi_ack, hip_pme_to_sr;
    wire [4:0] hip_app_msi_num;
    wire hip_rst_reset_status, hip_rst_serdes_pll_locked, hip_rst_pld_core_ready;
    // goblindma BAR0 master -> exported Qsys slave (control clock).
    wire [15:0] goblindma_bar0_address;
    wire goblindma_bar0_read, goblindma_bar0_write, goblindma_bar0_readdatavalid, goblindma_bar0_waitrequest;
    wire [31:0] goblindma_bar0_writedata, goblindma_bar0_readdata;
    wire [3:0] goblindma_bar0_byteenable;
`else
    wire [19:0] dma_window_page;
    wire dma_window_valid;
    wire dma_window_busy;
    wire dma_page_owned_ok;
    wire [19:0] dma_lease_page;              // lookup result page
    wire [31:0] dma_lease_generation_gray;   // lookup result generation (unused)
    // Multi-page aperture (docs/MULTI_PAGE_DMA.md): the gate's validator
    // drives the admission lookup; the gate's lease tags the line crossing.
    wire [19:0] dma_lookup_selected_page;
    wire dma_lookup_selected_valid;
    wire dma_lookup_result_current;
    wire [31:0] dma_lookup_generation_gray;
    wire dma_aperture_lease_valid;
    wire [31:0] dma_aperture_generation_gray;
    wire [15:0] dma_write_complete_count;
    wire [15:0] dma_write_error_count;
    wire [3:0] dma_write_error_code;
    // Gen3 completion status lives in the BAR2 mailbox; the BAR0 DMA error
    // status stays clear until the Gen3 service is advertised there.
    assign ddr_dma_error_valid_pcie = 1'b0;
    assign ddr_dma_error_code_pcie = 4'd0;
    // platform_control's window {valid, page} in its own domain. The gate and
    // aperture already treat any window change as a reprogramming event
    // (ddr_aperture_port legacy_stale); busy is advisory on the control side.
    wire [19:0] ctrl_window_page;
    wire ctrl_window_valid;
    wire ctrl_window_busy;
`ifdef CATAPULT_CONTROL_CLOCK_SPLIT
    wire ctrl_window_pending;
    word_mirror_cdc #(.WIDTH(21)) dma_window_mirror (
        .source_clk(ctrl_clk), .source_reset_n(ctrl_reset_n),
        .source_word({ctrl_window_valid, ctrl_window_page}),
        .source_pending(ctrl_window_pending),
        .destination_clk(idt_ctrl_clk_clk), .destination_reset_n(app_reset_n),
        .destination_word({dma_window_valid, dma_window_page})
    );
    (* preserve, altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
    reg [1:0] ctrl_window_busy_sync = 2'b00;
    always @(posedge ctrl_clk or negedge ctrl_reset_n)
        if (!ctrl_reset_n) ctrl_window_busy_sync <= 2'b00;
        else ctrl_window_busy_sync <= {ctrl_window_busy_sync[0], dma_window_busy};
    assign ctrl_window_busy = ctrl_window_busy_sync[1] || ctrl_window_pending;
`else
    assign dma_window_page = ctrl_window_page;
    assign dma_window_valid = ctrl_window_valid;
    assign ctrl_window_busy = dma_window_busy;
`endif
`endif  // CATAPULT_GOBLINDMA
`endif
`else
`ifdef CATAPULT_PLATFORM_CONTROL
    assign ddr_dma_error_valid_pcie = 1'b0;
    assign ddr_dma_error_code_pcie = 4'd0;
`endif
`endif
    reg [29:0] board_counter_gray = 30'd0;
    reg [29:0] board_counter_binary = 30'd0;
    wire [9:0] board_counter_low_next = board_counter_binary[9:0] + 10'd1;
    wire [9:0] board_counter_mid_next = board_counter_binary[19:10] +
                                        (&board_counter_binary[9:0]);
    wire [9:0] board_counter_high_next = board_counter_binary[29:20] +
                                         (&board_counter_binary[19:0]);
    wire [29:0] board_counter_next = {
        board_counter_high_next, board_counter_mid_next, board_counter_low_next
    };
    reg [29:0] board_gray_meta = 30'd0;
    reg [29:0] board_gray_sync = 30'd0;
    reg [3:0] mgmt_meta = 4'd0;
    reg [3:0] mgmt_sync = 4'd0;
    reg [1:0] mgmt_valid_pipe = 2'd0;
    reg [31:0] qsfp_status_meta = 32'd0;
    reg [31:0] qsfp_status_sync = 32'd0;
    reg [1:0] perst_sync = 2'b00;
    reg [1:0] reset_done_sync = 2'b00;
`ifdef CATAPULT_PCIE_LINK_PROBE
    // Sample after 25 million PCIe core-clock cycles (about 200 ms at the
    // 125-MHz x1 clock). LTSSM and its sampler share coreclkout, avoiding an
    // unsafe multi-bit clock crossing; the delay allows reset and link startup
    // to settle before the LEDs hold a human-readable value.
    reg [24:0] link_probe_count = 25'd0;
    reg [4:0] link_probe_ltssm = 5'd0;
    reg link_probe_captured = 1'b0;
    always @(posedge idt_ctrl_clk_clk) begin
        if (!link_probe_captured) begin
            if (link_probe_count == 25'd24999999) begin
                link_probe_ltssm <= hip_ltssmstate;
                link_probe_captured <= 1'b1;
            end else begin
                link_probe_count <= link_probe_count + 1'b1;
            end
        end
    end
`endif

    // Gray counter changes one bit per board-clock edge, making the passive
    // frequency observation safe to synchronize into the PCIe clock domain.
    function automatic [29:0] to_gray(input [29:0] value);
        to_gray = value ^ (value >> 1);
    endfunction
    always @(posedge board_clk125) begin
        board_counter_binary <= board_counter_next;
        board_counter_gray <= to_gray(board_counter_next);
    end

    // The four management pads are sampled only as inputs. Their logical bus
    // naming is intentionally not inferred from their current electrical level.
    always @(posedge idt_ctrl_clk_clk) begin
        // These passively sampled status pipelines are not reset by a signal
        // from another clock domain. Their configuration-time initial values
        // are invalid until the local valid pipeline fills.
        board_gray_meta <= board_counter_gray;
        board_gray_sync <= board_gray_meta;
        mgmt_meta <= {i2c_mon_sda, i2c_mon_scl, i2c_idt_sda, i2c_idt_scl};
        mgmt_sync <= mgmt_meta;
        mgmt_valid_pipe <= {mgmt_valid_pipe[0], 1'b1};
        ddr_status_meta <= diag_ddr_status;
        ddr_status_sync_raw <= ddr_status_meta;
        ddr_status_sync <= ddr_status_sync_raw;
`ifndef CATAPULT_CONTROL_CLOCK_SPLIT
        platform_capability_degraded <=
            {7'b0,
             (HYBRID_DIAGNOSTICS &&
              (ddr_status_sync[4] || ddr_health_sync[2] || ddr_health_sync[4] ||
               (ddr_health_sync[47:27] != 21'd0))),
             (platform_pcie1_ready != hip_dlup)};
        platform_ddr_init_done <= HYBRID_DIAGNOSTICS && ddr_health_sync[0];
        platform_ddr_cal_success <= HYBRID_DIAGNOSTICS && ddr_health_sync[1];
        platform_ddr_cal_fail <= HYBRID_DIAGNOSTICS && ddr_health_sync[2];
        platform_ddr_test_done <= HYBRID_DIAGNOSTICS && ddr_health_sync[3];
        platform_ddr_test_fatal <= HYBRID_DIAGNOSTICS && ddr_health_sync[4];
        platform_ddr_map_ready <= HYBRID_DIAGNOSTICS && ddr_health_sync[5];
        platform_ddr_usable_pages <= ddr_health_sync[26:6];
        platform_ddr_bad_pages <= ddr_health_sync[47:27];
`endif
        qsfp_status_meta <= diag_qsfp_status;
        qsfp_status_sync <= qsfp_status_meta;
        perst_sync <= {perst_sync[0], pcie1_perst_n};
        reset_done_sync <= {reset_done_sync[0], boot_reset_done};
    end

`ifdef CATAPULT_CONTROL_CLOCK_SPLIT
    // Health inputs sampled directly into the control domain. diag_ddr_status
    // fields are sticky once valid, as for the PCIe-side synchronizer; only
    // the bits platform_control reads cross ({health[47:0], fatal, test}).
    (* preserve, altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *)
    reg [49:0] ctrl_ddr_status_meta = 50'd0;
    (* preserve, altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name AUTO_SHIFT_REGISTER_RECOGNITION OFF" *)
    reg [49:0] ctrl_ddr_status_sync = 50'd0;
    // HIP link state is registered on coreclkout first, so only flop outputs
    // reach the control-domain synchronizer.
    (* preserve *) reg [1:0] pcie_link_state = 2'b00;
    (* preserve, altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
    reg [1:0] ctrl_link_meta = 2'b00;
    (* preserve, altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
    reg [1:0] ctrl_link_sync = 2'b00;
    always @(posedge idt_ctrl_clk_clk)
        pcie_link_state <= {platform_pcie1_ready, hip_dlup};
    wire [47:0] ctrl_ddr_health = ctrl_ddr_status_sync[49:2];
    reg platform_ddr_manager_fatal = 1'b0;
    wire platform_pcie1_ready_ctrl = ctrl_link_sync[1];
    always @(posedge ctrl_clk) begin
        ctrl_ddr_status_meta <= {diag_ddr_status[79:32], diag_ddr_status[29], diag_ddr_status[4]};
        ctrl_ddr_status_sync <= ctrl_ddr_status_meta;
        ctrl_link_meta <= pcie_link_state;
        ctrl_link_sync <= ctrl_link_meta;
        platform_capability_degraded <=
            {7'b0,
             (HYBRID_DIAGNOSTICS &&
              (ctrl_ddr_status_sync[0] || ctrl_ddr_health[2] || ctrl_ddr_health[4] ||
               (ctrl_ddr_health[47:27] != 21'd0))),
             (ctrl_link_sync[1] != ctrl_link_sync[0])};
        platform_ddr_init_done <= HYBRID_DIAGNOSTICS && ctrl_ddr_health[0];
        platform_ddr_cal_success <= HYBRID_DIAGNOSTICS && ctrl_ddr_health[1];
        platform_ddr_cal_fail <= HYBRID_DIAGNOSTICS && ctrl_ddr_health[2];
        platform_ddr_test_done <= HYBRID_DIAGNOSTICS && ctrl_ddr_health[3];
        platform_ddr_test_fatal <= HYBRID_DIAGNOSTICS && ctrl_ddr_health[4];
        platform_ddr_map_ready <= HYBRID_DIAGNOSTICS && ctrl_ddr_health[5];
        platform_ddr_usable_pages <= ctrl_ddr_health[26:6];
        platform_ddr_bad_pages <= ctrl_ddr_health[47:27];
        platform_ddr_manager_fatal <= HYBRID_DIAGNOSTICS && ctrl_ddr_status_sync[1];
    end
`else
    wire platform_pcie1_ready_ctrl = platform_pcie1_ready;
    wire platform_ddr_manager_fatal = HYBRID_DIAGNOSTICS && ddr_status_sync[29];
`endif

    assign inventory_words[31:0] = 32'h43415049; // "CAPI"
    assign inventory_words[63:32] = HYBRID_DIAGNOSTICS ?
                                     32'h00020008 : 32'h00010008;
    assign inventory_words[95:64] = {
        14'b0, hip_lane_act, hip_ltssmstate, hip_dlup,
        perst_sync[1], reset_done_sync[1], 6'b0
    };
    // Keep the Gray encoding in hardware; host software can decode it without
    // a long XOR chain on the PCIe clock path.
    assign inventory_words[127:96] = {2'b0, board_gray_sync};
    assign inventory_words[159:128] = {
        24'b0, {4{mgmt_valid_pipe[1]}}, mgmt_sync
    };
`ifdef CATAPULT_HYBRID_PORTS
    assign inventory_words[191:160] = HYBRID_DIAGNOSTICS ?
                                      ddr_status_sync[31:0] : 32'b0;
    assign inventory_words[223:192] = HYBRID_DIAGNOSTICS ?
                                      qsfp_status_sync : 32'b0;
`else
    assign inventory_words[191:160] = 32'b0;
    assign inventory_words[223:192] = 32'b0;
`endif
    // Validity bits 0..4 correspond to signature, ABI, PCIe, clock count and
    // passive pad samples. Reserved subsystem words remain invalid.
    assign inventory_words[255:224] =
        (mgmt_valid_pipe[1] ? 32'h0000001f : 32'h0000000f) |
`ifdef CATAPULT_HYBRID_PORTS
        (HYBRID_DIAGNOSTICS && ddr_status_sync[31] ? 32'h00000020 : 32'b0) |
        (HYBRID_DIAGNOSTICS && qsfp_status_sync[31] ? 32'h00000040 : 32'b0);
`else
        32'b0;
`endif

    assign bar0_status = inventory_words[31:0];
    pcie_x1 ep_pcie1 (
`ifdef CATAPULT_PCIE_GEN3
`ifdef CATAPULT_GOBLINDMA
        // Avalon-ST 256 HIP (prepare-gen3-goblindma-platform-seed.py): every
        // application interface goes to goblindma_top; BAR0 services hang off the
        // exported goblindma_bar0 slave on the control clock.
        .hip_ctrl_test_in(PCIE_HIP_TEST_IN), .hip_ctrl_simu_mode_pipe(1'b0),
        .hip_pipe_sim_pipe_pclk_in(1'b0), .hip_pipe_sim_pipe_rate(), .hip_pipe_sim_ltssmstate(),
        .hip_pipe_phystatus0(1'b0), .hip_pipe_rxdata0(8'b0), .hip_pipe_rxdatak0(1'b0),
        .hip_pipe_rxelecidle0(1'b0), .hip_pipe_rxstatus0(3'b0), .hip_pipe_rxvalid0(1'b0),
        .hip_pipe_phystatus1(1'b0), .hip_pipe_rxdata1(8'b0), .hip_pipe_rxdatak1(1'b0),
        .hip_pipe_rxelecidle1(1'b0), .hip_pipe_rxstatus1(3'b0), .hip_pipe_rxvalid1(1'b0),
        .hip_pipe_phystatus2(1'b0), .hip_pipe_rxdata2(8'b0), .hip_pipe_rxdatak2(1'b0),
        .hip_pipe_rxelecidle2(1'b0), .hip_pipe_rxstatus2(3'b0), .hip_pipe_rxvalid2(1'b0),
        .hip_pipe_phystatus3(1'b0), .hip_pipe_rxdata3(8'b0), .hip_pipe_rxdatak3(1'b0),
        .hip_pipe_rxelecidle3(1'b0), .hip_pipe_rxstatus3(3'b0), .hip_pipe_rxvalid3(1'b0),
        .hip_pipe_phystatus4(1'b0), .hip_pipe_rxdata4(8'b0), .hip_pipe_rxdatak4(1'b0),
        .hip_pipe_rxelecidle4(1'b0), .hip_pipe_rxstatus4(3'b0), .hip_pipe_rxvalid4(1'b0),
        .hip_pipe_phystatus5(1'b0), .hip_pipe_rxdata5(8'b0), .hip_pipe_rxdatak5(1'b0),
        .hip_pipe_rxelecidle5(1'b0), .hip_pipe_rxstatus5(3'b0), .hip_pipe_rxvalid5(1'b0),
        .hip_pipe_phystatus6(1'b0), .hip_pipe_rxdata6(8'b0), .hip_pipe_rxdatak6(1'b0),
        .hip_pipe_rxelecidle6(1'b0), .hip_pipe_rxstatus6(3'b0), .hip_pipe_rxvalid6(1'b0),
        .hip_pipe_phystatus7(1'b0), .hip_pipe_rxdata7(8'b0), .hip_pipe_rxdatak7(1'b0),
        .hip_pipe_rxelecidle7(1'b0), .hip_pipe_rxstatus7(3'b0), .hip_pipe_rxvalid7(1'b0),
        .hip_serial_rx_in0(pcie1_rx[0]), .hip_serial_tx_out0(pcie1_tx[0]),
        .hip_serial_rx_in1(pcie1_rx[1]), .hip_serial_tx_out1(pcie1_tx[1]),
        .hip_serial_rx_in2(pcie1_rx[2]), .hip_serial_tx_out2(pcie1_tx[2]),
        .hip_serial_rx_in3(pcie1_rx[3]), .hip_serial_tx_out3(pcie1_tx[3]),
        .hip_serial_rx_in4(pcie1_rx[4]), .hip_serial_tx_out4(pcie1_tx[4]),
        .hip_serial_rx_in5(pcie1_rx[5]), .hip_serial_tx_out5(pcie1_tx[5]),
        .hip_serial_rx_in6(pcie1_rx[6]), .hip_serial_tx_out6(pcie1_tx[6]),
        .hip_serial_rx_in7(pcie1_rx[7]), .hip_serial_tx_out7(pcie1_tx[7]),
        .npor_npor(hip_npor_n), .npor_pin_perst(pcie1_perst_n),
        .hip_coreclk_clk(idt_ctrl_clk_clk),
        .hip_rst_reset_status(hip_rst_reset_status),
        .hip_rst_serdes_pll_locked(hip_rst_serdes_pll_locked),
        .hip_rst_pld_clk_inuse(), .hip_rst_pld_core_ready(hip_rst_pld_core_ready),
        .hip_rst_testin_zero(),
        .hip_rx_st_data(hip_rx_st_data), .hip_rx_st_startofpacket(hip_rx_st_sop),
        .hip_rx_st_endofpacket(hip_rx_st_eop), .hip_rx_st_valid(hip_rx_st_valid),
        .hip_rx_st_error(hip_rx_st_err), .hip_rx_st_empty(hip_rx_st_empty),
        .hip_rx_st_ready(hip_rx_st_ready),
        .hip_rx_bar_be_rx_st_bar(hip_rx_st_bar), .hip_rx_bar_be_rx_st_mask(hip_rx_st_mask),
        .hip_tx_st_data(hip_tx_st_data), .hip_tx_st_startofpacket(hip_tx_st_sop),
        .hip_tx_st_endofpacket(hip_tx_st_eop), .hip_tx_st_valid(hip_tx_st_valid),
        .hip_tx_st_error(hip_tx_st_err), .hip_tx_st_empty(hip_tx_st_empty),
        .hip_tx_st_ready(hip_tx_st_ready),
        .hip_tx_cred_tx_cred_datafccp(hip_tx_cred_datafccp),
        .hip_tx_cred_tx_cred_datafcnp(hip_tx_cred_datafcnp),
        .hip_tx_cred_tx_cred_datafcp(hip_tx_cred_datafcp),
        .hip_tx_cred_tx_cred_fchipcons(hip_tx_cred_fchipcons),
        .hip_tx_cred_tx_cred_fcinfinite(hip_tx_cred_fcinfinite),
        .hip_tx_cred_tx_cred_hdrfccp(hip_tx_cred_hdrfccp),
        .hip_tx_cred_tx_cred_hdrfcnp(hip_tx_cred_hdrfcnp),
        .hip_tx_cred_tx_cred_hdrfcp(hip_tx_cred_hdrfcp),
        .hip_config_tl_hpg_ctrler(5'b0), .hip_config_tl_tl_cfg_add(hip_tl_cfg_add),
        .hip_config_tl_tl_cfg_ctl(hip_tl_cfg_ctl), .hip_config_tl_tl_cfg_sts(),
        .hip_config_tl_cpl_err(7'b0), .hip_config_tl_cpl_pending(hip_cpl_pending),
        .hip_int_msi_app_int_sts(1'b0), .hip_int_msi_app_msi_num(hip_app_msi_num),
        .hip_int_msi_app_msi_req(hip_app_msi_req), .hip_int_msi_app_msi_tc(3'b0),
        .hip_int_msi_app_int_ack(), .hip_int_msi_app_msi_ack(hip_app_msi_ack),
        // PME_Turn_Off is acknowledged at once, as in Intel's example application.
        .hip_power_mngt_pm_auxpwr(1'b0), .hip_power_mngt_pm_data(10'b0),
        .hip_power_mngt_pme_to_cr(hip_pme_to_sr), .hip_power_mngt_pm_event(1'b0),
        .hip_power_mngt_pme_to_sr(hip_pme_to_sr),
        .hip_lmi_lmi_addr(12'b0), .hip_lmi_lmi_din(32'b0), .hip_lmi_lmi_rden(1'b0),
        .hip_lmi_lmi_wren(1'b0), .hip_lmi_lmi_ack(), .hip_lmi_lmi_dout(),
        .hip_status_ko_cpl_spc_header(hip_ko_cpl_spc_header),
        .hip_status_ko_cpl_spc_data(hip_ko_cpl_spc_data),
        .goblindma_bar0_address(goblindma_bar0_address), .goblindma_bar0_read(goblindma_bar0_read),
        .goblindma_bar0_write(goblindma_bar0_write), .goblindma_bar0_writedata(goblindma_bar0_writedata),
        .goblindma_bar0_byteenable(goblindma_bar0_byteenable), .goblindma_bar0_readdata(goblindma_bar0_readdata),
        .goblindma_bar0_readdatavalid(goblindma_bar0_readdatavalid),
        .goblindma_bar0_waitrequest(goblindma_bar0_waitrequest), .goblindma_bar0_burstcount(1'b1),
        .goblindma_bar0_debugaccess(1'b0),
`else
`ifdef CATAPULT_GEN3_DMA
        // Native DMA: descriptor controller + mailbox on BAR2, admission gate
        // and page-window DDR target. Bus mastering stays off until the host
        // enables it. INTx and CRA remain inactive.
        .catapult_native_dma_window_ddr_window_page(dma_window_page),
        .catapult_native_dma_window_ddr_window_valid(dma_window_valid),
        .catapult_native_dma_window_page_owned_ok(dma_page_owned_ok),
        .catapult_native_dma_window_ddr_window_busy(dma_window_busy),
        .catapult_native_dma_window_lookup_selected_page(dma_lookup_selected_page),
        .catapult_native_dma_window_lookup_selected_valid(dma_lookup_selected_valid),
        .catapult_native_dma_window_lookup_result_current(dma_lookup_result_current),
        .catapult_native_dma_window_lookup_result_page(dma_lease_page),
        .catapult_native_dma_window_lookup_generation_gray(dma_lookup_generation_gray),
        .catapult_native_dma_window_lease_valid(dma_aperture_lease_valid),
        .catapult_native_dma_window_lease_generation_gray(dma_aperture_generation_gray),
        // No Gen2 host/DDR pipelines exist on this route.
        .catapult_native_dma_ddr_path_dma_host_busy(1'b0),
        .catapult_native_dma_ddr_path_dma_host_fault(1'b0),
        .catapult_native_dma_ddr_client_request_valid(dma_pcie_request_valid),
        .catapult_native_dma_ddr_client_request_write(dma_pcie_request_write),
        .catapult_native_dma_ddr_client_request_address(dma_pcie_request_address),
        .catapult_native_dma_ddr_client_request_writedata(dma_pcie_request_writedata),
        .catapult_native_dma_ddr_client_request_byteenable(dma_pcie_request_byteenable),
        .catapult_native_dma_ddr_client_request_ready(dma_pcie_request_ready),
        .catapult_native_dma_ddr_client_response_valid(dma_pcie_response_valid),
        .catapult_native_dma_ddr_client_response_readdata(dma_pcie_response_readdata),
        .catapult_native_dma_ddr_client_response_error(dma_pcie_response_error),
        .catapult_native_dma_ddr_client_response_ready(dma_pcie_response_ready),
        .catapult_native_dma_ddr_client_write_complete_count(dma_write_complete_count),
        .catapult_native_dma_ddr_client_write_error_count(dma_write_error_count),
        .catapult_native_dma_ddr_client_write_error_code(dma_write_error_code),
        // No quiescence proof yet: after a DMA timeout the gate stays closed
        // until reset (fail-safe).
        .catapult_native_dma_recovery_recovery_quiesced(1'b0),
        .catapult_native_dma_completion_session_generation(),
        .catapult_native_dma_completion_completion_valid(),
        .catapult_native_dma_completion_completion_id(),
        .catapult_native_dma_completion_completion_generation(),
        .catapult_native_dma_completion_completion_status(),
        .catapult_native_dma_completion_completion_fault_source(),
        .catapult_native_dma_completion_completion_ddr_error_code(),
        .catapult_native_dma_completion_operation_active(),
`else
        // No-bus-master guarantee: descriptors, Txs, INTx and CRA are inactive.
        .probe_txs_address(64'b0), .probe_txs_chipselect(1'b0),
        .probe_txs_byteenable(4'b0), .probe_txs_writedata(32'b0),
        .probe_txs_read(1'b0), .probe_txs_write(1'b0),
        .probe_txs_readdata(), .probe_txs_readdatavalid(), .probe_txs_waitrequest(),
        .probe_rd_ast_rx_valid(1'b0), .probe_rd_ast_rx_data(160'b0),
        .probe_rd_ast_rx_ready(), .probe_wr_ast_rx_valid(1'b0),
        .probe_wr_ast_rx_data(160'b0), .probe_wr_ast_rx_ready(),
        // This IP version's completion streams have no ready inputs.
        .probe_rd_ast_tx_data(), .probe_rd_ast_tx_valid(),
        .probe_wr_ast_tx_data(), .probe_wr_ast_tx_valid(),
        // MSI_Interface is an output-only status conduit in this IP.
        .probe_msi_interface_msi_intfc(),
`endif
        .probe_intx_interface_intx_req(1'b0), .probe_intx_interface_intx_ack(),
        .probe_cra_chipselect(1'b0), .probe_cra_address(14'b0),
        .probe_cra_byteenable(4'b0), .probe_cra_read(1'b0),
        .probe_cra_write(1'b0), .probe_cra_writedata(32'b0),
        .probe_cra_readdata(), .probe_cra_waitrequest(),
        .probe_coreclkout_clk(idt_ctrl_clk_clk), .probe_nreset_status_reset_n(),
        .pcie_256_hip_avmm_0_hip_ctrl_test_in(PCIE_HIP_TEST_IN),
        .pcie_256_hip_avmm_0_hip_ctrl_simu_mode_pipe(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_sim_pipe_pclk_in(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_sim_pipe_rate(),
        .pcie_256_hip_avmm_0_hip_pipe_sim_ltssmstate(),
        .pcie_256_hip_avmm_0_hip_pipe_eidleinfersel0(),
        .pcie_256_hip_avmm_0_hip_pipe_eidleinfersel1(),
        .pcie_256_hip_avmm_0_hip_pipe_eidleinfersel2(),
        .pcie_256_hip_avmm_0_hip_pipe_eidleinfersel3(),
        .pcie_256_hip_avmm_0_hip_pipe_eidleinfersel4(),
        .pcie_256_hip_avmm_0_hip_pipe_eidleinfersel5(),
        .pcie_256_hip_avmm_0_hip_pipe_eidleinfersel6(),
        .pcie_256_hip_avmm_0_hip_pipe_eidleinfersel7(),
        .pcie_256_hip_avmm_0_hip_pipe_powerdown0(),
        .pcie_256_hip_avmm_0_hip_pipe_powerdown1(),
        .pcie_256_hip_avmm_0_hip_pipe_powerdown2(),
        .pcie_256_hip_avmm_0_hip_pipe_powerdown3(),
        .pcie_256_hip_avmm_0_hip_pipe_powerdown4(),
        .pcie_256_hip_avmm_0_hip_pipe_powerdown5(),
        .pcie_256_hip_avmm_0_hip_pipe_powerdown6(),
        .pcie_256_hip_avmm_0_hip_pipe_powerdown7(),
        .pcie_256_hip_avmm_0_hip_pipe_rxpolarity0(),
        .pcie_256_hip_avmm_0_hip_pipe_rxpolarity1(),
        .pcie_256_hip_avmm_0_hip_pipe_rxpolarity2(),
        .pcie_256_hip_avmm_0_hip_pipe_rxpolarity3(),
        .pcie_256_hip_avmm_0_hip_pipe_rxpolarity4(),
        .pcie_256_hip_avmm_0_hip_pipe_rxpolarity5(),
        .pcie_256_hip_avmm_0_hip_pipe_rxpolarity6(),
        .pcie_256_hip_avmm_0_hip_pipe_rxpolarity7(),
        .pcie_256_hip_avmm_0_hip_pipe_txcompl0(),
        .pcie_256_hip_avmm_0_hip_pipe_txcompl1(),
        .pcie_256_hip_avmm_0_hip_pipe_txcompl2(),
        .pcie_256_hip_avmm_0_hip_pipe_txcompl3(),
        .pcie_256_hip_avmm_0_hip_pipe_txcompl4(),
        .pcie_256_hip_avmm_0_hip_pipe_txcompl5(),
        .pcie_256_hip_avmm_0_hip_pipe_txcompl6(),
        .pcie_256_hip_avmm_0_hip_pipe_txcompl7(),
        .pcie_256_hip_avmm_0_hip_pipe_txdata0(),
        .pcie_256_hip_avmm_0_hip_pipe_txdata1(),
        .pcie_256_hip_avmm_0_hip_pipe_txdata2(),
        .pcie_256_hip_avmm_0_hip_pipe_txdata3(),
        .pcie_256_hip_avmm_0_hip_pipe_txdata4(),
        .pcie_256_hip_avmm_0_hip_pipe_txdata5(),
        .pcie_256_hip_avmm_0_hip_pipe_txdata6(),
        .pcie_256_hip_avmm_0_hip_pipe_txdata7(),
        .pcie_256_hip_avmm_0_hip_pipe_txdatak0(),
        .pcie_256_hip_avmm_0_hip_pipe_txdatak1(),
        .pcie_256_hip_avmm_0_hip_pipe_txdatak2(),
        .pcie_256_hip_avmm_0_hip_pipe_txdatak3(),
        .pcie_256_hip_avmm_0_hip_pipe_txdatak4(),
        .pcie_256_hip_avmm_0_hip_pipe_txdatak5(),
        .pcie_256_hip_avmm_0_hip_pipe_txdatak6(),
        .pcie_256_hip_avmm_0_hip_pipe_txdatak7(),
        .pcie_256_hip_avmm_0_hip_pipe_txdetectrx0(),
        .pcie_256_hip_avmm_0_hip_pipe_txdetectrx1(),
        .pcie_256_hip_avmm_0_hip_pipe_txdetectrx2(),
        .pcie_256_hip_avmm_0_hip_pipe_txdetectrx3(),
        .pcie_256_hip_avmm_0_hip_pipe_txdetectrx4(),
        .pcie_256_hip_avmm_0_hip_pipe_txdetectrx5(),
        .pcie_256_hip_avmm_0_hip_pipe_txdetectrx6(),
        .pcie_256_hip_avmm_0_hip_pipe_txdetectrx7(),
        .pcie_256_hip_avmm_0_hip_pipe_txelecidle0(),
        .pcie_256_hip_avmm_0_hip_pipe_txelecidle1(),
        .pcie_256_hip_avmm_0_hip_pipe_txelecidle2(),
        .pcie_256_hip_avmm_0_hip_pipe_txelecidle3(),
        .pcie_256_hip_avmm_0_hip_pipe_txelecidle4(),
        .pcie_256_hip_avmm_0_hip_pipe_txelecidle5(),
        .pcie_256_hip_avmm_0_hip_pipe_txelecidle6(),
        .pcie_256_hip_avmm_0_hip_pipe_txelecidle7(),
        .pcie_256_hip_avmm_0_hip_pipe_txdeemph0(),
        .pcie_256_hip_avmm_0_hip_pipe_txdeemph1(),
        .pcie_256_hip_avmm_0_hip_pipe_txdeemph2(),
        .pcie_256_hip_avmm_0_hip_pipe_txdeemph3(),
        .pcie_256_hip_avmm_0_hip_pipe_txdeemph4(),
        .pcie_256_hip_avmm_0_hip_pipe_txdeemph5(),
        .pcie_256_hip_avmm_0_hip_pipe_txdeemph6(),
        .pcie_256_hip_avmm_0_hip_pipe_txdeemph7(),
        .pcie_256_hip_avmm_0_hip_pipe_txmargin0(),
        .pcie_256_hip_avmm_0_hip_pipe_txmargin1(),
        .pcie_256_hip_avmm_0_hip_pipe_txmargin2(),
        .pcie_256_hip_avmm_0_hip_pipe_txmargin3(),
        .pcie_256_hip_avmm_0_hip_pipe_txmargin4(),
        .pcie_256_hip_avmm_0_hip_pipe_txmargin5(),
        .pcie_256_hip_avmm_0_hip_pipe_txmargin6(),
        .pcie_256_hip_avmm_0_hip_pipe_txmargin7(),
        .pcie_256_hip_avmm_0_hip_pipe_txswing0(),
        .pcie_256_hip_avmm_0_hip_pipe_txswing1(),
        .pcie_256_hip_avmm_0_hip_pipe_txswing2(),
        .pcie_256_hip_avmm_0_hip_pipe_txswing3(),
        .pcie_256_hip_avmm_0_hip_pipe_txswing4(),
        .pcie_256_hip_avmm_0_hip_pipe_txswing5(),
        .pcie_256_hip_avmm_0_hip_pipe_txswing6(),
        .pcie_256_hip_avmm_0_hip_pipe_txswing7(),
        .pcie_256_hip_avmm_0_hip_pipe_phystatus0(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_phystatus1(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_phystatus2(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_phystatus3(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_phystatus4(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_phystatus5(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_phystatus6(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_phystatus7(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdata0(8'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdata1(8'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdata2(8'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdata3(8'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdata4(8'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdata5(8'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdata6(8'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdata7(8'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdatak0(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdatak1(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdatak2(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdatak3(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdatak4(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdatak5(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdatak6(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxdatak7(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxelecidle0(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxelecidle1(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxelecidle2(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxelecidle3(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxelecidle4(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxelecidle5(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxelecidle6(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxelecidle7(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxstatus0(3'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxstatus1(3'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxstatus2(3'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxstatus3(3'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxstatus4(3'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxstatus5(3'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxstatus6(3'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxstatus7(3'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxvalid0(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxvalid1(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxvalid2(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxvalid3(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxvalid4(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxvalid5(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxvalid6(1'b0),
        .pcie_256_hip_avmm_0_hip_pipe_rxvalid7(1'b0),
        .pcie_256_hip_avmm_0_hip_serial_rx_in0(pcie1_rx[0]),
        .pcie_256_hip_avmm_0_hip_serial_rx_in1(pcie1_rx[1]),
        .pcie_256_hip_avmm_0_hip_serial_rx_in2(pcie1_rx[2]),
        .pcie_256_hip_avmm_0_hip_serial_rx_in3(pcie1_rx[3]),
        .pcie_256_hip_avmm_0_hip_serial_rx_in4(pcie1_rx[4]),
        .pcie_256_hip_avmm_0_hip_serial_rx_in5(pcie1_rx[5]),
        .pcie_256_hip_avmm_0_hip_serial_rx_in6(pcie1_rx[6]),
        .pcie_256_hip_avmm_0_hip_serial_rx_in7(pcie1_rx[7]),
        .pcie_256_hip_avmm_0_hip_serial_tx_out0(pcie1_tx[0]),
        .pcie_256_hip_avmm_0_hip_serial_tx_out1(pcie1_tx[1]),
        .pcie_256_hip_avmm_0_hip_serial_tx_out2(pcie1_tx[2]),
        .pcie_256_hip_avmm_0_hip_serial_tx_out3(pcie1_tx[3]),
        .pcie_256_hip_avmm_0_hip_serial_tx_out4(pcie1_tx[4]),
        .pcie_256_hip_avmm_0_hip_serial_tx_out5(pcie1_tx[5]),
        .pcie_256_hip_avmm_0_hip_serial_tx_out6(pcie1_tx[6]),
        .pcie_256_hip_avmm_0_hip_serial_tx_out7(pcie1_tx[7]),
        .pcie_256_hip_avmm_0_reconfig_clk_locked_fixedclk_locked(),
        .pcie_256_hip_avmm_0_npor_npor(hip_npor_n),
        .pcie_256_hip_avmm_0_npor_pin_perst(pcie1_perst_n),
`endif  // CATAPULT_GOBLINDMA
`else
        .dut_npor_npor(hip_npor_n),
        .dut_npor_pin_perst(pcie1_perst_n),
        .hip_ctrl_test_in(PCIE_HIP_TEST_IN),
        .hip_ctrl_simu_mode_pipe(1'b0),
        .hip_pipe_sim_pipe_pclk_in(1'b0),
        .hip_pipe_sim_pipe_rate(), .hip_pipe_sim_ltssmstate(),
        .hip_pipe_eidleinfersel0(), .hip_pipe_powerdown0(),
        .hip_pipe_rxpolarity0(), .hip_pipe_txcompl0(), .hip_pipe_txdata0(),
        .hip_pipe_txdatak0(), .hip_pipe_txdetectrx0(),
        .hip_pipe_txelecidle0(), .hip_pipe_txdeemph0(), .hip_pipe_txmargin0(),
        .hip_pipe_txswing0(), .hip_pipe_phystatus0(1'b0),
        .hip_pipe_rxdata0(8'b0), .hip_pipe_rxdatak0(1'b0),
        .hip_pipe_rxelecidle0(1'b0), .hip_pipe_rxstatus0(3'b0),
        .hip_pipe_rxvalid0(1'b0),
        .hip_serial_rx_in0(pcie1_rx[0]),
`ifndef CATAPULT_PCIE1_X1
        .hip_serial_rx_in1(pcie1_rx[1]),
        .hip_serial_rx_in2(pcie1_rx[2]), .hip_serial_rx_in3(pcie1_rx[3]),
        .hip_serial_rx_in4(pcie1_rx[4]), .hip_serial_rx_in5(pcie1_rx[5]),
        .hip_serial_rx_in6(pcie1_rx[6]), .hip_serial_rx_in7(pcie1_rx[7]),
`endif
        .hip_serial_tx_out0(pcie1_tx[0]),
`ifndef CATAPULT_PCIE1_X1
        .hip_serial_tx_out1(pcie1_tx[1]),
        .hip_serial_tx_out2(pcie1_tx[2]), .hip_serial_tx_out3(pcie1_tx[3]),
        .hip_serial_tx_out4(pcie1_tx[4]), .hip_serial_tx_out5(pcie1_tx[5]),
        .hip_serial_tx_out6(pcie1_tx[6]), .hip_serial_tx_out7(pcie1_tx[7]),
`endif
        .pcie_sv_hip_avmm_0_reconfig_clk_locked_fixedclk_locked(),
        .bar0_status_export(bar0_status),
        .inventory_word_1_export(inventory_words[63:32]),
        .inventory_word_2_export(inventory_words[95:64]),
        .inventory_word_3_export(inventory_words[127:96]),
        .inventory_word_4_export(inventory_words[159:128]),
        .inventory_word_5_export(inventory_words[191:160]),
        .inventory_word_6_export(inventory_words[223:192]),
        .inventory_word_7_export(inventory_words[255:224]),
        .idt_ctrl_clk_clk(idt_ctrl_clk_clk),
`endif
`ifdef CATAPULT_PLATFORM_CONTROL
        // The standalone platform has no DDR block. The composite diagnostic
        // Composite exposes synchronized DDR qualification and page counts.
        .platform_health_capability_present(
            (HYBRID_DIAGNOSTICS ? 9'b000100011 : 9'b000100001) | temperature_present_mask),
        .platform_health_capability_valid(
            (HYBRID_DIAGNOSTICS ? 9'b000100011 : 9'b000100001) | temperature_valid_mask),
        .platform_health_capability_ready(
            {3'b000, 1'b1, 3'b000, platform_ddr_memory_ready,
             platform_pcie1_ready_ctrl} | temperature_valid_mask),
        .platform_health_capability_degraded(platform_capability_degraded),
        .platform_health_clocks_ready(1'b1),
        .platform_health_ddr_init_done(platform_ddr_init_done),
        .platform_health_ddr_cal_success(platform_ddr_cal_success),
        .platform_health_ddr_cal_fail(platform_ddr_cal_fail),
        .platform_health_startup_test_done(platform_ddr_test_done),
        .platform_health_startup_test_fatal(platform_ddr_test_fatal),
        .platform_health_page_map_ready(platform_ddr_map_ready),
        .platform_health_usable_page_count(platform_ddr_usable_pages),
        .platform_health_bad_page_count(platform_ddr_bad_pages),
        .platform_health_ddr_manager_fatal(platform_ddr_manager_fatal),
        .platform_health_platform_fatal(1'b0),
        .platform_health_capability_warning(1'b0),
        .platform_health_thermal_inhibit(1'b0),
`ifdef CATAPULT_RUNTIME_EVENT_PORTS
        .platform_health_external_event_valid(platform_external_event_valid),
        .platform_health_external_event_ready(platform_external_event_ready),
        .platform_health_external_event_record(platform_external_event_record),
`endif
`ifdef CATAPULT_HYBRID_PORTS
        .platform_health_map_probe_valid(platform_map_probe_valid),
        .platform_health_map_probe_ready(platform_map_probe_ready),
        .platform_health_map_probe_page(platform_map_probe_page),
        .platform_health_map_probe_response_valid(platform_map_probe_response_valid),
        .platform_health_map_probe_bad(platform_map_probe_bad),
`endif
        .platform_health_control_plane_ready(),
        .platform_health_application_ready(),
        .platform_health_memory_access_enable(platform_ddr_memory_ready),
        .platform_health_degraded(), .platform_health_event_pending(platform_event_pending),
`ifdef CATAPULT_GEN3_DMA
        .platform_ddr_dma_window_ddr_window_busy(ctrl_window_busy),
        .platform_ddr_dma_window_ddr_window_page(ctrl_window_page),
        .platform_ddr_dma_window_ddr_window_valid(ctrl_window_valid),
`endif
`ifndef CATAPULT_DDR_DMA_TARGET
        // The ordinary platform build has no DMA target connected. Keep its
        // selector control deterministic; the optional Qsys probe connects
        // this conduit directly to its target instead of exporting it.
        .platform_ddr_dma_window_ddr_window_busy(1'b0),
        .platform_ddr_dma_window_ddr_window_page(),
        .platform_ddr_dma_window_ddr_window_valid(),
`endif
        .platform_allocation_allocation_request_valid(allocation_request_valid_pcie),
        .platform_allocation_allocation_request_ready(allocation_request_ready_pcie),
        .platform_allocation_allocation_request_id(allocation_request_id_pcie),
        .platform_allocation_allocation_result_valid(allocation_result_valid_pcie),
        .platform_allocation_allocation_result_ready(allocation_result_ready_pcie),
        .platform_allocation_allocation_result_id(allocation_result_id_pcie),
        .platform_allocation_allocation_result_status(allocation_result_status_pcie),
        .platform_allocation_allocation_result_page(allocation_result_page_pcie),
        .platform_allocation_allocation_result_page_valid(allocation_result_page_valid_pcie),
        .platform_dma_status_ddr_dma_error_valid(ddr_dma_error_valid_pcie),
        .platform_dma_status_ddr_dma_error_code(ddr_dma_error_code_pcie),
        .platform_dma_status_ddr_dma_clear_error(ddr_dma_clear_error_pcie),
`ifdef CATAPULT_QSFP_NATIVE
        .native_clock_clk(board_clk125),
        .native_reset_reset_n(native_release[3]),
        .native_pins_host_present(pcie1_perst_n),
        .native_pins_refclk(diag_native_refclk),
        .native_pins_serial_rx(diag_native_rx),
        .native_pins_serial_tx(diag_native_tx),
`endif
`ifdef CATAPULT_CONTROL_CLOCK_SPLIT
        .control_clock_clk(ctrl_clk),
        .control_reset_reset_n(ctrl_reset_n),
`endif
`ifdef CATAPULT_TEMPERATURE
        .temperature_clock_clk(board_clk125),
        .temperature_reset_reset_n(temperature_release[3]),
        .temperature_health_sample_valid(temperature_sample_valid),
`endif
        .platform_qsfp_diagnostics_qsfp_reset_n(qsfp_reset_n_pcie),
        .platform_qsfp_diagnostics_qsfp_start(qsfp_start_pcie),
        .platform_qsfp_diagnostics_qsfp_busy(qsfp_busy_pcie),
        .platform_qsfp_diagnostics_qsfp_valid(qsfp_valid_pcie),
        .platform_qsfp_diagnostics_qsfp_timed_out(qsfp_timeout_pcie),
        .platform_qsfp_diagnostics_qsfp_snapshot(qsfp_snapshot_pcie),
`ifdef CATAPULT_DDR_DMA_TARGET
`ifndef CATAPULT_GEN3_DMA
        .ddr_dma_client_request_valid(dma_pcie_request_valid),
        .ddr_dma_client_request_write(dma_pcie_request_write),
        .ddr_dma_client_request_address(dma_pcie_request_address),
        .ddr_dma_client_request_writedata(dma_pcie_request_writedata),
        .ddr_dma_client_request_byteenable(dma_pcie_request_byteenable),
        .ddr_dma_client_request_ready(dma_pcie_request_ready),
        .ddr_dma_client_response_valid(dma_pcie_response_valid),
        .ddr_dma_client_response_readdata(dma_pcie_response_readdata),
        .ddr_dma_client_response_error(dma_pcie_response_error),
        .ddr_dma_client_response_ready(dma_pcie_response_ready),
        .ddr_dma_client_clear_error(ddr_dma_clear_error_pcie),
        .ddr_dma_client_operation_error_valid(ddr_dma_error_valid_pcie),
        .ddr_dma_client_operation_error_code(ddr_dma_error_code_pcie),
`endif
`endif
`endif
        .hip_status_ltssmstate(hip_ltssmstate),
        .hip_status_lane_act(hip_lane_act), .hip_status_dlup(hip_dlup),
        .reconfig_xcvr_clk_clk(board_clk125),
        .reconfig_xcvr_reset_reset_n(1'b1), .refclk_clk(pcie1_refclk)
    );
`ifdef CATAPULT_GOBLINDMA
    // ---------------- video DMA (docs/GOBLINDMA_PLATFORM.md) ----------------
    // goblindma owns both BARs. Its three domains: the HIP core clock (250 MHz
    // edge), the EMIF AFI clock (200 MHz engine, so the DDR line port needs
    // no crossing) and the board control clock (125 MHz registers and BAR0
    // master, the same clock as platform_control). All three reset from the
    // PCIe side only: MMIO must answer whether or not DDR is ready, and the
    // fast path refuses lines until the memory service is qualified.
    // hip_rst_reset_status: Intel's example application also holds its logic
    // in reset while the HIP reports reset_status.
    wire goblindma_async_n = hip_npor_n && !hip_rst_reset_status;
    wire goblindma_rst250_n, goblindma_rst200_n, goblindma_rst125_n;
    pcie_reset_release_sync goblindma_reset250 (.clk(idt_ctrl_clk_clk),
        .async_reset_n(goblindma_async_n), .reset_n(goblindma_rst250_n));
    pcie_reset_release_sync goblindma_reset200 (.clk(diag_allocation_afi_clk),
        .async_reset_n(goblindma_async_n), .reset_n(goblindma_rst200_n));
    pcie_reset_release_sync goblindma_reset125 (.clk(ctrl_clk),
        .async_reset_n(goblindma_async_n), .reset_n(goblindma_rst125_n));
    // Intel example application: pld_core_ready follows serdes_pll_locked.
    assign hip_rst_pld_core_ready = hip_rst_serdes_pll_locked;

    wire         vln_valid, vln_ready, vln_write, vln_rvalid, vln_rready, vln_wdone, vln_werr;
    wire vln_role, vln_role_refused;
    wire         vln_flush;
    wire [25:0]  vln_addr;
    wire [511:0] vln_wdata, vln_rdata;
    wire [63:0]  vln_be;
    wire [3:0]   vln_rerr;
    wire [15:0] goblindma_lease_lookups, goblindma_lease_refusals;
    reg  [31:0] goblindma_fastpath_stall;
    goblindma_top goblindma (
        .ln_role(vln_role), .ln_role_refused(vln_role_refused),
        .clk250(idt_ctrl_clk_clk), .rst250_n(goblindma_rst250_n),
        .clk200(diag_allocation_afi_clk), .rst200_n(goblindma_rst200_n),
        .clk125(ctrl_clk), .rst125_n(goblindma_rst125_n),
        .rx_st_data(hip_rx_st_data), .rx_st_sop(hip_rx_st_sop), .rx_st_eop(hip_rx_st_eop),
        .rx_st_valid(hip_rx_st_valid), .rx_st_err(hip_rx_st_err), .rx_st_empty(hip_rx_st_empty),
        .rx_st_bar(hip_rx_st_bar), .rx_st_ready(hip_rx_st_ready), .rx_st_mask(hip_rx_st_mask),
        .tx_st_data(hip_tx_st_data), .tx_st_sop(hip_tx_st_sop), .tx_st_eop(hip_tx_st_eop),
        .tx_st_valid(hip_tx_st_valid), .tx_st_err(hip_tx_st_err), .tx_st_empty(hip_tx_st_empty),
        .tx_st_ready(hip_tx_st_ready),
        .tl_cfg_add(hip_tl_cfg_add), .tl_cfg_ctl(hip_tl_cfg_ctl),
        .tx_cred_datafcp(hip_tx_cred_datafcp), .tx_cred_datafcnp(hip_tx_cred_datafcnp),
        .tx_cred_datafccp(hip_tx_cred_datafccp), .tx_cred_hdrfcp(hip_tx_cred_hdrfcp),
        .tx_cred_hdrfcnp(hip_tx_cred_hdrfcnp), .tx_cred_hdrfccp(hip_tx_cred_hdrfccp),
        .tx_cred_fchipcons(hip_tx_cred_fchipcons), .tx_cred_fcinfinite(hip_tx_cred_fcinfinite),
        .ko_cpl_spc_header(hip_ko_cpl_spc_header), .ko_cpl_spc_data(hip_ko_cpl_spc_data),
        // track_rxfc_cplbuf_ovf_hwtcl is off in this HIP: no overflow output.
        .rxfc_cplbuf_ovf(1'b0),
        .cpl_pending(hip_cpl_pending),
        .app_msi_req(hip_app_msi_req), .app_msi_ack(hip_app_msi_ack), .app_msi_num(hip_app_msi_num),
        // same clock: platform_control is on ctrl_clk (board 125 MHz) in GoblinDMA builds
        .platform_event(platform_event_pending),
        .ln_valid(vln_valid), .ln_ready(vln_ready), .ln_write(vln_write), .ln_addr(vln_addr),
        .ln_wdata(vln_wdata), .ln_be(vln_be), .ln_rvalid(vln_rvalid), .ln_rready(vln_rready),
        .role_valid(1'b0), .role_write(1'b0), .role_addr(26'd0), .role_wdata(512'd0),
        .role_be(64'd0), .role_rready(1'b1), .role_flush(1'b0),
        .role_ready(), .role_rvalid(), .role_rdata(), .role_rerr(), .role_wdone(), .role_werr(),
        .role_draining(), .role_stall(), .role_lookups(), .role_refusals(),
        .ln_rdata(vln_rdata), .ln_rerr(vln_rerr), .ln_wdone(vln_wdone), .ln_werr(vln_werr),
        .ln_flush(vln_flush),
        // Phase C sequencer input: no card-side producer in this image yet;
        // the BAR2 test producer (POLICY[20]) drives it from inside the core.
        .seq_valid(2'b00), .seq_ready(), .seq_desc(320'd0), .seq_id(212'd0), .seq_grant(4'd0),
        .sink_valid(), .sink_ready(2'b11), .sink_rec(),
        .ext_stats({goblindma_fastpath_stall, goblindma_lease_refusals, goblindma_lease_lookups}),
        .ecc_stats(diag_ddr_ecc_snapshot),
        .avm_address(goblindma_bar0_address), .avm_read(goblindma_bar0_read), .avm_write(goblindma_bar0_write),
        .avm_writedata(goblindma_bar0_writedata), .avm_byteenable(goblindma_bar0_byteenable),
        .avm_readdata(goblindma_bar0_readdata), .avm_readdatavalid(goblindma_bar0_readdatavalid),
        .avm_waitrequest(goblindma_bar0_waitrequest)
    );
    // DDR: lease per page from the memory service, then the line fast path
    // (catapult_diag_top), all on afi_clk. Reset with the fast path.
    goblindma_ddr_lease goblindma_ddr (
        .ln_role(vln_role), .role_refused(vln_role_refused),
        .clk(diag_allocation_afi_clk), .reset_n(diag_allocation_afi_reset_n),
        .flush(vln_flush),
        .ln_valid(vln_valid), .ln_ready(vln_ready), .ln_write(vln_write), .ln_addr(vln_addr),
        .ln_wdata(vln_wdata), .ln_be(vln_be), .ln_rvalid(vln_rvalid), .ln_rready(vln_rready),
        .ln_rdata(vln_rdata), .ln_rerr(vln_rerr), .ln_wdone(vln_wdone), .ln_werr(vln_werr),
        .req_valid(diag_dma_request_valid), .req_ready(diag_dma_request_ready),
        .req_write(diag_dma_request_write), .req_lease_ok(diag_dma_request_lease_ok),
        .req_generation_gray(diag_dma_request_generation_gray),
        .req_page(diag_dma_request_page), .req_line(diag_dma_request_line),
        .req_writedata(diag_dma_request_writedata), .req_byteenable(diag_dma_request_byteenable),
        .resp_valid(diag_dma_response_valid), .resp_ready(diag_dma_response_ready),
        .resp_readdata(diag_dma_response_readdata), .resp_error(diag_dma_response_error),
        .write_complete(diag_dma_write_complete), .write_error(diag_dma_write_error),
        .adm_valid(diag_admission_valid), .adm_ready(diag_admission_ready),
        .adm_page(diag_admission_page), .adm_id(diag_admission_id),
        .adm_resp_valid(diag_admission_response_valid),
        .adm_resp_id(diag_admission_response_id), .adm_resp_ok(diag_admission_response_ok),
        .adm_resp_generation_gray(diag_admission_response_generation_gray),
        .generation_gray(diag_admission_generation_gray),
        .lookups(goblindma_lease_lookups), .refusals(goblindma_lease_refusals), .draining()
    );
    // DDR stall statistics (BAR2 FASTPATH_STALL): cycles the lease adapter
    // offers a line to the fast path and it is not taken. Same clock as the
    // engine (AFI), free running.
    always @(posedge diag_allocation_afi_clk or negedge diag_allocation_afi_reset_n)
        if (!diag_allocation_afi_reset_n) goblindma_fastpath_stall <= 32'd0;
        else goblindma_fastpath_stall <= goblindma_fastpath_stall
                                         + {31'd0, diag_dma_request_valid && !diag_dma_request_ready};
`else
`ifdef CATAPULT_DDR_DMA_TARGET
`ifdef CATAPULT_GEN3_DMA
    // Pipelined line crossing: many lines in flight each way, each request
    // tagged with the aperture lease generation that the AFI side rechecks
    // per line.
    ddr_line_cdc dma_clock_crossing (
        .reset_n(app_reset_n && diag_allocation_afi_reset_n),
        .src_clk(idt_ctrl_clk_clk),
        .src_request_valid(dma_pcie_request_valid),
        .src_request_ready(dma_pcie_request_ready),
        .src_request_write(dma_pcie_request_write),
        .src_request_address(dma_pcie_request_address),
        .src_request_writedata(dma_pcie_request_writedata),
        .src_request_byteenable(dma_pcie_request_byteenable),
        .src_lease_ok(dma_aperture_lease_valid),
        .src_lease_generation_gray(dma_aperture_generation_gray),
        .src_response_valid(dma_pcie_response_valid),
        .src_response_ready(dma_pcie_response_ready),
        .src_response_readdata(dma_pcie_response_readdata),
        .src_response_error(dma_pcie_response_error),
        .src_write_complete_count(dma_write_complete_count),
        .src_write_error_count(dma_write_error_count),
        .src_write_error_code(dma_write_error_code),
        .dst_clk(diag_allocation_afi_clk),
        .dst_request_valid(diag_dma_request_valid),
        .dst_request_ready(diag_dma_request_ready),
        .dst_request_write(diag_dma_request_write),
        .dst_request_lease_ok(diag_dma_request_lease_ok),
        .dst_request_generation_gray(diag_dma_request_generation_gray),
        .dst_request_page(diag_dma_request_page),
        .dst_request_line(diag_dma_request_line),
        .dst_request_writedata(diag_dma_request_writedata),
        .dst_request_byteenable(diag_dma_request_byteenable),
        .dst_response_valid(diag_dma_response_valid),
        .dst_response_ready(diag_dma_response_ready),
        .dst_response_readdata(diag_dma_response_readdata),
        .dst_response_error(diag_dma_response_error),
        .dst_write_complete(diag_dma_write_complete),
        .dst_write_error(diag_dma_write_error),
        .dst_write_error_code(diag_dma_write_error_code)
    );
`else
    ddr_dma_client_cdc #(.DATA_WIDTH(`CATAPULT_DMA_DATA_WIDTH)) dma_clock_crossing (
        .source_clk(idt_ctrl_clk_clk), .source_reset_n(app_reset_n),
        .source_request_valid(dma_pcie_request_valid),
        .source_request_ready(dma_pcie_request_ready),
        .source_request_write(dma_pcie_request_write),
        .source_request_address(dma_pcie_request_address),
        .source_request_writedata(dma_pcie_request_writedata),
        .source_request_byteenable(dma_pcie_request_byteenable),
        .source_response_valid(dma_pcie_response_valid),
        .source_response_ready(dma_pcie_response_ready),
        .source_response_readdata(dma_pcie_response_readdata),
        .source_response_error(dma_pcie_response_error),
        .destination_clk(diag_allocation_afi_clk),
        .destination_reset_n(diag_allocation_afi_reset_n),
        .destination_request_valid(diag_dma_request_valid),
        .destination_request_ready(diag_dma_request_ready),
        .destination_request_write(diag_dma_request_write),
        .destination_request_address(diag_dma_request_address),
        .destination_request_writedata(diag_dma_request_writedata),
        .destination_request_byteenable(diag_dma_request_byteenable),
        .destination_response_valid(diag_dma_response_valid),
        .destination_response_ready(diag_dma_response_ready),
        .destination_response_readdata(diag_dma_response_readdata),
        .destination_response_error(diag_dma_response_error)
    );
`endif
`ifdef CATAPULT_GEN3_DMA
    ddr_page_admission_lookup #(.PAGE_WIDTH(20), .ID_WIDTH(16), .GEN_WIDTH(32)) dma_page_admission (
        .pcie_clk(idt_ctrl_clk_clk), .pcie_reset_n(app_reset_n),
        .selected_page(dma_lookup_selected_page),
        .selected_valid(dma_lookup_selected_valid),
        .page_owned_ok(dma_page_owned_ok),
        .result_current(dma_lookup_result_current),
        .current_generation_gray(dma_lookup_generation_gray),
        .lease_page(dma_lease_page),
        .lease_generation_gray(dma_lease_generation_gray),
        .afi_clk(diag_allocation_afi_clk), .afi_reset_n(diag_allocation_afi_reset_n),
        .afi_generation_gray(diag_admission_generation_gray),
        .query_valid(diag_admission_valid), .query_ready(diag_admission_ready),
        .query_page(diag_admission_page), .query_id(diag_admission_id),
        .response_valid(diag_admission_response_valid),
        .response_page(diag_admission_response_page),
        .response_id(diag_admission_response_id),
        .response_ok(diag_admission_response_ok),
        .response_generation_gray(diag_admission_response_generation_gray)
    );
`endif
`endif
`endif  // CATAPULT_GOBLINDMA
`ifdef CATAPULT_ALLOCATION_API
    ddr_allocation_result_cdc allocation_mailbox (
        .source_clk(ctrl_clk), .source_reset_n(ctrl_reset_n),
        .source_request_valid(allocation_request_valid_pcie),
        .source_request_ready(allocation_request_ready_pcie),
        .source_request_id(allocation_request_id_pcie),
        .source_result_valid(allocation_result_valid_pcie),
        .source_result_ready(allocation_result_ready_pcie),
        .source_result_id(allocation_result_id_pcie),
        .source_result_status(allocation_result_status_pcie),
        .source_result_page(allocation_result_page_pcie),
        .source_result_page_valid(allocation_result_page_valid_pcie),
        .destination_clk(diag_allocation_afi_clk),
        .destination_reset_n(diag_allocation_afi_reset_n),
        .ledger_request_valid(diag_allocation_request_valid),
        .ledger_request_ready(diag_allocation_request_ready),
        .ledger_request_id(diag_allocation_request_id),
        .ledger_result_valid(diag_allocation_result_valid),
        .ledger_result_ready(diag_allocation_result_ready),
        .ledger_result_id(diag_allocation_result_id),
        .ledger_result_status(diag_allocation_result_status),
        .ledger_result_page(diag_allocation_result_page),
        .ledger_result_page_valid(diag_allocation_result_page_valid)
    );
`else
`ifdef CATAPULT_PLATFORM_CONTROL
    assign allocation_request_ready_pcie = 1'b0;
    assign allocation_result_valid_pcie = 1'b0;
    assign allocation_result_id_pcie = 32'd0;
    assign allocation_result_status_pcie = 2'd0;
    assign allocation_result_page_pcie = 20'd0;
    assign allocation_result_page_valid_pcie = 1'b0;
`endif
`endif
`ifdef CATAPULT_PCIE_LINK_PROBE
    // Static, human-readable link-training probe for cases where PCIe is down
    // and BAR status cannot be read: LED[4:0]=LTSSM sampled after 200 ms,
    // LED5=PERST#, LED6=local HIP reset released, LED7=sample captured.
    assign {led4, led3, led2, led1, led0} = link_probe_ltssm;
    assign led5 = pcie1_perst_n;
    assign led6 = hip_npor_n;
    assign led7 = link_probe_captured;
`else
    assign led0 = hip_dlup;
`endif
endmodule

`default_nettype wire
