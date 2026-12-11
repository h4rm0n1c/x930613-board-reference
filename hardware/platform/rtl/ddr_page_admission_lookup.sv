`timescale 1ns/1ps
`default_nettype none
// One outstanding page-specific request.  Bundled page, request ID, result and
// generation stay stable while request/ack toggles cross clock domains.  Gray
// generation may lag AFI; this is an admission check, not an instantaneous
// retirement barrier.  A selector mismatch suppresses admission combinationally.
// The generation moves only on revocation, so a negative answer can become
// stale when the page is allocated later; it is re-queried every
// NEGATIVE_RETRY_CYCLES PCIe clocks while the same page stays selected.
module ddr_page_admission_lookup #(
    parameter integer PAGE_WIDTH = 20,
    parameter integer ID_WIDTH = 16,
    parameter integer GEN_WIDTH = 32,
    parameter integer NEGATIVE_RETRY_CYCLES = 256
) (
    input wire pcie_clk, input wire pcie_reset_n,
    input wire [PAGE_WIDTH-1:0] selected_page, input wire selected_valid,
    output wire page_owned_ok,
    output wire result_current,
    output wire [GEN_WIDTH-1:0] current_generation_gray,
    // Lease for the line fabric: the page and admission generation behind
    // page_owned_ok. The AFI side rechecks the generation per line.
    output wire [PAGE_WIDTH-1:0] lease_page,
    output wire [GEN_WIDTH-1:0] lease_generation_gray,
    input wire afi_clk, input wire afi_reset_n,
    input wire [GEN_WIDTH-1:0] afi_generation_gray,
    output wire query_valid, input wire query_ready,
    output wire [PAGE_WIDTH-1:0] query_page,
    output wire [ID_WIDTH-1:0] query_id,
    input wire response_valid, input wire [PAGE_WIDTH-1:0] response_page,
    input wire [ID_WIDTH-1:0] response_id, input wire response_ok,
    input wire [GEN_WIDTH-1:0] response_generation_gray
);
    wire reset_n = pcie_reset_n && afi_reset_n;
    (* async_reg = "true" *) reg pcie_release1, pcie_release2, afi_release1, afi_release2;
    always @(posedge pcie_clk or negedge reset_n)
        if (!reset_n) begin pcie_release1<=0; pcie_release2<=0; end
        else begin pcie_release1<=1; pcie_release2<=pcie_release1; end
    always @(posedge afi_clk or negedge reset_n)
        if (!reset_n) begin afi_release1<=0; afi_release2<=0; end
        else begin afi_release1<=1; afi_release2<=afi_release1; end
    reg request_toggle, response_toggle, response_seen;
    (* async_reg = "true" *) reg req_sync1, req_sync2, ack_sync1, ack_sync2;
    (* async_reg = "true" *) reg [GEN_WIDTH-1:0] gen_sync1, gen_sync2;
    reg [PAGE_WIDTH-1:0] request_page_q, result_page_q, return_page_q;
    reg [ID_WIDTH-1:0] request_id_q, result_id_q, return_id_q, latest_id;
    reg [PAGE_WIDTH-1:0] observed_page;
    reg observed_valid;
    reg [GEN_WIDTH-1:0] observed_generation;
    wire selection_changed = selected_valid != observed_valid ||
                             (selected_valid && selected_page != observed_page);
    wire generation_changed = gen_sync2 != observed_generation;
    reg [GEN_WIDTH-1:0] result_generation_q, return_generation_q;
    reg result_ok_q, result_valid_q, return_ok_q;
    reg [1:0] afi_state;
    reg afi_seen;
    reg [15:0] negative_age;
    wire pending = request_toggle != response_seen;
    wire matching = result_valid_q && selected_valid &&
                    result_page_q == selected_page && result_id_q == latest_id &&
                    result_generation_q == gen_sync2;
    assign result_current = matching;
    assign current_generation_gray = gen_sync2;
    assign page_owned_ok = pcie_release2 && matching && result_ok_q;
    assign lease_page = result_page_q;
    assign lease_generation_gray = result_generation_q;
    assign query_valid = afi_release2 && afi_state == 2'd1;
    assign query_page = request_page_q;
    assign query_id = request_id_q;
    always @(posedge pcie_clk or negedge pcie_release2) begin
        if (!pcie_release2) begin
            request_toggle<=0; response_seen<=0; ack_sync1<=0; ack_sync2<=0;
            gen_sync1<=0; gen_sync2<=0; request_page_q<=0; request_id_q<=0;
            result_page_q<=0; result_id_q<=0; result_generation_q<=0;
            result_ok_q<=0; result_valid_q<=0; latest_id<=0;
            observed_page<=0; observed_valid<=0; observed_generation<=0;
            negative_age<=0;
        end else begin
            ack_sync1<=response_toggle; ack_sync2<=ack_sync1;
            gen_sync1<=afi_generation_gray; gen_sync2<=gen_sync1;
            observed_page<=selected_page; observed_valid<=selected_valid;
            observed_generation<=gen_sync2;
            if (selection_changed || generation_changed) begin
                latest_id<=latest_id+1'b1;
                result_valid_q<=0;
            end
            if (result_valid_q && (!selected_valid || result_page_q != selected_page ||
                                   result_generation_q != gen_sync2)) result_valid_q<=0;
            // Retry a current negative answer after a back-off; a positive
            // answer is never dropped here (only revocation ends it).
            if (matching && !result_ok_q) begin
                if (negative_age >= 16'(NEGATIVE_RETRY_CYCLES - 1)) begin
                    negative_age<=0;
                    result_valid_q<=0;
                end else negative_age<=negative_age+1'b1;
            end else negative_age<=0;
            if (pending && ack_sync2 != response_seen) begin
                response_seen<=ack_sync2;
                result_page_q<=return_page_q; result_id_q<=return_id_q;
                result_generation_q<=return_generation_q; result_ok_q<=return_ok_q;
                result_valid_q<=1;
            end
            if (!pending && selected_valid && !matching && !selection_changed && !generation_changed) begin
                request_page_q<=selected_page; request_id_q<=latest_id;
                request_toggle<=~request_toggle; result_valid_q<=0;
            end
        end
    end
    always @(posedge afi_clk or negedge afi_release2) begin
        if (!afi_release2) begin
            req_sync1<=0; req_sync2<=0; afi_seen<=0; afi_state<=0;
            response_toggle<=0; return_page_q<=0; return_id_q<=0;
            return_generation_q<=0; return_ok_q<=0;
        end else begin
            req_sync1<=request_toggle; req_sync2<=req_sync1;
            case (afi_state)
                0: if(req_sync2!=afi_seen) afi_state<=1;
                1: if(query_valid && query_ready) begin afi_seen<=req_sync2; afi_state<=2; end
                2: if(response_valid) begin
                    return_page_q<=response_page; return_id_q<=response_id;
                    return_generation_q<=response_generation_gray; return_ok_q<=response_ok;
                    response_toggle<=afi_seen; afi_state<=0;
                end
                default: afi_state<=0;
            endcase
        end
    end
endmodule
`default_nettype wire
