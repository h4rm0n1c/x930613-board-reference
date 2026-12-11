`default_nettype none
`timescale 1ns/1ps

// Gen3 line-granular DDR target behind the Qsys 256-to-64-bit width adapter.
// It is a 64-bit Avalon-MM slave on the 4 KiB page window. Toward DDR it issues
// one 512-bit (64-byte) line per clock-crossing transaction, instead of one per
// 8-byte beat as ddr_dma_avalon_bridge does.
//
//  - Writes: an input register, then a write-combining line buffer. The line is
//    flushed when lane 7 lands, when a beat for another line arrives, before any
//    read, or after IDLE_FLUSH_CYCLES with no write. window_busy stays high
//    while any beat is held or a request is outstanding, so the operation
//    gate's DRAIN_DDR still waits for the DDR completion of every byte.
//  - Reads: a one-line read buffer. Further reads of the same line are served
//    from it, one per cycle. It is dropped on every accepted write, whenever
//    `invalidate` is high (the gate is idle) and on a fetch error.
//  - Window validity (page_access_ok) is checked on every beat. A write beat
//    without it poisons the line: no DDR request is made and
//    ERROR_WINDOW_INVALID is latched. A read without it returns zero data.
//    Loss of validity while a line is held also poisons it. The DDR-side
//    memory service independently re-checks ownership of every line.
//  - Timing (Gen3, 250 MHz): waitrequest and every enable of the wide buffers
//    depend only on registers plus the Avalon read/write strobes. No window,
//    ownership or address compare reaches them combinationally from outside.
module ddr_dma_line_target #(
    parameter integer IDLE_FLUSH_CYCLES = 4
) (
    input  wire         clk,
    input  wire         reset_n,
    input  wire [11:0]  address,
    input  wire [19:0]  window_page,
    input  wire         window_valid,
    input  wire         invalidate,
    output wire         window_busy,
    input  wire         ddr_path_busy,
    input  wire         ddr_path_fault,
    input  wire         read,
    input  wire         write,
    input  wire [63:0]  writedata,
    input  wire [7:0]   byteenable,
    output reg  [63:0]  readdata,
    output reg          readdatavalid,
    output wire         waitrequest,

    output wire         request_valid,
    input  wire         request_ready,
    output wire         request_write,
    output wire [31:0]  request_address,
    output wire [511:0] request_writedata,
    output wire [63:0]  request_byteenable,
    input  wire         response_valid,
    output wire         response_ready,
    input  wire [511:0] response_readdata,
    input  wire [3:0]   response_error,
    input  wire         clear_error,
    output wire         operation_error_valid,
    output wire [3:0]   operation_error_code
);
    localparam [3:0] ERROR_SIMULTANEOUS = 4'd6;
    localparam [3:0] ERROR_WINDOW_INVALID = 4'd8;
    localparam [3:0] ERROR_PIPELINE_FAULT = 4'd15;

    // Stage 1: one accepted write beat.
    reg        in_valid;
    reg [8:0]  in_word;        // address[11:3]
    reg [63:0] in_data;
    reg [7:0]  in_be;
    reg        in_ok;
    // Write-combining line buffer.
    reg         wdirty, wflush, wpoison;
    reg [5:0]   wline;
    reg [511:0] wdata;
    reg [63:0]  wbe;
    reg [7:0]   idle_count;
    // Read request slot and one-line read buffer.
    reg         rq_valid, rq_ok;
    reg [8:0]   rq_word;
    reg         rbuf_valid;
    reg [5:0]   rbuf_line;
    reg [19:0]  rbuf_page;
    reg [511:0] rbuf_data;
    // One outstanding clock-crossing transaction.
    reg         outstanding, outstanding_read;
    reg         window_ok_q;
    reg         error_valid_q;
    reg [3:0]   error_code_q;

    wire both = read && write;
    wire in_merge = in_valid && !wflush && (!wdirty || wline == in_word[8:3]);
    wire rq_hit = rbuf_valid && rbuf_line == rq_word[8:3] && rbuf_page == window_page;
    wire rq_done = rq_valid && (!rq_ok || rq_hit);
    wire stall_write = both || rq_valid || (in_valid && !in_merge);
    wire stall_read = both || in_valid || wdirty || (rq_valid && !rq_done);
    wire accept_write = write && !read && !stall_write;
    wire accept_read = read && !write && !stall_read;
    wire flush_go = wflush && !wpoison && !outstanding;
    wire fetch_go = rq_valid && rq_ok && !rq_hit && !outstanding && !wdirty;
    wire pipeline_fault = ddr_path_fault;

    assign waitrequest = both || (read && stall_read) || (write && stall_write);
    assign request_valid = flush_go || fetch_go;
    assign request_write = flush_go;
    assign request_address = {window_page, flush_go ? wline : rq_word[8:3], 6'd0};
    assign request_writedata = wdata;
    assign request_byteenable = flush_go ? wbe : 64'hffff_ffff_ffff_ffff;
    assign response_ready = outstanding;
    assign window_busy = in_valid || wdirty || rq_valid || outstanding || read || write ||
                         ddr_path_busy || pipeline_fault;
    assign operation_error_valid = error_valid_q || pipeline_fault;
    assign operation_error_code = error_valid_q ? error_code_q :
                                  (pipeline_fault ? ERROR_PIPELINE_FAULT : 4'd0);

    integer b;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            in_valid <= 1'b0; in_word <= 9'd0; in_data <= 64'd0; in_be <= 8'd0; in_ok <= 1'b0;
            wdirty <= 1'b0; wflush <= 1'b0; wpoison <= 1'b0; wline <= 6'd0;
            wdata <= 512'd0; wbe <= 64'd0; idle_count <= 8'd0;
            rq_valid <= 1'b0; rq_ok <= 1'b0; rq_word <= 9'd0;
            rbuf_valid <= 1'b0; rbuf_line <= 6'd0; rbuf_page <= 20'd0; rbuf_data <= 512'd0;
            outstanding <= 1'b0; outstanding_read <= 1'b0; window_ok_q <= 1'b0;
            readdata <= 64'd0; readdatavalid <= 1'b0;
            error_valid_q <= 1'b0; error_code_q <= 4'd0;
        end else begin
            window_ok_q <= window_valid;
            readdatavalid <= 1'b0;
            if (clear_error)
                error_valid_q <= 1'b0;
            if (both) begin
                error_valid_q <= 1'b1;
                error_code_q <= ERROR_SIMULTANEOUS;
            end

            // ---- write stage 1 ----
            if (accept_write) begin
                in_valid <= 1'b1;
                in_word <= address[11:3];
                in_data <= writedata;
                in_be <= byteenable;
                in_ok <= window_valid;
                rbuf_valid <= 1'b0;
            end else if (in_merge) begin
                in_valid <= 1'b0;
            end

            // ---- merge into the line buffer ----
            if (in_merge) begin
                wdirty <= 1'b1;
                wline <= in_word[8:3];
                for (b = 0; b < 64; b = b + 1)
                    if (in_word[2:0] == b[5:3] && in_be[b[2:0]]) begin
                        wdata[8*b +: 8] <= in_data[8*b[2:0] +: 8];
                        wbe[b] <= 1'b1;
                    end
                wpoison <= (wdirty && wpoison) || !in_ok;
                if (!in_ok) begin
                    error_valid_q <= 1'b1;
                    error_code_q <= ERROR_WINDOW_INVALID;
                end
                if (in_word[2:0] == 3'd7)
                    wflush <= 1'b1;
            end else if (wdirty && !window_ok_q) begin
                wpoison <= 1'b1;
            end

            // ---- flush triggers ----
            if (accept_write || in_valid || !wdirty || wflush)
                idle_count <= 8'd0;
            else if (idle_count != 8'hff)
                idle_count <= idle_count + 1'b1;
            if (wdirty && !wflush &&
                ((in_valid && !in_merge) || read ||
                 idle_count >= 8'(IDLE_FLUSH_CYCLES - 1)))
                wflush <= 1'b1;

            // ---- flush completion: issued, or dropped when poisoned ----
            if (wflush && wpoison) begin
                wdirty <= 1'b0; wflush <= 1'b0; wpoison <= 1'b0; wbe <= 64'd0;
                error_valid_q <= 1'b1;
                error_code_q <= ERROR_WINDOW_INVALID;
            end else if (flush_go && request_ready) begin
                wdirty <= 1'b0; wflush <= 1'b0; wbe <= 64'd0;
                outstanding <= 1'b1;
                outstanding_read <= 1'b0;
            end

            // ---- reads ----
            if (rq_valid && !rq_ok) begin
                readdata <= 64'd0;
                readdatavalid <= 1'b1;
            end else if (rq_valid && rq_hit) begin
                readdata <= rbuf_data[64*rq_word[2:0] +: 64];
                readdatavalid <= 1'b1;
            end
            if (fetch_go && request_ready) begin
                outstanding <= 1'b1;
                outstanding_read <= 1'b1;
            end
            if (accept_read) begin
                rq_valid <= 1'b1;
                rq_word <= address[11:3];
                rq_ok <= window_valid;
                if (!window_valid) begin
                    error_valid_q <= 1'b1;
                    error_code_q <= ERROR_WINDOW_INVALID;
                end
            end else if (rq_done) begin
                rq_valid <= 1'b0;
            end
            if (invalidate)
                rbuf_valid <= 1'b0;

            // ---- responses ----
            if (outstanding && response_valid) begin
                outstanding <= 1'b0;
                if (response_error != 4'd0) begin
                    error_valid_q <= 1'b1;
                    error_code_q <= response_error;
                end
                if (outstanding_read) begin
                    if (response_error != 4'd0) begin
                        // Complete the read with zero data; keep nothing.
                        readdata <= 64'd0;
                        readdatavalid <= 1'b1;
                        rq_valid <= 1'b0;
                        rbuf_valid <= 1'b0;
                    end else begin
                        // Answer the waiting read from the response itself, so
                        // it completes even if the buffer is being invalidated.
                        readdata <= response_readdata[64*rq_word[2:0] +: 64];
                        readdatavalid <= 1'b1;
                        rq_valid <= 1'b0;
                        rbuf_valid <= !invalidate;
                        rbuf_line <= rq_word[8:3];
                        rbuf_page <= window_page;
                        rbuf_data <= response_readdata;
                    end
                end
            end
        end
    end

    // synthesis translate_off
    always @(posedge clk) if (reset_n) begin
        if (request_valid && flush_go && fetch_go)
            $fatal(1, "line target issued a flush and a fetch together");
        if (outstanding && request_valid && request_ready)
            $fatal(1, "line target issued a second outstanding request");
    end
    // synthesis translate_on
endmodule

`default_nettype wire
