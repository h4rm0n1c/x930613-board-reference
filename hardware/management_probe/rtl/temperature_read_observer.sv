// Finite known-pin U5 probe. Fitted weak pulls on AW26/AV26 are reviewed
// separately. No START unless the bus is high. Read IDs before temperature.
module temperature_read_observer #(
    parameter integer PAD_COUNT=563,
    parameter integer BOOT_TICKS=16777216,
    parameter integer GAP_TICKS=125000,
    parameter integer PHASE_CYCLES=6250
) (
    input wire board_clk125,
    input wire [PAD_COUNT-1:0] pads,
    inout wire bus_scl, bus_sda,
    output wire led0
);
    (* preserve, noprune *) reg [PAD_COUNT-1:0] observed={PAD_COUNT{1'b0}};
    reg [26:0] heartbeat=0;
    reg [31:0] boot=0, gap=0;
    reg [3:0] selected=0;
    reg aborted=0, sampled=0;
    reg [1:0] initial_pads=0;
    wire boot_done=boot==32'(BOOT_TICKS-1);
    wire [31:0] results [0:7];
    wire identity_ok=results[0][2] && results[1][2] &&
        !(|results[0][7:3]) && !(|results[1][7:3]) &&
        results[0][15:8]==8'h55 &&
        (results[1][15:8]==8'h12 || results[1][15:8]==8'h13 || results[1][15:8]==8'h10);
    always @(posedge board_clk125) begin
        observed<=pads;
        heartbeat<=heartbeat+1'b1;
        if(!boot_done) boot<=boot+1'b1;
        if(boot_done && !sampled) begin
            sampled<=1; initial_pads<={bus_sda,bus_scl};
        end
        if(boot_done && selected<8) begin
            if(results[selected[2:0]][2] || results[selected[2:0]][4]) begin
                if(gap==32'(GAP_TICKS-1)) begin
                    gap<=0;
                    if((|results[selected[2:0]][5:3]) || (selected==1 && !identity_ok)) begin
                        aborted<=1; selected<=8;
                    end else selected<=selected+1'b1;
                end else gap<=gap+1'b1;
            end
        end
    end
    assign led0=heartbeat[26];
    genvar r;
    generate for(r=0;r<8;r=r+1) begin: readers
        localparam [7:0] POINTER=r==0 ? 8'hfe : r==1 ? 8'hff :
            r==2 ? 8'h03 : r==3 ? 8'h04 : r==4 ? 8'h00 :
            r==5 ? 8'h15 : r==6 ? 8'h01 : 8'h10;
        idt8n4q001_read #(.QUARTER_CYCLES(PHASE_CYCLES),
            .REGISTER_POINTER(POINTER),.SLAVE_ADDRESS(7'h4c)) reader(
            .clk(board_clk125),.reset_n(boot_done),.launch(selected==4'(r)),
            .scl(bus_scl),.sda(bus_sda),.status(results[r]),.pads());
    end endgenerate
    wire [287:0] report={16'h5535,8'h01,initial_pads,aborted,identity_ok,selected,
        results[7],results[6],results[5],results[4],results[3],results[2],results[1],results[0]};
    altsource_probe #(.probe_width(288),.source_width(1),.instance_id("U5RD"),
        .source_initial_value("0"),.enable_metastability("NO")) report_probe(
        .probe(report),.source(),.source_clk(board_clk125),.source_ena(1'b0),.clr(1'b0));
endmodule
