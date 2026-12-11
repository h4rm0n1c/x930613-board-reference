// Finite presence-only experiment on four corroborated I2C pairs.
// Seven fixed read addresses per bus, once each. No pointer or data writes.
module known_i2c_address_observer #(
    parameter integer PAD_COUNT = 557,
    parameter integer BOOT_TICKS = 16777216,
    parameter integer GAP_TICKS = 125000,
    parameter integer PHASE_TICKS = 1250,
    parameter integer DEADLINE_TICKS = 1250000
)(
    input wire board_clk125,
    input wire [PAD_COUNT-1:0] pads,
    inout wire [3:0] bus_scl, bus_sda,
    output wire led0
);
    (* preserve, noprune *) reg [PAD_COUNT-1:0] observed = '0;
    reg [26:0] heartbeat = 0;
    reg [31:0] boot = 0, gap = 0;
    reg [4:0] selected = 0;
    reg [3:0] blocked = 0;
    reg [27:0] skipped = 0;
    wire boot_done = boot == 32'(BOOT_TICKS-1);
    wire [15:0] raw_result [0:27];
    wire [15:0] results [0:27];
    wire [27:0] scl_low, sda_low;
    function automatic [6:0] address_for(input integer slot);
        case (slot)
            0: address_for=7'h41; // INA219 community address, straps unverified
            1: address_for=7'h4c; // TMP411A fixed address
            2: address_for=7'h50; // QSFP module
            3: address_for=7'h51; // FRU community/Microsoft address
            4: address_for=7'h6a; // PCIe clock buffer
            5: address_for=7'h6e; // QSFP XO
            6: address_for=7'h77; // published FPGA management endpoint
            default: address_for=7'h77;
        endcase
    endfunction
    always @(posedge board_clk125) begin
        observed <= pads;
        heartbeat <= heartbeat + 1'b1;
        if (!boot_done) boot <= boot + 1'b1;
        if (boot_done && selected < 28) begin
            // Never replace the original failure report with a skip marker.
            if (blocked[selected/7] && !raw_result[selected][15])
                skipped[selected] <= 1;
            if (results[selected][15]) begin
                // NACK with STOP is benign. An uncertain bus stops further probes.
                if (!skipped[selected] && !results[selected][13])
                    blocked[selected/7] <= 1;
                if (gap == 32'(GAP_TICKS-1)) begin
                    selected <= selected + 1'b1; gap <= 0;
                end else gap <= gap + 1'b1;
            end
        end
    end
    assign led0=heartbeat[26];
    genvar k,b;
    generate for(k=0;k<28;k=k+1) begin: attempts
        localparam integer BUS=k/7;
        qsfp_current_address_read #(.SLAVE_ADDRESS(address_for(k%7)),
            .PHASE_TICKS(PHASE_TICKS),.DEADLINE_TICKS(DEADLINE_TICKS)) reader(
            .clk(board_clk125),.reset_n(boot_done),
            .launch(selected==5'(k) && !blocked[BUS]),
            .scl_in(bus_scl[BUS]),.sda_in(bus_sda[BUS]),
            .scl_low(scl_low[k]),.sda_low(sda_low[k]),.result(raw_result[k]));
        // Error7 is an observer skip, not an I2C transaction or a NACK.
        assign results[k]=skipped[k] ? 16'h8700 : raw_result[k];
    end
    for(b=0;b<4;b=b+1) begin: buses
        assign bus_scl[b]=(|scl_low[b*7+:7]) ? 1'b0 : 1'bz;
        assign bus_sda[b]=(|sda_low[b*7+:7]) ? 1'b0 : 1'bz;
    end endgenerate
    wire [447:0] result_bits;
    generate for(k=0;k<28;k=k+1) begin: pack_results
        assign result_bits[k*16+:16]=results[k];
    end endgenerate
    wire [31:0] header={16'h4932,8'h01,3'b0,selected};
    wire [7:0] bus_levels={bus_sda[3],bus_scl[3],bus_sda[2],bus_scl[2],
                         bus_sda[1],bus_scl[1],bus_sda[0],bus_scl[0]};
    wire [487:0] report={header,bus_levels,result_bits};
    altsource_probe #(.probe_width(488),.source_width(1),.instance_id("I2CR"),
        .source_initial_value("0"),.enable_metastability("NO")) probe(
        .probe(report),.source(),.source_clk(board_clk125),.source_ena(1'b0),.clr(1'b0));
endmodule
