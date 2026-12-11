`default_nettype none
`timescale 1ns/1ps

// PCIe-side DDR window port for the Gen3 DMA data movers (see
// docs/DDR_LINE_FABRIC.md). Two independent 256-bit Avalon-MM burst slaves:
//
//  - write slave (from the read data mover, host -> DDR): one beat per clock.
//    Pairs of 32-byte beats become one 64-byte line request; a lone half
//    (burst start on an odd beat, burst end on an even beat) becomes a line
//    with the other half's byte enables clear. Writes are posted.
//  - read slave (from the write data mover, DDR -> host): each burst command
//    is split into line reads that are issued back to back, up to
//    RESPONSE_CREDITS lines in flight. Line responses return in order and are
//    replayed as beats, one per clock.
//
// Aperture rules (docs/MULTI_PAGE_DMA.md, Phase A): addresses are byte
// offsets in a 1 MiB aperture. address[19:12] indexes ddr_aperture_table,
// which gives each 4 KiB slot a DDR page and a validated ok bit. A line is
// poisoned (write dropped, read returns zero data) when:
//   - its slot is not ok (foreign or unallocated page): ERROR_LEASE (6);
//   - the table is not armed/current, the slot is >= the armed count, or the
//     burst runs past 1 MiB: ERROR_WINDOW_INVALID (8).
// Beat addresses are tracked over the whole aperture, so a burst crossing a
// 4 KiB boundary uses the next slot's entry. The AFI side re-checks every
// line's lease generation independently (ddr_line_fast_path).
//
// Table reads: the write side addresses the table from the accepted beat
// (combinational from the Avalon address, into the RAM address register) and
// registers the result in the next stage; the read side caches the entry of
// the slot it is issuing and re-reads it (2 cycles) when the slot changes.
//
// busy is high while any beat, line, command or outstanding DDR operation
// exists, so the operation gate's drain waits for every write completion.
// Timing: waitrequests and every wide-register enable depend on registers
// and the Avalon strobes only.
module ddr_line_burst_port #(
    parameter integer RESPONSE_CREDITS = 256,
    parameter integer READ_COMMAND_DEPTH_LOG2 = 4,
    parameter integer READ_TRACK_DEPTH_LOG2 = 9
) (
    input  wire         clk,
    input  wire         reset_n,

    input  wire [19:0]  wr_address,
    input  wire         wr_write,
    input  wire [4:0]   wr_burstcount,
    input  wire [255:0] wr_writedata,
    input  wire [31:0]  wr_byteenable,
    output reg          wr_waitrequest,

    input  wire [19:0]  rd_address,
    input  wire         rd_read,
    input  wire [4:0]   rd_burstcount,
    output reg  [255:0] rd_readdata,
    output reg          rd_readdatavalid,
    output reg          rd_waitrequest,

    // Aperture table (ddr_aperture_table): two registered read ports.
    output wire [7:0]   table_w_index,
    input  wire         table_w_ok,
    input  wire [19:0]  table_w_page,
    output wire [7:0]   table_r_index,
    input  wire         table_r_ok,
    input  wire [19:0]  table_r_page,
    input  wire         table_valid,      // armed and generation current
    input  wire [8:0]   table_count,
    output wire         busy,
    input  wire         ddr_path_fault,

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
    input  wire [15:0]  write_complete_count,
    input  wire [15:0]  write_error_count,
    input  wire [3:0]   write_error_code,

    input  wire         clear_error,
    output wire         operation_error_valid,
    output wire [3:0]   operation_error_code
);
    localparam [3:0] ERROR_LEASE = 4'd6;
    localparam [3:0] ERROR_PROTOCOL = 4'd7;
    localparam [3:0] ERROR_WINDOW_INVALID = 4'd8;
    localparam [3:0] ERROR_PIPELINE_FAULT = 4'd15;
    localparam integer CREDIT_W = $clog2(RESPONSE_CREDITS + 1);

    reg error_valid_q;
    reg [3:0] error_code_q;
    reg error_set;
    reg [3:0] error_set_code;

    // =====================================================================
    // Write slave
    // =====================================================================
    // Beat numbers are 16 bits: [15] overflow past 1 MiB, [14:7] slot,
    // [6:1] line, [0] half.
    reg         wb_active;
    reg [4:0]   wb_left;
    reg [15:0]  wb_next_beat;
    wire        w_accept = wr_write && !wr_waitrequest;
    wire [15:0] w_beat = wb_active ? wb_next_beat : {1'b0, wr_address[19:5]};
    wire [4:0]  w_count = wb_active ? wb_left : wr_burstcount;
    wire        w_last = w_count <= 5'd1;
    assign      table_w_index = w_beat[14:7];

    // Table state, registered once (table_valid is a wide compare).
    reg         table_valid_q;
    reg [8:0]   table_count_q;
    always @(posedge clk or negedge reset_n)
        if (!reset_n) begin table_valid_q <= 1'b0; table_count_q <= 9'd0; end
        else begin table_valid_q <= table_valid; table_count_q <= table_count; end

    // Stage 1: accepted beat; its slot's table entry is read meanwhile.
    reg         a_valid, a_last, a_window_ok;
    reg [15:0]  a_beat;
    reg [255:0] a_data;
    reg [31:0]  a_be;
    // Stage 2: beat with its slot verdict and page.
    reg         b_valid, b_last, b_ok;
    reg [3:0]   b_code;
    reg [15:0]  b_beat;
    reg [19:0]  b_page;
    reg [255:0] b_data;
    reg [31:0]  b_be;
    // Stage 3: held lower half of a line.
    reg         h_valid, h_ok;
    reg [3:0]   h_code;
    reg [14:0]  h_line_addr;
    reg [255:0] h_data;
    reg [31:0]  h_be;

    // Line formation (combinational from stage registers).
    wire        b_half = b_beat[0];
    wire [5:0]  b_line = b_beat[6:1];
    wire        hold_lower = b_valid && !b_half && !b_last;
    wire        merge = h_valid && b_half && h_line_addr == b_beat[15:1];
    wire        line_emit = b_valid && !hold_lower;
    wire        line_ok = b_ok && (!merge || h_ok);
    wire [3:0]  line_code = !b_ok ? b_code : h_code;
    wire        orphan = b_valid && h_valid && !merge;    // never for legal bursts
    wire [511:0] line_data = b_half ? {b_data, merge ? h_data : 256'd0} : {256'd0, b_data};
    wire [63:0]  line_be = b_half ? {b_be, merge ? h_be : 32'd0} : {32'd0, b_be};
    localparam integer WL_W = 20 + 6 + 64 + 512;
    wire         wl_push = line_emit && line_ok;
    wire         wl_valid, wl_ready_unused;
    wire [WL_W-1:0] wl_data;
    wire [4:0]   wl_count;
    wire         wl_pop;
    sync_fifo #(.WIDTH(WL_W), .DEPTH_LOG2(3), .RAM_STYLE("MLAB")) write_lines (
        .clk(clk), .reset_n(reset_n),
        .wr_valid(wl_push), .wr_ready(wl_ready_unused),
        .wr_data({b_page, b_line, line_be, line_data}),
        .rd_valid(wl_valid), .rd_ready(wl_pop), .rd_data(wl_data), .count(wl_count));

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            wb_active <= 1'b0; wb_left <= 5'd0; wb_next_beat <= 16'd0;
            a_valid <= 1'b0; a_last <= 1'b0; a_window_ok <= 1'b0; a_beat <= 16'd0;
            b_valid <= 1'b0; b_last <= 1'b0; b_ok <= 1'b0; b_code <= 4'd0;
            b_beat <= 16'd0; b_page <= 20'd0;
            h_valid <= 1'b0; h_ok <= 1'b0; h_code <= 4'd0; h_line_addr <= 15'd0;
            wr_waitrequest <= 1'b1;
        end else begin
            // Up to three beats can still form lines after this decision
            // (stages 1 and 2 and the beat accepted this cycle); the FIFO
            // holds 8.
            wr_waitrequest <= wl_count >= 5'd5;
            a_valid <= w_accept;
            if (w_accept) begin
                a_beat <= w_beat; a_last <= w_last;
                a_window_ok <= table_valid_q && !w_beat[15] &&
                               {1'b0, w_beat[14:7]} < table_count_q;
                if (w_last) wb_active <= 1'b0;
                else begin
                    wb_active <= 1'b1;
                    wb_left <= w_count - 1'b1;
                    wb_next_beat <= w_beat + 1'b1;
                end
            end
            b_valid <= a_valid;
            if (a_valid) begin
                b_beat <= a_beat; b_last <= a_last;
                b_ok <= a_window_ok && table_w_ok;
                b_code <= a_window_ok ? ERROR_LEASE : ERROR_WINDOW_INVALID;
                b_page <= table_w_page;
            end
            if (hold_lower) begin
                h_valid <= 1'b1; h_ok <= b_ok; h_code <= b_code;
                h_line_addr <= b_beat[15:1];
            end else if (b_valid) begin
                h_valid <= 1'b0;
            end
        end
    end
    always @(posedge clk) begin
        if (w_accept) begin a_data <= wr_writedata; a_be <= wr_byteenable; end
        if (a_valid) begin b_data <= a_data; b_be <= a_be; end
        if (hold_lower) begin h_data <= b_data; h_be <= b_be; end
    end

    // =====================================================================
    // Read slave
    // =====================================================================
    wire        cmd_valid, cmd_ready_unused;
    wire [19:0] cmd_data;              // {beat[14:0], burstcount[4:0]}
    wire [READ_COMMAND_DEPTH_LOG2+1:0] cmd_count;
    wire        cmd_pop;
    wire        r_accept = rd_read && !rd_waitrequest;
    sync_fifo #(.WIDTH(20), .DEPTH_LOG2(READ_COMMAND_DEPTH_LOG2), .RAM_STYLE("MLAB")) read_commands (
        .clk(clk), .reset_n(reset_n),
        .wr_valid(r_accept), .wr_ready(cmd_ready_unused),
        .wr_data({rd_address[19:5], rd_burstcount}),
        .rd_valid(cmd_valid), .rd_ready(cmd_pop), .rd_data(cmd_data), .count(cmd_count));

    // Line issuer for the current command. It caches the table entry of the
    // slot it is in (i_tab_*); i_tab_ready drops for 2 cycles after the slot
    // changes while the entry is re-read.
    reg         i_active;
    assign      cmd_pop = !i_active && cmd_valid;
    reg [15:0]  i_beat, i_last;
    wire        i_upper = i_beat[0] || (i_beat + 16'd1 <= i_last);
    wire        i_lower = !i_beat[0];
    reg         i_tab_ready, i_tab_ok;
    reg [1:0]   i_tab_wait;
    reg [3:0]   i_tab_code;
    reg [19:0]  i_tab_page;
    wire        i_ok = i_tab_ok && table_valid_q;
    wire [15:0] i_next = {i_beat[15:1] + 15'd1, 1'b0};
    wire        i_done = i_next > i_last;
    wire        i_slot_change = i_next[15:7] != i_beat[15:7];
    assign      table_r_index = i_beat[14:7];

    reg [CREDIT_W-1:0] outstanding_reads;
    wire       credit_ok = outstanding_reads < CREDIT_W'(RESPONSE_CREDITS);
    wire       mk_full;
    wire       mk_ready_unused;
    wire       mk_valid;
    wire [2:0] mk_data;                // {zero, upper, lower}
    wire [READ_TRACK_DEPTH_LOG2+1:0] mk_count;
    reg        mk_pop;

    // Request output register shared by both directions.
    reg         o_valid, o_write;
    reg [25:0]  o_line;                // {page, line}
    reg [511:0] o_data;
    reg [63:0]  o_be;
    wire        o_free = !o_valid || request_ready;
    reg         rr_read_turn;
    wire        read_wants = i_active && i_tab_ready && i_ok && credit_ok && !mk_full;
    wire        read_zero = i_active && i_tab_ready && !i_ok && !mk_full;
    wire        grant_read = o_free && read_wants && (rr_read_turn || !wl_valid);
    wire        grant_write = o_free && wl_valid && !grant_read;
    assign      wl_pop = grant_write;
    wire        i_step = grant_read || read_zero;
    wire        mk_push = i_step;

    sync_fifo #(.WIDTH(3), .DEPTH_LOG2(READ_TRACK_DEPTH_LOG2), .RAM_STYLE("M20K")) read_masks (
        .clk(clk), .reset_n(reset_n),
        .wr_valid(mk_push), .wr_ready(mk_ready_unused),
        .wr_data({!i_ok, i_upper, i_lower}),
        .rd_valid(mk_valid), .rd_ready(mk_pop), .rd_data(mk_data), .count(mk_count));
    assign mk_full = mk_count >= (READ_TRACK_DEPTH_LOG2+2)'((1 << READ_TRACK_DEPTH_LOG2) - 1);

    assign request_valid = o_valid;
    assign request_write = o_write;
    assign request_address = {o_line, 6'd0};
    assign request_writedata = o_data;
    assign request_byteenable = o_be;

    // Return path: replay each line as one or two beats.
    reg  r_phase;                      // 1: lower already sent, upper next
    wire m_zero = mk_data[2];
    wire r_can = mk_valid && (m_zero || response_valid);
    wire r_send_upper = r_phase || !mk_data[0];
    wire r_finish = r_can && (r_send_upper || !mk_data[1]);
    always @* begin
        mk_pop = r_finish;
    end
    assign response_ready = r_finish && !m_zero;

    // Writes in flight: issued minus completed, from the AFI counters.
    reg [15:0] issued_writes, seen_write_errors;
    wire writes_outstanding = issued_writes != write_complete_count;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            rd_waitrequest <= 1'b1;
            i_active <= 1'b0; i_beat <= 16'd0; i_last <= 16'd0;
            i_tab_ready <= 1'b0; i_tab_ok <= 1'b0; i_tab_wait <= 2'd0;
            i_tab_code <= 4'd0; i_tab_page <= 20'd0;
            outstanding_reads <= {CREDIT_W{1'b0}};
            o_valid <= 1'b0; o_write <= 1'b0; o_line <= 26'd0; o_be <= 64'd0;
            rr_read_turn <= 1'b0;
            r_phase <= 1'b0;
            rd_readdatavalid <= 1'b0;
            issued_writes <= 16'd0; seen_write_errors <= 16'd0;
        end else begin
            rd_waitrequest <= cmd_count >= (READ_COMMAND_DEPTH_LOG2+2)'((1 << READ_COMMAND_DEPTH_LOG2) - 1);
            // Load the next command when the issuer is idle.
            if (cmd_pop) begin
                i_active <= 1'b1;
                i_beat <= {1'b0, cmd_data[19:5]};
                i_last <= {1'b0, cmd_data[19:5]} + {11'd0, cmd_data[4:0]} - 16'd1;
                i_tab_ready <= 1'b0; i_tab_wait <= 2'd2;
            end else if (i_step) begin
                i_beat <= i_next;
                if (i_done) i_active <= 1'b0;
                else if (i_slot_change) begin i_tab_ready <= 1'b0; i_tab_wait <= 2'd2; end
            end else if (i_active && !i_tab_ready) begin
                // Address (i_beat slot) was presented last cycle; the RAM
                // output is valid now on the second waiting cycle.
                if (i_tab_wait == 2'd1) begin
                    i_tab_ready <= 1'b1;
                    i_tab_ok <= table_valid_q && !i_beat[15] &&
                                {1'b0, i_beat[14:7]} < table_count_q && table_r_ok;
                    i_tab_code <= (table_valid_q && !i_beat[15] &&
                                   {1'b0, i_beat[14:7]} < table_count_q) ?
                                  ERROR_LEASE : ERROR_WINDOW_INVALID;
                    i_tab_page <= table_r_page;
                end
                i_tab_wait <= i_tab_wait - 2'd1;
            end

            if (o_free) o_valid <= grant_read || grant_write;
            if (grant_read || grant_write) begin
                o_write <= grant_write;
                o_line <= grant_write ? wl_data[WL_W-1 -: 26] : {i_tab_page, i_beat[6:1]};
                o_be <= grant_write ? wl_data[575:512] : 64'hffff_ffff_ffff_ffff;
                rr_read_turn <= grant_write;
            end
            if (request_valid && request_ready && request_write)
                issued_writes <= issued_writes + 1'b1;

            outstanding_reads <= outstanding_reads + {{(CREDIT_W-1){1'b0}}, grant_read}
                                 - {{(CREDIT_W-1){1'b0}}, response_ready};

            rd_readdatavalid <= r_can;
            if (r_can) r_phase <= !r_finish;
            if (write_error_count != seen_write_errors)
                seen_write_errors <= write_error_count;
        end
    end
    always @(posedge clk) begin
        if (grant_write) o_data <= wl_data[511:0];
        if (r_can)
            rd_readdata <= m_zero ? 256'd0 :
                           (r_send_upper ? response_readdata[511:256] : response_readdata[255:0]);
    end

    // =====================================================================
    // Errors and busy
    // =====================================================================
    always @* begin
        error_set = 1'b0;
        error_set_code = 4'd0;
        if (orphan) begin
            error_set = 1'b1; error_set_code = ERROR_PROTOCOL;
        end else if (line_emit && !line_ok) begin
            error_set = 1'b1; error_set_code = line_code;
        end else if (read_zero) begin
            error_set = 1'b1; error_set_code = i_tab_code;
        end else if (response_ready && response_error != 4'd0) begin
            error_set = 1'b1; error_set_code = response_error;
        end else if (write_error_count != seen_write_errors) begin
            error_set = 1'b1; error_set_code = write_error_code;
        end
    end
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            error_valid_q <= 1'b0; error_code_q <= 4'd0;
        end else if (error_set) begin
            error_valid_q <= 1'b1; error_code_q <= error_set_code;
        end else if (clear_error) begin
            error_valid_q <= 1'b0;
        end
    end
    assign operation_error_valid = error_valid_q || ddr_path_fault;
    assign operation_error_code = error_valid_q ? error_code_q :
                                  (ddr_path_fault ? ERROR_PIPELINE_FAULT : 4'd0);
    // busy is registered (it feeds the operation gate's state). The Avalon
    // strobes are ORed in directly, so coverage is continuous: a strobe makes
    // busy high in its own cycle, and the state it creates is in busy_q from
    // the next cycle on.
    wire busy_now = wr_write || rd_read || wb_active || a_valid || b_valid || h_valid || wl_valid ||
                    wl_count != 5'd0 || o_valid || cmd_valid || cmd_count != 0 || i_active ||
                    mk_valid || mk_count != 0 || outstanding_reads != 0 ||
                    writes_outstanding || ddr_path_fault;
    reg busy_q;
    always @(posedge clk or negedge reset_n)
        if (!reset_n) busy_q <= 1'b0;
        else busy_q <= busy_now;
    assign busy = busy_q || wr_write || rd_read;

    // synthesis translate_off
    always @(posedge clk) if (reset_n) begin
        if (wl_push && !wl_ready_unused) $fatal(1, "ddr_line_burst_port: write-line FIFO overflow");
        if (r_accept && !cmd_ready_unused) $fatal(1, "ddr_line_burst_port: read command FIFO overflow");
        if (orphan) $display("ddr_line_burst_port: WARNING orphaned half line");
    end
    // synthesis translate_on
endmodule

`default_nettype wire
