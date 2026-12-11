// Input-only board observer. Source writes select frozen report pages only.
module passive_activity_observer (
    input wire board_clk125,
    input wire [564:0] pads,
    output wire led0
);
    wire [18:0] detail;
    assign detail[0] = pads[149]; // AK6
    assign detail[1] = pads[206]; // AM34
    assign detail[2] = pads[231]; // AN30
    assign detail[3] = pads[235]; // AN34
    assign detail[4] = pads[254]; // AP34
    assign detail[5] = pads[276]; // AR34
    assign detail[6] = pads[434]; // J6
    assign detail[7] = pads[446]; // J22
    assign detail[8] = pads[461]; // K22
    assign detail[9] = pads[503]; // N20
    assign detail[10] = pads[560]; // AW26
    assign detail[11] = pads[561]; // AV26
    assign detail[12] = pads[562]; // N7
    assign detail[13] = pads[563]; // P7
    assign detail[14] = pads[27]; // AB24
    assign detail[15] = pads[37]; // AC24
    assign detail[16] = pads[16]; // AA25
    assign detail[17] = pads[28]; // AB25
    assign detail[18] = pads[564]; // AB28
    wire [7:0] page;
    wire [127:0] data;
    wire done;
    reg [26:0] heartbeat=0;
    always @(posedge board_clk125) heartbeat<=heartbeat+1'b1;
    assign led0=heartbeat[26];
    passive_activity_capture capture(.clk(board_clk125),.pads(pads),
        .detail(detail),.page(page),.data(data),.done(done));
    wire [159:0] report={16'h5041,8'h01,page,data};
    // Page selector feeds only the combinational read mux. No capture rearm,
    // output control, reset, clock selection or pin/pull configuration path.
    altsource_probe #(.probe_width(160),.source_width(8),.instance_id("PASC"),
        .source_initial_value("0"),.enable_metastability("NO")) report_probe(
        .probe(report),.source(page),.source_clk(board_clk125),.source_ena(1'b1),.clr(1'b0));
endmodule
