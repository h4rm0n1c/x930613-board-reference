`timescale 1ns/1ps
`default_nettype none

// Destructive qualification test for the complete configured DDR user space.
// Address-signature write/read is followed by March C- with zero/one backgrounds.
// Data errors are accumulated and the test continues; calibration and bus
// timeouts remain fatal because meaningful coverage is then impossible.
module ddr3_comprehensive_bist #(
    parameter integer TIMEOUT_CYCLES = 200_000_000,
    parameter integer WORD_COUNT = 67_108_864,
    parameter [25:0] START_WORD = 26'd0,
    parameter [0:0] CAPTURE_ECC_EVENT_DATA = 1'b0
) (
    input  wire         clk,
    input  wire         reset_n,
    input  wire         init_done,
    input  wire         cal_success,
    input  wire         cal_fail,
    input  wire         test_enable,
    input  wire         ecc_pause_enable,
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
    // Every data mismatch or generated EMIF DBE status retires the containing page.
    // This stream is independent of the detailed mismatch counters/log.
    input  wire         qualification_fault_ready,
    output reg          qualification_fault_valid,
    output reg  [25:0]  qualification_fault_word_address,
    output reg          bist_done,
    output reg          bist_fail,
    output reg  [3:0]   result_code,
    output reg  [3:0]   fatal_code,
    output reg          event_valid,
    output reg  [25:0]  event_address,
    output reg          event_data_valid,
    output reg          last_irq_valid,
    output reg  [25:0]  last_irq_address,
    output reg  [2:0]   last_irq_phase,
    output reg          last_irq_data_valid,
    output reg  [3:0]   last_irq_ecc_status,
    output reg  [511:0] event_expected,
    output reg  [511:0] event_observed,
    output reg  [3:0]   event_ecc_status,
    output reg          event_ecc_interrupt,
    output reg          mismatch_valid,
    output reg  [25:0]  mismatch_address,
    output reg  [511:0] mismatch_expected,
    output reg  [511:0] mismatch_observed,
    output reg          last_mismatch_valid,
    output reg  [25:0]  last_mismatch_address,
    output reg  [2:0]   last_mismatch_phase,
    output reg  [63:0]  last_mismatch_byte_mask,
    output reg  [7:0]   last_mismatch_bit_mask,
    output reg          first_irq_valid,
    output reg  [25:0]  first_irq_address,
    output reg  [31:0]  mismatch_count,
    output reg  [31:0]  ecc_status_count,
    output reg  [31:0]  ecc_interrupt_count,
    output reg  [7:0]   phase_error_mask,
    output reg  [15:0]  region_error_mask,
    output reg  [527:0] mismatch_log,
    output reg  [4:0]   mismatch_log_count,
    output reg          mismatch_log_overflow,
    output reg  [2:0]   current_phase,
    output wire [25:0]  current_address,
    output wire [127:0] phase_mismatch_counts,
    output wire [255:0] region_mismatch_counts
);

    localparam [3:0] WAIT_CAL = 4'd0;
    localparam [3:0] WRITE_REQ = 4'd1;
    localparam [3:0] WRITE_ADVANCE = 4'd2;
    localparam [3:0] READ_REQ = 4'd3;
    localparam [3:0] READ_WAIT = 4'd4;
    localparam [3:0] READ_POST = 4'd5;
    localparam [3:0] ADVANCE = 4'd6;
    localparam [3:0] DONE = 4'd7;
    localparam [3:0] FATAL = 4'd8;
    localparam [3:0] ECC_PAUSED = 4'd9;

    localparam integer INDEX_WIDTH = (WORD_COUNT <= 2) ? 1 : $clog2(WORD_COUNT);
    localparam [INDEX_WIDTH-1:0] LAST_WORD = INDEX_WIDTH'(WORD_COUNT - 1);
    reg [3:0] state;
    reg [3:0] resume_state;
    reg [INDEX_WIDTH-1:0] word_index;
    reg [31:0] timeout_count;
    // Track the next timeout threshold alongside the counter so controller
    // waitrequest only gates a registered condition in the fault decision.
    reg timeout_due;
    reg irq_previous;
    reg [2:0] event_phase;
    reg last_read_valid;
    reg [25:0] last_read_address;
    reg [2:0] last_read_phase;
    reg [511:0] last_read_expected;
    reg [511:0] last_read_observed;
    reg [3:0] last_read_error;
    reg [15:0] phase_count [0:7];
    reg [15:0] region_count [0:15];
    wire read_response =
        ((state == READ_REQ) && avl_waitrequest_n && avl_readdatavalid) ||
        ((state == READ_WAIT) && avl_readdatavalid);
    wire irq_rise = ecc_interrupt && !irq_previous;
    wire last_read_matches_event = last_read_valid &&
        last_read_address == absolute_word && last_read_phase == current_phase;
    wire [511:0] expected_read_data;
    wire [511:0] write_data;
    integer i;
    integer mask_index;
    integer bit_index;

