`default_nettype none
`timescale 1ns/1ps

// Serializes native-HIP DMA completion publication with the shared Catapult
// DDR target's sticky error and drain status. A wrapper must translate the HIP
// descriptor ready-latency protocol into descriptor_ready and normalize the
// direction-specific HIP status streams.
module dma_operation_gate #(
    parameter integer TIMEOUT_CYCLES = 1024
) (
    input  wire         clk,
    input  wire         reset_n,
    input  wire         submit_valid,
    output wire         submit_ready,
    input  wire [159:0] submit_descriptor,
    input  wire [15:0]  submit_generation,
    input  wire         submit_write_direction,

    output wire         clear_ddr_error,
    output wire         descriptor_valid,
    input  wire         descriptor_ready,
    output wire [159:0] descriptor,
    output wire         descriptor_write_direction,

    input  wire         hip_status_valid,
    input  wire [7:0]   hip_status_id,
    input  wire         hip_status_success,
    input  wire         page_access_ok,
    input  wire         ddr_target_busy,
    input  wire         ddr_error_valid,
    input  wire [3:0]   ddr_error_code,

    // Assert only after the HIP and DDR route are known quiescent. A timeout
    // holds the queue closed until this condition and DDR idle are both true.
    input  wire         recovery_quiesced,

    output wire         completion_valid,
    input  wire         completion_ready,
    output wire [7:0]   completion_id,
    output wire [15:0]  completion_generation,
    output wire [1:0]   completion_status,
    output wire [1:0]   completion_fault_source,
    output wire [3:0]   completion_ddr_error_code,
    output wire         operation_active
);
    localparam [2:0] IDLE       = 3'd0;
    localparam [2:0] CLEAR      = 3'd1;
    localparam [2:0] SEND       = 3'd2;
    localparam [2:0] WAIT_HIP   = 3'd3;
    localparam [2:0] DRAIN_DDR  = 3'd4;
    localparam [2:0] REPORT     = 3'd5;
    localparam [2:0] QUARANTINE = 3'd6;

    localparam [1:0] STATUS_DONE      = 2'd0;
    localparam [1:0] STATUS_FAILED    = 2'd1;
    localparam [1:0] STATUS_UNCERTAIN = 2'd2;
    localparam [1:0] FAULT_NONE       = 2'd0;
    localparam [1:0] FAULT_HIP        = 2'd1;
    localparam [1:0] FAULT_DDR        = 2'd2;
    localparam [1:0] FAULT_BOTH       = 2'd3;
    localparam [3:0] ERROR_PAGE_ACCESS = 4'd9;

    reg [2:0] state;
    reg [159:0] descriptor_q;
    reg [7:0] id_q;
    reg [15:0] generation_q;
    reg write_direction_q;
    reg hip_success_q;
    reg page_access_lost_q;
    wire page_access_valid = (page_access_ok === 1'b1);
    reg [31:0] timeout_count;
    reg [1:0] status_q;
    reg [1:0] fault_source_q;
    reg [3:0] ddr_error_code_q;

    wire hip_done_match = hip_status_valid && hip_status_id == id_q;
    wire completion_taken = completion_valid && completion_ready;
    wire timeout_expired = timeout_count >= TIMEOUT_CYCLES - 1;
    wire timed_state = state == SEND || state == WAIT_HIP || state == DRAIN_DDR;
    wire fault_ownership_recovered = recovery_quiesced && !ddr_target_busy;

    assign submit_ready = state == IDLE && !ddr_target_busy;
    assign clear_ddr_error = state == CLEAR;
    assign descriptor_valid = state == SEND && !ddr_target_busy && page_access_valid;
    assign descriptor = descriptor_q;
    assign descriptor_write_direction = write_direction_q;
    assign completion_valid = state == REPORT;
    assign completion_id = id_q;
    assign completion_generation = generation_q;
    assign completion_status = status_q;
    assign completion_fault_source = fault_source_q;
    assign completion_ddr_error_code = ddr_error_code_q;
    assign operation_active = state != IDLE;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            // Do not accept work until the caller confirms the HIP and DDR
            // route are quiescent after power-up or reset.
            state <= QUARANTINE;
            descriptor_q <= 160'd0;
            id_q <= 8'd0;
            generation_q <= 16'd0;
            write_direction_q <= 1'b0;
            hip_success_q <= 1'b0;
            page_access_lost_q <= 1'b0;
            timeout_count <= 32'd0;
            status_q <= STATUS_UNCERTAIN;
            fault_source_q <= FAULT_NONE;
            ddr_error_code_q <= 4'd0;
        end else begin
            if (!timed_state || timeout_count >= TIMEOUT_CYCLES - 1)
                timeout_count <= 32'd0;
            else
                timeout_count <= timeout_count + 1'b1;

            if ((state == WAIT_HIP || state == DRAIN_DDR) && !page_access_valid)
                page_access_lost_q <= 1'b1;

            case (state)
                IDLE: begin
                    // Capture the wide descriptor whenever one is offered, so
                    // its 160-bit enable does not depend on ddr_target_busy
                    // (which carries the Avalon strobes combinationally). It is
                    // only used from SEND, after the accepting cycle below
                    // loaded the accepted value.
                    if (submit_valid) begin
                        descriptor_q <= submit_descriptor;
                        id_q <= submit_descriptor[153:146];
                    end
                    if (submit_valid && submit_ready) begin
                        generation_q <= submit_generation;
                        write_direction_q <= submit_write_direction;
                        hip_success_q <= 1'b0;
                        page_access_lost_q <= 1'b0;
                        status_q <= STATUS_UNCERTAIN;
                        fault_source_q <= FAULT_NONE;
                        ddr_error_code_q <= 4'd0;
                        if (!page_access_valid) begin
                            status_q <= STATUS_FAILED;
                            fault_source_q <= FAULT_DDR;
                            ddr_error_code_q <= ERROR_PAGE_ACCESS;
                            state <= REPORT;
                        end else begin
                            state <= CLEAR;
                        end
                    end
                end

                // Clear the shared sticky latch in a dedicated cycle. The
                // descriptor cannot reach the HIP until the following state.
                CLEAR: state <= SEND;

                SEND: begin
                    if (!page_access_valid) begin
                        status_q <= STATUS_FAILED;
                        fault_source_q <= FAULT_DDR;
                        ddr_error_code_q <= ERROR_PAGE_ACCESS;
                        state <= REPORT;
                    end else if (descriptor_valid && descriptor_ready) begin
                        timeout_count <= 32'd0;
                        state <= WAIT_HIP;
                    end else if (timeout_expired) begin
                        // No HIP descriptor was accepted, so no DMA ownership
                        // transferred. Report a bounded submission failure.
                        status_q <= STATUS_FAILED;
                        fault_source_q <= FAULT_HIP;
                        ddr_error_code_q <= 4'd0;
                        state <= REPORT;
                    end
                end

                WAIT_HIP: begin
                    if (hip_done_match) begin
                        hip_success_q <= hip_status_success;
                        timeout_count <= 32'd0;
                        state <= DRAIN_DDR;
                    end else if (timeout_expired) begin
                        status_q <= STATUS_UNCERTAIN;
                        fault_source_q <= FAULT_HIP;
                        ddr_error_code_q <= ddr_error_valid ? ddr_error_code : 4'd0;
                        state <= REPORT;
                    end
                end

                DRAIN_DDR: begin
                    if (!ddr_target_busy) begin
                        ddr_error_code_q <= (page_access_lost_q || !page_access_valid) ?
                                            ERROR_PAGE_ACCESS : (ddr_error_valid ? ddr_error_code : 4'd0);
                        if ((ddr_error_valid || page_access_lost_q || !page_access_valid) && !hip_success_q) begin
                            status_q <= STATUS_FAILED;
                            fault_source_q <= FAULT_BOTH;
                        end else if (ddr_error_valid || page_access_lost_q || !page_access_valid) begin
                            status_q <= STATUS_FAILED;
                            fault_source_q <= FAULT_DDR;
                        end else if (!hip_success_q) begin
                            status_q <= STATUS_FAILED;
                            fault_source_q <= FAULT_HIP;
                        end else begin
                            status_q <= STATUS_DONE;
                            fault_source_q <= FAULT_NONE;
                        end
                        state <= REPORT;
                    end else if (timeout_expired) begin
                        status_q <= STATUS_UNCERTAIN;
                        fault_source_q <= ddr_error_valid ? FAULT_BOTH : FAULT_DDR;
                        ddr_error_code_q <= ddr_error_valid ? ddr_error_code : 4'd0;
                        state <= REPORT;
                    end
                end

                REPORT: begin
                    if (completion_taken) begin
                        if (status_q == STATUS_UNCERTAIN) begin
                            if (fault_ownership_recovered)
                                state <= IDLE;
                            else
                                state <= QUARANTINE;
                        end else begin
                            state <= IDLE;
                        end
                    end
                end

                QUARANTINE: begin
                    if (fault_ownership_recovered)
                        state <= IDLE;
                end

                default: state <= QUARANTINE;
            endcase
        end
    end
endmodule

`default_nettype wire
