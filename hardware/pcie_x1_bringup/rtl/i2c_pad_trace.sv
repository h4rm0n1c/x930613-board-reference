// Bounded passive trace buffer for already-synchronized I2C pad samples.
// It has no connection to the bus drivers and cannot alter either line.
module i2c_pad_trace #(
    parameter integer SAMPLE_DIV = 128,
    parameter integer DEPTH = 1024,
    parameter integer ADDR_WIDTH = 10
) (
    input  wire                  clk,
    input  wire                  reset_n,
    input  wire                  start,
    input  wire                  done,
    input  wire [1:0]            pads,
    input  wire [ADDR_WIDTH-1:0] read_index,
    output wire [1:0]            read_data,
    output reg  [ADDR_WIDTH:0]   sample_count
);
    localparam [15:0] SAMPLE_LAST = 16'(SAMPLE_DIV-1);
    reg [1:0] samples [0:DEPTH-1];
    reg [ADDR_WIDTH-1:0] write_index = 0;
    reg [15:0] divider = 0;
    reg active = 0;
    reg start_seen = 0;

    assign read_data = samples[read_index];

    always @(posedge clk) begin
        if (!reset_n) begin
            write_index <= 0;
            sample_count <= 0;
            divider <= 0;
            active <= 0;
            start_seen <= 0;
        end else begin
            if (!start)
                start_seen <= 0;
            if (start && !start_seen) begin
                start_seen <= 1;
                active <= 1;
                write_index <= 0;
                sample_count <= 0;
                divider <= 0;
            end else if (active) begin
                if (done) begin
                    active <= 0;
                end else if (divider == SAMPLE_LAST) begin
                    divider <= 0;
                    samples[write_index] <= pads;
                    write_index <= write_index + 1'b1;
                    sample_count <= sample_count + 1'b1;
                    if (&write_index)
                        active <= 0;
                end else begin
                    divider <= divider + 1'b1;
                end
            end
        end
    end
endmodule
