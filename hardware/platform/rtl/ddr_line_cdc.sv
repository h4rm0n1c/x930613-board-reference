`default_nettype none
`timescale 1ns/1ps

// Pipelined clock crossing for 64-byte DDR line requests (PCIe -> AFI) and
// read-line responses (AFI -> PCIe). Many requests may be in flight.
//
// Contract (see docs/DDR_LINE_FABRIC.md):
//  - Every request is one whole line; address[5:0] is ignored.
//  - Requests are tagged here with the aperture lease (registered one clock):
//    lease_ok is the aperture table's validity (src_lease_ok); the page of
//    each line already comes from a validated table slot, and lines of
//    not-ok slots never leave the burst port. The armed admission generation
//    travels with the request; the AFI side accepts it only if that
//    generation is still current.
//  - Reads get exactly one response each, in request order. The source must
//    not have more reads outstanding than RESPONSE_DEPTH (credits); the AFI
//    side never waits for response space.
//  - Writes get no response. Their completions and failures come back as
//    Gray-coded 16-bit counters; src_write_error_code is the code of a recent
//    write failure.
module ddr_line_cdc #(
    parameter integer REQUEST_DEPTH_LOG2 = 9,
    parameter integer RESPONSE_DEPTH_LOG2 = 9
) (
    input  wire         reset_n,              // AND of both domains' resets

    // ---------------- PCIe (source) domain ----------------
    input  wire         src_clk,
    input  wire         src_request_valid,
    output wire         src_request_ready,
    input  wire         src_request_write,
    input  wire [31:0]  src_request_address,
    input  wire [511:0] src_request_writedata,
    input  wire [63:0]  src_request_byteenable,
    input  wire         src_lease_ok,
    input  wire [31:0]  src_lease_generation_gray,
    output wire         src_response_valid,
    input  wire         src_response_ready,
    output wire [511:0] src_response_readdata,
    output wire [3:0]   src_response_error,
    output reg  [15:0]  src_write_complete_count,
    output reg  [15:0]  src_write_error_count,
    output reg  [3:0]   src_write_error_code,

    // ---------------- AFI (destination) domain ----------------
    input  wire         dst_clk,
    output wire         dst_request_valid,
    input  wire         dst_request_ready,
    output wire         dst_request_write,
    output wire         dst_request_lease_ok,
    output wire [31:0]  dst_request_generation_gray,
    output wire [19:0]  dst_request_page,
    output wire [5:0]   dst_request_line,
    output wire [511:0] dst_request_writedata,
    output wire [63:0]  dst_request_byteenable,
    input  wire         dst_response_valid,
    output wire         dst_response_ready,
    input  wire [511:0] dst_response_readdata,
    input  wire [3:0]   dst_response_error,
    input  wire         dst_write_complete,   // one pulse per finished write
    input  wire         dst_write_error,      // with dst_write_complete, failed
    input  wire [3:0]   dst_write_error_code
);
    localparam integer REQ_W = 1 + 1 + 32 + 20 + 6 + 64 + 512;
    localparam integer RSP_W = 4 + 512;

    // Per-domain reset release for this module's own registers.
    (* async_reg = "true" *) reg dst_rst1, dst_rst2, src_rst1, src_rst2;
    always @(posedge dst_clk or negedge reset_n)
        if (!reset_n) begin dst_rst1 <= 1'b0; dst_rst2 <= 1'b0; end
        else begin dst_rst1 <= 1'b1; dst_rst2 <= dst_rst1; end
    always @(posedge src_clk or negedge reset_n)
        if (!reset_n) begin src_rst1 <= 1'b0; src_rst2 <= 1'b0; end
        else begin src_rst1 <= 1'b1; src_rst2 <= src_rst1; end

    // The lease is registered as one bundle (ok, generation) so the table's
    // generation compare stays off the FIFO write path. A lease one clock old
    // is still safe to send: the AFI side accepts the line only if the lease
    // generation is still current.
    reg        lease_ok_q;
    reg [31:0] lease_generation_q;
    always @(posedge src_clk or negedge src_rst2)
        if (!src_rst2) begin
            lease_ok_q <= 1'b0; lease_generation_q <= 32'd0;
        end else begin
            lease_ok_q <= src_lease_ok;
            lease_generation_q <= src_lease_generation_gray;
        end
    wire [19:0] page = src_request_address[31:12];
    wire tagged_ok = lease_ok_q;
    wire [REQ_W-1:0] req_in = {src_request_write, tagged_ok, lease_generation_q,
                               page, src_request_address[11:6],
                               src_request_byteenable, src_request_writedata};
    wire [REQ_W-1:0] req_out;
    wire [RESPONSE_DEPTH_LOG2:0] unused_rsp_free;
    wire [REQUEST_DEPTH_LOG2:0] unused_req_free;

    async_fifo #(.WIDTH(REQ_W), .DEPTH_LOG2(REQUEST_DEPTH_LOG2)) request_fifo (
        .reset_n(reset_n),
        .wr_clk(src_clk), .wr_valid(src_request_valid), .wr_ready(src_request_ready),
        .wr_data(req_in), .wr_free(unused_req_free),
        .rd_clk(dst_clk), .rd_valid(dst_request_valid), .rd_ready(dst_request_ready),
        .rd_data(req_out));
    assign {dst_request_write, dst_request_lease_ok, dst_request_generation_gray,
            dst_request_page, dst_request_line, dst_request_byteenable,
            dst_request_writedata} = req_out;

    async_fifo #(.WIDTH(RSP_W), .DEPTH_LOG2(RESPONSE_DEPTH_LOG2)) response_fifo (
        .reset_n(reset_n),
        .wr_clk(dst_clk), .wr_valid(dst_response_valid), .wr_ready(dst_response_ready),
        .wr_data({dst_response_error, dst_response_readdata}), .wr_free(unused_rsp_free),
        .rd_clk(src_clk), .rd_valid(src_response_valid), .rd_ready(src_response_ready),
        .rd_data({src_response_error, src_response_readdata}));

    // ---------------- write completion counters ----------------

    reg [15:0] complete_bin, error_bin, complete_gray, error_gray;
    reg [3:0] error_code_q;
    always @(posedge dst_clk or negedge dst_rst2) begin
        if (!dst_rst2) begin
            complete_bin <= 16'd0; error_bin <= 16'd0;
            complete_gray <= 16'd0; error_gray <= 16'd0; error_code_q <= 4'd0;
        end else begin
            if (dst_write_complete) complete_bin <= complete_bin + 1'b1;
            if (dst_write_complete && dst_write_error) begin
                error_bin <= error_bin + 1'b1;
                error_code_q <= dst_write_error_code;
            end
            complete_gray <= complete_bin ^ (complete_bin >> 1);
            error_gray <= error_bin ^ (error_bin >> 1);
        end
    end

    function automatic [15:0] gray2bin16(input [15:0] g);
        integer i;
        begin
            gray2bin16[15] = g[15];
            for (i = 14; i >= 0; i = i - 1) gray2bin16[i] = gray2bin16[i + 1] ^ g[i];
        end
    endfunction
    (* async_reg = "true" *) reg [15:0] complete_s1, complete_s2, error_s1, error_s2;
    (* async_reg = "true" *) reg [3:0] code_s1, code_s2;
    always @(posedge src_clk or negedge src_rst2) begin
        if (!src_rst2) begin
            complete_s1 <= 16'd0; complete_s2 <= 16'd0; error_s1 <= 16'd0; error_s2 <= 16'd0;
            code_s1 <= 4'd0; code_s2 <= 4'd0;
            src_write_complete_count <= 16'd0; src_write_error_count <= 16'd0;
            src_write_error_code <= 4'd0;
        end else begin
            complete_s1 <= complete_gray; complete_s2 <= complete_s1;
            error_s1 <= error_gray; error_s2 <= error_s1;
            code_s1 <= error_code_q; code_s2 <= code_s1;
            src_write_complete_count <= gray2bin16(complete_s2);
            src_write_error_count <= gray2bin16(error_s2);
            // The code is quasi-static; a sample taken while it changes can mix
            // two codes, so a zero sample is reported as 4'he (generic).
            src_write_error_code <= code_s2 != 4'd0 ? code_s2 : 4'he;
        end
    end
endmodule

`default_nettype wire
