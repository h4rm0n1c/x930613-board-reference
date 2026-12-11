`default_nettype none
// Board-clock control + eight lane-clock reusable packet interfaces, with a
// bounded same-card DAC demonstration client. No DDR, GPIO or storage access.
module qsfp_packet_service #(
    parameter [7:0] ROUTED_TX_MASK=0,
    parameter integer TX_LEASE_CYCLES=125000000,
    parameter integer SNAPSHOT_TIMEOUT_CYCLES=125000,
    parameter integer CLOCK_TIMEOUT_CYCLES=125000,
    parameter integer CLOCK_WINDOW_CYCLES=16777216,
    parameter integer LOCK_CYCLES=64,
    parameter integer TEST_FRAMES=16
)(
    input wire clk,reset_n,host_present,refclk,
    input wire [7:0] serial_rx,
    output wire [7:0] serial_tx,
    input wire [11:0] address,
    input wire read,write,
    input wire [31:0] writedata,
    input wire [3:0] byteenable,
    output reg [31:0] readdata,
    output reg readdatavalid,
    output wire waitrequest
);
    assign waitrequest=0;
    wire cmd=write && address==12'h010 && byteenable==4'hf;
    wire start_rx=cmd && writedata==32'h52585354;
    wire stop=cmd && writedata==32'h53544f50;
    wire arm_tx=cmd && writedata[31:8]==24'h41524d;
    wire capture_cmd=cmd && writedata[31:8]==24'h534e41;
    wire test_cmd=cmd && writedata==32'h545354ff;
    wire recognized=start_rx || stop || arm_tx || capture_cmd || test_cmd;
    wire [7:0] requested_capture={8{capture_cmd}} & writedata[7:0];
    wire [7:0] capture;
    wire rx_enabled,pll_reset_request,rx_reset_request;
    wire [7:0] armed_tx_mask,tx_reset_request,eligible_tx_mask,fault_mask;
    wire accepted,rejected,lease_expired,reconfig_busy,fabric_clock_locked;
    wire [31:0] fault_count,reject_count;
    wire [7:0] lane_clk,pll_locked,tx_cal_busy,rx_cal_busy;
    wire [7:0] rx_locked_data,rx_locked_ref,rx_signal_detect,tx_ready,rx_ready;
    wire [7:0] tx_analogreset,tx_digitalreset,rx_analogreset,rx_digitalreset;
    wire [511:0] xgmii_txd,xgmii_rxd,tx_data,rx_data;
    wire [63:0] xgmii_txc,xgmii_rxc,tx_keep,rx_keep;
    wire [7:0] block_lock,idle_deleted,traffic_allowed,clock_live;
    wire [7:0] tx_valid,tx_last,tx_accept,tx_flush,rx_valid,rx_last,rx_abort,rx_accept;
    wire [255:0] clock_age,clock_edges,clock_sequence;
    wire [7:0] cap_ready,cap_busy,cap_done,cap_valid,cap_timeout,cap_rejected;
    wire [2815:0] packet_snapshot;
    qsfp_native_policy #(.ROUTED_TX_MASK(ROUTED_TX_MASK),.TX_LEASE_CYCLES(TX_LEASE_CYCLES)) policy(
        .clk(clk),.reset_n(reset_n),.host_present(host_present),.start_rx(start_rx),.stop(stop),.arm_tx(arm_tx),
        .requested_tx_mask(writedata[7:0]),.pll_locked_async(pll_locked & {8{fabric_clock_locked}}),
        .tx_cal_busy_async(tx_cal_busy),.reconfig_busy_async(reconfig_busy),
        .rx_enabled(rx_enabled),.armed_tx_mask(armed_tx_mask),.pll_reset(pll_reset_request),
        .rx_reset(rx_reset_request),.tx_reset(tx_reset_request),.eligible_tx_mask(eligible_tx_mask),
        .accepted(accepted),.rejected(rejected),.lease_expired(lease_expired),
        .fault_mask(fault_mask),.fault_count(fault_count),.reject_count(reject_count));
    qsfp_baser_frontend frontend(
        .monitor_clk(clk),.refclk(refclk),.pll_reset_request(pll_reset_request),
        .rx_reset_request(rx_reset_request),.tx_reset_request(tx_reset_request),
        .serial_rx(serial_rx),.serial_tx(serial_tx),.tx_data(xgmii_txd),.tx_control(xgmii_txc),
        .rx_data(xgmii_rxd),.rx_control(xgmii_rxc),.rx_block_lock(block_lock),.rx_idle_deleted(idle_deleted),
        .lane_clk(lane_clk),.pll_locked(pll_locked),.tx_cal_busy(tx_cal_busy),.rx_cal_busy(rx_cal_busy),
        .rx_locked_data(rx_locked_data),.rx_locked_ref(rx_locked_ref),.rx_signal_detect(rx_signal_detect),
        .tx_ready(tx_ready),.rx_ready(rx_ready),.tx_analogreset(tx_analogreset),
        .tx_digitalreset(tx_digitalreset),.rx_analogreset(rx_analogreset),.rx_digitalreset(rx_digitalreset),
        .reconfig_busy(reconfig_busy),.fabric_clock_locked(fabric_clock_locked));
    ethernet_packet_bank #(.LOCK_CYCLES(LOCK_CYCLES),.CLOCK_TIMEOUT_CYCLES(CLOCK_TIMEOUT_CYCLES),
        .CLOCK_WINDOW_CYCLES(CLOCK_WINDOW_CYCLES),.SNAPSHOT_TIMEOUT_CYCLES(SNAPSHOT_TIMEOUT_CYCLES)) bank(
        .reset_n(reset_n),.monitor_clk(clk),.lane_clk(lane_clk),.permission_async(~tx_reset_request),
        .phy_ready_async(tx_ready & rx_ready),.block_lock(block_lock),
        .tx_data(tx_data),.tx_keep(tx_keep),.tx_valid(tx_valid),.tx_last(tx_last),.tx_error(8'd0),
        .tx_ready(tx_accept),.tx_flush(tx_flush),.rx_data(rx_data),.rx_keep(rx_keep),
        .rx_valid(rx_valid),.rx_last(rx_last),.rx_abort(rx_abort),.rx_ready(rx_accept),
        .xgmii_rxd(xgmii_rxd),.xgmii_rxc(xgmii_rxc),.xgmii_txd(xgmii_txd),.xgmii_txc(xgmii_txc),
        .traffic_allowed(traffic_allowed),.clock_live(clock_live),.clock_age(clock_age),
        .clock_edges(clock_edges),.clock_sequence(clock_sequence),.capture(capture),
        .capture_ready(cap_ready),.capture_busy(cap_busy),.capture_done(cap_done),
        .capture_valid(cap_valid),.capture_timeout(cap_timeout),.capture_rejected(cap_rejected),
        .snapshot(packet_snapshot));
    reg [63:0] uptime;
    reg test_toggle,test_session;
    reg [31:0] test_rejects,malformed_writes,submitted_commands,last_command;
    wire [7:0] test_ack,test_active;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg [7:0] ack_sync1,ack_sync2,active_sync1,active_sync2,allowed_sync1,allowed_sync2;
    wire [7:0] test_pending={8{test_toggle}} ^ ack_sync2;
    wire test_accept=test_cmd && !test_session && test_pending==0 && active_sync2==0 && allowed_sync2==8'hff;
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            uptime<=0;test_toggle<=0;test_session<=0;test_rejects<=0;
            malformed_writes<=0;submitted_commands<=0;last_command<=0;
            ack_sync1<=0;ack_sync2<=0;active_sync1<=0;active_sync2<=0;allowed_sync1<=0;allowed_sync2<=0;
        end else begin
            uptime<=uptime+1'b1;
            ack_sync1<=test_ack;ack_sync2<=ack_sync1;active_sync1<=test_active;active_sync2<=active_sync1;
            allowed_sync1<=traffic_allowed;allowed_sync2<=allowed_sync1;
            if(stop) test_session<=0;
            else if(test_accept) begin test_toggle<=~test_toggle;test_session<=1;end
            if(test_cmd && !test_accept && test_rejects!=32'hffffffff) test_rejects<=test_rejects+1'b1;
            if(write) begin
                last_command<=writedata;
                if(recognized) submitted_commands<=submitted_commands+1'b1;
                else if(malformed_writes!=32'hffffffff) malformed_writes<=malformed_writes+1'b1;
            end
        end
    end
    wire [7:0] test_cap_ready,test_cap_busy,test_cap_done,test_cap_valid,test_cap_timeout,test_cap_rejected;
    assign capture=requested_capture & cap_ready & test_cap_ready;
    wire [1535:0] test_snapshot;
    reg [351:0] published_packet[0:7];
    reg [191:0] published_test[0:7];
    reg [7:0] published_valid,published_test_valid,published_timeout,published_test_timeout;
    reg [31:0] capture_sequence[0:7];
    reg [31:0] capture_reject_count[0:7];
    reg [63:0] captured_at[0:7];
    genvar lane;
    generate for(lane=0;lane<8;lane=lane+1) begin: lanes
        (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
        reg request_sync1,request_sync2,reset_sync1,reset_sync2,test_gate1,test_gate2;
        reg ack,test_start_accepted;
        // Request and session permission cross independently. Never consume a
        // request merely because its toggle arrived before the permission
        // synchronizer. A canceled/unavailable request must still drain with a
        // bounded rejected acknowledgement once this clock runs again.
        localparam integer START_WAIT_CYCLES=16;
        reg [3:0] start_wait;
        wire start_ready=test_gate2 && traffic_allowed[lane] &&
            !test_active[lane] && !tx_valid[lane];
        wire start_fire=request_sync2!=ack && start_ready;
        wire [31:0] sent,received,bad,aborts,result;
        wire test_rejected;
        assign test_ack[lane]=ack;
        wire test_gate_reset_n=reset_n && test_session && host_present;
        always @(posedge lane_clk[lane] or negedge test_gate_reset_n) begin
            if(!test_gate_reset_n) begin test_gate1<=0;test_gate2<=0;end
            else begin test_gate1<=1;test_gate2<=test_gate1;end
        end
        always @(posedge lane_clk[lane] or negedge reset_n) begin
            if(!reset_n) begin reset_sync1<=0;reset_sync2<=0;end
            else begin reset_sync1<=1;reset_sync2<=reset_sync1;end
        end
        always @(posedge lane_clk[lane] or negedge reset_sync2) begin
            if(!reset_sync2) begin request_sync1<=0;request_sync2<=0;ack<=0;test_start_accepted<=0;start_wait<=0;end
            else begin
                request_sync1<=test_toggle;request_sync2<=request_sync1;
                if(request_sync2!=ack) begin
                    if(start_ready || start_wait==4'(START_WAIT_CYCLES-1)) begin
                        ack<=request_sync2;test_start_accepted<=start_ready;start_wait<=0;
                    end else start_wait<=start_wait+1'b1;
                end else start_wait<=0;
            end
        end
        ethernet_frame_selftest #(.LANE(lane),.PEER(lane ^ 4),.FRAMES(TEST_FRAMES)) test_client(
            .clk(lane_clk[lane]),.reset_n(reset_sync2),
            .start(start_fire),
            .enable(traffic_allowed[lane]),.tx_flush(tx_flush[lane]),
            .tx_data(tx_data[lane*64+:64]),.tx_keep(tx_keep[lane*8+:8]),.tx_valid(tx_valid[lane]),
            .tx_last(tx_last[lane]),.tx_ready(tx_accept[lane]),.rx_data(rx_data[lane*64+:64]),
            .rx_keep(rx_keep[lane*8+:8]),.rx_valid(rx_valid[lane]),.rx_last(rx_last[lane]),
            .rx_abort(rx_abort[lane]),.rx_ready(rx_accept[lane]),.active(test_active[lane]),
            .start_rejected(test_rejected),.tx_frames(sent),.rx_frames(received),.rx_bad(bad),
            .aborts(aborts),.result_flags(result));
        clock_domain_snapshot #(.WIDTH(192),.TIMEOUT_CYCLES(SNAPSHOT_TIMEOUT_CYCLES)) test_health(
            .reset_n(reset_n),.monitor_clk(clk),.request(capture[lane]),
            .ready(test_cap_ready[lane]),.busy(test_cap_busy[lane]),.done(test_cap_done[lane]),
            .valid(test_cap_valid[lane]),.timed_out(test_cap_timeout[lane]),.rejected(test_cap_rejected[lane]),
            .snapshot(test_snapshot[lane*192+:192]),.sample_clk(lane_clk[lane]),
            .sample({29'd0,test_start_accepted,ack,test_rejected,aborts,bad,received,sent,result}));
        always @(posedge clk or negedge reset_n) begin
            if(!reset_n) begin
                published_packet[lane]<=0;published_test[lane]<=0;published_valid[lane]<=0;
                published_test_valid[lane]<=0;published_timeout[lane]<=0;published_test_timeout[lane]<=0;
                capture_sequence[lane]<=0;capture_reject_count[lane]<=0;captured_at[lane]<=0;
            end else begin
                if(capture[lane] && cap_ready[lane] && test_cap_ready[lane]) begin
                    capture_sequence[lane]<=capture_sequence[lane]+1'b1;
                    published_valid[lane]<=0;published_test_valid[lane]<=0;
                    published_timeout[lane]<=0;published_test_timeout[lane]<=0;
                end
                if(requested_capture[lane] && !capture[lane] && capture_reject_count[lane]!=32'hffffffff)
                    capture_reject_count[lane]<=capture_reject_count[lane]+1'b1;
                if(cap_done[lane]) begin
                    published_packet[lane]<=packet_snapshot[lane*352+:352];
                    published_valid[lane]<=cap_valid[lane];published_timeout[lane]<=cap_timeout[lane];
                    captured_at[lane]<=uptime;
                end
                if(test_cap_done[lane]) begin
                    published_test[lane]<=test_snapshot[lane*192+:192];
                    published_test_valid[lane]<=test_cap_valid[lane];published_test_timeout[lane]<=test_cap_timeout[lane];
                end
            end
        end
    end endgenerate
    reg [31:0] value;
    integer selected,word_index;
    always @* begin
        value=0;selected=0;word_index=0;
        if(address[1:0]==0) begin
            if(address[11:8]>=1 && address[11:8]<=8) begin
                selected=int'(address[11:8])-1;word_index=int'(address[7:2]);
                if(word_index>=16 && word_index<=26) value=published_packet[selected][(word_index-16)*32+:32];
                else if(word_index>=32 && word_index<=37) value=published_test[selected][(word_index-32)*32+:32];
                else case(word_index)
                    0:value={20'd0,allowed_sync2[selected],clock_live[selected],test_pending[selected],active_sync2[selected],
                        test_cap_rejected[selected],cap_rejected[selected],test_cap_busy[selected],cap_busy[selected],
                        published_test_timeout[selected],published_timeout[selected],published_test_valid[selected],published_valid[selected]};
                    1:value=capture_sequence[selected];
                    2:value=clock_age[selected*32+:32];
                    3:value=clock_edges[selected*32+:32];
                    4:value=clock_sequence[selected*32+:32];
                    5:value=captured_at[selected][31:0];
                    6:value=captured_at[selected][63:32];
                    7:value=capture_reject_count[selected];
                    default:value=0;
                endcase
            end else case(address)
                12'h000:value=32'h31544b50; // PKT1
                12'h004:value=1;
                12'h008:value=8;
                12'h00c:value=125000000;
                12'h014:value={7'd0,host_present,8'd0,fault_mask,armed_tx_mask};
                12'h018:value={30'd0,lease_expired,rx_enabled};
                12'h01c:value={24'd0,eligible_tx_mask};
                12'h020:value={24'd0,ROUTED_TX_MASK};
                12'h024:value=submitted_commands;
                12'h028:value=malformed_writes;
                12'h02c:value=reject_count;
                12'h030:value=fault_count;
                12'h034:value=last_command;
                12'h038:value=uptime[31:0];
                12'h03c:value=uptime[63:32];
                12'h040:value=test_rejects;
                12'h044:value={15'd0,test_session,test_pending,active_sync2};
                12'h048:value={24'd0,allowed_sync2};
                12'h04c:value={31'd0,test_toggle};
                12'h060:value=10312500;
                12'h064:value=64;
                12'h068:value=32'(TEST_FRAMES);
                12'h06c:value=32'(CLOCK_WINDOW_CYCLES);
                12'h070:value=32'(SNAPSHOT_TIMEOUT_CYCLES);
                12'h074:value=32'(TX_LEASE_CYCLES);
                default:value=0;
            endcase
        end
    end
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin readdata<=0;readdatavalid<=0;end
        else begin readdata<=read?value:32'd0;readdatavalid<=read;end
    end
endmodule
`default_nettype wire
