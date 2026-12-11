`default_nettype none

`ifdef DDR_COMPREHENSIVE_MARCH
`ifdef DDR_MARCH_REGION7
`define DDR_BIST_WORD_COUNT 4194304
`define DDR_BIST_START_WORD 26'h1c00000
`elsif DDR_MARCH_TARGET_WORDS
`define DDR_BIST_WORD_COUNT 3
`define DDR_BIST_START_WORD 26'd0
`else
`define DDR_BIST_WORD_COUNT 67108864
`define DDR_BIST_START_WORD 26'd0
`endif
`define DDR_BIST_WALKING_MODE 0
`define DDR_BIST_ADDRESS_MODE 0
`define DDR_BIST_FULL_MODE 0
`elsif DDR_REGION7_SUB8_SCAN
`define DDR_BIST_WORD_COUNT 262144
`define DDR_BIST_START_WORD 26'h1e00000
`define DDR_BIST_WALKING_MODE 0
`define DDR_BIST_ADDRESS_MODE 0
`define DDR_BIST_FULL_MODE 1
`elsif DDR_REGION7_SCAN
`define DDR_BIST_WORD_COUNT 4194304
`define DDR_BIST_START_WORD 26'h1c00000
`define DDR_BIST_WALKING_MODE 0
`define DDR_BIST_ADDRESS_MODE 0
`define DDR_BIST_FULL_MODE 1
`elsif DDR_FULL_SCAN
`define DDR_BIST_WORD_COUNT 67108864
`define DDR_BIST_START_WORD 26'd0
`define DDR_BIST_WALKING_MODE 0
`define DDR_BIST_ADDRESS_MODE 0
`define DDR_BIST_FULL_MODE 1
`elsif DDR_ADDRESS_TEST
`define DDR_BIST_WORD_COUNT 27
`define DDR_BIST_START_WORD 26'd0
`define DDR_BIST_WALKING_MODE 0
`define DDR_BIST_ADDRESS_MODE 1
`define DDR_BIST_FULL_MODE 0
`elsif DDR_WALKING_DATA
`define DDR_BIST_WORD_COUNT 1024
`define DDR_BIST_START_WORD 26'd0
`define DDR_BIST_WALKING_MODE 1
`define DDR_BIST_ADDRESS_MODE 0
`define DDR_BIST_FULL_MODE 0
`else
`define DDR_BIST_WORD_COUNT 4
`define DDR_BIST_START_WORD 26'd0
`define DDR_BIST_WALKING_MODE 0
`define DDR_BIST_ADDRESS_MODE 0
`define DDR_BIST_FULL_MODE 0
`endif

module ddr3_bist_top (
    input  wire        CLK_125M,
    input  wire        oct_rzqin,
    output wire [7:0]  LEDS,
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
    output wire [0:0]  memory_mem_odt
);

    wire init_done;
    wire cal_success;
    wire cal_fail;
    wire afi_clk;
    wire afi_reset_n;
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
    wire ecc_interrupt;
    wire bist_done;
    wire bist_fail;
    wire [3:0] failure_code;
    wire [25:0] failure_address;
    wire [511:0] failure_expected;
    wire [511:0] failure_observed;
    wire [3:0] failure_ecc_status;
    wire failure_ecc_interrupt;
