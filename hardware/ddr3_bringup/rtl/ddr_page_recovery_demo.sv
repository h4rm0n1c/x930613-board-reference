`default_nettype none

// Card-side, destructive disposable-data example. One owned page is written
// and checked in full. A fatal read reports loss, waits for retirement AND
// application acknowledgement, then allocates and initializes a fresh page.
// Reinitializing a pattern is not recovery of the original application data.
// The allocator remains monotonic; this does not implement free or sessions.
module ddr_page_recovery_demo #(
    parameter integer PAGE_ADDR_WIDTH = 20,
    parameter integer VERIFY_PASSES = 3,
    parameter integer TIMEOUT_CYCLES = 100000
) (
    input wire clk, reset_n, start, service_failed,
    output wire allocate_valid,
    input wire allocate_ready, allocation_valid,
    output wire allocation_ready,
    input wire allocation_success,
    input wire [PAGE_ADDR_WIDTH-1:0] allocation_page,
    output wire request_valid,
    input wire request_ready,
    output wire request_write,
    output wire [PAGE_ADDR_WIDTH-1:0] request_page,
    output wire [5:0] request_word_in_page,
    output wire [511:0] request_writedata,
    output wire [63:0] request_byteenable,
    input wire response_valid,
    output wire response_ready,
    input wire [511:0] response_readdata,
    input wire [3:0] response_error,
    input wire retired_valid,
    input wire [PAGE_ADDR_WIDTH-1:0] retired_page,
    output wire loss_valid,
    input wire loss_ready,
    output wire [PAGE_ADDR_WIDTH-1:0] loss_page,
    output wire [31:0] loss_generation,
    output reg [3:0] loss_reason,
    output reg [31:0] loss_count, rebuild_count, verified_passes,
    output reg done, failed,
    output reg [2:0] failure_reason
);
    localparam [3:0] IDLE=0, ALLOCATE=1, ALLOCATION=2,
        WRITE=3, WRITE_RESPONSE=4, READ=5, READ_RESPONSE=6,
        LOST=7, FINISHED=8;
    reg [3:0] state;
    reg [PAGE_ADDR_WIDTH-1:0] page;
    reg [31:0] generation, watchdog;
    reg [5:0] word_index;
    reg loss_acknowledged, retirement_seen;
    wire matched_retirement = retired_valid && retired_page == page;

    function automatic [511:0] pattern(input [31:0] epoch, input [5:0] word_number);
        for (integer lane=0; lane<16; lane=lane+1)
            pattern[lane*32+:32] = 32'h93061300 ^ epoch ^
                ({26'b0,word_number} << 8) ^ (32'(lane)*32'h01010101);
    endfunction

    assign allocate_valid = state==ALLOCATE && !failed;
    assign allocation_ready = state==ALLOCATION && !failed;
    assign request_valid = (state==WRITE || state==READ) && !failed;
    assign request_write = state==WRITE;
    assign request_page = page;
    assign request_word_in_page = word_index;
    assign request_writedata = pattern(generation,word_index);
    assign request_byteenable = 64'hffffffffffffffff;
    assign response_ready = (state==WRITE_RESPONSE || state==READ_RESPONSE) && !failed;
    assign loss_valid = state==LOST && !loss_acknowledged && !failed;
    assign loss_page = page;
    assign loss_generation = generation;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state<=IDLE; page<=0; generation<=0; watchdog<=0; word_index<=0;
            loss_acknowledged<=0; retirement_seen<=0; loss_reason<=0;
            loss_count<=0; rebuild_count<=0; verified_passes<=0;
            done<=0; failed<=0; failure_reason<=0;
        end else if (!failed && !done) begin
            if (matched_retirement && state!=IDLE && state!=ALLOCATE && state!=ALLOCATION)
                retirement_seen<=1;
            if (service_failed) begin
                failed<=1; failure_reason<=3'd4;
            end else if (state!=IDLE && state!=LOST && watchdog>=TIMEOUT_CYCLES-1) begin
                failed<=1; failure_reason<=3'd5;
            end else begin
                if (state==IDLE || state==LOST) watchdog<=0;
                else watchdog<=watchdog+1;
                case (state)
                    IDLE: if (start) state<=ALLOCATE;
                    ALLOCATE: if (allocate_valid && allocate_ready) begin
                        state<=ALLOCATION; watchdog<=0;
                    end
                    ALLOCATION: if (allocation_valid && allocation_ready) begin
                        watchdog<=0;
                        if (!allocation_success) begin failed<=1; failure_reason<=3'd1; end
                        else if (generation==32'hffffffff) begin failed<=1; failure_reason<=3'd6; end
                        else begin
                            page<=allocation_page; generation<=generation+1;
                            if (loss_count!=0) rebuild_count<=rebuild_count+1;
                            word_index<=0; retirement_seen<=0; loss_acknowledged<=0;
                            state<=WRITE;
                        end
                    end
                    WRITE,READ: if (request_valid && request_ready) begin
                        watchdog<=0; state<=state==WRITE ? WRITE_RESPONSE : READ_RESPONSE;
                    end
                    WRITE_RESPONSE,READ_RESPONSE: if (response_valid && response_ready) begin
                        watchdog<=0;
                        if (response_error==4'hf || response_error==4'd1) begin
                            loss_count<=loss_count+1; loss_reason<=response_error;
                            loss_acknowledged<=0;
                            // BAD_PAGE already establishes committed map rejection.
                            if (response_error==4'd1) retirement_seen<=1;
                            state<=LOST;
                        end else if (response_error==4'd3) begin
                            state<=state==WRITE_RESPONSE ? WRITE : READ;
                        end else if (response_error!=0) begin
                            failed<=1; failure_reason<=3'd3;
                        end else if (state==READ_RESPONSE && response_readdata!=pattern(generation,word_index)) begin
                            failed<=1; failure_reason<=3'd2;
                        end else if (word_index!=63) begin
                            word_index<=word_index+6'd1;
                            state<=state==WRITE_RESPONSE ? WRITE : READ;
                        end else if (state==WRITE_RESPONSE) begin
                            word_index<=0; state<=READ;
                        end else begin
                            verified_passes<=verified_passes+1;
                            if (verified_passes+1>=32'(VERIFY_PASSES)) begin
                                done<=1; state<=FINISHED;
                            end else begin word_index<=0; state<=WRITE; end
                        end
                    end
                    LOST: begin
                        if (loss_valid && loss_ready) loss_acknowledged<=1;
                        // Both orders are legal. Neither notification alone permits reuse.
                        if ((loss_acknowledged || loss_ready) &&
                            (retirement_seen || matched_retirement)) begin
                            watchdog<=0; state<=ALLOCATE;
                        end
                    end
                    default: begin failed<=1; failure_reason<=3'd7; end
                endcase
            end
        end
    end
endmodule
`default_nettype wire
