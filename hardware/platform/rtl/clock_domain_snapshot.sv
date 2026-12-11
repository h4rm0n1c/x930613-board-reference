`default_nettype none
// One outstanding coherent snapshot across unrelated clocks. Common reset is
// required at both ends; do not connect a lane-only/PCS reset to reset_n.
// The monitor clock must remain running, with reset deasserted synchronously.
//
// Timeout reports failure once but retains ownership of the outstanding request
// until its acknowledgement arrives. A late reply is discarded, then another
// request is permitted. A stopped source therefore cannot mislabel old data as
// a new capture or prevent independent lanes/services from being queried.
//
// The held data bundle has SETTLE_CYCLES additional monitor periods after the
// synchronized acknowledgement. Integration MUST constrain its physical delay
// to that interval; this RTL test alone is not CDC/timing signoff. A successful
// snapshot is data as of the capture, not evidence the source clock still runs.
module clock_domain_snapshot #(
    parameter integer WIDTH=192,
    parameter integer TIMEOUT_CYCLES=125000,
    parameter integer SETTLE_CYCLES=4
) (
    input wire reset_n,
    input wire monitor_clk, request,
    output wire ready,
    output reg busy, done, valid, timed_out, rejected,
    output reg [WIDTH-1:0] snapshot,
    input wire sample_clk,
    input wire [WIDTH-1:0] sample
);
    localparam integer TIMER_WIDTH=(TIMEOUT_CYCLES<2)?1:$clog2(TIMEOUT_CYCLES);
    localparam integer SETTLE_WIDTH=(SETTLE_CYCLES<2)?1:$clog2(SETTLE_CYCLES+1);
    initial if(WIDTH<1 || TIMEOUT_CYCLES<2 || SETTLE_CYCLES<2)
        $fatal(1,"invalid snapshot parameters");
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg sample_reset_sync1,sample_reset_sync2;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg request_sync1,request_sync2,ack_sync1,ack_sync2;
    reg request_toggle,ack_toggle;
    (* preserve *) reg [WIDTH-1:0] held_sample;
    reg [TIMER_WIDTH-1:0] timer;
    reg [SETTLE_WIDTH-1:0] settling;
    reg expired;
    assign ready=!busy;
    always @(posedge sample_clk or negedge reset_n) begin
        if(!reset_n) begin sample_reset_sync1<=0;sample_reset_sync2<=0;end
        else begin sample_reset_sync1<=1;sample_reset_sync2<=sample_reset_sync1;end
    end
    always @(posedge sample_clk or negedge sample_reset_sync2) begin
        if(!sample_reset_sync2) begin
            request_sync1<=0;request_sync2<=0;ack_toggle<=0;held_sample<=0;
        end else begin
            request_sync1<=request_toggle;request_sync2<=request_sync1;
            if(request_sync2!=ack_toggle) begin
                held_sample<=sample;
                ack_toggle<=request_sync2;
            end
        end
    end
    always @(posedge monitor_clk or negedge reset_n) begin
        if(!reset_n) begin ack_sync1<=0;ack_sync2<=0;end
        else begin ack_sync1<=ack_toggle;ack_sync2<=ack_sync1;end
    end
    always @(posedge monitor_clk or negedge reset_n) begin
        if(!reset_n) begin
            request_toggle<=0;busy<=0;done<=0;valid<=0;timed_out<=0;
            rejected<=0;snapshot<=0;timer<=0;settling<=0;expired<=0;
        end else begin
            done<=0;rejected<=0;
            if(request) begin
                if(busy) rejected<=1;
                else begin
                    request_toggle<=~request_toggle;busy<=1;
                    valid<=0;timed_out<=0;snapshot<=0;
                    timer<=0;settling<=0;expired<=0;
                end
            end
            if(busy) begin
                if(!expired) begin
                    if(timer==TIMER_WIDTH'(TIMEOUT_CYCLES-1)) begin
                        expired<=1;timed_out<=1;done<=1;valid<=0;snapshot<=0;
                    end else timer<=timer+1'b1;
                end
                if(ack_sync2==request_toggle) begin
                    if(expired) begin busy<=0;settling<=0;end
                    else if(timer!=TIMER_WIDTH'(TIMEOUT_CYCLES-1)) begin
                        if(settling==SETTLE_WIDTH'(SETTLE_CYCLES-1)) begin
                            snapshot<=held_sample;valid<=1;done<=1;busy<=0;
                        end else settling<=settling+1'b1;
                    end
                end
            end
        end
    end
endmodule
`default_nettype wire