`ifdef DDR_COMPREHENSIVE_MARCH
    wire [3:0] march_result_code;
    wire [3:0] march_fatal_code;
    wire march_event_valid;
    wire [25:0] march_event_address;
    wire march_event_data_valid;
    wire march_last_irq_valid;
    wire [25:0] march_last_irq_address;
    wire [2:0] march_last_irq_phase;
    wire march_last_irq_data_valid;
    wire [3:0] march_last_irq_ecc_status;
    wire march_mismatch_valid;
    wire [25:0] march_mismatch_address;
    wire [511:0] march_mismatch_expected;
    wire [511:0] march_mismatch_observed;
    wire march_last_mismatch_valid;
    wire [25:0] march_last_mismatch_address;
    wire [2:0] march_last_mismatch_phase;
    wire [63:0] march_last_mismatch_byte_mask;
    wire [7:0] march_last_mismatch_bit_mask;
    wire march_first_irq_valid;
    wire [25:0] march_first_irq_address;
    wire [31:0] march_mismatch_count;
    wire [31:0] march_ecc_status_count;
    wire [31:0] march_ecc_interrupt_count;
    wire [7:0] march_phase_error_mask;
    wire [15:0] march_region_error_mask;
    wire [527:0] march_mismatch_log;
    wire [4:0] march_mismatch_log_count;
    wire march_mismatch_log_overflow;
    wire [2:0] march_current_phase;
    wire [25:0] march_current_address;
    wire [127:0] march_phase_mismatch_counts;
    wire [255:0] march_region_mismatch_counts;
    wire [2344:0] march_diagnostic_probe;
    wire march_qualification_fault_valid;
    wire [25:0] march_qualification_fault_word_address;
    wire march_map_ready;
    wire march_map_retire_ready;
    wire [20:0] march_unique_bad_pages;
    wire [19:0] march_qualification_page =
        march_qualification_fault_word_address[25:6];
    wire march_map_test_enable = march_test_enable && march_map_ready;
`ifdef DDR_MARCH_STP_DELAY
    localparam [34:0] MARCH_START_DELAY_CYCLES = 35'd20000000000;
    reg [34:0] march_start_delay_count = 35'd0;
    reg march_test_enable = 1'b0;
    always @(posedge afi_clk or negedge afi_reset_n) begin
        if (!afi_reset_n) begin
            march_start_delay_count <= 35'd0;
            march_test_enable <= 1'b0;
        end else if (!init_done || !cal_success) begin
            march_start_delay_count <= 35'd0;
            march_test_enable <= 1'b0;
        end else if (!march_test_enable) begin
            if (march_start_delay_count == MARCH_START_DELAY_CYCLES - 1'b1)
                march_test_enable <= 1'b1;
            else
                march_start_delay_count <= march_start_delay_count + 1'b1;
        end
    end
`else
    wire march_test_enable = 1'b1;
`endif
`ifdef DDR_MARCH_ECC_PAUSE
    wire march_ecc_pause_enable = 1'b1;
`else
    wire march_ecc_pause_enable = 1'b0;
`endif
    wire [510:0] march_probe_0 = march_diagnostic_probe[510:0];
    wire [510:0] march_probe_1 = march_diagnostic_probe[1021:511];
    wire [510:0] march_probe_2 = march_diagnostic_probe[1532:1022];
    wire [510:0] march_probe_3 = march_diagnostic_probe[2043:1533];
    wire [300:0] march_probe_4 = march_diagnostic_probe[2344:2044];
`else
    wire [1089:0] diagnostic_probe;
    wire [510:0] diagnostic_probe_low = diagnostic_probe[510:0];
    wire [510:0] diagnostic_probe_mid = diagnostic_probe[1021:511];
    wire [67:0] diagnostic_probe_high = diagnostic_probe[1089:1022];
`endif

    assign LEDS[0] = cal_fail | bist_fail;
    assign LEDS[1] = cal_success;
    assign LEDS[2] = init_done;
    assign LEDS[3] = bist_done;
`ifdef DDR_COMPREHENSIVE_MARCH
    assign LEDS[7:4] = {
        march_map_ready, (march_unique_bad_pages != 0), march_current_phase[1:0]
    };
`else
`ifdef DDR_REGION7_SUB8_SCAN
    assign LEDS[7:4] = bist_fail ? avl_address[17:14] : 4'b0000;
`elsif DDR_REGION7_SCAN
    assign LEDS[7:4] = bist_fail ? avl_address[21:18] : 4'b0000;
`else
    assign LEDS[7:4] = bist_fail ? avl_address[25:22] : 4'b0000;
`endif
`endif

`ifdef DDR_COMPREHENSIVE_MARCH
    // LSB-first diagnostic layout is decoded by read_ddr_march.tcl.
    assign march_diagnostic_probe = {
        march_unique_bad_pages, march_map_ready,
        march_last_mismatch_bit_mask, march_last_mismatch_byte_mask,
        march_last_mismatch_phase,
        march_last_mismatch_address, march_last_mismatch_valid,
        march_last_irq_ecc_status, march_last_irq_data_valid,
        march_last_irq_phase, march_last_irq_address, march_last_irq_valid,
        march_mismatch_log_overflow, march_mismatch_log_count,
        march_mismatch_log, march_fatal_code, cal_fail, cal_success, init_done,
        march_region_mismatch_counts, march_phase_mismatch_counts,
        march_region_error_mask, march_phase_error_mask,
        march_ecc_interrupt_count, march_ecc_status_count, march_mismatch_count,
        march_first_irq_address, march_first_irq_valid,
        march_mismatch_observed, march_mismatch_expected, march_mismatch_address,
        march_mismatch_valid, march_event_data_valid, march_event_address,
        march_event_valid, march_current_address, march_current_phase,
        march_result_code, bist_fail, bist_done
    };

    altsource_probe #(.sld_auto_instance_index("YES"), .instance_id("march_probe_0"),
        .probe_width(511), .source_width(1)) march_probe_0_inst (
        .probe(march_probe_0), .source(), .source_clk(afi_clk), .source_ena(1'b1));
    altsource_probe #(.sld_auto_instance_index("YES"), .instance_id("march_probe_1"),
        .probe_width(511), .source_width(1)) march_probe_1_inst (
        .probe(march_probe_1), .source(), .source_clk(afi_clk), .source_ena(1'b1));
    altsource_probe #(.sld_auto_instance_index("YES"), .instance_id("march_probe_2"),
        .probe_width(511), .source_width(1)) march_probe_2_inst (
        .probe(march_probe_2), .source(), .source_clk(afi_clk), .source_ena(1'b1));
    altsource_probe #(.sld_auto_instance_index("YES"), .instance_id("march_probe_3"),
        .probe_width(511), .source_width(1)) march_probe_3_inst (
        .probe(march_probe_3), .source(), .source_clk(afi_clk), .source_ena(1'b1));
    altsource_probe #(.sld_auto_instance_index("YES"), .instance_id("march_probe_4"),
        .probe_width(301), .source_width(1)) march_probe_4_inst (
        .probe(march_probe_4), .source(), .source_clk(afi_clk), .source_ena(1'b1));

    ddr_bad_page_map #(
        .PAGE_COUNT(1_048_576), .PAGE_ADDR_WIDTH(20), .COUNT_WIDTH(21)
    ) qualification_page_map (
        .clk(afi_clk), .reset_n(afi_reset_n), .map_ready(march_map_ready),
        .retire_valid(march_qualification_fault_valid),
        .retire_ready(march_map_retire_ready),
        .retire_page(march_qualification_page),
        .retire_response_valid(), .retire_response_page(),
        .lookup_valid(1'b0), .lookup_ready(), .lookup_page(20'b0),
        .lookup_response_valid(), .lookup_bad(),
        .unique_bad_pages(march_unique_bad_pages)
    );

    ddr3_comprehensive_bist #(
        .WORD_COUNT(`DDR_BIST_WORD_COUNT), .START_WORD(`DDR_BIST_START_WORD),
`ifdef DDR_MARCH_ECC_PAUSE
        .CAPTURE_ECC_EVENT_DATA(1'b1)
`else
        .CAPTURE_ECC_EVENT_DATA(1'b0)
`endif
    ) bist (
        .clk(afi_clk), .reset_n(afi_reset_n), .init_done(init_done),
        .cal_success(cal_success), .cal_fail(cal_fail), .test_enable(march_map_test_enable),
        .ecc_pause_enable(march_ecc_pause_enable),
        .qualification_fault_ready(march_map_retire_ready),
        .qualification_fault_valid(march_qualification_fault_valid),
        .qualification_fault_word_address(march_qualification_fault_word_address),
        .avl_beginbursttransfer(avl_beginbursttransfer), .avl_address(avl_address),
        .avl_burstcount(avl_burstcount), .avl_read(avl_read), .avl_write(avl_write),
        .avl_writedata(avl_writedata), .avl_byteenable(avl_byteenable),
        .avl_waitrequest_n(avl_waitrequest_n), .avl_readdata(avl_readdata),
        .avl_readdatavalid(avl_readdatavalid), .avl_rdata_error(avl_rdata_error),
        .ecc_interrupt(ecc_interrupt), .bist_done(bist_done), .bist_fail(bist_fail),
        .result_code(march_result_code), .event_valid(march_event_valid),
        .fatal_code(march_fatal_code),
        .event_address(march_event_address), .event_data_valid(march_event_data_valid),
        .last_irq_valid(march_last_irq_valid), .last_irq_address(march_last_irq_address),
        .last_irq_phase(march_last_irq_phase), .last_irq_data_valid(march_last_irq_data_valid),
        .last_irq_ecc_status(march_last_irq_ecc_status),
        .event_expected(), .event_observed(), .event_ecc_status(),
        .event_ecc_interrupt(), .mismatch_valid(march_mismatch_valid),
        .mismatch_address(march_mismatch_address),
        .mismatch_expected(march_mismatch_expected),
        .mismatch_observed(march_mismatch_observed),
        .last_mismatch_valid(march_last_mismatch_valid),
        .last_mismatch_address(march_last_mismatch_address),
        .last_mismatch_phase(march_last_mismatch_phase),
        .last_mismatch_byte_mask(march_last_mismatch_byte_mask),
        .last_mismatch_bit_mask(march_last_mismatch_bit_mask),
        .first_irq_valid(march_first_irq_valid), .first_irq_address(march_first_irq_address),
        .mismatch_count(march_mismatch_count),
        .ecc_status_count(march_ecc_status_count),
        .ecc_interrupt_count(march_ecc_interrupt_count),
        .phase_error_mask(march_phase_error_mask),
        .region_error_mask(march_region_error_mask),
        .mismatch_log(march_mismatch_log),
        .mismatch_log_count(march_mismatch_log_count),
        .mismatch_log_overflow(march_mismatch_log_overflow),
        .current_phase(march_current_phase), .current_address(march_current_address),
        .phase_mismatch_counts(march_phase_mismatch_counts),
        .region_mismatch_counts(march_region_mismatch_counts)
    );
`else
    // Retain the complete first-failure record for host retrieval over virtual JTAG.
    // Layout, least-significant bit first: done, fail, reason, current word,
    // failing word address, expected data, observed data, raw ECC bits, cal status.
    assign diagnostic_probe = {
        cal_fail, cal_success, init_done,
        failure_ecc_interrupt, failure_ecc_status,
        failure_observed, failure_expected, failure_address, avl_address,
        failure_code, bist_fail, bist_done
    };

    altsource_probe #(
        .sld_auto_instance_index("YES"),
        .instance_id("ddr3_bist_diagnostic_low"),
        .probe_width(511),
        .source_width(1)
    ) diagnostic_low (
        .probe(diagnostic_probe_low),
        .source(),
        .source_clk(afi_clk),
        .source_ena(1'b1)
    );

    altsource_probe #(
        .sld_auto_instance_index("YES"),
        .instance_id("ddr3_bist_diagnostic_mid"),
        .probe_width(511),
        .source_width(1)
    ) diagnostic_mid (
        .probe(diagnostic_probe_mid),
        .source(),
        .source_clk(afi_clk),
        .source_ena(1'b1)
    );

    altsource_probe #(
        .sld_auto_instance_index("YES"),
        .instance_id("ddr3_bist_diagnostic_high"),
        .probe_width(68),
        .source_width(1)
    ) diagnostic_high (
        .probe(diagnostic_probe_high),
        .source(),
        .source_clk(afi_clk),
        .source_ena(1'b1)
    );

    ddr3_bist #(
        .WORD_COUNT(`DDR_BIST_WORD_COUNT),
        .WALKING_DATA(`DDR_BIST_WALKING_MODE),
        .ADDRESS_TEST(`DDR_BIST_ADDRESS_MODE),
        .FULL_SCAN(`DDR_BIST_FULL_MODE),
        .START_WORD(`DDR_BIST_START_WORD)
    ) bist (
        .clk(afi_clk),
        .reset_n(afi_reset_n),
        .init_done(init_done),
        .cal_success(cal_success),
        .cal_fail(cal_fail),
        .avl_beginbursttransfer(avl_beginbursttransfer),
        .avl_address(avl_address),
        .avl_burstcount(avl_burstcount),
        .avl_read(avl_read),
        .avl_write(avl_write),
        .avl_writedata(avl_writedata),
        .avl_byteenable(avl_byteenable),
        .avl_waitrequest_n(avl_waitrequest_n),
        .avl_readdata(avl_readdata),
        .avl_readdatavalid(avl_readdatavalid),
        .avl_rdata_error(avl_rdata_error),
        .ecc_interrupt(ecc_interrupt),
        .bist_done(bist_done),
        .bist_fail(bist_fail),
        .failure_code(failure_code),
        .failure_address(failure_address),
        .failure_expected(failure_expected),
        .failure_observed(failure_observed),
        .failure_ecc_status(failure_ecc_status),
        .failure_ecc_interrupt(failure_ecc_interrupt)
    );
