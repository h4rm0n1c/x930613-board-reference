`default_nettype none

// One-outstanding bundled-data request/response mailbox from the PCIe clock
// domain to the DDR AFI clock domain. Payloads remain held until the response
// is accepted at the source. Either reset cancels the mailbox protocol; an
// orphaned destination response is drained so a completed DDR-side operation
// cannot wedge the next transaction after PCIe reset.
//
// This is a correctness bridge, not a throughput FIFO. A production DMA path
// will need multiple outstanding entries or a streaming queue. DATA_WIDTH 512
// carries one whole 64-byte DDR line per transaction (Gen3 line target).
module ddr_dma_client_cdc #(
    parameter integer DATA_WIDTH = 64
) (
    input  wire        source_clk,
    input  wire        source_reset_n,
    input  wire        source_request_valid,
    output wire        source_request_ready,
    input  wire        source_request_write,
    input  wire [31:0] source_request_address,
    input  wire [DATA_WIDTH-1:0]   source_request_writedata,
    input  wire [DATA_WIDTH/8-1:0] source_request_byteenable,
    output wire        source_response_valid,
    input  wire        source_response_ready,
    output wire [DATA_WIDTH-1:0] source_response_readdata,
    output wire [3:0]  source_response_error,

    input  wire        destination_clk,
    input  wire        destination_reset_n,
    output wire        destination_request_valid,
    input  wire        destination_request_ready,
    output wire        destination_request_write,
    output wire [31:0] destination_request_address,
    output wire [DATA_WIDTH-1:0]   destination_request_writedata,
    output wire [DATA_WIDTH/8-1:0] destination_request_byteenable,
    input  wire        destination_response_valid,
    output wire        destination_response_ready,
    input  wire [DATA_WIDTH-1:0] destination_response_readdata,
    input  wire [3:0]  destination_response_error
);
    localparam [1:0] DEST_IDLE = 2'd0;
    localparam [1:0] DEST_REQUEST = 2'd1;
    localparam [1:0] DEST_WAIT_RESPONSE = 2'd2;

    wire combined_reset_n = source_reset_n && destination_reset_n;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg source_release1, source_release2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg destination_release1, destination_release2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg request_sync1, request_sync2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg response_sync1, response_sync2, response_sync3;

    reg request_toggle;
    reg response_toggle;
    reg response_seen;
    reg destination_request_seen;
    reg [1:0] destination_state;
    reg request_write_q;
    reg [31:0] request_address_q;
    reg [DATA_WIDTH-1:0] request_writedata_q;
    reg [DATA_WIDTH/8-1:0] request_byteenable_q;
    reg [DATA_WIDTH-1:0] response_readdata_q;
    reg [3:0] response_error_q;
    // End the asynchronous bundle here. Downstream Qsys width adapters must
    // receive data registered in their own PCIe clock domain, rather than
    // becoming implicit capture points for an AFI-domain payload.
    (* preserve *) reg [DATA_WIDTH-1:0] source_response_readdata_q;
    (* preserve *) reg [3:0] source_response_error_q;
    reg source_response_valid_q;

    wire source_release = source_release2;
    wire destination_release = destination_release2;

    assign source_request_ready = source_release &&
                                  (request_toggle == response_seen);
    assign source_response_valid = source_release &&
                                   source_response_valid_q;
    assign source_response_readdata = source_response_readdata_q;
    assign source_response_error = source_response_error_q;

    assign destination_request_valid = destination_release &&
                                      (destination_state == DEST_REQUEST);
    assign destination_request_write = request_write_q;
    assign destination_request_address = request_address_q;
    assign destination_request_writedata = request_writedata_q;
    assign destination_request_byteenable = request_byteenable_q;
    // Always drain a response while the destination domain is live. This also
    // consumes a late response from an operation that outlived PCIe reset.
    assign destination_response_ready = destination_release;

    always @(posedge source_clk or negedge combined_reset_n) begin
        if (!combined_reset_n) begin
            source_release1 <= 1'b0;
            source_release2 <= 1'b0;
        end else begin
            source_release1 <= 1'b1;
            source_release2 <= source_release1;
        end
    end

    always @(posedge destination_clk or negedge combined_reset_n) begin
        if (!combined_reset_n) begin
            destination_release1 <= 1'b0;
            destination_release2 <= 1'b0;
        end else begin
            destination_release1 <= 1'b1;
            destination_release2 <= destination_release1;
        end
    end

    always @(posedge source_clk or negedge source_release) begin
        if (!source_release) begin
            request_toggle <= 1'b0;
            response_sync1 <= 1'b0;
            response_sync2 <= 1'b0;
            response_sync3 <= 1'b0;
            response_seen <= 1'b0;
            request_write_q <= 1'b0;
            request_address_q <= 32'd0;
            request_writedata_q <= {DATA_WIDTH{1'b0}};
            request_byteenable_q <= {(DATA_WIDTH/8){1'b0}};
            source_response_readdata_q <= {DATA_WIDTH{1'b0}};
            source_response_error_q <= 4'd0;
            source_response_valid_q <= 1'b0;
        end else begin
            response_sync1 <= response_toggle;
            response_sync2 <= response_sync1;
            response_sync3 <= response_sync2;
            if (source_request_valid && source_request_ready) begin
                request_write_q <= source_request_write;
                request_address_q <= source_request_address;
                request_writedata_q <= source_request_writedata;
                request_byteenable_q <= source_request_byteenable;
                request_toggle <= ~request_toggle;
            end
            // The toggle traverses three flops; capture on the fourth source
            // edge gives at least three complete source periods for settling.
            // Keep this exact bundle bounded in SDC, and publish valid only
            // with the registered payload. Hold it throughout backpressure.
            if ((response_sync3 != response_seen) && !source_response_valid_q) begin
                source_response_readdata_q <= response_readdata_q;
                source_response_error_q <= response_error_q;
                source_response_valid_q <= 1'b1;
            end
            if (source_response_valid && source_response_ready) begin
                response_seen <= response_sync3;
                source_response_valid_q <= 1'b0;
            end
        end
    end

    always @(posedge destination_clk or negedge destination_release) begin
        if (!destination_release) begin
            request_sync1 <= 1'b0;
            request_sync2 <= 1'b0;
            response_toggle <= 1'b0;
            destination_request_seen <= 1'b0;
            destination_state <= DEST_IDLE;
            response_readdata_q <= {DATA_WIDTH{1'b0}};
            response_error_q <= 4'd0;
        end else begin
            request_sync1 <= request_toggle;
            request_sync2 <= request_sync1;
            case (destination_state)
                DEST_IDLE: begin
                    if (request_sync2 != destination_request_seen)
                        destination_state <= DEST_REQUEST;
                end
                DEST_REQUEST: begin
                    if (destination_request_valid && destination_request_ready) begin
                        destination_request_seen <= request_sync2;
                        destination_state <= DEST_WAIT_RESPONSE;
                    end
                end
                DEST_WAIT_RESPONSE: begin
                    if (destination_response_valid && destination_response_ready) begin
                        response_readdata_q <= destination_response_readdata;
                        response_error_q <= destination_response_error;
                        response_toggle <= destination_request_seen;
                        destination_state <= DEST_IDLE;
                    end
                end
                default: destination_state <= DEST_IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
