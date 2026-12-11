`default_nettype none
// Lane-local packet admission. This does not arm/reset a physical transmitter.
// The independent board policy must grant permission before PCS IDLEs can run;
// packet admission then additionally waits for consecutive block-lock samples.
// Async inhibit asserts even with a stopped lane clock; release is synchronized.
module ethernet_lane_guard #(
    parameter integer LOCK_CYCLES=64
)(
    input wire clk,reset_n,
    input wire permission_async,phy_ready_async,clock_live_async,
    input wire block_lock,
    output wire lane_reset_n,permission_ready,traffic_allowed,
    output reg [31:0] link_up_events,link_down_events
);
    localparam integer LOCK_WIDTH=(LOCK_CYCLES<2)?1:$clog2(LOCK_CYCLES+1);
    initial if(LOCK_CYCLES<1) $fatal(1,"Invalid Ethernet lock qualification");
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg reset_sync1,reset_sync2;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg run_sync1,run_sync2;
    reg [LOCK_WIDTH-1:0] locked_cycles;
    reg qualified,previous_active;
    wire run_reset_n=lane_reset_n && permission_async && phy_ready_async && clock_live_async;
    assign lane_reset_n=reset_sync2;
    assign permission_ready=run_sync2;
    // run_sync2 clears asynchronously on inhibit, including with a stopped
    // lane clock. Do not also feed the raw monitor-domain inhibit into every
    // packet datapath: its release would bypass the synchronized run gate.
    assign traffic_allowed=run_sync2 && qualified && block_lock;
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin reset_sync1<=0;reset_sync2<=0;end
        else begin reset_sync1<=1;reset_sync2<=reset_sync1;end
    end
    always @(posedge clk or negedge run_reset_n) begin
        if(!run_reset_n) begin run_sync1<=0;run_sync2<=0;end
        else begin run_sync1<=1;run_sync2<=run_sync1;end
    end
    // Inhibit clears qualification while the clock is stopped too. A short
    // permission interruption cannot resurrect the previous packet session.
    always @(posedge clk or negedge run_sync2) begin
        if(!run_sync2) begin locked_cycles<=0;qualified<=0;end
        else if(!block_lock) begin locked_cycles<=0;qualified<=0;end
        else if(!qualified) begin
            if(locked_cycles==LOCK_WIDTH'(LOCK_CYCLES-1)) qualified<=1;
            else locked_cycles<=locked_cycles+1'b1;
        end
    end
    // These count transitions observed by the lane clock, not every monitor-
    // domain fault while that clock is absent. Independent clock age remains
    // authoritative for stopped-clock diagnosis.
    always @(posedge clk or negedge lane_reset_n) begin
        if(!lane_reset_n) begin previous_active<=0;link_up_events<=0;link_down_events<=0;end
        else begin
            previous_active<=traffic_allowed;
            if(traffic_allowed && !previous_active && link_up_events!=32'hffffffff)
                link_up_events<=link_up_events+1'b1;
            if(!traffic_allowed && previous_active && link_down_events!=32'hffffffff)
                link_down_events<=link_down_events+1'b1;
        end
    end
endmodule
`default_nettype wire
