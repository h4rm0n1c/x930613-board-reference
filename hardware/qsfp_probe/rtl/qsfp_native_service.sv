`default_nettype none
// Experimental raw-PMA qualification peripheral, 4 KiB byte-addressed Avalon
// window. All control/read logic runs on the independent 125-MHz board clock.
// A board-reset input must NOT be replaced by per-lane or PCIe/PERST reset.
// PERST/host presence revokes TX permission through the dedicated policy.
module qsfp_native_service #(
    parameter [7:0] ROUTED_TX_MASK=8'h00,
    parameter integer TX_LEASE_CYCLES=125000000,
    parameter integer SNAPSHOT_TIMEOUT_CYCLES=125000,
    parameter integer CLOCK_TIMEOUT_CYCLES=125000,
    parameter integer CLOCK_WINDOW_CYCLES=16777216,
    parameter integer SNAPSHOT_FRESH_CYCLES=125000000,
    parameter integer PRBS_LOCK_WORDS=64
) (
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
    assign waitrequest=1'b0;
    wire command_write=write && address==12'h010 && byteenable==4'hf;
    wire start_rx=command_write && writedata==32'h52585354; // RXST
    wire stop=command_write && writedata==32'h53544f50;     // STOP
    wire arm_tx=command_write && writedata[31:8]==24'h41524d; // ARM + mask
    wire capture_command=command_write && writedata[31:8]==24'h534e41; // SNA + mask
    wire recognized=start_rx || stop || arm_tx || capture_command;
    wire [7:0] capture_requests={8{capture_command}} & writedata[7:0];
    wire rx_enabled,pll_reset_request,rx_reset_request;
    wire [7:0] armed_tx_mask,tx_reset_request,eligible_tx_mask,fault_mask;
    wire accepted,rejected,lease_expired,reconfig_busy;
    wire [31:0] fault_count,reject_count;
    wire [7:0] tx_clk,rx_clk,pll_locked,tx_cal_busy,rx_cal_busy;
    wire [7:0] rx_locked_data,rx_locked_ref,rx_signal_detect,tx_ready,rx_ready;
    wire [7:0] tx_analogreset,tx_digitalreset,rx_analogreset,rx_digitalreset;
    wire [639:0] tx_data,rx_data;
    qsfp_native_policy #(.ROUTED_TX_MASK(ROUTED_TX_MASK),.TX_LEASE_CYCLES(TX_LEASE_CYCLES)) policy(
        .clk(clk),.reset_n(reset_n),.host_present(host_present),.start_rx(start_rx),.stop(stop),.arm_tx(arm_tx),
        .requested_tx_mask(writedata[7:0]),.pll_locked_async(pll_locked),
        .tx_cal_busy_async(tx_cal_busy),.reconfig_busy_async(reconfig_busy),
        .rx_enabled(rx_enabled),.armed_tx_mask(armed_tx_mask),.pll_reset(pll_reset_request),
        .rx_reset(rx_reset_request),.tx_reset(tx_reset_request),.eligible_tx_mask(eligible_tx_mask),
        .accepted(accepted),.rejected(rejected),.lease_expired(lease_expired),
        .fault_mask(fault_mask),.fault_count(fault_count),.reject_count(reject_count));
    qsfp_native_frontend frontend(
        .monitor_clk(clk),.refclk(refclk),.pll_reset_request(pll_reset_request),
        .rx_reset_request(rx_reset_request),.tx_reset_request(tx_reset_request),
        .serial_rx(serial_rx),.serial_tx(serial_tx),.tx_data(tx_data),.rx_data(rx_data),
        .tx_clk(tx_clk),.rx_clk(rx_clk),.pll_locked(pll_locked),.tx_cal_busy(tx_cal_busy),
        .rx_cal_busy(rx_cal_busy),.rx_locked_data(rx_locked_data),.rx_locked_ref(rx_locked_ref),
        .rx_signal_detect(rx_signal_detect),.tx_ready(tx_ready),.rx_ready(rx_ready),
        .tx_analogreset(tx_analogreset),.tx_digitalreset(tx_digitalreset),
        .rx_analogreset(rx_analogreset),.rx_digitalreset(rx_digitalreset),.reconfig_busy(reconfig_busy));
    reg [63:0] uptime;
    reg [31:0] submitted_commands,malformed_writes,last_command;
    wire [7:0] capture_ready,capture_busy,capture_done,capture_valid,capture_timeout,capture_rejected;
    wire [7:0] rx_live,tx_live;
    wire [1535:0] lane_snapshot;
    wire [255:0] rx_age,tx_age,rx_edges,tx_edges,rx_sequence,tx_sequence;
    reg [7:0] published_valid,published_timeout;
    reg [511:0] published [0:7];
    reg [31:0] capture_sequence [0:7];
    reg [31:0] capture_rejects [0:7];
    wire [95:0] health_async;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg [95:0] health_sync1,health_sync2;
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin health_sync1<=0;health_sync2<=0;end
        else begin health_sync1<=health_async;health_sync2<=health_sync1;end
    end
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin uptime<=0;submitted_commands<=0;malformed_writes<=0;last_command<=0;end
        else begin
            uptime<=uptime+1'b1;
            if(write) begin
                last_command<=writedata;
                if(recognized) submitted_commands<=submitted_commands+1'b1;
                else if(malformed_writes!=32'hffffffff) malformed_writes<=malformed_writes+1'b1;
            end
        end
    end
    genvar lane;
    generate for(lane=0;lane<8;lane=lane+1) begin: lanes
        // Logical lane numbering follows source group/port indexing; physical
        // connector labels and DAC pair mapping remain to be measured.
        assign health_async[lane*12+:12]={rx_digitalreset[lane],tx_digitalreset[lane],
            rx_analogreset[lane],tx_analogreset[lane],rx_ready[lane],tx_ready[lane],
            rx_signal_detect[lane],rx_locked_ref[lane],rx_locked_data[lane],
            rx_cal_busy[lane],tx_cal_busy[lane],pll_locked[lane]};
        qsfp_lane_diagnostics #(.DATA_BITS(80),.LOCK_WORDS(PRBS_LOCK_WORDS),
            .SNAPSHOT_TIMEOUT_CYCLES(SNAPSHOT_TIMEOUT_CYCLES),
            .CLOCK_TIMEOUT_CYCLES(CLOCK_TIMEOUT_CYCLES),.CLOCK_WINDOW_CYCLES(CLOCK_WINDOW_CYCLES)) diagnostics(
            .reset_n(reset_n),.monitor_clk(clk),.tx_clk(tx_clk[lane]),.rx_clk(rx_clk[lane]),
            .tx_enable(tx_ready[lane]),.rx_enable(rx_ready[lane]),
            .tx_data(tx_data[lane*80+:80]),.rx_data(rx_data[lane*80+:80]),.capture(capture_requests[lane]),
            .capture_ready(capture_ready[lane]),.capture_busy(capture_busy[lane]),
            .capture_done(capture_done[lane]),.capture_valid(capture_valid[lane]),
            .capture_timed_out(capture_timeout[lane]),.capture_rejected(capture_rejected[lane]),
            .snapshot(lane_snapshot[lane*192+:192]),
            .rx_clock_live(rx_live[lane]),.tx_clock_live(tx_live[lane]),
            .rx_clock_age(rx_age[lane*32+:32]),.tx_clock_age(tx_age[lane*32+:32]),
            .rx_window_edges(rx_edges[lane*32+:32]),.tx_window_edges(tx_edges[lane*32+:32]),
            .rx_window_sequence(rx_sequence[lane*32+:32]),.tx_window_sequence(tx_sequence[lane*32+:32]));
        always @(posedge clk or negedge reset_n) begin
            if(!reset_n) begin
                published[lane]<=0;published_valid[lane]<=0;published_timeout[lane]<=0;
                capture_sequence[lane]<=0;capture_rejects[lane]<=0;
            end else begin
                if(capture_rejected[lane] && capture_rejects[lane]!=32'hffffffff)
                    capture_rejects[lane]<=capture_rejects[lane]+1'b1;
                if(capture_requests[lane] && capture_ready[lane]) begin
                    capture_sequence[lane]<=capture_sequence[lane]+1'b1;
                    published[lane]<=0;published_valid[lane]<=0;published_timeout[lane]<=0;
                end else if(capture_done[lane]) begin
                    published_valid[lane]<=capture_valid[lane];
                    published_timeout[lane]<=capture_timeout[lane];
                    published[lane]<={32'd0,uptime,20'd0,health_sync2[lane*12+:12],
                        tx_sequence[lane*32+:32],rx_sequence[lane*32+:32],
                        tx_edges[lane*32+:32],rx_edges[lane*32+:32],
                        tx_age[lane*32+:32],rx_age[lane*32+:32],lane_snapshot[lane*192+:192]};
                end
            end
        end
    end endgenerate
    reg [31:0] read_value;
    integer selected_lane;
    reg [63:0] capture_age;
    always @* begin
        read_value=0;selected_lane=0;capture_age=0;
        if(address[1:0]==0) begin
            if(address[11:8]>=1 && address[11:8]<=8) begin
                selected_lane=int'(address[11:8])-1;
                capture_age=uptime-published[selected_lane][479:416];
                if(address[7:6]==2'b01)
                    read_value=published[selected_lane][int'(address[5:2])*32+:32];
                else case(address[7:2])
                    0: read_value={21'd0,
                        (published_valid[selected_lane] && rx_live[selected_lane] && capture_age<64'(SNAPSHOT_FRESH_CYCLES)),
                        1'b0,rx_enabled,eligible_tx_mask[selected_lane],armed_tx_mask[selected_lane],
                        tx_live[selected_lane],rx_live[selected_lane],capture_ready[selected_lane],
                        capture_busy[selected_lane],published_timeout[selected_lane],published_valid[selected_lane]};
                    1: read_value=capture_sequence[selected_lane];
                    2: read_value=capture_rejects[selected_lane];
                    4: read_value=(capture_age>64'hffffffff)?32'hffffffff:capture_age[31:0];
                    5: read_value={20'd0,health_sync2[selected_lane*12+:12]};
                    default: read_value=0;
                endcase
            end else case(address)
                12'h000:read_value=32'h3154414e; // NAT1
                12'h004:read_value=1; // Experimental native interface revision
                12'h008:read_value=32'h00000008; // Eight raw lanes, not Ethernet ports
                12'h00c:read_value=125000000;
                12'h014:read_value={7'd0,host_present,8'd0,fault_mask,armed_tx_mask};
                12'h018:read_value={30'd0,lease_expired,rx_enabled};
                12'h01c:read_value={24'd0,eligible_tx_mask};
                12'h020:read_value={24'd0,ROUTED_TX_MASK};
                12'h024:read_value=submitted_commands;
                12'h028:read_value=malformed_writes;
                12'h02c:read_value=reject_count;
                12'h030:read_value=fault_count;
                12'h034:read_value=last_command;
                12'h038:read_value=uptime[31:0];
                12'h03c:read_value=uptime[63:32];
                12'h060:read_value=10312500; // kbit/s per lane
                12'h064:read_value=80; // Raw parallel word bits
                12'h068:read_value=128; // Source cycles per heartbeat edge
                12'h06c:read_value=32'(CLOCK_WINDOW_CYCLES);
                12'h070:read_value=32'(SNAPSHOT_TIMEOUT_CYCLES);
                12'h074:read_value=32'(TX_LEASE_CYCLES);
                12'h078:read_value=32'(SNAPSHOT_FRESH_CYCLES);
                12'h07c:read_value=32'(CLOCK_TIMEOUT_CYCLES);
                default:read_value=0;
            endcase
        end
    end
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin readdata<=0;readdatavalid<=0;end
        else begin readdatavalid<=read;readdata<=read?read_value:32'd0;end
    end
endmodule
`default_nettype wire
