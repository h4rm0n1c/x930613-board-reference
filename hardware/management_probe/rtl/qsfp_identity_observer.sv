`default_nettype none
// One finite identity capture on the confirmed NIC/QSFP0 management pins.
// No page/control/data writes. Source selector affects frozen report data only.
module qsfp_identity_observer #(
    parameter integer PAD_COUNT=563,
    parameter integer BOOT_TICKS=125000000,
    parameter integer PHASE_TICKS=6250,
    parameter integer DEADLINE_TICKS=12500000
)(
    input wire board_clk125,
    input wire [PAD_COUNT-1:0] pads,
    inout wire bus_scl,bus_sda,
    output wire led0
);
    (* preserve,noprune *) reg [PAD_COUNT-1:0] observed=0;
    reg [26:0] heartbeat=0;
    reg [31:0] boot=0;
    reg [1:0] state=0;
    reg [7:0] index=0,count=0;
    reg failed=0,flat_memory=0;
    reg [7:0] identifier=0;
    reg [1791:0] snapshot=0; // 112 16-bit records; unused records remain zero.
    wire reset_n=boot==32'(BOOT_TICKS-1);
    wire [7:0] pointer=index<3 ? index : index==3 || index==100 ? 8'd127 :
        index==101 ? 8'd2 : index==102 ? 8'd0 : index+8'd124;
    wire request_ready,response_valid,response_stop,scl_low,sda_low;
    wire [15:0] response_data;
    wire [3:0] response_error;
    wire bad_guard=(index==0 && response_data[7:0]!=8'h0d && response_data[7:0]!=8'h11) ||
        (index==2 && response_data[0]) ||
        ((index==3 || index==100) && !flat_memory && response_data[7:0]!=0) ||
        (index==101 && (response_data[0] || response_data[2]!=flat_memory)) ||
        (index==102 && response_data[7:0]!=identifier);
    assign bus_scl=scl_low ? 1'b0 : 1'bz;
    assign bus_sda=sda_low ? 1'b0 : 1'bz;
    assign led0=heartbeat[26];
    board_sensor_read #(.PHASE_TICKS(PHASE_TICKS),.DEADLINE_TICKS(DEADLINE_TICKS),
        .QSFP_IDENTITY_ONLY(1)) reader(
        .clk(board_clk125),.reset_n(reset_n),.request_valid(state==1),
        .request_ready(request_ready),.request_address(7'h50),.request_register(pointer),
        .request_word(1'b0),.response_valid(response_valid),.response_ready(state==2),
        .response_data(response_data),.response_error(response_error),.response_stop(response_stop),
        .scl_in(bus_scl),.sda_in(bus_sda),.scl_low(scl_low),.sda_low(sda_low));
    always @(posedge board_clk125) begin
        observed<=pads;heartbeat<=heartbeat+1'b1;
        if(!reset_n) boot<=boot+1'b1;
        case(state)
            0: if(reset_n) state<=1;
            1: if(request_ready) state<=2;
            2: if(response_valid) begin
                snapshot[index*16 +: 16]<={3'b100,response_stop,response_error,response_data[7:0]};
                count<=index+1'b1;
                if(index==0) identifier<=response_data[7:0];
                if(index==2) flat_memory<=response_data[2];
                if(response_error!=0 || !response_stop || bad_guard) begin failed<=1;state<=3;end
                else if(index==102) state<=3;
                else begin index<=index+1'b1;state<=1;end
            end
            default: state<=3;
        endcase
    end
    wire [7:0] page;
    wire [255:0] metadata={128'b0,32'd103,24'b0,count,30'b0,failed,state==3,32'h31444951};
    wire [255:0] payload=page==0 ? metadata :
        page<=7 ? snapshot[(page-1)*256 +: 256] : 256'b0;
    altsource_probe #(.probe_width(288),.source_width(8),.instance_id("QSID"),
        .source_initial_value("0"),.enable_metastability("NO")) report_probe(
        .probe({16'h5149,8'h01,page,payload}),.source(page),
        .source_clk(board_clk125),.source_ena(1'b1),.clr(1'b0));
endmodule
`default_nettype wire
