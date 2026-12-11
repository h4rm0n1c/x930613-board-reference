`default_nettype none

// One-outstanding allocation command/result mailbox. PCIe reset resets only
// this mailbox; the AFI-owned allocation ledger is outside the combined
// mailbox reset and retains accepted grants. If reset interrupts a command,
// software retries the same request ID. If it interrupts a result, the ledger
// keeps result_valid asserted and this mailbox republishes it after re-arm.
module ddr_allocation_result_cdc #(
    parameter integer PAGE_ADDR_WIDTH = 20
) (
    input  wire                       source_clk,
    input  wire                       source_reset_n,
    input  wire                       source_request_valid,
    output wire                       source_request_ready,
    input  wire [31:0]                source_request_id,
    output wire                       source_result_valid,
    input  wire                       source_result_ready,
    output wire [31:0]                source_result_id,
    output wire [1:0]                 source_result_status,
    output wire [PAGE_ADDR_WIDTH-1:0] source_result_page,
    output wire                       source_result_page_valid,

    input  wire                       destination_clk,
    input  wire                       destination_reset_n,
    output wire                       ledger_request_valid,
    input  wire                       ledger_request_ready,
    output wire [31:0]                ledger_request_id,
    input  wire                       ledger_result_valid,
    output wire                       ledger_result_ready,
    input  wire [31:0]                ledger_result_id,
    input  wire [1:0]                 ledger_result_status,
    input  wire [PAGE_ADDR_WIDTH-1:0] ledger_result_page,
    input  wire                       ledger_result_page_valid
);
    localparam [1:0] RESULT_IDLE = 2'd0;
    localparam [1:0] RESULT_WAIT_HOST = 2'd1;
    localparam [1:0] RESULT_ACK_LEDGER = 2'd2;

    // Reset either side of the mailbox together, but never reset the AFI
    // allocator/ledger with a PCIe link or function reset.
    wire mailbox_reset_n = source_reset_n && destination_reset_n;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg source_release1, source_release2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg destination_release1, destination_release2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg request_sync1, request_sync2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg result_ack_sync1, result_ack_sync2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg result_sync1, result_sync2;

    reg [31:0] source_request_id_q;
    reg source_request_toggle;
    reg source_active;
    reg [31:0] source_active_id;
    reg source_result_seen;
    reg [31:0] destination_request_id_q;
    reg destination_request_seen;
    reg destination_request_pending;
    reg destination_result_toggle;
    reg [1:0] destination_result_state;
    reg [31:0] destination_result_id_q;
    reg [1:0] destination_result_status_q;
    reg [PAGE_ADDR_WIDTH-1:0] destination_result_page_q;
    reg destination_result_page_valid_q;

    wire source_release = source_release2;
    wire destination_release = destination_release2;
    wire source_response_valid = source_release &&
                                 (result_sync2 != source_result_seen);

    assign source_request_ready = source_release && !source_active &&
                                  !source_response_valid;
    assign source_result_valid = source_response_valid;
    assign source_result_id = destination_result_id_q;
    assign source_result_status = destination_result_status_q;
    assign source_result_page = destination_result_page_q;
    assign source_result_page_valid = destination_result_page_valid_q;
    assign ledger_request_id = destination_request_id_q;
    assign ledger_request_valid = destination_release &&
                                  destination_request_pending &&
                                  !(ledger_result_valid &&
                                    ledger_result_id == destination_request_id_q);
    assign ledger_result_ready = destination_release &&
                                 (destination_result_state == RESULT_ACK_LEDGER);

    // The combined PCIe/AFI reset can assert asynchronously, but its release
    // must be synchronized independently into both clocks. Use the second
    // stage as the reset for each domain's state, not only as a ready gate;
    // otherwise raw AFI reset deassertion reaches PCIe flops' recovery pins.
    always @(posedge source_clk or negedge mailbox_reset_n) begin
        if (!mailbox_reset_n) begin
            source_release1 <= 1'b0;
            source_release2 <= 1'b0;
        end else begin
            source_release1 <= 1'b1;
            source_release2 <= source_release1;
        end
    end

    always @(posedge destination_clk or negedge mailbox_reset_n) begin
        if (!mailbox_reset_n) begin
            destination_release1 <= 1'b0;
            destination_release2 <= 1'b0;
        end else begin
            destination_release1 <= 1'b1;
            destination_release2 <= destination_release1;
        end
    end

    always @(posedge source_clk or negedge source_release) begin
        if (!source_release) begin
            source_request_id_q <= 32'd0;
            source_request_toggle <= 1'b0;
            source_active <= 1'b0;
            source_active_id <= 32'd0;
            source_result_seen <= 1'b0;
        end else begin
            if (source_request_valid && source_request_ready) begin
                source_request_id_q <= source_request_id;
                source_active_id <= source_request_id;
                source_request_toggle <= ~source_request_toggle;
                source_active <= 1'b1;
            end
            if (source_response_valid && source_result_ready) begin
                source_result_seen <= result_sync2;
                if (!source_active || source_result_id == source_active_id)
                    source_active <= 1'b0;
            end
        end
    end

    // Synchronize the request toggle and response acknowledgment into AFI.
    always @(posedge destination_clk or negedge destination_release) begin
        if (!destination_release) begin
            request_sync1 <= 1'b0;
            request_sync2 <= 1'b0;
            result_ack_sync1 <= 1'b0;
            result_ack_sync2 <= 1'b0;
            destination_request_id_q <= 32'd0;
            destination_request_seen <= 1'b0;
            destination_request_pending <= 1'b0;
            destination_result_toggle <= 1'b0;
            destination_result_state <= RESULT_IDLE;
            destination_result_id_q <= 32'd0;
            destination_result_status_q <= 2'd0;
            destination_result_page_q <= {PAGE_ADDR_WIDTH{1'b0}};
            destination_result_page_valid_q <= 1'b0;
        end else begin
            // These source-domain values are stable bundled-data payloads:
            // request_id is held until its result; result fields are held
            // until the ledger accepts the returning acknowledgment.
            request_sync1 <= source_request_toggle;
            request_sync2 <= request_sync1;
            result_ack_sync1 <= source_result_seen;
            result_ack_sync2 <= result_ack_sync1;

            if (!destination_request_pending &&
                request_sync2 != destination_request_seen) begin
                destination_request_id_q <= source_request_id_q;
                destination_request_pending <= 1'b1;
            end

            if (destination_request_pending && ledger_result_valid &&
                ledger_result_id == destination_request_id_q) begin
                // A retry may arrive after the ledger completed the request
                // but before the source received its result. The pending
                // ledger result itself satisfies that request.
                destination_request_seen <= request_sync2;
                destination_request_pending <= 1'b0;
            end else if (ledger_request_valid && ledger_request_ready) begin
                destination_request_seen <= request_sync2;
                destination_request_pending <= 1'b0;
            end

            case (destination_result_state)
                RESULT_IDLE: begin
                    if (ledger_result_valid) begin
                        destination_result_id_q <= ledger_result_id;
                        destination_result_status_q <= ledger_result_status;
                        destination_result_page_q <= ledger_result_page;
                        destination_result_page_valid_q <= ledger_result_page_valid;
                        destination_result_toggle <= ~destination_result_toggle;
                        destination_result_state <= RESULT_WAIT_HOST;
                    end
                end
                RESULT_WAIT_HOST: begin
                    if (result_ack_sync2 == destination_result_toggle)
                        destination_result_state <= RESULT_ACK_LEDGER;
                end
                RESULT_ACK_LEDGER: begin
                    if (ledger_result_ready)
                        destination_result_state <= RESULT_IDLE;
                end
                default: destination_result_state <= RESULT_IDLE;
            endcase
        end
    end

    // The source-domain response toggle synchronizer is separate from the
    // destination mailbox process so its metastability chain stays local.
    always @(posedge source_clk or negedge source_release) begin
        if (!source_release) begin
            result_sync1 <= 1'b0;
            result_sync2 <= 1'b0;
        end else begin
            result_sync1 <= destination_result_toggle;
            result_sync2 <= result_sync1;
        end
    end
endmodule

`default_nettype wire
