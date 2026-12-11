`default_nettype none
// Registered divide-by-125: 125 MHz -> 1 MHz, 63 input periods high / 62 low.
// Integration MUST route adc_clk on a clock network and constrain its waveform
// with create_generated_clock -edges {1 127 251} from the 125-MHz source.
// Reset may truncate a pulse; keep the ADC and its consumers reset until their
// own clock-domain reset synchronizers release. No combinational clock gating.
module temperature_clock_divider (
    input wire board_clk, reset_n,
    output reg adc_clk
);
    reg [6:0] count;
    always @(posedge board_clk or negedge reset_n) begin
        if(!reset_n) begin count<=0;adc_clk<=0;end
        else begin
            adc_clk<=count<7'd63;
            if(count==7'd124) count<=0;
            else count<=count+1'b1;
        end
    end
endmodule
`default_nettype wire
