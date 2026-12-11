// Temporary four-attempt observer: both documented QSFP pairs, both orientations.
// Only the four corroborated management pads may be pulled low. No other bus I/O.
module qsfp_current_read_observer #(
    parameter integer PAD_COUNT = 561
) (
    input wire board_clk125,
    input wire [PAD_COUNT-1:0] pads,
    inout wire [1:0] qsfp0_pair,
    inout wire [1:0] qsfp1_pair,
    output wire led0
);
    (* preserve, noprune *) reg [PAD_COUNT-1:0] observed = {PAD_COUNT{1'b0}};
    reg [26:0] heartbeat = 0;
    reg [23:0] boot = 0;
    reg [2:0] selected = 0;
    reg [16:0] gap = 0;
    wire boot_done = &boot;
    wire [15:0] results [0:3];
    wire [3:0] scl_low, sda_low;
    always @(posedge board_clk125) begin
        observed <= pads;
        heartbeat <= heartbeat + 1'b1;
        if (!boot_done) boot <= boot + 1'b1;
        if (boot_done && selected < 4) begin
            if (results[selected[1:0]][15]) begin
                if (gap == 17'd125000) begin selected <= selected + 1'b1; gap <= 0; end
                else gap <= gap + 1'b1;
            end
        end
    end
    assign led0 = heartbeat[26];
    // Each controller has one launch and a hard deadline; attempts are serialized.
    qsfp_current_address_read q0_forward(
        .clk(board_clk125),.reset_n(boot_done),.launch(selected==0),
        .scl_in(qsfp0_pair[0]),.sda_in(qsfp0_pair[1]),
        .scl_low(scl_low[0]),.sda_low(sda_low[0]),.result(results[0]));
    qsfp_current_address_read q0_reverse(
        .clk(board_clk125),.reset_n(boot_done),.launch(selected==1),
        .scl_in(qsfp0_pair[1]),.sda_in(qsfp0_pair[0]),
        .scl_low(scl_low[1]),.sda_low(sda_low[1]),.result(results[1]));
    qsfp_current_address_read q1_forward(
        .clk(board_clk125),.reset_n(boot_done),.launch(selected==2),
        .scl_in(qsfp1_pair[0]),.sda_in(qsfp1_pair[1]),
        .scl_low(scl_low[2]),.sda_low(sda_low[2]),.result(results[2]));
    qsfp_current_address_read q1_reverse(
        .clk(board_clk125),.reset_n(boot_done),.launch(selected==3),
        .scl_in(qsfp1_pair[1]),.sda_in(qsfp1_pair[0]),
        .scl_low(scl_low[3]),.sda_low(sda_low[3]),.result(results[3]));
    assign qsfp0_pair[0] = (scl_low[0] || sda_low[1]) ? 1'b0 : 1'bz;
    assign qsfp0_pair[1] = (sda_low[0] || scl_low[1]) ? 1'b0 : 1'bz;
    assign qsfp1_pair[0] = (scl_low[2] || sda_low[3]) ? 1'b0 : 1'bz;
    assign qsfp1_pair[1] = (sda_low[2] || scl_low[3]) ? 1'b0 : 1'bz;
    // Fixed read-only report. The unused source has no route into control logic.
    wire [95:0] report = {16'h5152,8'h01,5'b0,selected,
                          results[3],results[2],results[1],results[0]};
    altsource_probe #(.probe_width(96),.source_width(1),.instance_id("QSRD"),
        .source_initial_value("0"),.enable_metastability("NO")) report_probe(
        .probe(report),.source(),.source_clk(board_clk125),.source_ena(1'b0),.clr(1'b0));
endmodule
