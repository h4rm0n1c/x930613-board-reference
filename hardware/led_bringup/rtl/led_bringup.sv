// Volatile first-light test for Microsoft Storey Peak / Catapult v2.
// Only the documented 125 MHz clock and LED0 are used.
module led_bringup (
    input  logic clk125,
    output logic led0
);
    logic [24:0] divider = '0;

    always_ff @(posedge clk125) begin
        divider <= divider + 1'b1;
        led0    <= divider[24];
    end
endmodule
