`default_nettype none
`timescale 1ns/1ps

// Multi-page DMA aperture (docs/MULTI_PAGE_DMA.md, Phase A): the line burst
// port plus the 256-slot aperture table and its validator, in the PCIe clock
// domain.
//
// Host programming (registers in dma_native_hip_gate): write slot entries,
// set the count, arm. Arming validates every entry's page through the shared
// admission lookup and snapshots the admission generation. The table stays
// usable while that generation is current. A revocation (retirement barrier,
// retire, map change) ends it, and the host must re-arm.
//
// Legacy single-window mode: a change of window_page/window_valid (the
// platform's BAR0 window register) programs slot 0 = window_page, count = 1
// and arms. In legacy mode a revoked or failed table is re-armed
// automatically while the window stays valid, matching the previous
// self-recovering single-page lease. Any host table write leaves legacy mode
// until the window changes again.
//
// Gate admission (access_ok, registered): the table is current and every
// armed slot is owned. A partly owned table is refused before a descriptor
// starts; per-line checks still poison any line of a not-ok slot (code 6).
module ddr_aperture_port #(
    parameter integer RESPONSE_CREDITS = 256,
    parameter integer NEGATIVE_RETRY_CYCLES = 256
) (
    input  wire         clk,
    input  wire         reset_n,

    input  wire [19:0]  wr_address,
    input  wire         wr_write,
    input  wire [4:0]   wr_burstcount,
    input  wire [255:0] wr_writedata,
    input  wire [31:0]  wr_byteenable,
    output wire         wr_waitrequest,
    input  wire [19:0]  rd_address,
    input  wire         rd_read,
    input  wire [4:0]   rd_burstcount,
    output wire [255:0] rd_readdata,
    output wire         rd_readdatavalid,
    output wire         rd_waitrequest,

    // Legacy single window.
    input  wire [19:0]  window_page,
    input  wire         window_valid,

    // Host table programming (single-cycle strobes).
    input  wire         host_entry_write,
    input  wire [7:0]   host_entry_index,
    input  wire [19:0]  host_entry_page,
    input  wire         host_count_write,
    input  wire [8:0]   host_count,
    input  wire         host_arm,
    input  wire         host_disarm,
    input  wire         host_clear_refused,

    output wire         status_armed,
    output wire         status_validating,
    output wire         status_validation_failed,
    output wire         status_refused,
    output wire         status_revoked,
    output wire         status_table_valid,
    output wire         status_legacy,
    output wire [8:0]   status_ok_count,
    output wire [8:0]   status_count,
    output reg          access_ok,

    // Lease for the line clock crossing.
    output wire         lease_valid,
    output wire [31:0]  lease_generation_gray,

    // Shared admission lookup (ddr_page_admission_lookup).
    output wire [19:0]  lookup_selected_page,
    output wire         lookup_selected_valid,
    input  wire         lookup_result_current,
    input  wire [19:0]  lookup_result_page,
    input  wire         lookup_page_owned_ok,
    input  wire [31:0]  lookup_generation_gray,

    output wire         busy,
    input  wire         ddr_path_fault,
    output wire         request_valid,
    input  wire         request_ready,
    output wire         request_write,
    output wire [31:0]  request_address,
    output wire [511:0] request_writedata,
    output wire [63:0]  request_byteenable,
    input  wire         response_valid,
    output wire         response_ready,
    input  wire [511:0] response_readdata,
    input  wire [3:0]   response_error,
    input  wire [15:0]  write_complete_count,
    input  wire [15:0]  write_error_count,
    input  wire [3:0]   write_error_code,
    input  wire         clear_error,
    output wire         operation_error_valid,
    output wire [3:0]   operation_error_code
);
    wire [7:0]  table_w_index, table_r_index;
    wire        table_w_ok, table_r_ok;
    wire [19:0] table_w_page, table_r_page;
    wire        table_valid, revoked, armed, validating, validation_failed;
    wire [8:0]  armed_count, ok_count;
    wire [31:0] armed_generation;

    // ---------------- legacy adapter ----------------
    reg         observed_valid;
    reg [19:0]  observed_page;
    reg         legacy_pending, legacy_mode, legacy_arm_next;
    reg [8:0]   count_r;
    wire        host_any = host_entry_write || host_count_write || host_arm || host_disarm;
    wire        window_changed = window_valid != observed_valid ||
                                 (window_valid && window_page != observed_page);
    wire        idle = !busy && !validating;
    wire        legacy_start = legacy_pending && idle && !host_any && !legacy_arm_next;
    wire        legacy_write = legacy_start && window_valid;
    wire        legacy_disarm = legacy_start && !window_valid;
    wire        legacy_rearm = legacy_mode && !legacy_pending && !legacy_arm_next &&
                               window_valid && idle && !host_any &&
                               (revoked || (!armed && validation_failed));
    wire        legacy_arm = legacy_arm_next || legacy_rearm;
    // In legacy mode a window that is invalid, changing or being re-armed
    // stops traffic at once (the burst port registers this once), as the
    // previous single-page lease did.
    wire        legacy_stale = legacy_mode && (!window_valid || window_changed ||
                                               legacy_pending || legacy_arm_next);
    wire        usable = table_valid && !legacy_stale;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            observed_valid <= 1'b0; observed_page <= 20'd0;
            legacy_pending <= 1'b0; legacy_mode <= 1'b0; legacy_arm_next <= 1'b0;
            count_r <= 9'd0;
        end else begin
            observed_valid <= window_valid; observed_page <= window_page;
            legacy_arm_next <= 1'b0;
            if (window_changed) legacy_pending <= 1'b1;
            if (host_any) begin
                legacy_mode <= 1'b0;
                legacy_pending <= 1'b0;
            end else if (legacy_start) begin
                legacy_pending <= window_changed;
                legacy_mode <= 1'b1;
                if (window_valid) begin
                    count_r <= 9'd1;
                    legacy_arm_next <= 1'b1;   // count_r is sampled at arm
                end
            end
            if (host_count_write) count_r <= host_count;
        end
    end

    // A table is fully usable for admission only when every armed slot is
    // owned. Registered: table_valid is a 32-bit compare.
    always @(posedge clk or negedge reset_n)
        if (!reset_n) access_ok <= 1'b0;
        else access_ok <= usable && armed_count != 9'd0 && ok_count == armed_count;

    ddr_aperture_table #(.PAGE_WIDTH(20), .GEN_WIDTH(32),
                         .NEGATIVE_RETRY_CYCLES(NEGATIVE_RETRY_CYCLES)) aperture (
        .clk(clk), .reset_n(reset_n),
        .entry_write(host_entry_write || legacy_write),
        .entry_index(legacy_write ? 8'd0 : host_entry_index),
        .entry_page(legacy_write ? window_page : host_entry_page),
        .count(count_r), .arm(host_arm || legacy_arm),
        .disarm(host_disarm || legacy_disarm), .busy(busy),
        .armed(armed), .validating(validating), .validation_failed(validation_failed),
        .refused(status_refused), .ok_count(ok_count),
        .table_valid(table_valid), .revoked(revoked),
        .armed_generation(armed_generation),
        .current_generation_gray(lookup_generation_gray),
        .selected_page(lookup_selected_page), .selected_valid(lookup_selected_valid),
        .result_current(lookup_result_current), .result_page(lookup_result_page),
        .page_owned_ok(lookup_page_owned_ok),
        .clear_refused(host_clear_refused), .armed_count(armed_count),
        .read_index(table_w_index), .read_ok(table_w_ok), .read_page(table_w_page),
        .read2_index(table_r_index), .read2_ok(table_r_ok), .read2_page(table_r_page)
    );

    assign status_armed = armed;
    assign status_validating = validating;
    assign status_validation_failed = validation_failed;
    assign status_revoked = revoked;
    assign status_table_valid = table_valid;
    assign status_legacy = legacy_mode;
    assign status_ok_count = ok_count;
    assign status_count = armed_count;
    assign lease_valid = usable;
    assign lease_generation_gray = armed_generation;

    ddr_line_burst_port #(.RESPONSE_CREDITS(RESPONSE_CREDITS)) port (
        .clk(clk), .reset_n(reset_n),
        .wr_address(wr_address), .wr_write(wr_write), .wr_burstcount(wr_burstcount),
        .wr_writedata(wr_writedata), .wr_byteenable(wr_byteenable),
        .wr_waitrequest(wr_waitrequest),
        .rd_address(rd_address), .rd_read(rd_read), .rd_burstcount(rd_burstcount),
        .rd_readdata(rd_readdata), .rd_readdatavalid(rd_readdatavalid),
        .rd_waitrequest(rd_waitrequest),
        .table_w_index(table_w_index), .table_w_ok(table_w_ok), .table_w_page(table_w_page),
        .table_r_index(table_r_index), .table_r_ok(table_r_ok), .table_r_page(table_r_page),
        .table_valid(usable), .table_count(armed_count),
        .busy(busy), .ddr_path_fault(ddr_path_fault),
        .request_valid(request_valid), .request_ready(request_ready),
        .request_write(request_write), .request_address(request_address),
        .request_writedata(request_writedata), .request_byteenable(request_byteenable),
        .response_valid(response_valid), .response_ready(response_ready),
        .response_readdata(response_readdata), .response_error(response_error),
        .write_complete_count(write_complete_count),
        .write_error_count(write_error_count), .write_error_code(write_error_code),
        .clear_error(clear_error),
        .operation_error_valid(operation_error_valid),
        .operation_error_code(operation_error_code)
    );
endmodule

`default_nettype wire
