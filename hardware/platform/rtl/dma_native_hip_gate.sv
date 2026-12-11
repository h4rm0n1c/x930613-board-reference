`default_nettype none
`timescale 1ns/1ps

// Gate the Gen3 native HIP example's DMA descriptors and local-memory path.
// The Avalon-ST source interfaces are readyLatency=0 here. Qsys inserts its
// standard adapters when these sources connect to the HIP's readyLatency=3
// sinks; do not connect the HIP ready pins directly to dma_operation_gate.
module dma_native_hip_gate #(
    parameter integer TIMEOUT_CYCLES = 1024
) (
    input  wire         clk,
    input  wire         reset_n,
    output wire [15:0]  session_generation,

    input  wire [7:0]   control_address,
    input  wire         control_read,
    input  wire         control_write,
    input  wire [31:0]  control_writedata,
    input  wire [3:0]   control_byteenable,
    output reg  [31:0]  control_readdata,
    output reg          control_readdatavalid,
    output wire         control_waitrequest,

    input  wire [10:0]  reserved_address,
    input  wire         reserved_read,
    input  wire         reserved_write,
    input  wire [31:0]  reserved_writedata,
    output wire [31:0]  reserved_readdata,
    output reg          reserved_readdatavalid,
    output wire         reserved_waitrequest,

    input  wire         read_submit_valid,
    output wire         read_submit_ready,
    input  wire [159:0] read_submit_data,
    input  wire         write_submit_valid,
    output wire         write_submit_ready,
    input  wire [159:0] write_submit_data,

    output wire         read_descriptor_valid,
    input  wire         read_descriptor_ready,
    output wire [159:0] read_descriptor_data,
    output wire         write_descriptor_valid,
    input  wire         write_descriptor_ready,
    output wire [159:0] write_descriptor_data,

    input  wire         read_status_valid,
    input  wire [31:0]  read_status_data,
    output wire         read_status_forward_valid,
    output wire [31:0]  read_status_forward_data,
    input  wire         write_status_valid,
    input  wire [31:0]  write_status_data,
    output wire         write_status_forward_valid,
    output wire [31:0]  write_status_forward_data,

    input  wire         recovery_quiesced,

    input  wire [19:0]  data_write_address,
    input  wire         data_write_write,
    input  wire [4:0]   data_write_burstcount,
    input  wire [255:0] data_write_writedata,
    input  wire [31:0]  data_write_byteenable,
    output wire         data_write_waitrequest,
    input  wire [19:0]  data_read_address,
    input  wire         data_read_read,
    input  wire [4:0]   data_read_burstcount,
    output wire [255:0] data_read_readdata,
    output wire         data_read_readdatavalid,
    output wire         data_read_waitrequest,

    // Legacy single window (platform BAR0); arms aperture slot 0.
    input  wire [19:0]  window_page,
    input  wire         window_valid,
    output wire         window_busy,
    // Shared admission lookup, driven by the aperture validator.
    output wire [19:0]  lookup_selected_page,
    output wire         lookup_selected_valid,
    input  wire         page_owned_ok,
    input  wire         lookup_result_current,
    input  wire [19:0]  lookup_result_page,
    input  wire [31:0]  lookup_generation_gray,
    // Aperture lease for the line clock crossing.
    output wire         lease_valid,
    output wire [31:0]  lease_generation_gray,
    input  wire         ddr_path_busy,
    input  wire         ddr_path_fault,
    output wire         ddr_request_valid,
    input  wire         ddr_request_ready,
    output wire         ddr_request_write,
    output wire [31:0]  ddr_request_address,
    output wire [511:0] ddr_request_writedata,
    output wire [63:0]  ddr_request_byteenable,
    input  wire         ddr_response_valid,
    output wire         ddr_response_ready,
    input  wire [511:0] ddr_response_readdata,
    input  wire [3:0]   ddr_response_error,
    input  wire [15:0]  ddr_write_complete_count,
    input  wire [15:0]  ddr_write_error_count,
    input  wire [3:0]   ddr_write_error_code,

    output wire         completion_valid,
    output wire [7:0]   completion_id,
    output wire [15:0]  completion_generation,
    output wire [1:0]   completion_status,
    output wire [1:0]   completion_fault_source,
    output wire [3:0]   completion_ddr_error_code,
    output wire         operation_active
);
    assign reserved_readdata = 32'b0;
    assign reserved_waitrequest = 1'b0;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) reserved_readdatavalid <= 1'b0;
        else reserved_readdatavalid <= reserved_read;
    end

    // The vendor controller samples ready in IDLE and may pulse valid three
    // clocks later despite declaring readyLatency=0. Each independent slot
    // stays available until that pulse arrives; never gate ready on valid.
    reg read_buf_full, write_buf_full;
    reg [159:0] read_buf_data, write_buf_data;
    reg prefer_write;
    reg [15:0] session_generation_q;
    reg completion_mailbox_valid;
    reg [31:0] completion_sequence_q;
    reg [7:0] completion_id_q;
    reg [15:0] completion_generation_q;
    reg [1:0] completion_status_q;
    reg [1:0] completion_fault_source_q;
    reg [3:0] completion_ddr_error_code_q;
    reg [31:0] control_read_data_q;

    localparam [7:0] CONTROL_SESSION_GENERATION = 8'h00;
    localparam [7:0] CONTROL_STATUS = 8'h04;
    localparam [7:0] CONTROL_COMPLETION_SEQUENCE = 8'h08;
    localparam [7:0] CONTROL_COMPLETION_INFO = 8'h0c;
    localparam [7:0] CONTROL_COMPLETION_GENERATION = 8'h10;
    localparam [7:0] CONTROL_ACK_SEQUENCE = 8'h14;
    localparam [7:0] CONTROL_ABI_ID = 8'h18;
    localparam [31:0] CONTROL_ABI_MAGIC = 32'h31414d44; // little-endian "DMA1"
    // Multi-page aperture (docs/MULTI_PAGE_DMA.md, docs/CONTROL_ABI.md).
    localparam [7:0] CONTROL_CAPS = 8'h1c;
    localparam [7:0] CONTROL_AP_INDEX = 8'h20;
    localparam [7:0] CONTROL_AP_ENTRY = 8'h24;
    localparam [7:0] CONTROL_AP_COUNT = 8'h28;
    localparam [7:0] CONTROL_AP_COMMAND = 8'h2c;
    localparam [7:0] CONTROL_AP_STATUS = 8'h30;
    localparam [31:0] CONTROL_CAPS_VALUE = 32'h0100_0001; // aperture, 256 slots

    wire choose_write = write_buf_full && (!read_buf_full || prefer_write);
    wire selected_valid = choose_write ? write_buf_full : read_buf_full;
    wire [159:0] selected_descriptor = choose_write ? write_buf_data : read_buf_data;
    wire gate_submit_ready;
    wire submit_ready = gate_submit_ready && !completion_mailbox_valid;
    wire descriptor_valid;
    wire descriptor_write_direction;
    wire [159:0] descriptor;
    wire selected_descriptor_ready = descriptor_write_direction ?
                                     write_descriptor_ready : read_descriptor_ready;
    // The HIP status words arrive combinationally from Intel's data-mover
    // RAMs. Register the normalized result once so the 250-MHz path ends
    // here instead of in the gate's state register (Gen3 timing).
    wire hip_status_valid_raw;
    wire [7:0] hip_status_id_raw;
    wire hip_status_success_raw;
    reg hip_status_valid;
    reg [7:0] hip_status_id;
    reg hip_status_success;
    wire gate_completion_valid;
    wire gate_completion_ready = !completion_mailbox_valid;
    wire [7:0] gate_completion_id;
    wire [15:0] gate_completion_generation;
    wire [1:0] gate_completion_status;
    wire [1:0] gate_completion_fault_source;
    wire [3:0] gate_completion_ddr_error_code;
    wire gate_operation_active;
    wire ddr_target_busy;
    // Admission: the aperture table is current and every armed slot is owned
    // (registered in ddr_aperture_port). The line port enforces each slot at
    // every access; the gate sees a registered copy and still re-checks in
    // SEND and DRAIN_DDR (Gen3 timing).
    wire page_access_ok;
    reg gate_page_access_ok;
    // Aperture host interface (control registers below).
    reg [7:0] ap_index_q;
    wire control_reg_write = control_write && !control_waitrequest && control_byteenable == 4'hf;
    wire ap_entry_write = control_reg_write && control_address == CONTROL_AP_ENTRY;
    wire ap_count_write = control_reg_write && control_address == CONTROL_AP_COUNT;
    wire ap_command = control_reg_write && control_address == CONTROL_AP_COMMAND;
    wire ap_armed, ap_validating, ap_failed, ap_refused, ap_revoked, ap_table_valid, ap_legacy;
    wire [8:0] ap_ok_count, ap_count;
    wire ddr_error_valid;
    wire [3:0] ddr_error_code;
    wire clear_ddr_error;
    assign window_busy = ddr_target_busy || gate_operation_active;

    // Pipelined line port (2026-11-12, docs/DDR_LINE_FABRIC.md): full-rate
    // 256-bit bursts from both data movers, many 64-byte lines in flight.
    // The previous one-line-at-a-time ddr_dma_line_target measured
    // (card figure omitted) on the card.
    ddr_aperture_port local_ddr_port (
        .clk(clk), .reset_n(reset_n),
        .wr_address(data_write_address), .wr_write(data_write_write),
        .wr_burstcount(data_write_burstcount), .wr_writedata(data_write_writedata),
        .wr_byteenable(data_write_byteenable), .wr_waitrequest(data_write_waitrequest),
        .rd_address(data_read_address), .rd_read(data_read_read),
        .rd_burstcount(data_read_burstcount), .rd_readdata(data_read_readdata),
        .rd_readdatavalid(data_read_readdatavalid), .rd_waitrequest(data_read_waitrequest),
        .window_page(window_page), .window_valid(window_valid === 1'b1),
        .host_entry_write(ap_entry_write), .host_entry_index(ap_index_q),
        .host_entry_page(control_writedata[19:0]),
        .host_count_write(ap_count_write), .host_count(control_writedata[8:0]),
        .host_arm(ap_command && control_writedata[0]),
        .host_disarm(ap_command && control_writedata[1]),
        .host_clear_refused(ap_command && control_writedata[2]),
        .status_armed(ap_armed), .status_validating(ap_validating),
        .status_validation_failed(ap_failed), .status_refused(ap_refused),
        .status_revoked(ap_revoked), .status_table_valid(ap_table_valid),
        .status_legacy(ap_legacy), .status_ok_count(ap_ok_count), .status_count(ap_count),
        .access_ok(page_access_ok),
        .lease_valid(lease_valid), .lease_generation_gray(lease_generation_gray),
        .lookup_selected_page(lookup_selected_page),
        .lookup_selected_valid(lookup_selected_valid),
        .lookup_result_current(lookup_result_current),
        .lookup_result_page(lookup_result_page),
        .lookup_page_owned_ok(page_owned_ok === 1'b1),
        .lookup_generation_gray(lookup_generation_gray),
        .busy(ddr_target_busy), .ddr_path_fault(ddr_path_fault),
        .request_valid(ddr_request_valid), .request_ready(ddr_request_ready),
        .request_write(ddr_request_write), .request_address(ddr_request_address),
        .request_writedata(ddr_request_writedata),
        .request_byteenable(ddr_request_byteenable),
        .response_valid(ddr_response_valid), .response_ready(ddr_response_ready),
        .response_readdata(ddr_response_readdata), .response_error(ddr_response_error),
        .write_complete_count(ddr_write_complete_count),
        .write_error_count(ddr_write_error_count),
        .write_error_code(ddr_write_error_code),
        .clear_error(clear_ddr_error),
        .operation_error_valid(ddr_error_valid),
        .operation_error_code(ddr_error_code)
    );
    // ddr_path_busy (the old Gen2 host pipeline) is unused on this route.
    wire unused_ddr_path_busy = ddr_path_busy;

    assign read_submit_ready = !read_buf_full;
    assign write_submit_ready = !write_buf_full;
    assign read_descriptor_valid = descriptor_valid && !descriptor_write_direction;
    assign write_descriptor_valid = descriptor_valid && descriptor_write_direction;
    assign read_descriptor_data = descriptor;
    assign write_descriptor_data = descriptor;

    // The stock generator expects raw HIP status words. Forward them without
    // alteration while the independent normalizer feeds the operation gate.
    assign read_status_forward_valid = read_status_valid;
    assign read_status_forward_data = read_status_data;
    assign write_status_forward_valid = write_status_valid;
    assign write_status_forward_data = write_status_data;
    assign session_generation = session_generation_q;
    assign completion_valid = completion_mailbox_valid;
    assign completion_id = completion_id_q;
    assign completion_generation = completion_generation_q;
    assign completion_status = completion_status_q;
    assign completion_fault_source = completion_fault_source_q;
    assign completion_ddr_error_code = completion_ddr_error_code_q;
    assign operation_active = gate_operation_active;
    assign control_waitrequest = 1'b0;

    wire control_read_accepted = control_read && !control_waitrequest;
    wire control_write_accepted = control_write && !control_waitrequest;
    wire completion_ack_accepted = control_write_accepted &&
        control_address == CONTROL_ACK_SEQUENCE && control_byteenable == 4'hf &&
        completion_mailbox_valid && control_writedata == completion_sequence_q;

    always @* begin
        case (control_address)
            CONTROL_SESSION_GENERATION:
                control_read_data_q = {16'd0, session_generation_q};
            CONTROL_STATUS:
                control_read_data_q = {29'd0, 1'b0, completion_mailbox_valid,
                                       gate_operation_active};
            CONTROL_COMPLETION_SEQUENCE:
                control_read_data_q = completion_sequence_q;
            CONTROL_COMPLETION_INFO:
                control_read_data_q = {16'd0, completion_ddr_error_code_q,
                                       completion_fault_source_q,
                                       completion_status_q, completion_id_q};
            CONTROL_COMPLETION_GENERATION:
                control_read_data_q = {16'd0, completion_generation_q};
            CONTROL_ACK_SEQUENCE:
                control_read_data_q = completion_sequence_q;
            CONTROL_ABI_ID:
                control_read_data_q = CONTROL_ABI_MAGIC;
            CONTROL_CAPS:
                control_read_data_q = CONTROL_CAPS_VALUE;
            CONTROL_AP_INDEX:
                control_read_data_q = {24'd0, ap_index_q};
            CONTROL_AP_COUNT:
                control_read_data_q = {23'd0, ap_count};
            CONTROL_AP_STATUS:
                control_read_data_q = {7'd0, ap_ok_count, 9'd0, ap_legacy, ap_refused, ap_failed,
                                       ap_revoked, ap_validating, ap_table_valid, ap_armed};
            default:
                control_read_data_q = 32'd0;
        endcase
    end

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            session_generation_q <= 16'd0;
            completion_mailbox_valid <= 1'b0;
            completion_sequence_q <= 32'd0;
            completion_id_q <= 8'd0;
            completion_generation_q <= 16'd0;
            completion_status_q <= 2'd0;
            completion_fault_source_q <= 2'd0;
            completion_ddr_error_code_q <= 4'd0;
            control_readdata <= 32'd0;
            control_readdatavalid <= 1'b0;
            ap_index_q <= 8'd0;
        end else begin
            // The slot index auto-increments on every entry write.
            if (control_reg_write && control_address == CONTROL_AP_INDEX)
                ap_index_q <= control_writedata[7:0];
            else if (ap_entry_write)
                ap_index_q <= ap_index_q + 1'b1;
            control_readdatavalid <= control_read_accepted;
            if (control_read_accepted)
                control_readdata <= control_read_data_q;
            if (control_write_accepted &&
                control_address == CONTROL_SESSION_GENERATION &&
                control_byteenable == 4'hf && control_writedata[31:16] == 16'd0)
                session_generation_q <= control_writedata[15:0];

            if (completion_ack_accepted)
                completion_mailbox_valid <= 1'b0;
            if (gate_completion_valid && gate_completion_ready) begin
                completion_mailbox_valid <= 1'b1;
                completion_sequence_q <= completion_sequence_q + 1'b1;
                completion_id_q <= gate_completion_id;
                completion_generation_q <= gate_completion_generation;
                completion_status_q <= gate_completion_status;
                completion_fault_source_q <= gate_completion_fault_source;
                completion_ddr_error_code_q <= gate_completion_ddr_error_code;
            end
        end
    end

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            prefer_write <= 1'b0;
            read_buf_full <= 1'b0;
            write_buf_full <= 1'b0;
            read_buf_data <= 160'd0;
            write_buf_data <= 160'd0;
        end else begin
            if (read_submit_valid && !read_buf_full) begin
                read_buf_data <= read_submit_data;
                read_buf_full <= 1'b1;
            end
            if (write_submit_valid && !write_buf_full) begin
                write_buf_data <= write_submit_data;
                write_buf_full <= 1'b1;
            end
            if (selected_valid && submit_ready) begin
                if (choose_write) write_buf_full <= 1'b0;
                else read_buf_full <= 1'b0;
                prefer_write <= !choose_write;
            end
            // synthesis translate_off
            if (read_submit_valid && read_buf_full)
                $fatal(1, "read descriptor arrived while buffer full");
            if (write_submit_valid && write_buf_full)
                $fatal(1, "write descriptor arrived while buffer full");
            // synthesis translate_on
        end
    end

    dma_hip_status_normalizer status_normalizer (
        .write_direction(descriptor_write_direction),
        .read_status_valid(read_status_valid),
        .read_status_data(read_status_data),
        .write_status_valid(write_status_valid),
        .write_status_data(write_status_data),
        .status_valid(hip_status_valid_raw),
        .status_id(hip_status_id_raw),
        .status_success(hip_status_success_raw)
    );

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            hip_status_valid <= 1'b0;
            hip_status_id <= 8'd0;
            hip_status_success <= 1'b0;
            gate_page_access_ok <= 1'b0;
        end else begin
            hip_status_valid <= hip_status_valid_raw;
            hip_status_id <= hip_status_id_raw;
            hip_status_success <= hip_status_success_raw;
            gate_page_access_ok <= page_access_ok;
        end
    end

    // The operation gate resets into QUARANTINE. Nothing can be in flight
    // after reset, so it may leave that power-up quarantine once (when the
    // DDR target is idle). The flag clears the first time the gate is idle;
    // any later fault quarantine then holds until reset unless the external
    // recovery_quiesced input proves quiescence. (2026-11-12 card finding:
    // with recovery_quiesced tied low the gate never left reset quarantine.)
    reg startup_quiesced;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n)
            startup_quiesced <= 1'b1;
        else if (!gate_operation_active)
            startup_quiesced <= 1'b0;
    end

    dma_operation_gate #(.TIMEOUT_CYCLES(TIMEOUT_CYCLES)) operation_gate (
        .clk(clk),
        .reset_n(reset_n),
        .submit_valid(selected_valid && !completion_mailbox_valid),
        .submit_ready(gate_submit_ready),
        .submit_descriptor(selected_descriptor),
        .submit_generation(session_generation_q),
        .submit_write_direction(choose_write),
        .clear_ddr_error(clear_ddr_error),
        .descriptor_valid(descriptor_valid),
        .descriptor_ready(selected_descriptor_ready),
        .descriptor(descriptor),
        .descriptor_write_direction(descriptor_write_direction),
        .hip_status_valid(hip_status_valid),
        .hip_status_id(hip_status_id),
        .hip_status_success(hip_status_success),
        .page_access_ok(gate_page_access_ok),
        .ddr_target_busy(ddr_target_busy),
        .ddr_error_valid(ddr_error_valid),
        .ddr_error_code(ddr_error_code),
        .recovery_quiesced(recovery_quiesced || startup_quiesced),
        .completion_valid(gate_completion_valid),
        .completion_ready(gate_completion_ready),
        .completion_id(gate_completion_id),
        .completion_generation(gate_completion_generation),
        .completion_status(gate_completion_status),
        .completion_fault_source(gate_completion_fault_source),
        .completion_ddr_error_code(gate_completion_ddr_error_code),
        .operation_active(gate_operation_active)
    );
endmodule

`default_nettype wire
