`default_nettype none

// Composite PCIe1 + full-capacity DDR startup qualification and a bounded
// allocated-page application-path test. Optional QSFP diagnostics hold all
// PHY resets asserted and never expose a transmitter-enable command. The build target never programs hardware.
// Gen3 DMA moves one 64-byte DDR line per clock-crossing transaction.
`ifndef CATAPULT_DMA_DATA_WIDTH
`ifdef CATAPULT_GEN3_DMA
`define CATAPULT_DMA_DATA_WIDTH 512
`else
`define CATAPULT_DMA_DATA_WIDTH 64
`endif
`endif
module catapult_diag_top (
    input  wire        board_clk125,
    input  wire [7:0]  pcie1_rx,
    output wire [7:0]  pcie1_tx,
    input  wire        pcie1_refclk,
    input  wire        pcie1_perst_n,
    input  wire        i2c_idt_scl,
    input  wire        i2c_idt_sda,
    input  wire        i2c_mon_scl,
    input  wire        i2c_mon_sda,
    input  wire        oct_rzqin,
    output wire [15:0] memory_mem_a,
    output wire [2:0]  memory_mem_ba,
    output wire [0:0]  memory_mem_ck,
    output wire [0:0]  memory_mem_ck_n,
    output wire [0:0]  memory_mem_cke,
    output wire [0:0]  memory_mem_cs_n,
    output wire [8:0]  memory_mem_dm,
    output wire [0:0]  memory_mem_ras_n,
    output wire [0:0]  memory_mem_cas_n,
    output wire [0:0]  memory_mem_we_n,
    output wire        memory_mem_reset_n,
    inout  wire [71:0] memory_mem_dq,
    inout  wire [8:0]  memory_mem_dqs,
    inout  wire [8:0]  memory_mem_dqs_n,
    output wire [0:0]  memory_mem_odt,
`ifdef CATAPULT_QSFP_PINS
    input wire qsfp_refclk,
    input wire [3:0] qsfp0_rx,
    output wire [3:0] qsfp0_tx,
    input wire [3:0] qsfp1_rx,
    output wire [3:0] qsfp1_tx,
`endif
    output wire        led0
);
    wire init_done;
    wire cal_success;
    wire cal_fail;
    wire afi_clk;
    wire afi_reset_n;
    // Signals between the startup March engine / application service and the
    // generated EMIF are selected only after the destructive startup test.
    wire [25:0] avl_address;
    wire [6:0] avl_burstcount;
    wire avl_beginbursttransfer;
    wire avl_read;
    wire avl_write;
    wire [511:0] avl_writedata;
    wire [63:0] avl_byteenable;
    wire avl_waitrequest_n;
    wire [511:0] avl_readdata;
    wire avl_readdatavalid;
    wire [3:0] avl_rdata_error;
    wire [25:0] startup_avl_address;
    wire [6:0] startup_avl_burstcount;
    wire startup_avl_beginbursttransfer;
    wire startup_avl_read;
    wire startup_avl_write;
    wire [511:0] startup_avl_writedata;
    wire [63:0] startup_avl_byteenable;
    wire [25:0] application_avl_address;
    wire [6:0] application_avl_burstcount;
    wire application_avl_beginbursttransfer;
    wire application_avl_read;
    wire application_avl_write;
    wire [511:0] application_avl_writedata;
    wire [63:0] application_avl_byteenable;
    wire ecc_interrupt;
    wire qualification_done;
    wire qualification_fatal;
    wire qualification_degraded;
    wire qualified_page_map_ready;
    wire application_service_startup_qualified;
    wire startup_page_map_ready;
    wire replay_retire_valid;
    wire replay_retire_ready;
    wire [19:0] replay_retire_page;
    wire replay_retire_done_valid;
    wire [19:0] replay_retire_done_page;
    wire service_retire_valid;
    wire service_retire_ready;
    wire [19:0] service_retire_page;
    wire service_retire_done_valid;
    wire [19:0] service_retire_done_page;
    wire runtime_retire_valid;
    wire runtime_retire_ready;
    wire [19:0] runtime_retire_page;
    wire runtime_retired_valid;
    wire runtime_retired_ready;
    wire [19:0] runtime_retired_page;
    wire runtime_fault_valid;
    wire runtime_fault_ready;
    wire [19:0] runtime_fault_page;
    wire runtime_fault_busy;
    wire runtime_fault_manager_failed;
    reg runtime_fault_seen = 1'b0;
    wire page_replay_done;
    wire page_replay_error;
    wire runtime_map_ready;
    wire [20:0] runtime_bad_page_count;
    wire [20:0] runtime_usable_page_count;
    wire [20:0] runtime_allocated_page_limit;
    wire map_probe_valid;
    wire map_probe_ready;
    wire [19:0] map_probe_page;
    wire map_probe_response_valid;
    wire map_probe_bad;
    wire runtime_retirement_notice_valid;
    wire [19:0] runtime_retirement_notice_page;
    wire runtime_allocator_exhausted;
    wire [1:0] client_allocate_valid;
    wire [1:0] client_allocate_ready;
    wire [1:0] client_allocation_valid;
    wire [1:0] client_allocation_ready;
    wire client_allocation_success;
    wire [19:0] client_allocation_page;
    wire path_allocate_valid;
    wire path_allocate_ready;
    wire path_allocation_valid;
    wire path_allocation_ready;
    wire path_allocation_success;
    wire [19:0] path_allocation_page;
    wire ledger_request_valid;
    wire ledger_request_ready;
    wire [31:0] ledger_request_id;
    wire ledger_allocate_valid;
    wire ledger_allocate_ready;
    wire ledger_allocation_ready;
    wire ledger_result_valid;
    wire ledger_result_ready;
    wire [31:0] ledger_result_id;
    wire [1:0] ledger_result_status;
    wire [19:0] ledger_result_page;
    wire ledger_result_page_valid;
    wire ledger_busy;
    wire path_allocation_guard_test_passed;
    wire path_request_valid;
    wire path_request_ready;
    wire path_request_write;
    wire [19:0] path_request_page;
    wire [5:0] path_request_word;
    wire [511:0] path_request_writedata;
    wire [63:0] path_request_byteenable;
    wire path_response_valid;
    wire path_response_ready;
    wire [511:0] path_response_readdata;
    wire [3:0] path_response_error;
    wire path_test_done;
    wire path_test_failed;
    wire [19:0] path_test_page;
    wire [6:0] path_test_completed_words;
    wire [1:0] client_request_valid;
    wire [1:0] client_request_ready;
    wire [1:0] client_request_write;
    wire [39:0] client_request_page;
    wire [11:0] client_request_word_in_page;
    wire [1023:0] client_request_writedata;
    wire [127:0] client_request_byteenable;
    wire [1:0] client_response_valid;
    wire [1:0] client_response_ready;
    wire [1023:0] client_response_readdata;
    wire [7:0] client_response_error;
