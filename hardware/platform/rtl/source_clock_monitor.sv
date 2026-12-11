`default_nettype none
// Independent-domain clock activity/frequency observer. The source emits a
// divided toggle, never a wide asynchronous counter. Integration must choose
// HEARTBEAT_BITS so monitor sampling cannot alias successive toggles (at least
// four monitor periods per toggle interval, across supported clock limits).
//
// clock_live means recent fabric-clock activity only, NOT CDR lock or valid
// application data. Window frequency is relative to monitor_clk accuracy:
// source_Hz = window_edges * 2**(HEARTBEAT_BITS-1) * monitor_Hz / WINDOW_CYCLES.
// Synchronizer/window phase contributes roughly one edge of quantization.
// The monitor clock must run independently; common reset at both ends is
// required, and monitor reset deassertion must be synchronous at integration.
module source_clock_monitor #(
    parameter integer HEARTBEAT_BITS=8,
    parameter integer WINDOW_CYCLES=16777216,
    parameter integer TIMEOUT_CYCLES=125000
) (
    input wire reset_n,monitor_clk,sample_clk,
    output reg clock_live,
    output reg [31:0] age_cycles,
    output reg [31:0] window_edges,
    output reg [31:0] window_sequence
);
    localparam integer WINDOW_BITS=(WINDOW_CYCLES<2)?1:$clog2(WINDOW_CYCLES);
    initial if(HEARTBEAT_BITS<2 || HEARTBEAT_BITS>32 || WINDOW_CYCLES<2 || TIMEOUT_CYCLES<2)
        $fatal(1,"invalid clock monitor parameters");
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg sample_reset_sync1,sample_reset_sync2;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg heartbeat_sync1,heartbeat_sync2;
    reg [HEARTBEAT_BITS-1:0] heartbeat_counter;
    reg heartbeat_seen;
    reg [WINDOW_BITS-1:0] window_timer;
    reg [31:0] edges;
    wire edge_seen=heartbeat_sync2!=heartbeat_seen;
    wire [31:0] edges_next=(edge_seen && edges!=32'hffffffff) ? edges+1'b1 : edges;
    always @(posedge sample_clk or negedge reset_n) begin
        if(!reset_n) begin sample_reset_sync1<=0;sample_reset_sync2<=0;end
        else begin sample_reset_sync1<=1;sample_reset_sync2<=sample_reset_sync1;end
    end
    always @(posedge sample_clk or negedge sample_reset_sync2) begin
        if(!sample_reset_sync2) heartbeat_counter<=0;
        else heartbeat_counter<=heartbeat_counter+1'b1;
    end
    always @(posedge monitor_clk or negedge reset_n) begin
        if(!reset_n) begin heartbeat_sync1<=0;heartbeat_sync2<=0;end
        else begin
            heartbeat_sync1<=heartbeat_counter[HEARTBEAT_BITS-1];
            heartbeat_sync2<=heartbeat_sync1;
        end
    end
    always @(posedge monitor_clk or negedge reset_n) begin
        if(!reset_n) begin
            clock_live<=0;age_cycles<=32'hffffffff;heartbeat_seen<=0;
            edges<=0;window_timer<=0;window_edges<=0;window_sequence<=0;
        end else begin
            heartbeat_seen<=heartbeat_sync2;
            if(edge_seen) begin age_cycles<=0;clock_live<=1;end
            else begin
                if(age_cycles!=32'hffffffff) age_cycles<=age_cycles+1'b1;
                if(age_cycles>=32'(TIMEOUT_CYCLES-1)) clock_live<=0;
            end
            if(window_timer==WINDOW_BITS'(WINDOW_CYCLES-1)) begin
                window_edges<=edges_next;window_sequence<=window_sequence+1'b1;
                window_timer<=0;edges<=0;
            end else begin window_timer<=window_timer+1'b1;edges<=edges_next;end
        end
    end
endmodule
`default_nettype wire
