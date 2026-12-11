`default_nettype none

// Whole-card startup and health gate. Every input must be synchronous to clk;
// subsystem wrappers synchronize their own clock-domain status before feeding
// this module. Capability-specific faults are warnings unless a manager marks
// them fatal, so (for example) loss of QSFP link need not stop healthy DDR.
module platform_supervisor (
    input  wire        clk,
    input  wire        reset_n,
    input  wire        clocks_ready,
    input  wire        ddr_init_done,
    input  wire        ddr_cal_success,
    input  wire        ddr_cal_fail,
    input  wire        startup_test_done,
    input  wire        startup_test_fatal,
    input  wire        page_map_ready,
    input  wire [20:0] usable_page_count,
    input  wire [20:0] bad_page_count,
    input  wire        ddr_manager_fatal,
    input  wire        platform_fatal,
    input  wire        capability_warning,
    input  wire        thermal_inhibit,
    output wire [2:0]  startup_state,
    output wire [3:0]  failure_code,
    output wire        control_plane_ready,
    output wire        application_ready,
    output wire        memory_access_enable,
    output wire        degraded
);
    localparam [2:0] ST_WAIT_CLOCK = 3'd0;
    localparam [2:0] ST_WAIT_DDR   = 3'd1;
    localparam [2:0] ST_QUALIFY    = 3'd2;
    localparam [2:0] ST_READY      = 3'd3;
    localparam [2:0] ST_DEGRADED   = 3'd4;
    localparam [2:0] ST_FAILED     = 3'd5;

    localparam [3:0] FAIL_NONE            = 4'd0;
    localparam [3:0] FAIL_DDR_CALIBRATION = 4'd1;
    localparam [3:0] FAIL_STARTUP_TEST    = 4'd2;
    localparam [3:0] FAIL_NO_USABLE_PAGES = 4'd3;
    localparam [3:0] FAIL_DDR_MANAGER     = 4'd4;
    localparam [3:0] FAIL_PLATFORM        = 4'd5;
    localparam [3:0] FAIL_PAGE_MAP        = 4'd6;

    reg [2:0] state = ST_WAIT_CLOCK;
    reg [3:0] failure = FAIL_NONE;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= ST_WAIT_CLOCK;
            failure <= FAIL_NONE;
        end else if (platform_fatal) begin
            state <= ST_FAILED;
            failure <= FAIL_PLATFORM;
        end else begin
            case (state)
                ST_WAIT_CLOCK: begin
                    if (clocks_ready) begin
                        state <= ST_WAIT_DDR;
                    end
                end
                ST_WAIT_DDR: begin
                    if (ddr_manager_fatal) begin
                        state <= ST_DEGRADED;
                        failure <= FAIL_DDR_MANAGER;
                    end else if (ddr_cal_fail) begin
                        state <= ST_DEGRADED;
                        failure <= FAIL_DDR_CALIBRATION;
                    end else if (ddr_init_done && ddr_cal_success) begin
                        state <= ST_QUALIFY;
                    end
                end
                ST_QUALIFY: begin
                    if (ddr_manager_fatal) begin
                        state <= ST_DEGRADED;
                        failure <= FAIL_DDR_MANAGER;
                    end else if (ddr_cal_fail) begin
                        state <= ST_DEGRADED;
                        failure <= FAIL_DDR_CALIBRATION;
                    end else if (startup_test_fatal) begin
                        state <= ST_DEGRADED;
                        failure <= FAIL_STARTUP_TEST;
                    end else if (startup_test_done) begin
                        if (page_map_ready && (usable_page_count != 21'd0)) begin
                            state <= ST_READY;
                            failure <= FAIL_NONE;
                        end else begin
                            // Non-memory services can run in degraded mode;
                            // application memory remains independently gated.
                            state <= ST_DEGRADED;
                            failure <= page_map_ready ?
                                       FAIL_NO_USABLE_PAGES : FAIL_PAGE_MAP;
                        end
                    end
                end
                ST_READY: begin
                    if (ddr_cal_fail || startup_test_fatal ||
                        ddr_manager_fatal) begin
                        state <= ST_DEGRADED;
                        failure <= ddr_manager_fatal ? FAIL_DDR_MANAGER :
                                   (ddr_cal_fail ? FAIL_DDR_CALIBRATION :
                                                   FAIL_STARTUP_TEST);
                    end else if (!page_map_ready ||
                                 (usable_page_count == 21'd0)) begin
                        state <= ST_DEGRADED;
                        failure <= page_map_ready ?
                                   FAIL_NO_USABLE_PAGES : FAIL_PAGE_MAP;
                    end
                end
                ST_DEGRADED: begin
                    if (!ddr_cal_fail && !startup_test_fatal &&
                        !ddr_manager_fatal && ddr_init_done &&
                        ddr_cal_success && startup_test_done && page_map_ready &&
                        (usable_page_count != 21'd0)) begin
                        state <= ST_READY;
                        failure <= FAIL_NONE;
                    end else if (ddr_manager_fatal) begin
                        failure <= FAIL_DDR_MANAGER;
                    end else if (ddr_cal_fail) begin
                        failure <= FAIL_DDR_CALIBRATION;
                    end
                end
                ST_FAILED: begin
                    // Platform-wide failure is latched until reset. The
                    // control path remains available for diagnosis.
                    state <= ST_FAILED;
                end
                default: begin
                    state <= ST_FAILED;
                    failure <= FAIL_PLATFORM;
                end
            endcase
        end
    end

    assign startup_state = state;
    assign failure_code = failure;
    // Keep the control/diagnostic path available whenever its board clock is
    // good, including when DDR startup or the application has failed.
    assign control_plane_ready = clocks_ready;
    assign application_ready = ((state == ST_READY) ||
                                (state == ST_DEGRADED)) && clocks_ready &&
                               !thermal_inhibit && !platform_fatal;
    assign memory_access_enable = (state == ST_READY) && clocks_ready &&
                                  !thermal_inhibit && !platform_fatal &&
                                  !ddr_cal_fail && !startup_test_fatal &&
                                  !ddr_manager_fatal && page_map_ready &&
                                  (usable_page_count != 21'd0);
    assign degraded = (state == ST_DEGRADED) ||
                      ((state == ST_READY) &&
                       (capability_warning || thermal_inhibit ||
                        (bad_page_count != 21'd0) || !page_map_ready ||
                        (usable_page_count == 21'd0)));
endmodule

`default_nettype wire
