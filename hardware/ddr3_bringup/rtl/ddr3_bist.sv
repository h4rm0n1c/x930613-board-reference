`default_nettype none

module ddr3_bist #(
    parameter integer TIMEOUT_CYCLES = 200_000_000,
    parameter integer WORD_COUNT = 4,
    parameter integer WALKING_DATA = 0,
    parameter integer ADDRESS_TEST = 0,
    parameter integer FULL_SCAN = 0,
    parameter [25:0] START_WORD = 26'd0
) (
    input  wire         clk,
    input  wire         reset_n,
    input  wire         init_done,
    input  wire         cal_success,
    input  wire         cal_fail,
    output wire         avl_beginbursttransfer,
    output wire [25:0]  avl_address,
    output wire [6:0]   avl_burstcount,
    output wire         avl_read,
    output wire         avl_write,
    output wire [511:0] avl_writedata,
    output wire [63:0]  avl_byteenable,
    input  wire         avl_waitrequest_n,
    input  wire [511:0] avl_readdata,
    input  wire         avl_readdatavalid,
    input  wire [3:0]   avl_rdata_error,
    input  wire         ecc_interrupt,
    output reg          bist_done,
    output reg          bist_fail,
    output reg  [3:0]   failure_code,
    output reg  [25:0]  failure_address,
    output reg  [511:0] failure_expected,
    output reg  [511:0] failure_observed,
    output reg  [3:0]   failure_ecc_status,
    output reg          failure_ecc_interrupt
);

    localparam [3:0] WAIT_CAL  = 4'd0;
    localparam [3:0] WRITE_REQ = 4'd1;
    localparam [3:0] WRITE_GAP = 4'd2;
    localparam [3:0] READ_REQ  = 4'd3;
    localparam [3:0] READ_WAIT = 4'd4;
    localparam [3:0] READ_NEXT = 4'd5;
    localparam [3:0] DONE      = 4'd6;
    localparam [3:0] FAILED    = 4'd7;

    reg [3:0] state;
    localparam integer INDEX_WIDTH = (WORD_COUNT <= 2) ? 1 : $clog2(WORD_COUNT);
    localparam [INDEX_WIDTH-1:0] HALF_WORD_COUNT =
        {1'b1, {(INDEX_WIDTH-1){1'b0}}};
    localparam [INDEX_WIDTH-1:0] LAST_WORD = INDEX_WIDTH'(WORD_COUNT - 1);
    reg [INDEX_WIDTH-1:0] word_index;
    reg [31:0] timeout_count;

    function automatic [511:0] test_pattern(input [INDEX_WIDTH-1:0] index);
        integer byte_index;
        integer data_bit;
        reg [7:0] address_mix;
        reg [511:0] value;
        begin
            if (WALKING_DATA != 0) begin
                if (index < HALF_WORD_COUNT) begin
                    value = 512'b0;
                    data_bit = integer'(index);
                    value[data_bit] = 1'b1;
                end else begin
                    value = {512{1'b1}};
                    data_bit = integer'(index) - integer'(HALF_WORD_COUNT);
                    value[data_bit] = 1'b0;
                end
            end else if (ADDRESS_TEST != 0) begin
                for (byte_index = 0; byte_index < 64; byte_index = byte_index + 1)
                    value[byte_index*8 +: 8] =
                        8'ha5 ^ 8'(index) ^ byte_index[7:0];
            end else if (FULL_SCAN != 0) begin
                value = 512'b0;
                // Vary every byte lane while retaining an injective address tag
                // in the low 2*INDEX_WIDTH bits for alias detection.
                for (byte_index = 0; byte_index < 64; byte_index = byte_index + 1) begin
                    address_mix = 8'(index) ^ 8'(index >> 8) ^
                                  8'(index >> 16) ^ 8'(byte_index * 8'h3d);
                    value[byte_index*8 +: 8] = 8'ha5 ^ address_mix;
                end
                value[INDEX_WIDTH-1:0] = index;
                value[(2*INDEX_WIDTH)-1:INDEX_WIDTH] = ~index;
            end else begin
                for (byte_index = 0; byte_index < 64; byte_index = byte_index + 1)
                    value[byte_index*8 +: 8] =
                        8'h3c ^ (index[1:0] * 8'h51) ^ byte_index[7:0];
            end
            test_pattern = value;
        end
    endfunction

    function automatic [25:0] test_address(input [INDEX_WIDTH-1:0] index);
        integer address_bit;
        reg [25:0] value;
        begin
            if (ADDRESS_TEST != 0) begin
                value = 26'b0;
                if (index != 0) begin
                    address_bit = integer'(index) - 1;
                    value[address_bit] = 1'b1;
                end
                test_address = value;
            end else if (FULL_SCAN != 0) begin
                test_address = START_WORD + 26'(index);
            end else begin
                test_address = {{(26-INDEX_WIDTH){1'b0}}, index};
            end
        end
    endfunction

    wire read_response =
        ((state == READ_REQ) && avl_waitrequest_n && avl_readdatavalid) ||
        ((state == READ_WAIT) && avl_readdatavalid);

    assign avl_beginbursttransfer = (state == WRITE_REQ) || (state == READ_REQ);
    assign avl_address = test_address(word_index);
    assign avl_burstcount = 7'd1;
    assign avl_read = (state == READ_REQ);
    assign avl_write = (state == WRITE_REQ);
    assign avl_writedata = test_pattern(word_index);
    assign avl_byteenable = 64'hffff_ffff_ffff_ffff;

    // Keep the current address in the status register while the test is
    // active. On the cycle that enters FAILED this captures the failing word;
    // it then remains stable. This avoids putting the wide failure-event
    // decode on the address-register data path.
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n)
            failure_address <= 26'd0;
        else if (state != FAILED)
            failure_address <= test_address(word_index);
    end

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= WAIT_CAL;
            word_index <= {INDEX_WIDTH{1'b0}};
            timeout_count <= 32'd0;
            bist_done <= 1'b0;
            bist_fail <= 1'b0;
            failure_code <= 4'd0;
            failure_expected <= 512'd0;
            failure_observed <= 512'd0;
            failure_ecc_status <= 4'd0;
            failure_ecc_interrupt <= 1'b0;
        end else if (state != DONE && state != FAILED &&
                     (cal_fail || ecc_interrupt || (|avl_rdata_error))) begin
            state <= FAILED;
            timeout_count <= 32'd0;
            bist_fail <= 1'b1;
            failure_code <= cal_fail ? 4'd3 : 4'd2;
            failure_expected <= test_pattern(word_index);
            failure_observed <= avl_readdata;
            failure_ecc_status <= avl_rdata_error;
            failure_ecc_interrupt <= ecc_interrupt;
        end else if (read_response) begin
            timeout_count <= 32'd0;
            if (avl_readdata != test_pattern(word_index)) begin
                state <= FAILED;
                bist_fail <= 1'b1;
                failure_code <= 4'd1;
                failure_expected <= test_pattern(word_index);
                failure_observed <= avl_readdata;
                failure_ecc_status <= 4'd0;
                failure_ecc_interrupt <= 1'b0;
            end else begin
                state <= READ_NEXT;
            end
        end else begin
            case (state)
                WAIT_CAL: begin
                    if (init_done && cal_success) begin
                        state <= WRITE_REQ;
                        word_index <= {INDEX_WIDTH{1'b0}};
                        timeout_count <= 32'd0;
                    end
                end
                WRITE_REQ: begin
                    if (avl_waitrequest_n) begin
                        state <= WRITE_GAP;
                        timeout_count <= 32'd0;
                    end else if (timeout_count >= TIMEOUT_CYCLES - 1) begin
                        state <= FAILED;
                        bist_fail <= 1'b1;
                        failure_code <= 4'd4;
                        failure_expected <= test_pattern(word_index);
                        failure_observed <= 512'd0;
                        failure_ecc_status <= 4'd0;
                        failure_ecc_interrupt <= 1'b0;
                        timeout_count <= 32'd0;
                    end else begin
                        timeout_count <= timeout_count + 1'b1;
                    end
                end
                WRITE_GAP: begin
                    if (word_index == LAST_WORD) begin
                        word_index <= {INDEX_WIDTH{1'b0}};
                        state <= READ_REQ;
                    end else begin
                        word_index <= word_index + 1'b1;
                        state <= WRITE_REQ;
                    end
                end
                READ_REQ: begin
                    if (avl_waitrequest_n) begin
                        state <= READ_WAIT;
                        timeout_count <= 32'd0;
                    end else if (timeout_count >= TIMEOUT_CYCLES - 1) begin
                        state <= FAILED;
                        bist_fail <= 1'b1;
                        failure_code <= 4'd5;
                        failure_expected <= test_pattern(word_index);
                        failure_observed <= 512'd0;
                        failure_ecc_status <= 4'd0;
                        failure_ecc_interrupt <= 1'b0;
                        timeout_count <= 32'd0;
                    end else begin
                        timeout_count <= timeout_count + 1'b1;
                    end
                end
                READ_WAIT: begin
                    if (timeout_count >= TIMEOUT_CYCLES - 1) begin
                        state <= FAILED;
                        bist_fail <= 1'b1;
                        failure_code <= 4'd5;
                        failure_expected <= test_pattern(word_index);
                        failure_observed <= 512'd0;
                        failure_ecc_status <= 4'd0;
                        failure_ecc_interrupt <= 1'b0;
                        timeout_count <= 32'd0;
                    end else begin
                        timeout_count <= timeout_count + 1'b1;
                    end
                end
                READ_NEXT: begin
                    timeout_count <= 32'd0;
                    if (word_index == LAST_WORD) begin
                        state <= DONE;
                        bist_done <= 1'b1;
                    end else begin
                        word_index <= word_index + 1'b1;
                        state <= READ_REQ;
                    end
                end
                DONE: begin
                    bist_done <= 1'b1;
                end
                FAILED: begin
                    bist_fail <= 1'b1;
                end
                default: begin
                    state <= FAILED;
                    bist_fail <= 1'b1;
                end
            endcase
        end
    end

endmodule

`default_nettype wire
