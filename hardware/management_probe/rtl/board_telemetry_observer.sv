`default_nettype none
// Finite lab wrapper: one complete sensor batch, read the real BRD1 aperture,
// freeze the report, withdraw the bus lease. Never transmit a peripheral data
// write. All non-management pads preserve the reviewed input-only plan.
module board_telemetry_observer #(
    parameter integer PAD_COUNT=563,
    parameter integer PHASE_TICKS=6250,
    parameter integer DEADLINE_TICKS=12500000,
    parameter integer POLL_CYCLES=125000000,
    parameter integer STARTUP_CYCLES=125000000,
    parameter integer STALE_CYCLES=250000000
)(
    input wire board_clk125,
    input wire [PAD_COUNT-1:0] pads,
    inout wire bus_scl,bus_sda,
    output wire led0
);
    (* preserve,noprune *) reg [PAD_COUNT-1:0] observed=0;
    reg [26:0] heartbeat=0;
    reg [1:0] state=0;
    reg [3:0] index=0;
    reg [511:0] snapshot=0;
    wire snapshot_ready=state==3;
    wire scl_low,sda_low,batch_done,temperature_valid,power_voltage_valid;
    wire [31:0] readdata;
    wire readdatavalid,waitrequest;
    wire unused=&{1'b0,temperature_valid,power_voltage_valid,waitrequest};
    assign bus_scl=scl_low ? 1'b0 : 1'bz;
    assign bus_sda=sda_low ? 1'b0 : 1'bz;
    assign led0=heartbeat[26];
    // One-way configuration reset release, independent of the PCIe reset.
    reg [3:0] reset_release=0;
    wire reset_n=reset_release[3];
    board_telemetry_peripheral #(.PHASE_TICKS(PHASE_TICKS),.DEADLINE_TICKS(DEADLINE_TICKS),
        .POLL_CYCLES(POLL_CYCLES),.STARTUP_CYCLES(STARTUP_CYCLES),.STALE_CYCLES(STALE_CYCLES))
        peripheral(.clk(board_clk125),.reset_n(reset_n),.enable(!snapshot_ready),
        .scl_in(bus_scl),.sda_in(bus_sda),.scl_low(scl_low),.sda_low(sda_low),
        .address({index,2'b0}),.read(state==1),.write(1'b0),.writedata(32'b0),
        .readdata(readdata),.readdatavalid(readdatavalid),.waitrequest(waitrequest),
        .temperature_valid(temperature_valid),.power_voltage_valid(power_voltage_valid),.batch_done(batch_done));
    initial if(POLL_CYCLES<128) $fatal(1,"snapshot must finish before next poll");
    always @(posedge board_clk125) begin
        reset_release<={reset_release[2:0],1'b1};
        heartbeat<=heartbeat+1'b1;observed<=pads;
        case(state)
            0:if(batch_done) state<=1;
            1:state<=2;
            2:if(readdatavalid) begin
                snapshot[index*32+:32]<=readdata;
                if(index==15) state<=3;
                else begin index<=index+1'b1;state<=1;end
            end
            default:state<=3;
        endcase
    end
    wire [31:0] report_header={16'h4254,8'h01,7'b0,snapshot_ready};
    // Each vendor probe is limited to511bits. Two immutable256-bit halves
    // retain the full BRD1 register image and identical completion headers.
    altsource_probe #(.probe_width(288),.source_width(1),.instance_id("BRT0"),
        .source_initial_value("0"),.enable_metastability("NO")) probe_low(
        .probe({report_header,snapshot[255:0]}),.source(),.source_clk(board_clk125),.source_ena(1'b0),.clr(1'b0));
    altsource_probe #(.probe_width(288),.source_width(1),.instance_id("BRT1"),
        .source_initial_value("0"),.enable_metastability("NO")) probe_high(
        .probe({report_header,snapshot[511:256]}),.source(),.source_clk(board_clk125),.source_ena(1'b0),.clr(1'b0));
endmodule
`default_nettype wire