`endif

    system u_system (
        .clk_clk(CLK_125M),
        .reset_reset_n(1'b1),
        .memory_mem_a(memory_mem_a),
        .memory_mem_ba(memory_mem_ba),
        .memory_mem_ck(memory_mem_ck),
        .memory_mem_ck_n(memory_mem_ck_n),
        .memory_mem_cke(memory_mem_cke),
        .memory_mem_cs_n(memory_mem_cs_n),
        .memory_mem_dm(memory_mem_dm),
        .memory_mem_ras_n(memory_mem_ras_n),
        .memory_mem_cas_n(memory_mem_cas_n),
        .memory_mem_we_n(memory_mem_we_n),
        .memory_mem_reset_n(memory_mem_reset_n),
        .memory_mem_dq(memory_mem_dq),
        .memory_mem_dqs(memory_mem_dqs),
        .memory_mem_dqs_n(memory_mem_dqs_n),
        .memory_mem_odt(memory_mem_odt),
        .oct_rzqin(oct_rzqin),
        .ddr3_mem_status_local_init_done(init_done),
        .ddr3_mem_status_local_cal_success(cal_success),
        .ddr3_mem_status_local_cal_fail(cal_fail),
        .mem_afi_clk_clk(afi_clk),
        .mem_afi_reset_reset_n(afi_reset_n),
        .mem_avl_rdata_error_local_rdata_error(avl_rdata_error),
        .mem_ecc_interrupt_ecc_interrupt(ecc_interrupt),
        .mem_avl_beginbursttransfer(avl_beginbursttransfer),
        .mem_avl_address(avl_address),
        .mem_avl_burstcount(avl_burstcount),
        .mem_avl_read(avl_read),
        .mem_avl_write(avl_write),
        .mem_avl_writedata(avl_writedata),
        .mem_avl_byteenable(avl_byteenable),
        .mem_avl_waitrequest_n(avl_waitrequest_n),
        .mem_avl_readdata(avl_readdata),
        .mem_avl_readdatavalid(avl_readdatavalid)
    );

endmodule

`undef DDR_BIST_WORD_COUNT
`undef DDR_BIST_START_WORD
`undef DDR_BIST_WALKING_MODE
`undef DDR_BIST_ADDRESS_MODE
`undef DDR_BIST_FULL_MODE
`default_nettype wire
