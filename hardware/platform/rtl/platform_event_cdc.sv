`default_nettype none

// One-record asynchronous mailbox for the serialized runtime-retirement
// producer. The record remains stable until the destination event queue has
// space and acknowledges it; request and acknowledgment toggles cross through
// identified two-register synchronizers.
module platform_event_cdc (
    input  wire        source_clk,
    input  wire        source_reset_n,
    input  wire        source_valid,
    output wire        source_ready,
    input  wire [63:0] source_record,

    input  wire        destination_clk,
    input  wire        destination_reset_n,
    output wire        destination_valid,
    input  wire        destination_ready,
    output wire [63:0] destination_record
);
    reg request_toggle;
    reg acknowledgment_toggle;
    wire combined_reset_n = source_reset_n && destination_reset_n;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg source_reset_sync1, source_reset_sync2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg destination_reset_sync1, destination_reset_sync2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg request_sync1, request_sync2;
    (* altera_attribute = {"-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON"} *)
    reg acknowledgment_sync1, acknowledgment_sync2;
    reg [63:0] held_record;

    wire source_domain_reset_n = source_reset_sync2;
    wire destination_domain_reset_n = destination_reset_sync2;
    wire source_busy = request_toggle != acknowledgment_sync2;
    wire destination_pending = request_sync2 != acknowledgment_toggle;

    assign source_ready = source_domain_reset_n && !source_busy;
    assign destination_valid = destination_domain_reset_n && destination_pending;
    assign destination_record = held_record;

    // Assert both domains asynchronously when either endpoint resets, but
    // release each domain only on its own clock. This prevents the source
    // reset from becoming an unsynchronized data/valid path into PCIe logic.
    always @(posedge source_clk or negedge combined_reset_n) begin
        if (!combined_reset_n) begin
            source_reset_sync1 <= 1'b0;
            source_reset_sync2 <= 1'b0;
        end else begin
            source_reset_sync1 <= 1'b1;
            source_reset_sync2 <= source_reset_sync1;
        end
    end

    always @(posedge destination_clk or negedge combined_reset_n) begin
        if (!combined_reset_n) begin
            destination_reset_sync1 <= 1'b0;
            destination_reset_sync2 <= 1'b0;
        end else begin
            destination_reset_sync1 <= 1'b1;
            destination_reset_sync2 <= destination_reset_sync1;
        end
    end

    always @(posedge source_clk or negedge source_domain_reset_n) begin
        if (!source_domain_reset_n) begin
            request_toggle <= 1'b0;
            acknowledgment_sync1 <= 1'b0;
            acknowledgment_sync2 <= 1'b0;
        end else begin
            acknowledgment_sync1 <= acknowledgment_toggle;
            acknowledgment_sync2 <= acknowledgment_sync1;
            if (source_valid && source_ready) begin
                held_record <= source_record;
                request_toggle <= ~request_toggle;
            end
        end
    end

    always @(posedge destination_clk or negedge destination_domain_reset_n) begin
        if (!destination_domain_reset_n) begin
            acknowledgment_toggle <= 1'b0;
            request_sync1 <= 1'b0;
            request_sync2 <= 1'b0;
        end else begin
            request_sync1 <= request_toggle;
            request_sync2 <= request_sync1;
            if (destination_valid && destination_ready)
                acknowledgment_toggle <= request_sync2;
        end
    end
endmodule

`default_nettype wire
