// Exactly one current-address read: START,address+R,ACK,byte,NACK,STOP.
// No write-address, pointer, data-write, retry or bus-clear. Address is compile-time.
// Low-enable outputs must connect only to reviewed open-drain management pads.
module qsfp_current_address_read #(
    parameter integer PHASE_TICKS = 1250,
    parameter integer DEADLINE_TICKS = 1_250_000,
    parameter [6:0] SLAVE_ADDRESS = 7'h50
) (
    input wire clk, input wire reset_n, input wire launch,
    input wire scl_in, input wire sda_in,
    output reg scl_low = 0, output reg sda_low = 0,
    output wire [15:0] result
);
    localparam [7:0] ADDRESS_READ = {SLAVE_ADDRESS,1'b1};
    localparam [3:0] IDLE=0, PREFLIGHT=1, START=2, SETUP=3,
        RISE=4, SAMPLE=5, FALL=6, STOP_SETUP=7,
        STOP_RISE=8, STOP_RELEASE=9, STOP_WAIT=10, FINISHED=11;
    reg [3:0] state = IDLE;
    reg [1:0] scl_sync = 2'b11, sda_sync = 2'b11;
    reg [31:0] phase_count = 0, elapsed = 0;
    reg [2:0] stage = 0, bit_index = 7;
    reg [7:0] data = 0;
    reg done = 0, ack = 0, stopped = 0, busy = 0;
    reg [3:0] error_code = 0;
    wire phase_end = phase_count == 32'(PHASE_TICKS-1);
    assign result = {done,ack,stopped,busy,error_code,data};
    always @(posedge clk) begin
        if (!reset_n) begin
            scl_sync <= 2'b11; sda_sync <= 2'b11;
        end else begin
            scl_sync <= {scl_sync[0],scl_in};
            sda_sync <= {sda_sync[0],sda_in};
        end
    end
    always @(posedge clk) begin
        if (!reset_n) begin
            state <= IDLE; scl_low <= 0; sda_low <= 0;
            phase_count <= 0; elapsed <= 0; stage <= 0; bit_index <= 7;
            data <= 0; done <= 0; ack <= 0; stopped <= 0;
            busy <= 0; error_code <= 0;
        end else if (busy && elapsed == 32'(DEADLINE_TICKS-1)) begin
            // Uncertain STOP: release both lines and retain explicit timeout.
            scl_low <= 0; sda_low <= 0; busy <= 0; done <= 1;
            error_code <= 3; state <= FINISHED;
        end else begin
            if (busy) elapsed <= elapsed + 1'b1;
            if (state == IDLE) begin
                if (launch) begin busy <= 1; state <= PREFLIGHT; phase_count <= 0; end
            end else if (state != FINISHED) begin
                if (!phase_end) phase_count <= phase_count + 1'b1;
                else begin
                    phase_count <= 0;
                    case (state)
                        PREFLIGHT: begin
                            if (!scl_sync[1] || !sda_sync[1]) begin
                                error_code <= 1; busy <= 0; done <= 1; state <= FINISHED;
                            end else begin sda_low <= 1; state <= START; end
                        end
                        START: begin scl_low <= 1; state <= SETUP; end
                        SETUP: begin
                            sda_low <= stage == 0 ? !ADDRESS_READ[bit_index] : 1'b0;
                            state <= RISE;
                        end
                        RISE: begin scl_low <= 0; state <= SAMPLE; end
                        SAMPLE: if (scl_sync[1]) begin
                            if (stage == 0 && ADDRESS_READ[bit_index] && !sda_sync[1]) begin
                                // Arbitration/unexpected low: do not force a STOP onto another master.
                                error_code <= 4; scl_low <= 0; sda_low <= 0;
                                done <= 1; busy <= 0; state <= FINISHED;
                            end else begin
                                if (stage == 0) begin
                                    if (bit_index == 0) stage <= 1;
                                    else bit_index <= bit_index - 1'b1;
                                end else if (stage == 1) begin
                                    ack <= !sda_sync[1];
                                    if (sda_sync[1]) begin error_code <= 2; stage <= 4; end
                                    else begin stage <= 2; bit_index <= 7; end
                                end else if (stage == 2) begin
                                    data <= {data[6:0],sda_sync[1]};
                                    if (bit_index == 0) stage <= 3;
                                    else bit_index <= bit_index - 1'b1;
                                end else if (stage == 3) stage <= 4;
                                state <= FALL;
                            end
                        end
                        FALL: begin
                            scl_low <= 1;
                            state <= stage == 4 ? STOP_SETUP : SETUP;
                        end
                        STOP_SETUP: begin sda_low <= 1; state <= STOP_RISE; end
                        STOP_RISE: begin scl_low <= 0; state <= STOP_RELEASE; end
                        STOP_RELEASE: if (scl_sync[1]) begin sda_low <= 0; state <= STOP_WAIT; end
                        STOP_WAIT: begin
                            if (scl_sync[1] && sda_sync[1]) stopped <= 1;
                            else error_code <= 5;
                            done <= 1; busy <= 0; state <= FINISHED;
                        end
                        default: begin
                            scl_low <= 0; sda_low <= 0; error_code <= 6;
                            done <= 1; busy <= 0; state <= FINISHED;
                        end
                    endcase
                end
            end
        end
    end
endmodule
