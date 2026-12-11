`default_nettype none
// Single-clock, fixed-slot store-and-forward queue. No frame is visible until
// its last beat is accepted and validated. RAM is read synchronously.
// DROP_WHEN_FULL=1 accepts and discards whole RX frames; =0 backpressures TX
// before a frame starts. Once started, a frame is always drained to its end.
// A synchronous flush invalidates queued frames, aborts a partial output and
// drains any partial input to its boundary. Downstream must observe m_abort
// independently of ready. Reset must also reset downstream frame assembly.
module packet_frame_queue #(
    parameter integer FRAME_SLOTS=4,
    parameter integer WORDS_PER_FRAME=256,
    parameter integer MIN_FRAME_BYTES=1,
    parameter bit DROP_WHEN_FULL=0
)(
    input wire clk,reset_n,flush,
    input wire [63:0] s_data,
    input wire [7:0] s_keep,
    input wire s_valid,s_last,s_error,
    output wire s_ready,
    output wire [63:0] m_data,
    output wire [7:0] m_keep,
    output wire m_valid,m_last,m_abort,
    input wire m_ready,
    output reg [31:0] good_frames,dropped_frames,bad_frames,overflow_frames,flushed_frames,
    output wire [$clog2(FRAME_SLOTS+1)-1:0] queued_frames
);
    localparam integer SLOT_W=$clog2(FRAME_SLOTS);
    localparam integer WORD_W=$clog2(WORDS_PER_FRAME);
    localparam integer COUNT_W=$clog2(FRAME_SLOTS+1);
    localparam integer BYTE_W=$clog2(WORDS_PER_FRAME*8+9);
    initial begin
        if(FRAME_SLOTS<2 || (FRAME_SLOTS&(FRAME_SLOTS-1))!=0 ||
           WORDS_PER_FRAME<2 || (WORDS_PER_FRAME&(WORDS_PER_FRAME-1))!=0 ||
           MIN_FRAME_BYTES<1 || MIN_FRAME_BYTES>WORDS_PER_FRAME*8)
            $fatal(1,"Invalid packet frame queue geometry");
    end
    reg [72:0] memory [0:FRAME_SLOTS*WORDS_PER_FRAME-1];
    reg [SLOT_W-1:0] write_slot,read_slot;
    reg [WORD_W:0] words_used;
    reg [WORD_W-1:0] read_word;
    reg [COUNT_W-1:0] frame_count;
    reg [BYTE_W-1:0] bytes_used;
    reg in_frame,discard,bad_q,overflow_q,flush_q,emitted;
    reg [72:0] output_word;
    reg output_valid;
    assign m_data=output_word[63:0];
    assign m_keep=output_word[71:64];
    assign m_last=output_word[72];
    assign m_valid=output_valid && reset_n && !flush;
    assign m_abort=reset_n && flush && emitted;
    assign queued_frames=frame_count;
    wire pop_frame=m_valid && m_ready && m_last;
    wire room=(frame_count<COUNT_W'(FRAME_SLOTS)) || pop_frame;
    assign s_ready=reset_n && (flush || DROP_WHEN_FULL || in_frame || room);
    wire take=s_valid && s_ready;
    wire [SLOT_W-1:0] next_read_slot=read_slot+1'b1;
    wire fetch=reset_n && !flush && (!output_valid || m_ready) &&
               (pop_frame ? frame_count>1 : frame_count!=0);
    wire [SLOT_W-1:0] fetch_slot=pop_frame?next_read_slot:read_slot;
    wire [WORD_W-1:0] fetch_word=pop_frame?{WORD_W{1'b0}}:read_word;
    wire [SLOT_W+WORD_W-1:0] fetch_address={fetch_slot,fetch_word};
    wire [WORD_W:0] input_word=in_frame?words_used:{(WORD_W+1){1'b0}};
    wire [BYTE_W-1:0] input_bytes=in_frame?bytes_used:{BYTE_W{1'b0}};
    function automatic [3:0] count_bytes(input [7:0] keep);
        integer k;
        begin
            count_bytes=0;
            for(k=0;k<8;k=k+1) count_bytes=count_bytes+{3'd0,keep[k]};
        end
    endfunction
    wire [3:0] byte_increment=count_bytes(s_keep);
    wire malformed=(s_keep==0) || (!s_last && s_keep!=8'hff) ||
                   (s_last && (s_keep & (s_keep+8'd1))!=0);
    wire too_long=input_word>=(WORD_W+1)'(WORDS_PER_FRAME);
    wire too_short=s_last && (input_bytes+BYTE_W'(byte_increment)<BYTE_W'(MIN_FRAME_BYTES));
    wire bad_now=s_error || malformed || too_long || too_short || (in_frame && bad_q);
    wire overflow_now=in_frame?overflow_q:!room;
    wire flush_now=flush || (in_frame && flush_q);
    wire drop_now=flush_now || overflow_now || bad_now || (in_frame && discard);
    wire commit=take && s_last && !drop_now;
    wire drop_end=take && s_last && drop_now;
    function automatic [31:0] sat_add(input [31:0] old_value,input [31:0] amount);
        reg [32:0] sum;
        begin sum={1'b0,old_value}+{1'b0,amount};sat_add=sum[32]?32'hffffffff:sum[31:0];end
    endfunction
    // Separate synchronous RAM ports; no reset loop over packet storage.
    always @(posedge clk) begin
        if(take && !drop_now)
            memory[{write_slot,input_word[WORD_W-1:0]}]<={s_last,s_keep,s_data};
        if(fetch) output_word<=memory[fetch_address];
    end
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            write_slot<=0;read_slot<=0;words_used<=0;read_word<=0;frame_count<=0;
            bytes_used<=0;in_frame<=0;discard<=0;bad_q<=0;overflow_q<=0;flush_q<=0;
            output_valid<=0;emitted<=0;
            good_frames<=0;dropped_frames<=0;bad_frames<=0;overflow_frames<=0;flushed_frames<=0;
        end else begin
            if(commit) good_frames<=sat_add(good_frames,1);
            if(drop_end || flush)
                dropped_frames<=sat_add(dropped_frames,(flush?32'(frame_count):32'd0)+32'(drop_end));
            if(drop_end && bad_now) bad_frames<=sat_add(bad_frames,1);
            if(drop_end && overflow_now) overflow_frames<=sat_add(overflow_frames,1);
            if(flush || (drop_end && flush_now))
                flushed_frames<=sat_add(flushed_frames,(flush?32'(frame_count):32'd0)+32'(drop_end && flush_now));
            if(flush) begin
                write_slot<=0;read_slot<=0;read_word<=0;frame_count<=0;output_valid<=0;emitted<=0;
                words_used<=0;bytes_used<=0;
                if(take) begin
                    in_frame<=!s_last;discard<=!s_last;flush_q<=!s_last;
                    bad_q<=bad_now;overflow_q<=overflow_now;
                end else if(in_frame) begin discard<=1;flush_q<=1;end
            end else begin
                case({commit,pop_frame})
                    2'b10:frame_count<=frame_count+1'b1;
                    2'b01:frame_count<=frame_count-1'b1;
                    default:begin end
                endcase
                if(!output_valid || m_ready) output_valid<=fetch;
                if(pop_frame) begin read_slot<=next_read_slot;read_word<=0;end
                if(fetch) read_word<=fetch_word+1'b1;
                if(m_valid && m_ready) emitted<=!m_last;
                if(commit) write_slot<=write_slot+1'b1;
                if(take) begin
                    in_frame<=!s_last;
                    if(s_last) begin
                        words_used<=0;bytes_used<=0;discard<=0;bad_q<=0;overflow_q<=0;flush_q<=0;
                    end else begin
                        if(input_word<(WORD_W+1)'(WORDS_PER_FRAME)) words_used<=input_word+1'b1;
                        if(!too_long) bytes_used<=input_bytes+BYTE_W'(byte_increment);
                        discard<=drop_now;bad_q<=bad_now;overflow_q<=overflow_now;flush_q<=flush_now;
                    end
                end
            end
        end
    end
endmodule
`default_nettype wire
