// Temporary JTAG SAMPLE observer. No PCIe, DDR, flash, I2C or UART controller.
// Pads are input-only. Constraints must preserve the reviewed per-pad pull state.
module passive_pad_observer #(
    parameter integer PAD_COUNT = 1
) (
    input wire board_clk125,
    input wire [PAD_COUNT-1:0] pads,
    output wire led0
);
    // Keep real input receivers in the fitted design even without fabric clients.
    // Native boundary scan observes the pins; these registers only retain I/O.
    (* preserve, noprune *) reg [PAD_COUNT-1:0] observed = {PAD_COUNT{1'b0}};
    reg [26:0] heartbeat = 27'b0;
    always @(posedge board_clk125) begin
        observed <= pads;
        heartbeat <= heartbeat + 1'b1;
    end
    assign led0 = heartbeat[26];
endmodule
