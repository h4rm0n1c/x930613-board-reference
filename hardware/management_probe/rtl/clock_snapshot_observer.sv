// Finite lab observer: read documented registers 0..23 once, then stop.
// Only known N7/P7 clock bus is driven, low/release. No parameter-data write.
module clock_snapshot_observer #(
    parameter integer PAD_COUNT = 563,
    parameter integer BOOT_TICKS = 16777216,
    parameter integer GAP_TICKS = 125000,
    parameter integer PHASE_CYCLES = 625
) (
    input wire board_clk125,
    input wire [PAD_COUNT-1:0] pads,
    inout wire idt_scl, inout wire idt_sda,
    output wire led0
);
    (* preserve, noprune *) reg [PAD_COUNT-1:0] observed = {PAD_COUNT{1'b0}};
    reg [26:0] heartbeat = 0;
    reg [31:0] boot = 0, gap = 0;
    reg [4:0] selected = 0;
    wire boot_done = boot == 32'(BOOT_TICKS-1);
    wire [31:0] results [0:23];
    always @(posedge board_clk125) begin
        observed <= pads;
        heartbeat <= heartbeat + 1'b1;
        if (!boot_done) boot <= boot + 1'b1;
        if (boot_done && selected < 24) begin
            if (results[selected][2] || results[selected][4]) begin
                if (gap == 32'(GAP_TICKS-1)) begin
                    selected <= selected + 1'b1; gap <= 0;
                end else gap <= gap + 1'b1;
            end
        end
    end
    assign led0 = heartbeat[26];
    genvar r;
    generate for (r=0;r<24;r=r+1) begin: readers
        idt8n4q001_read #(.QUARTER_CYCLES(PHASE_CYCLES),
            .REGISTER_POINTER(8'(r))) reader(
            .clk(board_clk125),.reset_n(boot_done),.launch(selected==5'(r)),
            .scl(idt_scl),.sda(idt_sda),.status(results[r]),.pads());
    end endgenerate
    // Three independently addressed, read-only 288-bit reports. Header:
    // 434c = clock, 02 = format, final byte = completed-attempt count (24).
    wire [31:0] header = {16'h434c,8'h02,3'b0,selected};
    wire [287:0] report0 = {header,results[7],results[6],results[5],results[4],
        results[3],results[2],results[1],results[0]};
    wire [287:0] report1 = {header,results[15],results[14],results[13],results[12],
        results[11],results[10],results[9],results[8]};
    wire [287:0] report2 = {header,results[23],results[22],results[21],results[20],
        results[19],results[18],results[17],results[16]};
    altsource_probe #(.probe_width(288),.source_width(1),.instance_id("CLK0"),
        .source_initial_value("0"),.enable_metastability("NO")) probe0(
        .probe(report0),.source(),.source_clk(board_clk125),.source_ena(1'b0),.clr(1'b0));
    altsource_probe #(.probe_width(288),.source_width(1),.instance_id("CLK1"),
        .source_initial_value("0"),.enable_metastability("NO")) probe1(
        .probe(report1),.source(),.source_clk(board_clk125),.source_ena(1'b0),.clr(1'b0));
    altsource_probe #(.probe_width(288),.source_width(1),.instance_id("CLK2"),
        .source_initial_value("0"),.enable_metastability("NO")) probe2(
        .probe(report2),.source(),.source_clk(board_clk125),.source_ena(1'b0),.clr(1'b0));
endmodule
