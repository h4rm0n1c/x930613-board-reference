// Temporary peripheral probe. Only documented IDT N7/P7 may be driven low.
// Three single-shot register0 reads, no data writes, clock programming or retry.
module clock_read_observer #(
    parameter integer PAD_COUNT = 563,
    parameter integer BOOT_TICKS = 16777216,
    parameter integer GAP_TICKS = 125000,
    parameter integer FAST_PHASE = 625,
    parameter integer MID_PHASE = 6250,
    parameter integer SLOW_PHASE = 62500
) (
    input wire board_clk125,
    input wire [PAD_COUNT-1:0] pads,
    inout wire idt_scl, inout wire idt_sda,
    output wire led0
);
    (* preserve, noprune *) reg [PAD_COUNT-1:0] observed = {PAD_COUNT{1'b0}};
    reg [26:0] heartbeat = 0;
    reg [31:0] boot = 0, gap = 0;
    reg [1:0] selected = 0;
    wire boot_done = boot == 32'(BOOT_TICKS-1);
    wire [31:0] results [0:2];
    always @(posedge board_clk125) begin
        observed <= pads;
        heartbeat <= heartbeat + 1'b1;
        if (!boot_done) boot <= boot + 1'b1;
        if (boot_done && selected < 3) begin
            if (results[selected][2] || results[selected][4]) begin
                if (gap == 32'(GAP_TICKS-1)) begin selected <= selected + 1'b1; gap <= 0; end
                else gap <= gap + 1'b1;
            end
        end
    end
    assign led0 = heartbeat[26];
    idt8n4q001_read #(.QUARTER_CYCLES(FAST_PHASE)) fast_reader(
        .clk(board_clk125),.reset_n(boot_done),.launch(selected==0),
        .scl(idt_scl),.sda(idt_sda),.status(results[0]),.pads());
    idt8n4q001_read #(.QUARTER_CYCLES(MID_PHASE)) mid_reader(
        .clk(board_clk125),.reset_n(boot_done),.launch(selected==1),
        .scl(idt_scl),.sda(idt_sda),.status(results[1]),.pads());
    idt8n4q001_read #(.QUARTER_CYCLES(SLOW_PHASE)) slow_reader(
        .clk(board_clk125),.reset_n(boot_done),.launch(selected==2),
        .scl(idt_scl),.sda(idt_sda),.status(results[2]),.pads());
    wire [127:0] report = {16'h434c,8'h01,6'b0,selected,
                           results[2],results[1],results[0]};
    altsource_probe #(.probe_width(128),.source_width(1),.instance_id("CLRD"),
        .source_initial_value("0"),.enable_metastability("NO")) report_probe(
        .probe(report),.source(),.source_clk(board_clk125),.source_ena(1'b0),.clr(1'b0));
endmodule
