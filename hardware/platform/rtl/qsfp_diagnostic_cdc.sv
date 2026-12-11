`default_nettype none

// One-shot, one-outstanding mailbox for the consuming QSFP PCS diagnostic
// capture. The request crosses into the 125 MHz status domain; the complete
// 160-bit result is held stable there while a completion toggle crosses back.
// A timeout fences all later captures until reset because the CSR response
// interface has no transaction tag with which to distinguish a late response.
// The protected PHY CSR block is not reset by source_reset_n. Integration must
// require reconfiguration after a reset that interrupted a capture, before it
// permits another capture; a retained old response could otherwise be mistaken
// for the first response of the new request.
module qsfp_diagnostic_cdc #(
    parameter integer SNAPSHOT_TIMEOUT_CYCLES = 1024
) (
    input  wire         source_clk,
    input  wire         source_reset_n,
    input  wire         source_start,
    output reg          source_busy,
    output reg          source_valid,
    output reg          source_timed_out,
    output reg  [159:0] source_snapshot,

    input  wire         destination_clk,
    output wire [15:0]  status_address,
    output wire         status_read,
    input  wire [31:0]  status_readdata,
    input  wire         status_readdata_valid
);
    localparam [1:0] DEST_IDLE = 2'd0;
    localparam [1:0] DEST_WAIT_BUSY = 2'd1;
    localparam [1:0] DEST_WAIT_RESULT = 2'd2;

    // The PHY CSR block is not reset by PCIe reset. Releasing the status
    // domain synchronously prevents raw source reset deassertion from reaching
    // destination state flops. Assertion remains asynchronous.
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg destination_reset_sync1, destination_reset_sync2;
    wire destination_reset_n = destination_reset_sync2;

    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg destination_request_sync1, destination_request_sync2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg source_result_sync1, source_result_sync2;

    reg source_request_toggle;
    reg source_result_seen;
    reg destination_request_seen;
    reg destination_result_toggle;
    reg [1:0] destination_state;
    reg destination_capture_start;
    reg [159:0] destination_snapshot_q;
    reg destination_timed_out_q;

    wire snapshot_busy;
    wire snapshot_valid;
    wire snapshot_timed_out;
    wire [255:0] snapshot_data;
    wire snapshot_status_read;
    assign status_read = destination_reset_n && snapshot_status_read;

    always @(posedge destination_clk or negedge source_reset_n) begin
        if (!source_reset_n) begin
            destination_reset_sync1 <= 1'b0;
            destination_reset_sync2 <= 1'b0;
        end else begin
            destination_reset_sync1 <= 1'b1;
            destination_reset_sync2 <= destination_reset_sync1;
        end
    end

    qsfp_status_snapshot #(
        .TIMEOUT_CYCLES(SNAPSHOT_TIMEOUT_CYCLES)
    ) capture (
        .clk(destination_clk),
        .reset(!destination_reset_n),
        .start(destination_capture_start),
        .status_address(status_address),
        .status_read(snapshot_status_read),
        .status_readdata(status_readdata),
        .status_readdata_valid(status_readdata_valid),
        .busy(snapshot_busy),
        .snapshot_valid(snapshot_valid),
        .timed_out(snapshot_timed_out),
        .snapshot(snapshot_data)
    );

    // Request toggle synchronizer. The source cannot change the toggle or
    // start another capture while source_busy is set.
    always @(posedge destination_clk or negedge destination_reset_n) begin
        if (!destination_reset_n) begin
            destination_request_sync1 <= 1'b0;
            destination_request_sync2 <= 1'b0;
        end else begin
            destination_request_sync1 <= source_request_toggle;
            destination_request_sync2 <= destination_request_sync1;
        end
    end

    // Start one local snapshot after observing a new request, then publish
    // only a complete success or a bounded timeout. No CSR writes are issued.
    always @(posedge destination_clk or negedge destination_reset_n) begin
        if (!destination_reset_n) begin
            destination_request_seen <= 1'b0;
            destination_result_toggle <= 1'b0;
            destination_state <= DEST_IDLE;
            destination_capture_start <= 1'b0;
            destination_snapshot_q <= 160'd0;
            destination_timed_out_q <= 1'b0;
        end else begin
            destination_capture_start <= 1'b0;
            case (destination_state)
                DEST_IDLE: begin
                    if (destination_request_sync2 != destination_request_seen) begin
                        destination_request_seen <= destination_request_sync2;
                        destination_capture_start <= 1'b1;
                        destination_state <= DEST_WAIT_BUSY;
                    end
                end

                DEST_WAIT_BUSY: begin
                    if (snapshot_busy)
                        destination_state <= DEST_WAIT_RESULT;
                end

                DEST_WAIT_RESULT: begin
                    if (snapshot_valid || snapshot_timed_out) begin
                        destination_snapshot_q <= snapshot_valid ? snapshot_data[159:0] : 160'd0;
                        destination_timed_out_q <= snapshot_timed_out;
                        destination_result_toggle <= ~destination_result_toggle;
                        destination_state <= DEST_IDLE;
                    end
                end

                default: destination_state <= DEST_IDLE;
            endcase
        end
    end

    // Completion toggle synchronizer and source-domain result capture. The
    // bundled data is stable before the toggle changes and remains stable
    // until a later accepted request (which can only follow this capture).
    always @(posedge source_clk or negedge source_reset_n) begin
        if (!source_reset_n) begin
            source_result_sync1 <= 1'b0;
            source_result_sync2 <= 1'b0;
        end else begin
            source_result_sync1 <= destination_result_toggle;
            source_result_sync2 <= source_result_sync1;
        end
    end

    always @(posedge source_clk or negedge source_reset_n) begin
        if (!source_reset_n) begin
            source_request_toggle <= 1'b0;
            source_result_seen <= 1'b0;
            source_busy <= 1'b0;
            source_valid <= 1'b0;
            source_timed_out <= 1'b0;
            source_snapshot <= 160'd0;
        end else begin
            if (source_start && !source_busy && !source_timed_out) begin
                source_request_toggle <= ~source_request_toggle;
                source_busy <= 1'b1;
                source_valid <= 1'b0;
                source_snapshot <= 160'd0;
                source_timed_out <= 1'b0;
            end

            if (source_busy && source_result_sync2 != source_result_seen) begin
                source_result_seen <= source_result_sync2;
                source_busy <= 1'b0;
                source_valid <= !destination_timed_out_q;
                source_timed_out <= destination_timed_out_q;
                source_snapshot <= destination_timed_out_q ? 160'd0 :
                                    destination_snapshot_q;
            end
        end
    end
endmodule

`default_nettype wire
