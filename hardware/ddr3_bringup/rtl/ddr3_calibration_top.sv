`default_nettype none

module ddr3_calibration_top (
    input  wire        CLK_125M,
    input  wire        oct_rzqin,
    output wire [2:0]  LEDS,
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

    // The reference LED assignment associates these states with LEDS[6:4].
    // This small image maps them to LEDS[2:0] for a compact calibration probe.
    assign LEDS = {init_done, cal_success, cal_fail};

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
        .mem_avl_beginbursttransfer(1'b0),
        .mem_avl_address(26'b0),
        .mem_avl_burstcount(7'b0),
        .mem_avl_read(1'b0),
        .mem_avl_write(1'b0),
        .mem_avl_writedata(512'b0),
        .mem_avl_byteenable(64'b0),
        .mem_avl_waitrequest_n(),
        .mem_avl_readdata(),
        .mem_avl_readdatavalid()
    );

endmodule

`default_nettype wire
