`default_nettype none

// One outstanding, read-only DDR page-map query across PCIe and DDR clocks.
// The 20-bit page is held stable for the request toggle handshake and the
// result is held until the PCIe-side consumer accepts it. Either reset cancels
// an in-flight query; it never changes the DDR bitmap.
module ddr_page_probe_cdc (
    input  wire        source_clk,
    input  wire        source_reset_n,
    input  wire        source_valid,
    output wire        source_ready,
    input  wire [19:0] source_page,
    output wire        source_response_valid,
    input  wire        source_response_ready,
    output wire        source_response_bad,

    input  wire        destination_clk,
    input  wire        destination_reset_n,
    output wire        destination_valid,
    input  wire        destination_ready,
    output wire [19:0] destination_page,
    input  wire        destination_response_valid,
    input  wire        destination_response_bad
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
    reg response_sync1, response_sync2;

    reg request_toggle;
    reg response_toggle;
    reg response_seen;
    reg [19:0] held_page;
    reg held_response_bad;
    reg [1:0] destination_state;
    reg destination_request_seen;

    assign source_ready = source_release2 &&
                          (request_toggle == response_seen);
    assign source_response_valid = source_release2 &&
                                   (response_sync2 != response_seen);
    assign source_response_bad = held_response_bad;
    assign destination_valid = destination_release2 &&
                               (destination_state == DEST_REQUEST);
    assign destination_page = held_page;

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

    always @(posedge source_clk or negedge source_release2) begin
        if (!source_release2) begin
            request_toggle <= 1'b0;
            response_sync1 <= 1'b0;
            response_sync2 <= 1'b0;
            response_seen <= 1'b0;
            held_page <= 20'd0;
        end else begin
            response_sync1 <= response_toggle;
            response_sync2 <= response_sync1;
            if (source_valid && source_ready) begin
                held_page <= source_page;
                request_toggle <= ~request_toggle;
            end
            if (source_response_valid && source_response_ready)
                response_seen <= response_sync2;
        end
    end

    always @(posedge destination_clk or negedge destination_release2) begin
        if (!destination_release2) begin
            request_sync1 <= 1'b0;
            request_sync2 <= 1'b0;
            response_toggle <= 1'b0;
            destination_state <= DEST_IDLE;
            destination_request_seen <= 1'b0;
            held_response_bad <= 1'b0;
        end else begin
            request_sync1 <= request_toggle;
            request_sync2 <= request_sync1;
            case (destination_state)
                DEST_IDLE: begin
                    if (request_sync2 != destination_request_seen)
                        destination_state <= DEST_REQUEST;
                end
                DEST_REQUEST: begin
                    if (destination_valid && destination_ready) begin
                        destination_request_seen <= request_sync2;
                        destination_state <= DEST_WAIT_RESPONSE;
                    end
                end
                DEST_WAIT_RESPONSE: begin
                    if (destination_response_valid) begin
                        held_response_bad <= destination_response_bad;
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
