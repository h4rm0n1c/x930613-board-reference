`default_nettype none
`timescale 1ns/1ps
// Read-only poller of the UniPHY controller's ECC CSRs (docs/DESIGN_RULES.md
// rule 6: replaces the JTAG master if_csr_m0 in the product image).
//
// The EMIF is generated with CTL_CSR_CONNECTION=EXPORT, which gives an
// Avalon-MM slave on afi_clk (this module's clock). Once enabled (after
// calibration), it reads words FIRST_WORD .. FIRST_WORD+WORDS-1 one at a time,
// then waits PERIOD cycles and repeats. A sweep commits all its words to
// `snapshot` together, so a reader never sees words from two sweeps.
//
// snapshot = {status, word[WORDS-1], ..., word[0]}
//   status [15:0] sweep count (wraps), [16] valid (at least one sweep),
//          [17] timeout (sticky: a read got no data within TIMEOUT cycles),
//          [31:18] zero.
//
// Interface rules (rule 1): read and address are registers; read data and
// readdatavalid are registered before use. Only the one-bit handshake state
// sees the slave's combinational waitrequest. It never writes.
// One read is outstanding at a time. After a timeout it waits TIMEOUT more
// cycles, ignoring any late data, before the next sweep starts from word 0.
module ddr_ecc_csr_reader #(
    parameter integer ADDR_WIDTH = 16,
    parameter integer FIRST_WORD = 'h130,
    parameter integer WORDS = 5,
    parameter integer PERIOD = 65536,
    parameter integer TIMEOUT = 1024
) (
    input  wire                    clk,
    input  wire                    reset_n,
    input  wire                    enable,
    output reg                     csr_read,
    output reg  [ADDR_WIDTH-1:0]   csr_address,
    input  wire                    csr_waitrequest,
    input  wire [31:0]             csr_readdata,
    input  wire                    csr_readdatavalid,
    output reg  [32*WORDS+31:0]    snapshot
);
    localparam [1:0] IDLE = 2'd0, REQUEST = 2'd1, WAIT_DATA = 2'd2, QUIET = 2'd3;
    localparam integer IW = WORDS > 1 ? $clog2(WORDS) : 1;
    localparam integer PW = $clog2(PERIOD + 1);
    localparam integer TW = $clog2(TIMEOUT + 1);
    localparam integer LAST_WORD = WORDS - 1;
    localparam [IW-1:0] LAST = LAST_WORD[IW-1:0];

    reg [1:0] state;
    reg [IW-1:0] index;
    reg [PW-1:0] wait_count;
    reg [TW-1:0] timer;
    reg [31:0] shadow [0:WORDS-1];
    reg [31:0] data_q;
    reg data_valid_q;
    reg [15:0] sweeps;
    reg valid, timed_out;

    always @(posedge clk or negedge reset_n)
        if (!reset_n) begin
            data_q <= 32'd0;
            data_valid_q <= 1'b0;
        end else begin
            data_q <= csr_readdata;
            data_valid_q <= csr_readdatavalid;
        end

    integer i;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= IDLE;
            index <= {IW{1'b0}};
            wait_count <= {PW{1'b0}};
            timer <= {TW{1'b0}};
            csr_read <= 1'b0;
            csr_address <= {ADDR_WIDTH{1'b0}};
            sweeps <= 16'd0;
            valid <= 1'b0;
            timed_out <= 1'b0;
            snapshot <= {(32 * WORDS + 32){1'b0}};
            for (i = 0; i < WORDS; i = i + 1) shadow[i] <= 32'd0;
        end else begin
            case (state)
                IDLE: begin
                    // The first sweep starts as soon as the CSR is enabled.
                    if (!enable) wait_count <= {PW{1'b0}};
                    else if (wait_count != 0) wait_count <= wait_count - 1'b1;
                    else begin
                        index <= {IW{1'b0}};
                        csr_read <= 1'b1;
                        csr_address <= FIRST_WORD[ADDR_WIDTH-1:0];
                        state <= REQUEST;
                    end
                end
                REQUEST:
                    // Avalon: the read is accepted in the cycle waitrequest is low.
                    if (!csr_waitrequest) begin
                        csr_read <= 1'b0;
                        timer <= TIMEOUT[TW-1:0];
                        state <= WAIT_DATA;
                    end
                WAIT_DATA:
                    if (data_valid_q) begin
                        shadow[index] <= data_q;
                        if (index == LAST) begin
                            snapshot <= {14'd0, timed_out, 1'b1, sweeps + 16'd1, data_q,
                                         pack_shadow(0)};
                            sweeps <= sweeps + 16'd1;
                            valid <= 1'b1;
                            wait_count <= PERIOD[PW-1:0];
                            state <= IDLE;
                        end else begin
                            index <= index + 1'b1;
                            csr_read <= 1'b1;
                            csr_address <= csr_address + 1'b1;
                            state <= REQUEST;
                        end
                    end else if (timer == 0) begin
                        timed_out <= 1'b1;
                        snapshot[32 * WORDS + 17] <= 1'b1;
                        timer <= TIMEOUT[TW-1:0];
                        state <= QUIET;
                    end else begin
                        timer <= timer - 1'b1;
                    end
                QUIET:
                    // Let any late response drain before reading again.
                    if (data_valid_q) timer <= TIMEOUT[TW-1:0];
                    else if (timer != 0) timer <= timer - 1'b1;
                    else begin
                        wait_count <= PERIOD[PW-1:0];
                        state <= IDLE;
                    end
            endcase
        end
    end

    // Words 0 .. WORDS-2 of the current sweep (the last arrives as data_q).
    function automatic [32*(WORDS-1)-1:0] pack_shadow(input integer unused);
        integer k;
        begin
            pack_shadow = {32*(WORDS-1){1'b0}};
            for (k = 0; k < WORDS - 1; k = k + 1)
                pack_shadow[32*k +: 32] = shadow[k];
        end
    endfunction

`ifndef SYNTHESIS
    // The handshake must never issue a second read while one is outstanding,
    // and must hold the address stable while waitrequest stalls a read.
    reg [ADDR_WIDTH-1:0] held_address;
    reg held;
    always @(posedge clk)
        if (!reset_n) held <= 1'b0;
        else begin
            if (held && csr_read && csr_address !== held_address)
                $fatal(1, "ddr_ecc_csr_reader: address changed under waitrequest");
            held <= csr_read && csr_waitrequest;
            held_address <= csr_address;
            if (csr_read && state != REQUEST)
                $fatal(1, "ddr_ecc_csr_reader: read asserted outside REQUEST");
        end
`endif
endmodule
`default_nettype wire
