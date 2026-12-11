// Single-shot, open-drain-only byte read of IDT8N4Q001 at 0x6e.
// Default pointer matches the recovered Storey Peak firmware's dump.
module idt8n4q001_read #(
    parameter integer QUARTER_CYCLES = 625,
    parameter integer STRETCH_TIMEOUT_CYCLES = 10000,
    parameter [7:0] REGISTER_POINTER = 8'h00,
    parameter [6:0] SLAVE_ADDRESS = 7'h6e
) (
    input  wire        clk,
    input  wire        reset_n,
    input  wire        launch,
    inout  wire        scl,
    inout  wire        sda,
    output reg  [31:0] status,
    output wire [1:0]  pads
);
    localparam [4:0] IDLE=0, PREFLIGHT=1, START_A=2, START_B=3,
        TX_SETUP=4, TX_RISE=5, TX_HIGH=6, TX_FALL=7,
        ACK_RISE=8, ACK_HIGH=9, ACK_FALL=10,
        RESTART_A=11, RESTART_RISE=12, RESTART_B=13,
        RX_SETUP=14, RX_RISE=15, RX_HIGH=16, RX_FALL=17,
        STOP_A=18, STOP_RISE=19, STOP_B=20, FINISH=21, ERROR=22,
        RESTART_C=23, ACK_LOW=24, RESTART_HIGH=25, RX_NACK_LOW=26;
    localparam [15:0] QUARTER_LAST = 16'(QUARTER_CYCLES-1);
    localparam [15:0] STRETCH_LAST = 16'(STRETCH_TIMEOUT_CYCLES-1);
    reg [4:0] state = IDLE;
    reg scl_low = 1'b0, sda_low = 1'b0;
    reg [1:0] scl_sync = 2'b11, sda_sync = 2'b11;
    reg [15:0] phase_count = 0, stretch_count = 0;
    reg [7:0] tx_byte = 0, rx_byte = 0;
    reg [2:0] bit_index = 0;
    reg [1:0] byte_index = 0;
    reg launch_seen = 0;
    reg read_phase = 0;
    wire scl_in = scl_sync[1];
    wire sda_in = sda_sync[1];
    assign pads = {sda_in, scl_in};

    // Open drain: the FPGA can pull either line low or release it. It never
    // sources a logic high and there is no internal pull-up in this module.
    assign scl = scl_low ? 1'b0 : 1'bz;
    assign sda = sda_low ? 1'b0 : 1'bz;

    always @(posedge clk) begin
        scl_sync <= {scl_sync[0], scl};
        sda_sync <= {sda_sync[0], sda};
    end

    always @(posedge clk) begin
        if (!reset_n) begin
            state <= IDLE; scl_low <= 0; sda_low <= 0;
            phase_count <= 0; stretch_count <= 0;
            tx_byte <= 0; rx_byte <= 0; bit_index <= 0;
            byte_index <= 0; launch_seen <= 0; status <= 0; read_phase <= 0;
        end else begin
            status[1:0] <= {sda_in, scl_in};
            if (launch && !launch_seen) begin
                launch_seen <= 1;
                if (state == IDLE) begin
                    status <= 0; status[1:0] <= {sda_in, scl_in};
                    state <= PREFLIGHT;
                end
            end
            case (state)
                IDLE: begin scl_low <= 0; sda_low <= 0; end
                PREFLIGHT: begin
                    if (scl_in && sda_in) begin
                        phase_count <= 0; state <= START_A;
                    end else if (stretch_count >= STRETCH_LAST) begin
                        status <= 0; status[4] <= 1; status[1:0] <= {sda_in, scl_in};
                        state <= ERROR;
                    end else stretch_count <= stretch_count + 1'b1;
                end
                START_A: if (phase_count >= QUARTER_LAST) begin
                    phase_count <= 0; sda_low <= 1; state <= START_B;
                end else phase_count <= phase_count + 1'b1;
                START_B: if (phase_count >= QUARTER_LAST) begin
                    phase_count <= 0; scl_low <= 1; byte_index <= 0;
                    tx_byte <= {SLAVE_ADDRESS,1'b0}; bit_index <= 7; state <= TX_SETUP;
                end else phase_count <= phase_count + 1'b1;
                TX_SETUP: begin
                    sda_low <= ~tx_byte[bit_index];
                    if (phase_count >= QUARTER_LAST) begin
                        phase_count <= 0; state <= TX_RISE;
                    end else phase_count <= phase_count + 1'b1;
                end
                TX_RISE: begin
                    scl_low <= 0;
                    if (scl_in) begin stretch_count <= 0; state <= TX_HIGH; end
                    else if (stretch_count >= STRETCH_LAST) state <= ERROR;
                    else stretch_count <= stretch_count + 1'b1;
                end
                TX_HIGH: if (phase_count >= QUARTER_LAST) begin
                    phase_count <= 0; state <= TX_FALL;
                end else phase_count <= phase_count + 1'b1;
                TX_FALL: begin
                    scl_low <= 1;
                    if (bit_index != 0) begin bit_index <= bit_index - 1'b1; state <= TX_SETUP; end
                    else begin
                        sda_low <= 0;
                        phase_count <= 0;
                        state <= ACK_LOW;
                    end
                end
                ACK_LOW: if (phase_count >= QUARTER_LAST) begin
                    phase_count <= 0; state <= ACK_RISE;
                end else phase_count <= phase_count + 1'b1;
                ACK_RISE: begin
                    scl_low <= 0;
                    if (scl_in) begin stretch_count <= 0; state <= ACK_HIGH; end
                    else if (stretch_count >= STRETCH_LAST) state <= ERROR;
                    else stretch_count <= stretch_count + 1'b1;
                end
                ACK_HIGH: if (phase_count >= QUARTER_LAST) begin
                    phase_count <= 0;
                    if (read_phase) begin
                        if (!sda_in) status[5] <= 1;
                        read_phase <= 0; state <= STOP_A;
                    end else if (sda_in) begin
                        status[3] <= 1;
                        // 1=write address NACK, 2=register pointer NACK,
                        // 3=read address NACK. Zero means no address NACK.
                        status[7:6] <= byte_index + 1'b1;
                        state <= STOP_A;
                    end
                    else state <= ACK_FALL;
                end else phase_count <= phase_count + 1'b1;
                ACK_FALL: begin
                    scl_low <= 1;
                    if (byte_index == 0) begin
                        byte_index <= 1; tx_byte <= REGISTER_POINTER; bit_index <= 7; state <= TX_SETUP;
                    end else if (byte_index == 1) state <= RESTART_A;
                    else begin bit_index <= 7; rx_byte <= 0; sda_low <= 0; state <= RX_SETUP; end
                end
                RESTART_A: begin
                    sda_low <= 0;
                    if (phase_count >= QUARTER_LAST) begin
                        phase_count <= 0; state <= RESTART_RISE;
                    end else phase_count <= phase_count + 1'b1;
                end
                RESTART_RISE: begin
                    scl_low <= 0;
                    if (scl_in) begin
                        stretch_count <= 0; phase_count <= 0; state <= RESTART_HIGH;
                    end
                    else if (stretch_count >= STRETCH_LAST) state <= ERROR;
                    else stretch_count <= stretch_count + 1'b1;
                end
                // The synchronizer delay is not an I2C setup interval. Hold
                // SCL high for a full phase before SDA creates repeated START.
                RESTART_HIGH: if (phase_count >= QUARTER_LAST) begin
                    phase_count <= 0; state <= RESTART_B;
                end else phase_count <= phase_count + 1'b1;
                RESTART_B: begin
                    sda_low <= 1;
                    if (phase_count >= QUARTER_LAST) begin
                        phase_count <= 0; state <= RESTART_C;
                    end else phase_count <= phase_count + 1'b1;
                end
                RESTART_C: if (phase_count >= QUARTER_LAST) begin
                    phase_count <= 0; scl_low <= 1;
                    byte_index <= 2; tx_byte <= {SLAVE_ADDRESS,1'b1}; bit_index <= 7;
                    state <= TX_SETUP;
                end else phase_count <= phase_count + 1'b1;
                RX_SETUP: begin
                    sda_low <= 0;
                    if (phase_count >= QUARTER_LAST) begin
                        phase_count <= 0; state <= RX_RISE;
                    end else phase_count <= phase_count + 1'b1;
                end
                RX_RISE: begin
                    scl_low <= 0;
                    if (scl_in) begin stretch_count <= 0; state <= RX_HIGH; end
                    else if (stretch_count >= STRETCH_LAST) state <= ERROR;
                    else stretch_count <= stretch_count + 1'b1;
                end
                RX_HIGH: begin
                    if (phase_count == 0) rx_byte[bit_index] <= sda_in;
                    if (phase_count >= QUARTER_LAST) begin
                        phase_count <= 0; state <= RX_FALL;
                    end else phase_count <= phase_count + 1'b1;
                end
                RX_FALL: begin
                    scl_low <= 1;
                    if (bit_index != 0) begin bit_index <= bit_index - 1'b1; state <= RX_SETUP; end
                    else begin
                        read_phase <= 1; phase_count <= 0; state <= RX_NACK_LOW;
                    end
                end
                // Give the target a complete SCL-low phase to release its
                // final data bit before the master clocks a released-SDA NACK.
                RX_NACK_LOW: if (phase_count >= QUARTER_LAST) begin
                    phase_count <= 0; state <= ACK_RISE;
                end else phase_count <= phase_count + 1'b1;
                STOP_A: begin
                    // ACK/NACK is sampled while SCL is high. Pull SCL low
                    // first, then SDA, so the stop sequence cannot look like
                    // an unintended START to the target.
                    scl_low <= 1;
                    if (!scl_low) begin sda_low <= 0; phase_count <= 0; end
                    else begin
                        sda_low <= 1;
                        if (phase_count >= QUARTER_LAST) begin
                            phase_count <= 0; state <= STOP_RISE;
                        end else phase_count <= phase_count + 1'b1;
                    end
                end
                STOP_RISE: begin
                    scl_low <= 0;
                    if (scl_in) begin stretch_count <= 0; state <= STOP_B; end
                    else if (stretch_count >= STRETCH_LAST) state <= ERROR;
                    else stretch_count <= stretch_count + 1'b1;
                end
                STOP_B: if (phase_count >= QUARTER_LAST) begin
                    phase_count <= 0; sda_low <= 0; state <= FINISH;
                end else phase_count <= phase_count + 1'b1;
                FINISH: begin
                    status[2] <= 1; status[1:0] <= 2'b11;
                    status[15:8] <= rx_byte;
                    state <= IDLE;
                end
                ERROR: begin
                    scl_low <= 0; sda_low <= 0; status[4] <= 1; state <= IDLE;
                end
                default: state <= ERROR;
            endcase
        end
    end
endmodule
