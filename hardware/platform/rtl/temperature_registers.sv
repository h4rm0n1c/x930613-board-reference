`default_nettype none
// Read-only local register contract for temperature_frontend's board-domain
// outputs. The optional temperature_peripheral owns the whole-card mapping.
// Raw code, signed temperature and validity share one atomic 32-bit word.
module temperature_registers #(
    parameter integer MONITOR_HZ=125000000,
    parameter integer SOURCE_HZ=1000000,
    parameter integer STALE_CYCLES=250000000,
    parameter integer CAPTURE_ALLOWANCE_CYCLES=125000
) (
    input wire clk,reset_n,
    input wire [5:0] address,
    input wire read,write,
    output reg [31:0] readdata,
    output reg readdatavalid,
    output wire waitrequest,
    input wire sample_valid,
    input wire [7:0] sample_raw,
    input wire signed [8:0] temperature_c,
    input wire within_characterized_range,
    input wire [31:0] sample_sequence,sample_age_cycles,
    input wire conversion_busy,conversion_timed_out,
    input wire [31:0] conversion_timeout_count,
    input wire clock_live,
    input wire [31:0] clock_age_cycles,
    input wire capture_pending,capture_timed_out,recovery_pending
);
    assign waitrequest=1'b0;
    wire [31:0] sample_word={7'b0,temperature_c,sample_raw,
        recovery_pending,capture_timed_out,capture_pending,clock_live,
        conversion_timed_out,conversion_busy,within_characterized_range,sample_valid};
    reg [31:0] value;
    initial if(MONITOR_HZ<1 || (SOURCE_HZ!=1000000 && SOURCE_HZ!=500000) || STALE_CYCLES<2 ||
               CAPTURE_ALLOWANCE_CYCLES>=STALE_CYCLES)
        $fatal(1,"invalid temperature register parameters");
    always @* begin
        value=0;
        case(address)
            6'h00:value=32'h31504d54; // TMP1
            6'h04:value=1;
            6'h08:value=32'(MONITOR_HZ);
            6'h0c:value=32'(SOURCE_HZ);
            6'h10:value=sample_word;
            6'h14:value=sample_sequence;
            6'h18:value=sample_age_cycles;
            6'h1c:value=conversion_timeout_count;
            6'h20:value=clock_age_cycles;
            6'h24:value=32'(STALE_CYCLES);
            6'h28:value=32'(CAPTURE_ALLOWANCE_CYCLES);
            default:value=0;
        endcase
    end
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin readdata<=0;readdatavalid<=0;end
        else begin
            readdatavalid<=read;
            // Writes have no producer or sensor side effect. A malformed
            // simultaneous read/write completes with zero, never stalls.
            readdata<=(read && !write) ? value : 32'd0;
        end
    end
endmodule
`default_nettype wire