`ifdef CATAPULT_DDR_DMA_TARGET
`ifdef CATAPULT_GEN3_DMA
    // DDR line fabric (AFI side of ddr_line_cdc).
    wire line_request_valid, line_request_ready, line_request_write, line_request_lease_ok;
    wire [31:0] line_request_generation_gray;
    wire [19:0] line_request_page;
    wire [5:0] line_request_line;
    wire [511:0] line_request_writedata;
    wire [63:0] line_request_byteenable;
    wire line_response_valid, line_response_ready;
    wire [511:0] line_response_readdata;
    wire [3:0] line_response_error;
    wire line_write_complete, line_write_error;
    wire [3:0] line_write_error_code;
    wire service_fault_valid, service_fault_ready;
    wire [19:0] service_fault_page;
    wire line_fast_fault_pending, line_drained;
`else
    wire dma_source_request_valid;
    wire dma_source_request_ready;
    wire dma_source_request_write;
    wire [31:0] dma_source_request_address;
    wire [`CATAPULT_DMA_DATA_WIDTH-1:0] dma_source_request_writedata;
    wire [`CATAPULT_DMA_DATA_WIDTH/8-1:0] dma_source_request_byteenable;
    wire dma_source_response_valid;
    wire dma_source_response_ready;
    wire [`CATAPULT_DMA_DATA_WIDTH-1:0] dma_source_response_readdata;
    wire [3:0] dma_source_response_error;
`endif
`ifdef CATAPULT_GEN3_DMA
    wire admission_valid, admission_ready, admission_response_valid, admission_response_ok;
    wire [19:0] admission_page, admission_response_page;
    wire [15:0] admission_id, admission_response_id;
    wire [31:0] admission_response_generation_gray, admission_generation_gray;
