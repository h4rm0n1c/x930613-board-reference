`default_nettype none
// Isolated timing/resource probe, never a loadable board image. All data/status
// pins are virtual; the clock is constrained to the raw-PMA word rate. Register
// data and controls so measured checker paths have real synchronous launch FFs.
module prbs31_resource_probe (
    input wire probe_clk, enable,
    input wire [39:0] corrupt,
    output wire locked,inverted,
    output wire [63:0] checked_bits,error_bits,
    output wire [31:0] lost_lock_count
);
    reg [3:0] release_count=0;
    reg enable_meta,enable_sync;
    reg [39:0] corrupt_reg,data_reg;
    wire [39:0] generated;
    always @(posedge probe_clk) begin
        release_count<={release_count[2:0],1'b1};
        enable_meta<=enable;enable_sync<=enable_meta;
        corrupt_reg<=corrupt;
        data_reg<=generated^corrupt_reg;
    end
    prbs31_parallel_generator generator(.clk(probe_clk),.reset_n(release_count[3]),
        .enable(enable_sync),.inject_error(1'b0),.data(generated));
    prbs31_parallel_checker checker_core(.clk(probe_clk),.reset_n(release_count[3]),
        .enable(enable_sync),.data(data_reg),.locked(locked),.inverted(inverted),
        .checked_bits(checked_bits),.error_bits(error_bits),.lost_lock_count(lost_lock_count));
endmodule
`default_nettype wire
