`default_nettype none
// Serial convention: bit 0 is sent/observed first. x^31 + x^28 + 1.
// Injection changes the transmitted word, never the generator state.
module prbs31_parallel_generator #(
    parameter integer DATA_BITS = 40,
    parameter [30:0] SEED = 31'h7fffffff
) (
    input wire clk, reset_n, enable, inject_error,
    output wire [DATA_BITS-1:0] data
);
    reg [30:0] state;
    reg [30:0] next_state;
    reg [DATA_BITS-1:0] next_data;
    integer i;
    initial if (DATA_BITS < 1 || SEED == 0) $fatal(1, "invalid PRBS31 generator parameters");
    always @* begin
        next_state = state;
        next_data = 0;
        for (i=0; i<DATA_BITS; i=i+1) begin
            next_data[i] = next_state[30] ^ next_state[27];
            next_state = {next_state[29:0], next_data[i]};
        end
    end
    assign data = next_data ^ {{(DATA_BITS-1){1'b0}}, inject_error};
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) state <= SEED;
        else if (enable) state <= next_state;
    end
endmodule

// Acquisition observes the input history and recognizes either polarity.
// Once locked, expected state advances independently of received data, so a
// single flipped wire bit counts as ONE error, not three self-sync syndromes.
// Only locked intervals contribute to checked_bits/error_bits; reacquisition
// intervals are explicitly excluded. An independent observer must expire
// status if this clock stops. The data output alone cannot establish CDR lock.
// Statistics commit one clock after the accepted word. Disable drains that
// last word before holding counters; reset clears both pipeline and counters.
module prbs31_parallel_checker #(
    parameter integer DATA_BITS = 40,
    parameter integer LOCK_WORDS = 64,
    parameter integer LOSS_WORDS = 4
) (
    input wire clk, reset_n, enable,
    input wire [DATA_BITS-1:0] data,
    output reg locked,
    output reg inverted,
    output reg [63:0] checked_bits,
    output reg [63:0] error_bits,
    output reg [31:0] lost_lock_count
);
    localparam integer GOOD_WIDTH = (LOCK_WORDS < 2) ? 1 : $clog2(LOCK_WORDS+1);
    localparam integer BAD_WIDTH = (LOSS_WORDS < 2) ? 1 : $clog2(LOSS_WORDS+1);
    localparam integer ERR_WIDTH = (DATA_BITS < 2) ? 1 : $clog2(DATA_BITS+1);
    localparam integer COUNT_LEAVES = 2**$clog2(DATA_BITS);
    reg [30:0] history, expected;
    reg [5:0] warmup;
    reg [GOOD_WIDTH-1:0] good_run;
    reg [BAD_WIDTH-1:0] bad_run;
    reg candidate_inverted;
    reg [30:0] history_next, expected_next;
    reg [5:0] warmup_next;
    reg [DATA_BITS-1:0] syndrome_bits,error_vector;
    wire [ERR_WIDTH-1:0] errors;
    reg [ERR_WIDTH-1:0] pending_errors;
    reg pending_word;
    reg predicted;
    integer i;
    initial if (DATA_BITS < 1 || DATA_BITS > 255 || LOCK_WORDS < 1 || LOSS_WORDS < 1)
        $fatal(1, "invalid PRBS31 checker parameters");
    always @* begin
        history_next=history;
        expected_next=expected;
        // Acquisition already excludes every word that starts before the
        // history is warm. Saturate ONCE per word, never through 40 cascaded
        // compare/increment stages on the raw-PMA clock's critical path.
        warmup_next=(DATA_BITS>=31 || warmup>=6'(31-DATA_BITS)) ?
                    6'd31 : warmup+6'(DATA_BITS);
        syndrome_bits=0;
        error_vector=0;
        predicted=0;
        for(i=0;i<DATA_BITS;i=i+1) begin
            syndrome_bits[i]=data[i] ^ history_next[30] ^ history_next[27];
            history_next={history_next[29:0],data[i]};
            predicted=expected_next[30] ^ expected_next[27];
            error_vector[i]=data[i] ^ inverted ^ predicted;
            expected_next={expected_next[29:0],predicted};
        end
    end
    // A balanced reduction has logarithmic depth. A procedural accumulator
    // over all bits can become a long chain of six-bit adders after synthesis.
    function automatic [ERR_WIDTH-1:0] count_errors(input [DATA_BITS-1:0] bits_in);
        reg [ERR_WIDTH-1:0] tree [1:2*COUNT_LEAVES-1];
        integer n;
        begin
            for(n=0;n<COUNT_LEAVES;n=n+1)
                tree[COUNT_LEAVES+n]=(n<DATA_BITS) ? ERR_WIDTH'(bits_in[n]) : ERR_WIDTH'(0);
            for(n=COUNT_LEAVES-1;n>0;n=n-1) tree[n]=tree[2*n]+tree[2*n+1];
            count_errors=tree[1];
        end
    endfunction
    assign errors=count_errors(error_vector);
    function automatic [63:0] sat_add(input [63:0] value, input [63:0] amount);
        sat_add=(value > 64'hffffffffffffffff-amount) ? 64'hffffffffffffffff : value+amount;
    endfunction
    wire acquisition_good = warmup == 31 && history_next != 0 &&
                            history_next != 31'h7fffffff &&
                            (syndrome_bits == 0 || &syndrome_bits);
    wire acquisition_inverted = &syndrome_bits;
    wire word_has_error=|error_vector;
    // Separate the popcount tree from the 64-bit saturating accumulator. The
    // qualification bit travels with the count, including the final bad word
    // on loss and the final accepted word before disable.
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            pending_word<=0;pending_errors<=0;checked_bits<=0;error_bits<=0;
        end else begin
            pending_word<=enable && locked;
            pending_errors<=errors;
            if(pending_word) begin
                checked_bits<=sat_add(checked_bits,64'(DATA_BITS));
                error_bits<=sat_add(error_bits,64'(pending_errors));
            end
        end
    end
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            history<=0;expected<=0;warmup<=0;good_run<=0;bad_run<=0;
            candidate_inverted<=0;locked<=0;inverted<=0;
            lost_lock_count<=0;
        end else if(!enable) begin
            history<=0;expected<=0;warmup<=0;good_run<=0;bad_run<=0;
            if(locked && lost_lock_count!=32'hffffffff) lost_lock_count<=lost_lock_count+1'b1;
            locked<=0;
        end else begin
            history<=history_next;
            warmup<=warmup_next;
            if(locked) begin
                expected<=expected_next;
                if(!word_has_error) bad_run<=0;
                else if(bad_run==BAD_WIDTH'(LOSS_WORDS-1)) begin
                    locked<=0;good_run<=0;bad_run<=0;
                    if(lost_lock_count!=32'hffffffff) lost_lock_count<=lost_lock_count+1'b1;
                end else bad_run<=bad_run+1'b1;
            end else if(acquisition_good) begin
                candidate_inverted<=acquisition_inverted;
                if((good_run==0 || candidate_inverted==acquisition_inverted) &&
                   (LOCK_WORDS==1 || good_run==GOOD_WIDTH'(LOCK_WORDS-1))) begin
                    locked<=1;inverted<=acquisition_inverted;
                    expected<=acquisition_inverted ? ~history_next : history_next;
                    good_run<=0;bad_run<=0;
                end else if(good_run!=0 && candidate_inverted!=acquisition_inverted)
                    good_run<=1;
                else good_run<=good_run+1'b1;
            end else good_run<=0;
        end
    end
endmodule
`default_nettype wire