`else
    wire dma_lookup_valid;
    wire [19:0] dma_lookup_logical_page;
    reg dma_lookup_pending = 1'b0;
    reg [19:0] dma_lookup_physical_page = 20'd0;
    wire dma_memory_request_valid;
    wire dma_memory_request_ready;
    wire dma_memory_request_write;
    wire [19:0] dma_memory_request_page;
    wire [5:0] dma_memory_request_word;
    wire [511:0] dma_memory_request_writedata;
    wire [63:0] dma_memory_request_byteenable;
    wire dma_memory_response_valid;
    wire dma_memory_response_ready;
    wire [511:0] dma_memory_response_readdata;
    wire [3:0] dma_memory_response_error;
`endif
`endif
    wire application_service_read;
    wire application_service_write;
    wire [25:0] application_service_address;
    wire [511:0] application_service_writedata;
    wire [63:0] application_service_byteenable;
    wire application_service_waitrequest;
    wire application_service_readdatavalid;
    wire [511:0] application_service_readdata;
    wire [3:0] application_service_rdata_error;
    // EMIF-side user port (after the line fast path when present).
    wire emif_user_read;
    wire emif_user_write;
    wire [25:0] emif_user_address;
    wire [511:0] emif_user_writedata;
    wire [63:0] emif_user_byteenable;
    wire emif_user_waitrequest;
    wire emif_user_readdatavalid;
    wire [511:0] emif_user_readdata;
    wire [3:0] emif_user_rdata_error;
    wire retirement_barrier_active;
    wire [20:0] usable_page_count;
    wire [20:0] bad_page_count;
    wire platform_ddr_fatal;
    wire [3:0] platform_ddr_failure_code;
    wire [3:0] result_code;
    wire [3:0] fatal_code;
    wire [31:0] mismatch_count;
    wire [31:0] ecc_status_count;
    wire [31:0] ecc_interrupt_count;
    wire [25:0] last_mismatch_address;
    wire [31:0] ddr_status;
    wire [47:0] ddr_health_status;
    wire [79:0] ddr_status_bundle;

    // The startup self-test owns allocator client 0. The PCIe BAR allocation
    // API drives client 1 through its reset-retained AFI ledger.
    assign client_allocate_valid = {ledger_allocate_valid, path_allocate_valid};
    assign client_allocation_ready = {ledger_allocation_ready, path_allocation_ready};
    assign path_allocate_ready = client_allocate_ready[0];
    assign path_allocation_valid = client_allocation_valid[0];
    assign path_allocation_success = client_allocation_success;
    assign path_allocation_page = client_allocation_page;

    // The startup test retires physical faults straight into the application
    // service's allocator map (ddr_startup_qualifier EXTERNAL_MAP); its own copy
    // of the bitmap and the replay walk (ddr_startup_bad_page_replay) are gone,
    // saving 64 M20Ks. Startup ends when the March test is done and its last
    // retirement has completed. Then the bounded client/EMIF path test runs
    // before memory readiness is exposed to the host.
    assign application_service_startup_qualified = startup_page_map_ready &&
        runtime_map_ready && page_replay_done && !page_replay_error;
    // Registered once here: this status combines the qualifier's flags
    // (bist_done, retirement_pending, fatal_code) with the path tests and
    // fans out to every DDR client and GoblinDMA's issue logic. Unregistered
    // it cost 8 levels into goblindma_channel a_seq (fit G6GRcN, +0.104 ns
    // AFI). It changes only at qualification end or on a fatal fault, so a
    // one-cycle delay is harmless.
    wire qualified_page_map_ready_d = startup_page_map_ready &&
        application_service_startup_qualified && path_test_done &&
        !path_test_failed && path_allocation_guard_test_passed;
    reg qualified_page_map_ready_q;
    always @(posedge afi_clk or negedge afi_reset_n)
        if (!afi_reset_n) qualified_page_map_ready_q <= 1'b0;
        else qualified_page_map_ready_q <= qualified_page_map_ready_d;
    assign qualified_page_map_ready = qualified_page_map_ready_q;
    assign bad_page_count = qualified_page_map_ready ?
        runtime_bad_page_count : 21'd0;
    assign usable_page_count = qualified_page_map_ready ?
        runtime_usable_page_count : 21'd0;
    assign platform_ddr_fatal = qualification_fatal || page_replay_error ||
                                path_test_failed || runtime_fault_manager_failed;
    assign platform_ddr_failure_code = qualification_fatal ? fatal_code :
        (path_test_failed ? 4'd2 : (page_replay_error ? 4'd6 :
         (runtime_fault_manager_failed ? 4'd7 : result_code)));

    // Startup qualification is the only retirement source until it completes. Runtime
    // DBEs then use the same guarded allocator and retirement completion path.
    assign service_retire_valid = page_replay_done ? runtime_retire_valid :
                                  replay_retire_valid;
    assign service_retire_page = page_replay_done ? runtime_retire_page :
                                 replay_retire_page;
    assign replay_retire_ready = !page_replay_done && service_retire_ready;
    assign runtime_retire_ready = page_replay_done && service_retire_ready;
    assign replay_retire_done_valid = service_retire_done_valid &&
                                      !page_replay_done;
    assign replay_retire_done_page = service_retire_done_page;

    always @(posedge afi_clk or negedge afi_reset_n) begin
        if (!afi_reset_n)
            runtime_fault_seen <= 1'b0;
        else if (runtime_retired_valid)
            runtime_fault_seen <= 1'b1;
    end

    assign avl_beginbursttransfer = qualification_done ?
        application_avl_beginbursttransfer : startup_avl_beginbursttransfer;
    assign avl_address = qualification_done ? application_avl_address :
        startup_avl_address;
    assign avl_burstcount = qualification_done ? application_avl_burstcount :
        startup_avl_burstcount;
    assign avl_read = qualification_done ? application_avl_read : startup_avl_read;
    assign avl_write = qualification_done ? application_avl_write : startup_avl_write;
    assign avl_writedata = qualification_done ? application_avl_writedata :
        startup_avl_writedata;
    assign avl_byteenable = qualification_done ? application_avl_byteenable :
        startup_avl_byteenable;

    // Retain the compact inventory snapshot and carry post-qualification page
    // counts separately across the PCIe clock-domain synchronizer.
    assign ddr_status = {
        (qualification_done | platform_ddr_fatal),
        (ecc_interrupt_count != 32'd0), runtime_fault_manager_failed, 3'b0,
        last_mismatch_address[16:0],
        platform_ddr_failure_code,
        (qualification_degraded | page_replay_error | path_test_failed |
         runtime_fault_seen | runtime_fault_manager_failed), qualification_done,
        cal_fail, cal_success,
        init_done
    };
    assign ddr_health_status = {
        bad_page_count, usable_page_count, qualified_page_map_ready,
        platform_ddr_fatal, qualification_done, cal_fail, cal_success,
        init_done
    };
    assign ddr_status_bundle = {ddr_health_status, ddr_status};

    wire board_clk125_core = board_clk125;
`ifdef CATAPULT_QSFP_DIAGNOSTICS
    wire [31:0] qsfp_address;
    wire [1:0] qsfp_read;
    wire [63:0] qsfp_readdata;
    wire [1:0] qsfp_readdata_valid;
    wire [1119:0] reconfig_to_xcvr;
    wire [735:0] reconfig_from_xcvr;
    wire mii_clk315;
    wire mii_pll_locked;
    wire mii_pll_reset;
    wire mii_pll_ready;

    qsfp_pll_supervisor mii_pll_supervisor (
        .clk(board_clk125_core),
        .pll_locked_async(mii_pll_locked),
        .pll_areset(mii_pll_reset),
        .pll_ready(mii_pll_ready)
    );

    qsfp_dual_reconfig qsfp_core (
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
        .phy0_clk_status(board_clk125_core),
        .phy0_status_addr(qsfp_address[15:0]),
        .phy0_status_read(qsfp_read[0]),
        .phy0_status_readdata(qsfp_readdata[0 +: 32]),
        .phy0_status_readdata_valid(qsfp_readdata_valid[0]),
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
        .phy1_clk_status(board_clk125_core),
        .phy1_status_addr(qsfp_address[31:16]),
        .phy1_status_read(qsfp_read[1]),
        .phy1_status_readdata(qsfp_readdata[32 +: 32]),
        .phy1_status_readdata_valid(qsfp_readdata_valid[1]),
        .phy1_status_write(1'b0),
        .phy1_status_writedata(32'b0),
        .phy1_tx_mii_c(16'b0),
        .phy1_tx_mii_d(128'b0),
        .phy1_tx_mii_valid(1'b0),
        .phy1_reconfig_to_xcvr(reconfig_to_xcvr[1119:560]),
        .phy1_reconfig_from_xcvr(reconfig_from_xcvr[735:368]),
        .phy1_tx_serial(qsfp1_tx),
        .xcvr_reconfig_mgmt_clk_clk(board_clk125_core),
        .xcvr_reconfig_mgmt_rst_reset(1'b0),
        .xcvr_reconfig_reconfig_mgmt_address(7'b0),
        .xcvr_reconfig_reconfig_mgmt_read(1'b0),
        .xcvr_reconfig_reconfig_mgmt_write(1'b0),
        .xcvr_reconfig_reconfig_mgmt_writedata(32'b0),
        .xcvr_reconfig_reconfig_to_xcvr(reconfig_to_xcvr),
        .xcvr_reconfig_reconfig_from_xcvr(reconfig_from_xcvr)
    );
`endif

    pcie1_inventory_top #(.HYBRID_DIAGNOSTICS(1'b1)) pcie_status (
        .board_clk125(board_clk125_core),
        .pcie1_rx(pcie1_rx), .pcie1_tx(pcie1_tx),
        .pcie1_refclk(pcie1_refclk), .pcie1_perst_n(pcie1_perst_n),
        .i2c_idt_scl(i2c_idt_scl), .i2c_idt_sda(i2c_idt_sda),
        .i2c_mon_scl(i2c_mon_scl), .i2c_mon_sda(i2c_mon_sda),
        .diag_ddr_status(ddr_status_bundle),
        .diag_runtime_event_clk(afi_clk),
        .diag_runtime_event_reset_n(afi_reset_n),
        .diag_runtime_event_valid(runtime_retired_valid),
        .diag_runtime_event_ready(runtime_retired_ready),
        .diag_runtime_event_record({8'd0, 8'd1, 8'd2, 8'd2, 12'd0,
                                    runtime_retired_page}),
        .diag_map_probe_clk(afi_clk),
        .diag_map_probe_reset_n(afi_reset_n),
        .diag_map_probe_valid(map_probe_valid),
        .diag_map_probe_ready(map_probe_ready),
        .diag_map_probe_page(map_probe_page),
        .diag_map_probe_response_valid(map_probe_response_valid),
        .diag_map_probe_bad(map_probe_bad),
        .diag_allocation_afi_clk(afi_clk),
        .diag_allocation_afi_reset_n(afi_reset_n),
        .diag_allocation_request_valid(ledger_request_valid),
        .diag_allocation_request_ready(ledger_request_ready),
        .diag_allocation_request_id(ledger_request_id),
        .diag_allocation_result_valid(ledger_result_valid),
        .diag_allocation_result_ready(ledger_result_ready),
        .diag_allocation_result_id(ledger_result_id),
        .diag_allocation_result_status(ledger_result_status),
        .diag_allocation_result_page(ledger_result_page),
        .diag_allocation_result_page_valid(ledger_result_page_valid),
`ifdef CATAPULT_DDR_DMA_TARGET
`ifdef CATAPULT_GEN3_DMA
        .diag_dma_request_valid(line_request_valid),
        .diag_dma_request_ready(line_request_ready),
        .diag_dma_request_write(line_request_write),
        .diag_dma_request_lease_ok(line_request_lease_ok),
        .diag_dma_request_generation_gray(line_request_generation_gray),
        .diag_dma_request_page(line_request_page),
        .diag_dma_request_line(line_request_line),
        .diag_dma_request_writedata(line_request_writedata),
        .diag_dma_request_byteenable(line_request_byteenable),
        .diag_dma_response_valid(line_response_valid),
        .diag_dma_response_ready(line_response_ready),
        .diag_dma_response_readdata(line_response_readdata),
        .diag_dma_response_error(line_response_error),
        .diag_dma_write_complete(line_write_complete),
        .diag_dma_write_error(line_write_error),
        .diag_dma_write_error_code(line_write_error_code),
`else
        .diag_dma_request_valid(dma_source_request_valid),
        .diag_dma_request_ready(dma_source_request_ready),
        .diag_dma_request_write(dma_source_request_write),
        .diag_dma_request_address(dma_source_request_address),
        .diag_dma_request_writedata(dma_source_request_writedata),
        .diag_dma_request_byteenable(dma_source_request_byteenable),
        .diag_dma_response_valid(dma_source_response_valid),
        .diag_dma_response_ready(dma_source_response_ready),
        .diag_dma_response_readdata(dma_source_response_readdata),
        .diag_dma_response_error(dma_source_response_error),
`endif
`ifdef CATAPULT_GEN3_DMA
        .diag_admission_valid(admission_valid),
        .diag_admission_ready(admission_ready),
        .diag_admission_page(admission_page),
        .diag_admission_id(admission_id),
        .diag_admission_response_valid(admission_response_valid),
        .diag_admission_response_page(admission_response_page),
        .diag_admission_response_id(admission_response_id),
        .diag_admission_response_ok(admission_response_ok),
        .diag_admission_response_generation_gray(admission_response_generation_gray),
        .diag_admission_generation_gray(admission_generation_gray),
        .diag_ddr_ecc_snapshot(ddr_ecc_snapshot),
`endif
`endif
`ifdef CATAPULT_QSFP_DIAGNOSTICS
        .diag_qsfp_address(qsfp_address), .diag_qsfp_read(qsfp_read),
        .diag_qsfp_readdata(qsfp_readdata),
        .diag_qsfp_readdata_valid(qsfp_readdata_valid),
`endif
`ifdef CATAPULT_QSFP_NATIVE
        .diag_native_refclk(qsfp_refclk),
        .diag_native_rx({qsfp1_rx,qsfp0_rx}),
        .diag_native_tx({qsfp1_tx,qsfp0_tx}),
`endif
        .diag_qsfp_status(32'b0), .led0(led0)
    );

`ifdef CATAPULT_DDR_DMA_TARGET
`ifndef CATAPULT_GEN3_DMA
    // The page is an identity translation here. This is not the authority
    // check: the shared memory service below independently verifies that the
    // selected page was allocated to client 1 and is still healthy.
    always @(posedge afi_clk or negedge afi_reset_n) begin
        if (!afi_reset_n) begin
            dma_lookup_pending <= 1'b0;
            dma_lookup_physical_page <= 20'd0;
        end else begin
            dma_lookup_pending <= dma_lookup_valid;
            if (dma_lookup_valid)
                dma_lookup_physical_page <= dma_lookup_logical_page;
        end
    end

    ddr_dma_client_adapter #(.DMA_DATA_WIDTH(`CATAPULT_DMA_DATA_WIDTH)) host_ddr_dma (
        .clk(afi_clk), .reset_n(afi_reset_n),
        .memory_ready(qualified_page_map_ready),
        .dma_request_valid(dma_source_request_valid),
        .dma_request_ready(dma_source_request_ready),
        .dma_request_write(dma_source_request_write),
        .dma_request_address(dma_source_request_address),
        .dma_request_writedata(dma_source_request_writedata),
        .dma_request_byteenable(dma_source_request_byteenable),
        .dma_response_valid(dma_source_response_valid),
        .dma_response_ready(dma_source_response_ready),
        .dma_response_readdata(dma_source_response_readdata),
        .dma_response_error(dma_source_response_error),
        .page_lookup_valid(dma_lookup_valid), .page_lookup_ready(1'b1),
        .page_lookup_logical_page(dma_lookup_logical_page),
        .page_lookup_response_valid(dma_lookup_pending),
        .page_lookup_owned(1'b1),
        .page_lookup_physical_page(dma_lookup_physical_page),
        .memory_request_valid(dma_memory_request_valid),
        .memory_request_ready(dma_memory_request_ready),
        .memory_request_write(dma_memory_request_write),
        .memory_request_page(dma_memory_request_page),
        .memory_request_word_in_page(dma_memory_request_word),
        .memory_request_writedata(dma_memory_request_writedata),
        .memory_request_byteenable(dma_memory_request_byteenable),
        .memory_response_valid(dma_memory_response_valid),
        .memory_response_ready(dma_memory_response_ready),
        .memory_response_readdata(dma_memory_response_readdata),
        .memory_response_error(dma_memory_response_error)
    );
`endif
`endif

    ddr_allocation_result_ledger #(.PAGE_ADDR_WIDTH(20)) pcie_page_ledger (
        .clk(afi_clk), .reset_n(afi_reset_n),
        .memory_ready(qualified_page_map_ready),
        .request_valid(ledger_request_valid), .request_ready(ledger_request_ready),
        .request_id(ledger_request_id),
        .allocate_valid(ledger_allocate_valid),
        .allocate_ready(client_allocate_ready[1]),
        .allocation_ready(ledger_allocation_ready),
        .allocation_valid(client_allocation_valid[1]),
        .allocation_success(client_allocation_success),
        .allocation_page(client_allocation_page),
        .result_valid(ledger_result_valid), .result_ready(ledger_result_ready),
        .result_id(ledger_result_id), .result_status(ledger_result_status),
        .result_page(ledger_result_page),
        .result_page_valid(ledger_result_page_valid), .busy(ledger_busy)
    );

    // Diagnostic bisection holds the qualifier and its page map in reset;
    // EMIF calibration and refresh remain active, so this is not DDR omission.
`ifdef CATAPULT_GEN3_OMIT_DDR_BIST
    wire qualifier_reset_n = 1'b0;
`else
    wire qualifier_reset_n = afi_reset_n;
`endif
    ddr_startup_qualifier #(.EXTERNAL_MAP(1)) startup_memory_check (
        .clk(afi_clk), .reset_n(qualifier_reset_n),
        .init_done(init_done), .cal_success(cal_success), .cal_fail(cal_fail),
        .avl_waitrequest_n(avl_waitrequest_n), .avl_readdata(avl_readdata),
        .avl_readdatavalid(avl_readdatavalid),
        .avl_rdata_error(avl_rdata_error), .ecc_interrupt(ecc_interrupt),
        .avl_beginbursttransfer(startup_avl_beginbursttransfer),
        .avl_address(startup_avl_address), .avl_burstcount(startup_avl_burstcount),
        .avl_read(startup_avl_read), .avl_write(startup_avl_write),
        .avl_writedata(startup_avl_writedata), .avl_byteenable(startup_avl_byteenable),
        .qualification_done(qualification_done),
        .qualification_fatal(qualification_fatal),
        .qualification_degraded(qualification_degraded),
        .qualified_page_map_ready(startup_page_map_ready),
        .usable_page_count(), .bad_page_count(),
        .result_code(result_code), .fatal_code(fatal_code),
        .mismatch_count(mismatch_count),
        .ecc_status_count(ecc_status_count),
        .ecc_interrupt_count(ecc_interrupt_count),
        .last_mismatch_address(last_mismatch_address),
        .bad_page_lookup_valid(1'b0), .bad_page_lookup_ready(),
        .bad_page_lookup_page(20'd0), .bad_page_lookup_response_valid(),
        .bad_page_lookup(),
        .ext_map_ready(runtime_map_ready),
        .ext_retire_valid(replay_retire_valid),
        .ext_retire_ready(replay_retire_ready),
        .ext_retire_page(replay_retire_page),
        .ext_retire_done_valid(replay_retire_done_valid),
        .ext_unique_bad_pages(runtime_bad_page_count)
    );

    // Startup owns the service retire port until it is done (mux above).
    assign page_replay_done = startup_page_map_ready;
    assign page_replay_error = 1'b0;

`ifdef CATAPULT_DDR_DMA_TARGET
`ifdef CATAPULT_GEN3_DMA
    // Client 1 keeps its allocation and ownership role; its data moves on the
    // line fast path, so its guarded request port stays idle.
    assign client_request_valid = {1'b0, path_request_valid};
    assign client_request_write = {1'b0, path_request_write};
    assign client_request_page = {20'd0, path_request_page};
    assign client_request_word_in_page = {6'd0, path_request_word};
    assign client_request_writedata = {512'd0, path_request_writedata};
    assign client_request_byteenable = {64'd0, path_request_byteenable};
    assign client_response_ready = {1'b1, path_response_ready};
`else
    assign client_request_valid = {dma_memory_request_valid, path_request_valid};
    assign client_request_write = {dma_memory_request_write, path_request_write};
    assign client_request_page = {dma_memory_request_page, path_request_page};
    assign client_request_word_in_page = {dma_memory_request_word, path_request_word};
    assign client_request_writedata = {dma_memory_request_writedata, path_request_writedata};
    assign client_request_byteenable = {dma_memory_request_byteenable, path_request_byteenable};
    assign client_response_ready = {dma_memory_response_ready, path_response_ready};
    assign dma_memory_request_ready = client_request_ready[1];
    assign dma_memory_response_valid = client_response_valid[1];
    assign dma_memory_response_readdata = client_response_readdata[1023:512];
    assign dma_memory_response_error = client_response_error[7:4];
`endif
`else
    assign client_request_valid = {1'b0, path_request_valid};
    assign client_request_write = {1'b0, path_request_write};
    assign client_request_page = {20'd0, path_request_page};
    assign client_request_word_in_page = {6'd0, path_request_word};
    assign client_request_writedata = {512'd0, path_request_writedata};
    assign client_request_byteenable = {64'd0, path_request_byteenable};
    assign client_response_ready = {1'b0, path_response_ready};
`endif
    assign path_request_ready = client_request_ready[0];
    assign path_response_valid = client_response_valid[0];
    assign path_response_readdata = client_response_readdata[511:0];
    assign path_response_error = client_response_error[3:0];

    ddr_multi_client_memory_service #(
        .PAGE_COUNT(1_048_576), .PAGE_ADDR_WIDTH(20), .COUNT_WIDTH(21),
        .WORD_ADDR_WIDTH(26), .CLIENT_COUNT(2)
    ) runtime_memory_service (
        .clk(afi_clk), .reset_n(afi_reset_n),
        .startup_qualified(application_service_startup_qualified),
        .client_allocate_valid(client_allocate_valid),
        .client_allocate_ready(client_allocate_ready),
        .client_allocation_valid(client_allocation_valid),
        .client_allocation_ready(client_allocation_ready),
        .client_allocation_success(client_allocation_success),
        .client_allocation_page(client_allocation_page),
        .exhausted(runtime_allocator_exhausted),
        .retire_valid(service_retire_valid), .retire_ready(service_retire_ready),
        .retire_page(service_retire_page),
        .retirement_notice_valid(runtime_retirement_notice_valid),
        .retirement_notice_ready(1'b1),
        .retirement_notice_page(runtime_retirement_notice_page),
        .retire_done_valid(service_retire_done_valid),
        .retire_done_page(service_retire_done_page),
        .client_request_valid(client_request_valid),
        .client_request_ready(client_request_ready),
        .client_request_write(client_request_write),
        .client_request_page(client_request_page),
        .client_request_word_in_page(client_request_word_in_page),
        .client_request_writedata(client_request_writedata),
        .client_request_byteenable(client_request_byteenable),
        .client_response_valid(client_response_valid),
        .client_response_ready(client_response_ready),
        .client_response_readdata(client_response_readdata),
        .client_response_error(client_response_error),
`ifdef CATAPULT_GEN3_DMA
        .runtime_fault_valid(service_fault_valid),
        .runtime_fault_ready(service_fault_ready),
        .runtime_fault_page(service_fault_page),
        .external_drained(line_drained),
        .external_hold(line_fast_fault_pending),
`else
        .runtime_fault_valid(runtime_fault_valid),
        .runtime_fault_ready(runtime_fault_ready),
        .runtime_fault_page(runtime_fault_page),
`endif
        .memory_read(application_service_read),
        .memory_write(application_service_write),
        .memory_address(application_service_address),
        .memory_writedata(application_service_writedata),
        .memory_byteenable(application_service_byteenable),
        .memory_waitrequest(application_service_waitrequest),
        .memory_readdatavalid(application_service_readdatavalid),
        .memory_readdata(application_service_readdata),
        .memory_readdata_error(application_service_rdata_error),
        .map_ready(runtime_map_ready), .bad_page_count(runtime_bad_page_count),
        .usable_page_count(runtime_usable_page_count),
        .allocated_page_limit(runtime_allocated_page_limit),
        .map_probe_valid(map_probe_valid), .map_probe_ready(map_probe_ready),
        .map_probe_page(map_probe_page),
        .map_probe_response_valid(map_probe_response_valid),
        .map_probe_bad(map_probe_bad),
        .retirement_barrier_active(retirement_barrier_active)
`ifdef CATAPULT_GEN3_DMA
        ,.admission_valid(admission_valid), .admission_ready(admission_ready),
        .admission_page(admission_page), .admission_id(admission_id),
        .admission_response_valid(admission_response_valid),
        .admission_response_page(admission_response_page),
        .admission_response_id(admission_response_id),
        .admission_response_ok(admission_response_ok),
        .admission_response_generation_gray(admission_response_generation_gray),
        .admission_generation_gray(admission_generation_gray)
`endif
    );

`ifdef CATAPULT_GEN3_DMA
    ddr_line_fast_path #(
        .PAGE_COUNT(1_048_576), .PAGE_ADDR_WIDTH(20), .TRACK_DEPTH_LOG2(9)
    ) line_fast_path (
        .clk(afi_clk), .reset_n(afi_reset_n),
        .startup_qualified(application_service_startup_qualified),
        .map_ready(runtime_map_ready),
        .retirement_barrier_active(retirement_barrier_active),
        .allocated_page_limit(runtime_allocated_page_limit),
        .generation_gray(admission_generation_gray),
        .req_valid(line_request_valid), .req_ready(line_request_ready),
        .req_write(line_request_write), .req_lease_ok(line_request_lease_ok),
        .req_generation_gray(line_request_generation_gray),
        .req_page(line_request_page), .req_line(line_request_line),
        .req_writedata(line_request_writedata),
        .req_byteenable(line_request_byteenable),
        .resp_valid(line_response_valid), .resp_ready(line_response_ready),
        .resp_readdata(line_response_readdata), .resp_error(line_response_error),
        .write_complete(line_write_complete), .write_error(line_write_error),
        .write_error_code(line_write_error_code),
        .svc_read(application_service_read), .svc_write(application_service_write),
        .svc_address(application_service_address),
        .svc_writedata(application_service_writedata),
        .svc_byteenable(application_service_byteenable),
        .svc_waitrequest(application_service_waitrequest),
        .svc_readdatavalid(application_service_readdatavalid),
        .svc_readdata(application_service_readdata),
        .svc_readdata_error(application_service_rdata_error),
        .mem_read(emif_user_read), .mem_write(emif_user_write),
        .mem_address(emif_user_address), .mem_writedata(emif_user_writedata),
        .mem_byteenable(emif_user_byteenable),
        .mem_waitrequest(emif_user_waitrequest),
        .mem_readdatavalid(emif_user_readdatavalid),
        .mem_readdata(emif_user_readdata),
        .mem_readdata_error(emif_user_rdata_error),
        .svc_fault_valid(service_fault_valid), .svc_fault_ready(service_fault_ready),
        .svc_fault_page(service_fault_page),
        .fault_valid(runtime_fault_valid), .fault_ready(runtime_fault_ready),
        .fault_page(runtime_fault_page),
        .fast_fault_pending(line_fast_fault_pending),
        .drained(line_drained)
    );
`else
    assign emif_user_read = application_service_read;
    assign emif_user_write = application_service_write;
    assign emif_user_address = application_service_address;
    assign emif_user_writedata = application_service_writedata;
    assign emif_user_byteenable = application_service_byteenable;
    assign application_service_waitrequest = emif_user_waitrequest;
    assign application_service_readdatavalid = emif_user_readdatavalid;
    assign application_service_readdata = emif_user_readdata;
    assign application_service_rdata_error = emif_user_rdata_error;
`endif

    ddr_runtime_fault_manager #(
        .PAGE_ADDR_WIDTH(20), .TIMEOUT_CYCLES(100_000)
    ) runtime_fault_manager (
        .clk(afi_clk), .reset_n(afi_reset_n),
        .fault_valid(runtime_fault_valid), .fault_ready(runtime_fault_ready),
        .fault_page(runtime_fault_page),
        .retire_valid(runtime_retire_valid), .retire_ready(runtime_retire_ready),
        .retire_page(runtime_retire_page),
        .retire_done_valid(service_retire_done_valid),
        .retire_done_page(service_retire_done_page),
        .retired_valid(runtime_retired_valid), .retired_ready(runtime_retired_ready),
        .retired_page(runtime_retired_page),
        .busy(runtime_fault_busy), .failed(runtime_fault_manager_failed)
    );

    ddr_application_path_selftest #(
        .PAGE_ADDR_WIDTH(20), .TIMEOUT_CYCLES(1_000_000)
    ) application_path_test (
        .clk(afi_clk), .reset_n(afi_reset_n),
        .start(application_service_startup_qualified),
        .allocate_valid(path_allocate_valid), .allocate_ready(path_allocate_ready),
        .allocation_valid(path_allocation_valid),
        .allocation_ready(path_allocation_ready),
        .allocation_success(path_allocation_success),
        .allocation_page(path_allocation_page),
        .allocated_page_limit(runtime_allocated_page_limit),
        .request_valid(path_request_valid), .request_ready(path_request_ready),
        .request_write(path_request_write), .request_page(path_request_page),
        .request_word_in_page(path_request_word),
        .request_writedata(path_request_writedata),
        .request_byteenable(path_request_byteenable),
        .response_valid(path_response_valid), .response_ready(path_response_ready),
        .response_readdata(path_response_readdata),
        .response_error(path_response_error),
        .memory_command_issued(application_service_read ||
                               application_service_write),
        .done(path_test_done), .failed(path_test_failed),
        .allocation_guard_test_passed(path_allocation_guard_test_passed),
        .tested_page(path_test_page), .completed_words(path_test_completed_words)
    );

    ddr_application_emif_adapter application_emif_adapter (
        .application_enable(application_service_startup_qualified),
        .memory_read(emif_user_read),
        .memory_write(emif_user_write),
        .memory_address(emif_user_address),
        .memory_writedata(emif_user_writedata),
        .memory_byteenable(emif_user_byteenable),
        .memory_waitrequest(emif_user_waitrequest),
        .memory_readdatavalid(emif_user_readdatavalid),
        .memory_readdata(emif_user_readdata),
        .memory_readdata_error(emif_user_rdata_error),
        .emif_beginbursttransfer(application_avl_beginbursttransfer),
        .emif_address(application_avl_address),
        .emif_burstcount(application_avl_burstcount),
        .emif_read(application_avl_read), .emif_write(application_avl_write),
        .emif_writedata(application_avl_writedata),
        .emif_byteenable(application_avl_byteenable),
        .emif_waitrequest_n(avl_waitrequest_n),
        .emif_readdatavalid(avl_readdatavalid),
        .emif_readdata(avl_readdata), .emif_readdata_error(avl_rdata_error)
    );

    system ddr_emif (
        .clk_clk(board_clk125), .reset_reset_n(1'b1),
        .memory_mem_a(memory_mem_a), .memory_mem_ba(memory_mem_ba),
        .memory_mem_ck(memory_mem_ck), .memory_mem_ck_n(memory_mem_ck_n),
        .memory_mem_cke(memory_mem_cke), .memory_mem_cs_n(memory_mem_cs_n),
        .memory_mem_dm(memory_mem_dm), .memory_mem_ras_n(memory_mem_ras_n),
        .memory_mem_cas_n(memory_mem_cas_n), .memory_mem_we_n(memory_mem_we_n),
        .memory_mem_reset_n(memory_mem_reset_n), .memory_mem_dq(memory_mem_dq),
        .memory_mem_dqs(memory_mem_dqs), .memory_mem_dqs_n(memory_mem_dqs_n),
        .memory_mem_odt(memory_mem_odt), .oct_rzqin(oct_rzqin),
        .ddr3_mem_status_local_init_done(init_done),
        .ddr3_mem_status_local_cal_success(cal_success),
        .ddr3_mem_status_local_cal_fail(cal_fail),
        .mem_afi_clk_clk(afi_clk), .mem_afi_reset_reset_n(afi_reset_n),
        .mem_avl_rdata_error_local_rdata_error(avl_rdata_error),
        .mem_ecc_interrupt_ecc_interrupt(ecc_interrupt),
        .mem_avl_beginbursttransfer(avl_beginbursttransfer),
        .mem_avl_address(avl_address), .mem_avl_burstcount(avl_burstcount),
        .mem_avl_read(avl_read), .mem_avl_write(avl_write),
        .mem_avl_writedata(avl_writedata), .mem_avl_byteenable(avl_byteenable),
        .mem_avl_waitrequest_n(avl_waitrequest_n),
        .mem_avl_readdata(avl_readdata),
        .mem_avl_readdatavalid(avl_readdatavalid),
        // Read-only ECC CSR slave (CTL_CSR_CONNECTION=EXPORT; never written).
        .mem_csr_address(ecc_csr_address), .mem_csr_read(ecc_csr_read),
        .mem_csr_readdata(ecc_csr_readdata), .mem_csr_write(1'b0),
        .mem_csr_writedata(32'd0), .mem_csr_waitrequest(ecc_csr_waitrequest),
        .mem_csr_byteenable(4'hf), .mem_csr_readdatavalid(ecc_csr_readdatavalid)
    );

    // The controller's ECC CSRs (0x130..0x134) for the host, in place of the
    // JTAG master if_csr_m0 (docs/DESIGN_RULES.md rule 6). Polls after
    // calibration; the snapshot reaches GoblinDMA BAR2 0x054..0x068.
    wire [15:0] ecc_csr_address;
    wire ecc_csr_read, ecc_csr_waitrequest, ecc_csr_readdatavalid;
    wire [31:0] ecc_csr_readdata;
    wire [191:0] ddr_ecc_snapshot;
    ddr_ecc_csr_reader #(.ADDR_WIDTH(16), .FIRST_WORD('h130), .WORDS(5)) ecc_csr_reader (
        .clk(afi_clk), .reset_n(afi_reset_n), .enable(cal_success),
        .csr_read(ecc_csr_read), .csr_address(ecc_csr_address),
        .csr_waitrequest(ecc_csr_waitrequest), .csr_readdata(ecc_csr_readdata),
        .csr_readdatavalid(ecc_csr_readdatavalid), .snapshot(ddr_ecc_snapshot));
endmodule

`default_nettype wire
