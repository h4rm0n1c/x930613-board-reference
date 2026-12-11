`timescale 1ns/1ps
`default_nettype none
// PCIe-domain table. The validator owns the lookup selector while active.
module ddr_aperture_table #(
    parameter integer PAGE_WIDTH = 20,
    parameter integer GEN_WIDTH = 32,
    parameter integer NEGATIVE_RETRY_CYCLES = 256
) (
    input wire clk, input wire reset_n,
    input wire entry_write, input wire [7:0] entry_index,
    input wire [PAGE_WIDTH-1:0] entry_page,
    input wire [8:0] count, input wire arm, input wire disarm, input wire busy,
    output reg armed, output reg validating, output reg validation_failed,
    output reg refused, output reg [8:0] ok_count,
    output wire table_valid, output wire revoked,
    output reg [GEN_WIDTH-1:0] armed_generation,
    input wire [GEN_WIDTH-1:0] current_generation_gray,
    output reg [PAGE_WIDTH-1:0] selected_page, output wire selected_valid,
    input wire result_current, input wire [PAGE_WIDTH-1:0] result_page,
    input wire page_owned_ok,
    input wire clear_refused,
    output wire [8:0] armed_count,
    // Two registered read ports for the burst port (write and read sides).
    input wire [7:0] read_index, output reg read_ok,
    output reg [PAGE_WIDTH-1:0] read_page,
    input wire [7:0] read2_index, output reg read2_ok,
    output reg [PAGE_WIDTH-1:0] read2_page
);
    (* ramstyle = "M20K" *) reg [PAGE_WIDTH:0] entries [0:255];
    reg [8:0] walk_index, count_q, found;
    reg [GEN_WIDTH-1:0] generation_q;
    reg restarted;
    reg [15:0] negative_age;
    reg [1:0] state;
    reg [PAGE_WIDTH:0] validation_entry;
    localparam LOAD = 0, CAPTURE = 1, WAIT_RESULT = 2, FINISH = 3;
    assign selected_valid = validating && state == WAIT_RESULT;
    assign table_valid = armed && current_generation_gray == armed_generation;
    assign revoked = armed && !table_valid;
    assign armed_count = count_q;
    // One write port (host entry or validator verdict, never both: host
    // writes are refused while validating) and two registered read ports,
    // all in a plain clocked block so Quartus can infer M20K.
    wire host_write = entry_write && !busy && !validating;
    wire verdict_write = validating && state == WAIT_RESULT && result_current &&
                         result_page == selected_page &&
                         (page_owned_ok || negative_age >= 16'(NEGATIVE_RETRY_CYCLES-1));
    wire ram_we = host_write || verdict_write;
    wire [7:0] ram_waddr = verdict_write ? walk_index[7:0] : entry_index;
    wire [PAGE_WIDTH:0] ram_wdata = verdict_write ? {page_owned_ok, selected_page}
                                                  : {1'b0, entry_page};
    // The write port is registered once. The enable and data depend on the
    // burst port's busy term and on the admission lookup, and both are too
    // deep to meet the M20K input setup directly (2026-11-13 fit: data mover
    // address -> busy -> datain). The one-cycle delay is safe for these
    // reasons:
    // - a host write lands before the earliest validator read, because arm
    //   is sampled no sooner than the cycle after it and LOAD reads one
    //   cycle later still;
    // - the validator never reads back the entry it just wrote;
    // - the burst port reads entries only once the table is armed, after
    //   the final verdict has landed.
    reg ram_we_q;
    reg [7:0] ram_waddr_q;
    reg [PAGE_WIDTH:0] ram_wdata_q;
    always @(posedge clk) begin
        ram_we_q <= reset_n && ram_we;
        ram_waddr_q <= ram_waddr;
        ram_wdata_q <= ram_wdata;
        if (ram_we_q) entries[ram_waddr_q] <= ram_wdata_q;
        {read_ok, read_page} <= entries[read_index];
        {read2_ok, read2_page} <= entries[read2_index];
        validation_entry <= entries[walk_index[7:0]];
    end
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            armed<=0; validating<=0; validation_failed<=0; refused<=0;
            ok_count<=0; armed_generation<=0; walk_index<=0; count_q<=0;
            found<=0; generation_q<=0; restarted<=0; negative_age<=0;
            selected_page<=0; state<=LOAD;
        end else begin
            if (clear_refused) refused<=0;
            if ((entry_write || arm) && (busy || validating)) refused<=1;
            if (disarm) armed<=0;
            if (host_write) armed<=0;
            if (arm && !busy && !validating) begin
                armed<=0; validation_failed<=0; ok_count<=0;
                if (count == 0 || count > 256) validation_failed<=1;
                else begin
                    validating<=1; count_q<=count; walk_index<=0; found<=0;
                    generation_q<=current_generation_gray; restarted<=0;
                    negative_age<=0; state<=LOAD;
                end
            end else if (validating) begin
                case (state)
                    LOAD: state<=CAPTURE;
                    CAPTURE: begin
                        selected_page<=validation_entry[PAGE_WIDTH-1:0];
                        negative_age<=0; state<=WAIT_RESULT;
                    end
                    WAIT_RESULT: begin
                        if (result_current && result_page == selected_page) begin
                            if (verdict_write) begin
                                if (page_owned_ok) found<=found+1'b1;
                                if (walk_index+1'b1 == count_q) state<=FINISH;
                                else begin walk_index<=walk_index+1'b1; state<=LOAD; end
                                negative_age<=0;
                            end else negative_age<=negative_age+1'b1;
                        end else negative_age<=0;
                    end
                    FINISH: begin
                        if (current_generation_gray != generation_q) begin
                            if (restarted) begin
                                validating<=0; validation_failed<=1;
                            end else begin
                                restarted<=1; generation_q<=current_generation_gray;
                                walk_index<=0; found<=0; state<=LOAD;
                            end
                        end else begin
                            validating<=0; armed<=1; armed_generation<=generation_q;
                            ok_count<=found;
                        end
                    end
                    default: state<=LOAD;
                endcase
            end
        end
    end
endmodule
`default_nettype wire