`ifdef DDR_MARCH_TARGET_WORDS
    function automatic [25:0] selected_target_word(input [INDEX_WIDTH-1:0] index);
        begin
            case (index)
                0: selected_target_word = 26'h1f04fbe;
                1: selected_target_word = 26'h1f1fbcb;
                2: selected_target_word = 26'h1ef87be;
                default: selected_target_word = 26'h1f04fbe;
            endcase
        end
    endfunction
    wire [25:0] absolute_word = selected_target_word(word_index);
`else
    wire [25:0] absolute_word = START_WORD + 26'(word_index);
`endif

    function automatic [511:0] address_signature(input [25:0] address);
        integer byte_index;
        reg [7:0] mix;
        reg [511:0] value;
        begin
            value = 512'd0;
            for (byte_index = 0; byte_index < 64; byte_index = byte_index + 1) begin
                mix = 8'(address) ^ 8'(address >> 8) ^ 8'(address >> 16) ^
                      8'(byte_index * 8'h3d);
                value[byte_index*8 +: 8] = 8'ha5 ^ mix;
            end
            // An injective tag for all 26 configured word-address bits.
            value[25:0] = address;
            value[51:26] = ~address;
            address_signature = value;
        end
    endfunction

    function automatic [511:0] read_pattern(
        input [2:0] phase,
        input [25:0] address
    );
        begin
            case (phase)
                3'd1: read_pattern = address_signature(address);
                3'd4, 3'd6: read_pattern = {512{1'b1}};
                default: read_pattern = 512'd0;
            endcase
        end
    endfunction

    function automatic [511:0] write_pattern(
        input [2:0] phase,
        input [25:0] address
    );
        begin
            case (phase)
                3'd0: write_pattern = address_signature(address);
                3'd3, 3'd5: write_pattern = {512{1'b1}};
                default: write_pattern = 512'd0;
            endcase
        end
    endfunction

    function automatic [31:0] sat_inc32(input [31:0] value);
        sat_inc32 = (&value) ? value : value + 1'b1;
    endfunction

    // The expected pattern comes from a register. The pattern generator plus
    // the 512-bit compare plus the capture enables was the worst afi_clk path
    // (+0.310 ns, build obpVMG; docs/TIMING_AUDIT.md). Phase and address
    // change only when a new access starts (ADVANCE) and stay put until the
    // read returns; read data cannot arrive in the cycle a read is accepted
    // (Avalon) and this BIST has one read outstanding, so the register always
    // holds the current pattern when data arrives. Checked in simulation below.
    reg [511:0] expected_read_data_q;
    always @(posedge clk) expected_read_data_q <= read_pattern(current_phase, absolute_word);
    assign expected_read_data = expected_read_data_q;
    assign write_data = write_pattern(current_phase, absolute_word);
    assign current_address = absolute_word;
    assign phase_mismatch_counts = {
        phase_count[7], phase_count[6], phase_count[5], phase_count[4],
        phase_count[3], phase_count[2], phase_count[1], phase_count[0]
    };
    assign region_mismatch_counts = {
        region_count[15], region_count[14], region_count[13], region_count[12],
        region_count[11], region_count[10], region_count[9], region_count[8],
        region_count[7], region_count[6], region_count[5], region_count[4],
        region_count[3], region_count[2], region_count[1], region_count[0]
    };
    assign avl_beginbursttransfer = (state == WRITE_REQ) || (state == READ_REQ);
    assign avl_address = absolute_word;
    assign avl_burstcount = 7'd1;
    assign avl_read = (state == READ_REQ);
    assign avl_write = (state == WRITE_REQ);
    assign avl_writedata = write_data;
    assign avl_byteenable = 64'hffff_ffff_ffff_ffff;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= WAIT_CAL;
            resume_state <= WAIT_CAL;
            word_index <= {INDEX_WIDTH{1'b0}};
            begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
            bist_done <= 1'b0;
            bist_fail <= 1'b0;
            result_code <= 4'd0;
            fatal_code <= 4'd0;
            event_valid <= 1'b0;
            event_address <= 26'd0;
            event_data_valid <= 1'b0;
            last_irq_valid <= 1'b0;
            last_irq_address <= 26'd0;
            last_irq_phase <= 3'd0;
            last_irq_data_valid <= 1'b0;
            last_irq_ecc_status <= 4'd0;
            event_expected <= 512'd0;
            event_observed <= 512'd0;
            event_ecc_status <= 4'd0;
            event_ecc_interrupt <= 1'b0;
            mismatch_valid <= 1'b0;
            mismatch_address <= 26'd0;
            qualification_fault_valid <= 1'b0;
            qualification_fault_word_address <= 26'd0;
            mismatch_expected <= 512'd0;
            mismatch_observed <= 512'd0;
            last_mismatch_valid <= 1'b0;
            last_mismatch_address <= 26'd0;
            last_mismatch_phase <= 3'd0;
            last_mismatch_byte_mask <= 64'd0;
            last_mismatch_bit_mask <= 8'd0;
            first_irq_valid <= 1'b0;
            first_irq_address <= 26'd0;
            mismatch_count <= 32'd0;
            ecc_status_count <= 32'd0;
            ecc_interrupt_count <= 32'd0;
            phase_error_mask <= 8'd0;
            region_error_mask <= 16'd0;
            mismatch_log <= 528'd0;
            mismatch_log_count <= 5'd0;
            mismatch_log_overflow <= 1'b0;
            current_phase <= 3'd0;
            irq_previous <= 1'b0;
            event_phase <= 3'd0;
            last_read_valid <= 1'b0;
            last_read_address <= 26'd0;
            last_read_phase <= 3'd0;
            last_read_expected <= 512'd0;
            last_read_observed <= 512'd0;
            last_read_error <= 4'd0;
        end else begin
            irq_previous <= ecc_interrupt;

            if (qualification_fault_valid && qualification_fault_ready)
                qualification_fault_valid <= 1'b0;

            if (CAPTURE_ECC_EVENT_DATA && read_response) begin
                last_read_valid <= 1'b1;
                last_read_address <= absolute_word;
                last_read_phase <= current_phase;
                last_read_expected <= expected_read_data;
                last_read_observed <= avl_readdata;
                last_read_error <= avl_rdata_error;
            end

            if (irq_rise) begin
                ecc_interrupt_count <= sat_inc32(ecc_interrupt_count);
                bist_fail <= 1'b1;
                phase_error_mask[current_phase] <= 1'b1;
                region_error_mask[absolute_word[25:22]] <= 1'b1;
                if (CAPTURE_ECC_EVENT_DATA) begin
                    last_irq_valid <= 1'b1;
                    last_irq_address <= absolute_word;
                    last_irq_phase <= current_phase;
                    last_irq_data_valid <= read_response || last_read_matches_event;
                    last_irq_ecc_status <= read_response ? avl_rdata_error :
                        (last_read_matches_event ? last_read_error : 4'd0);
                end
                if (!first_irq_valid) begin
                    first_irq_valid <= 1'b1;
                    first_irq_address <= absolute_word;
                end
                if (!event_valid) event_phase <= current_phase;
                if (!event_valid) begin
                    event_valid <= 1'b1;
                    result_code <= 4'd2;
                    event_address <= absolute_word;
                    event_data_valid <= read_response ||
                        (CAPTURE_ECC_EVENT_DATA && last_read_valid &&
                         last_read_address == absolute_word &&
                         last_read_phase == current_phase);
                    if (read_response) begin
                        event_expected <= expected_read_data;
                        event_observed <= avl_readdata;
                        event_ecc_status <= avl_rdata_error;
                    end else if (CAPTURE_ECC_EVENT_DATA && last_read_valid &&
                                 last_read_address == absolute_word &&
                                 last_read_phase == current_phase) begin
                        event_expected <= last_read_expected;
                        event_observed <= last_read_observed;
                        event_ecc_status <= last_read_error;
                    end else begin
                        event_expected <= expected_read_data;
                        event_observed <= avl_readdata;
                        event_ecc_status <= avl_rdata_error;
                    end
                    event_ecc_interrupt <= 1'b1;
                end
            end

            // Some EMIF configurations raise the sticky interrupt after the
            // Avalon response. Complete the first-event snapshot from the
            // response retained for this exact address and March phase.
            if (CAPTURE_ECC_EVENT_DATA && event_valid && !event_data_valid &&
                result_code == 4'd2 && read_response &&
                event_address == absolute_word && event_phase == current_phase) begin
                event_data_valid <= 1'b1;
                event_expected <= expected_read_data;
                event_observed <= avl_readdata;
                event_ecc_status <= avl_rdata_error;
            end
            if (CAPTURE_ECC_EVENT_DATA && last_irq_valid && !last_irq_data_valid &&
                read_response && last_irq_address == absolute_word &&
                last_irq_phase == current_phase) begin
                last_irq_data_valid <= 1'b1;
                last_irq_ecc_status <= avl_rdata_error;
            end

            if (state != DONE && state != FATAL &&
                (|avl_rdata_error) && read_response) begin
                ecc_status_count <= sat_inc32(ecc_status_count);
                bist_fail <= 1'b1;
                phase_error_mask[current_phase] <= 1'b1;
                region_error_mask[absolute_word[25:22]] <= 1'b1;
                if (!event_valid && !irq_rise) begin
                    event_valid <= 1'b1;
                    result_code <= 4'd2;
                    event_address <= absolute_word;
                    event_data_valid <= 1'b1;
                    event_expected <= expected_read_data;
                    event_observed <= avl_readdata;
                    event_ecc_status <= avl_rdata_error;
                    event_ecc_interrupt <= ecc_interrupt;
                end
            end

            if (state != DONE && state != FATAL && read_response &&
                ((avl_readdata != expected_read_data) || (|avl_rdata_error))) begin
                qualification_fault_valid <= 1'b1;
                qualification_fault_word_address <= absolute_word;
            end

            if (state != DONE && state != FATAL && read_response &&
                avl_readdata != expected_read_data) begin
                // Keep detailed data-mismatch accounting separate from the
                // fault stream, which also includes ECC-corrected read events.
                mismatch_count <= sat_inc32(mismatch_count);
                last_mismatch_valid <= 1'b1;
                last_mismatch_address <= absolute_word;
                last_mismatch_phase <= current_phase;
                last_mismatch_byte_mask <= 64'd0;
                last_mismatch_bit_mask <= 8'd0;
                for (mask_index = 0; mask_index < 64; mask_index = mask_index + 1) begin
                    if (avl_readdata[mask_index*8 +: 8] !=
                        expected_read_data[mask_index*8 +: 8]) begin
                        last_mismatch_byte_mask[mask_index] <= 1'b1;
                        for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                            if (avl_readdata[mask_index*8 + bit_index] !=
                                expected_read_data[mask_index*8 + bit_index])
                                last_mismatch_bit_mask[bit_index] <= 1'b1;
                        end
                    end
                end
                if (mismatch_log_count < 5'd16) begin
                    mismatch_log[mismatch_log_count * 33 +: 33] <=
                        {current_phase, absolute_word, avl_rdata_error};
                    mismatch_log_count <= mismatch_log_count + 1'b1;
                end else begin
                    mismatch_log_overflow <= 1'b1;
                end
                bist_fail <= 1'b1;
                phase_error_mask[current_phase] <= 1'b1;
                region_error_mask[absolute_word[25:22]] <= 1'b1;
                if (!mismatch_valid) begin
                    mismatch_valid <= 1'b1;
                    mismatch_address <= absolute_word;
                    mismatch_expected <= expected_read_data;
                    mismatch_observed <= avl_readdata;
                end
                if (!event_valid && !irq_rise && !(|avl_rdata_error)) begin
                    event_valid <= 1'b1;
                    result_code <= 4'd1;
                    event_address <= absolute_word;
                    event_data_valid <= 1'b1;
                    event_expected <= expected_read_data;
                    event_observed <= avl_readdata;
                    event_ecc_status <= 4'd0;
                    event_ecc_interrupt <= 1'b0;
                end
            end

            if (cal_fail && state != DONE && state != FATAL) begin
                state <= FATAL;
                bist_fail <= 1'b1;
                fatal_code <= 4'd3;
                begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                if (!event_valid) begin
                    event_valid <= 1'b1;
                    result_code <= 4'd3;
                    event_address <= absolute_word;
                    event_data_valid <= 1'b0;
                    event_expected <= 512'd0;
                    event_observed <= 512'd0;
                    event_ecc_status <= avl_rdata_error;
                    event_ecc_interrupt <= ecc_interrupt;
                end
            end else if (state != DONE && state != FATAL) begin
                if (qualification_fault_valid && !qualification_fault_ready) begin
                    begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                end else if (ecc_pause_enable && ecc_interrupt && !read_response &&
                    state != WAIT_CAL && state != READ_REQ &&
                    state != READ_WAIT && state != ECC_PAUSED) begin
                    resume_state <= state;
                    state <= ECC_PAUSED;
                    begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                end else begin
                case (state)
                    WAIT_CAL: begin
                        if (init_done && cal_success && test_enable) begin
                            state <= WRITE_REQ;
                            current_phase <= 3'd0;
                            word_index <= {INDEX_WIDTH{1'b0}};
                            begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                        end
                    end
                    WRITE_REQ: begin
                        if (avl_waitrequest_n) begin
                            state <= WRITE_ADVANCE;
                            begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                        end else if (timeout_due) begin
                            state <= FATAL;
                            bist_fail <= 1'b1;
                            fatal_code <= 4'd4;
                            begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                            if (!event_valid) begin
                                event_valid <= 1'b1;
                                result_code <= 4'd4;
                                event_address <= absolute_word;
                                event_data_valid <= 1'b0;
                                event_expected <= write_data;
                                event_observed <= 512'd0;
                                event_ecc_status <= 4'd0;
                                event_ecc_interrupt <= 1'b0;
                            end
                        end else begin
                            timeout_count <= timeout_count + 1'b1;
                            timeout_due <= (TIMEOUT_CYCLES <= 1) || (timeout_count >= TIMEOUT_CYCLES - 2);
                        end
                    end
                    WRITE_ADVANCE: begin
                        begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                        state <= ADVANCE;
                    end
                    READ_REQ: begin
                        if (avl_waitrequest_n) begin
                            state <= avl_readdatavalid ? READ_POST : READ_WAIT;
                            begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                        end else if (timeout_due) begin
                            state <= FATAL;
                            bist_fail <= 1'b1;
                            fatal_code <= 4'd5;
                            begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                            if (!event_valid) begin
                                event_valid <= 1'b1;
                                result_code <= 4'd5;
                                event_address <= absolute_word;
                                event_data_valid <= 1'b0;
                                event_expected <= expected_read_data;
                                event_observed <= 512'd0;
                                event_ecc_status <= 4'd0;
                                event_ecc_interrupt <= 1'b0;
                            end
                        end else begin
                            timeout_count <= timeout_count + 1'b1;
                            timeout_due <= (TIMEOUT_CYCLES <= 1) || (timeout_count >= TIMEOUT_CYCLES - 2);
                        end
                    end
                    READ_WAIT: begin
                        if (read_response) begin
                            state <= READ_POST;
                            begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                        end else if (timeout_due) begin
                            state <= FATAL;
                            bist_fail <= 1'b1;
                            fatal_code <= 4'd5;
                            begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                            if (!event_valid) begin
                                event_valid <= 1'b1;
                                result_code <= 4'd5;
                                event_address <= absolute_word;
                                event_data_valid <= 1'b0;
                                event_expected <= expected_read_data;
                                event_observed <= 512'd0;
                                event_ecc_status <= 4'd0;
                                event_ecc_interrupt <= 1'b0;
                            end
                        end else begin
                            timeout_count <= timeout_count + 1'b1;
                            timeout_due <= (TIMEOUT_CYCLES <= 1) || (timeout_count >= TIMEOUT_CYCLES - 2);
                        end
                    end
                    READ_POST: begin
                        begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                        if (current_phase >= 3'd3 && current_phase <= 3'd6)
                            state <= WRITE_REQ;
                        else
                            state <= ADVANCE;
                    end
                    ADVANCE: begin
                        begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                        if ((current_phase == 3'd0 || current_phase == 3'd1 ||
                             current_phase == 3'd2 || current_phase == 3'd3 ||
                             current_phase == 3'd4 || current_phase == 3'd7) &&
                            word_index == LAST_WORD) begin
                            case (current_phase)
                                3'd0: begin current_phase <= 3'd1; word_index <= 0; state <= READ_REQ; end
                                3'd1: begin current_phase <= 3'd2; word_index <= 0; state <= WRITE_REQ; end
                                3'd2: begin current_phase <= 3'd3; word_index <= 0; state <= READ_REQ; end
                                3'd3: begin current_phase <= 3'd4; word_index <= 0; state <= READ_REQ; end
                                3'd4: begin current_phase <= 3'd5; word_index <= LAST_WORD; state <= READ_REQ; end
                                default: begin state <= DONE; bist_done <= 1'b1; end
                            endcase
                        end else if ((current_phase == 3'd5 || current_phase == 3'd6) &&
                                     word_index == {INDEX_WIDTH{1'b0}}) begin
                            if (current_phase == 3'd5) begin
                                current_phase <= 3'd6;
                                word_index <= LAST_WORD;
                                state <= READ_REQ;
                            end else begin
                                current_phase <= 3'd7;
                                word_index <= {INDEX_WIDTH{1'b0}};
                                state <= READ_REQ;
                            end
                        end else begin
                            if (current_phase == 3'd5 || current_phase == 3'd6)
                                word_index <= word_index - 1'b1;
                            else
                                word_index <= word_index + 1'b1;
                            if (current_phase == 3'd0 || current_phase == 3'd2)
                                state <= WRITE_REQ;
                            else
                                state <= READ_REQ;
                        end
                    end
                    DONE: bist_done <= 1'b1;
                    ECC_PAUSED: begin
                        if (!ecc_interrupt) begin
                            state <= resume_state;
                            begin timeout_count <= 32'd0; timeout_due <= (TIMEOUT_CYCLES <= 1); end
                        end
                    end
                    default: state <= FATAL;
                endcase
                end
            end
        end
    end

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            for (i = 0; i < 8; i = i + 1) phase_count[i] <= 16'd0;
            for (i = 0; i < 16; i = i + 1) region_count[i] <= 16'd0;
        end else if (state != DONE && state != FATAL && read_response &&
                     avl_readdata != expected_read_data) begin
            if (phase_count[current_phase] != 16'hffff)
                phase_count[current_phase] <= phase_count[current_phase] + 1'b1;
            if (region_count[absolute_word[25:22]] != 16'hffff)
                region_count[absolute_word[25:22]] <=
                    region_count[absolute_word[25:22]] + 1'b1;
        end
    end
    // synthesis translate_off
    always @(posedge clk) if (reset_n && read_response &&
                              expected_read_data_q !== read_pattern(current_phase, absolute_word))
        $fatal(1, "ddr3_comprehensive_bist: read data arrived with a stale expected pattern");
    // synthesis translate_on
endmodule

`default_nettype wire
