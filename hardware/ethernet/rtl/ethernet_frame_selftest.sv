`default_nettype none
// Bounded lane-clock application client. Keep transmitting an accepted frame's
// tail after a flush: the frame queue must see its original last boundary.
// start is a local one-cycle command; a new batch is rejected while draining.
// RX compares full Ethernet frames excluding FCS, including source and sequence.
module ethernet_frame_selftest #(
    parameter integer LANE=0,
    parameter integer PEER=4,
    parameter integer FRAMES=16
)(
    input wire clk,reset_n,start,enable,tx_flush,
    output wire [63:0] tx_data,
    output wire [7:0] tx_keep,
    output wire tx_valid,tx_last,
    input wire tx_ready,
    input wire [63:0] rx_data,
    input wire [7:0] rx_keep,
    input wire rx_valid,rx_last,rx_abort,
    output wire rx_ready,
    output reg active,start_rejected,
    output reg [31:0] tx_frames,rx_frames,rx_bad,aborts,
    output wire [31:0] result_flags
);
    initial if(LANE<0 || LANE>7 || PEER<0 || PEER>7 || FRAMES<1 || FRAMES>256)
        $fatal(1,"Invalid frame selftest parameters");
    function automatic [15:0] frame_length(input [31:0] seq);
        case(seq[1:0])
            0:frame_length=64;
            1:frame_length=128;
            2:frame_length=512;
            3:frame_length=1518;
        endcase
    endfunction
    function automatic [7:0] frame_byte(input integer source_lane,input [31:0] seq,input [15:0] offset);
        case(offset)
            0,6:frame_byte=8'h02;
            1,2,3,4,7,8,9,10:frame_byte=0;
            5:frame_byte=8'(source_lane ^ 4);
            11,16:frame_byte=8'(source_lane);
            12:frame_byte=8'h88;
            13:frame_byte=8'hb5;
            14:frame_byte=8'h53;
            15:frame_byte=8'h50;
            17:frame_byte=seq[7:0];
            18:frame_byte=seq[15:8];
            19:frame_byte=seq[23:16];
            20:frame_byte=seq[31:24];
            default:frame_byte=offset[7:0] ^ seq[7:0] ^ 8'(source_lane*29);
        endcase
    endfunction
    reg in_frame;
    reg [15:0] tx_offset,rx_offset;
    reg rx_mismatch;
    reg batch_started,failed,flush_q;
    wire [15:0] tx_length=frame_length(tx_frames);
    wire [15:0] rx_length=frame_length(rx_frames);
    reg [63:0] tx_word;
    reg [7:0] tx_mask;
    reg bad_beat;
    always @* begin
        tx_word=0;tx_mask=0;
        for(integer j=0;j<8;j=j+1) begin
            if(tx_offset+16'(j)<tx_length) begin
                tx_word[j*8+:8]=frame_byte(LANE,tx_frames,tx_offset+16'(j));
                tx_mask[j]=1;
            end
        end
    end
    always @* begin
        bad_beat=0;
        for(integer j=0;j<8;j=j+1) begin
            if(rx_keep[j] != (rx_offset+16'(j)<rx_length)) bad_beat=1;
            if(rx_keep[j] && rx_data[j*8+:8]!=frame_byte(PEER,rx_frames,rx_offset+16'(j))) bad_beat=1;
        end
    end
    assign tx_data=tx_word;
    assign tx_keep=tx_mask;
    assign tx_last=tx_offset+16'd8>=tx_length;
    assign tx_valid=in_frame;
    assign rx_ready=1'b1;
    assign result_flags={26'd0,failed,start_rejected,in_frame,
        (batch_started && tx_frames==32'(FRAMES) && rx_frames==32'(FRAMES) && !failed),
        (batch_started && tx_frames==32'(FRAMES)),active};
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            active<=0;start_rejected<=0;tx_frames<=0;rx_frames<=0;rx_bad<=0;
            aborts<=0;in_frame<=0;tx_offset<=0;rx_offset<=0;rx_mismatch<=0;
            batch_started<=0;failed<=0;flush_q<=0;
        end else begin
            start_rejected<=0;
            flush_q<=tx_flush;
            if(start) begin
                if(active || in_frame) start_rejected<=1;
                else begin
                    active<=1;tx_frames<=0;rx_frames<=0;rx_bad<=0;aborts<=0;
                    tx_offset<=0;rx_offset<=0;rx_mismatch<=0;
                    batch_started<=1;failed<=0;
                end
            end else begin
                if(active && enable && !in_frame && tx_frames<32'(FRAMES)) in_frame<=1;
                if(in_frame && tx_ready) begin
                    if(tx_last) begin
                        tx_frames<=tx_frames+1'b1;in_frame<=0;tx_offset<=0;
                    end else tx_offset<=tx_offset+16'd8;
                end
                if(active && tx_frames==32'(FRAMES) && rx_frames>=32'(FRAMES)) active<=0;
                if(tx_flush && !flush_q) begin
                    active<=0;
                    if(batch_started && (in_frame || tx_frames<32'(FRAMES))) begin
                        failed<=1;
                        if(aborts!=32'hffffffff) aborts<=aborts+1'b1;
                    end
                end
                if(rx_abort) begin
                    rx_offset<=0;rx_mismatch<=0;failed<=1;
                    if(aborts!=32'hffffffff) aborts<=aborts+1'b1;
                end else if(rx_valid) begin
                    if(rx_last) begin
                        if(rx_mismatch || bad_beat || rx_offset+16'd8<rx_length || rx_frames>=32'(FRAMES)) begin
                            failed<=1;
                            if(rx_bad!=32'hffffffff) rx_bad<=rx_bad+1'b1;
                        end
                        if(rx_frames!=32'hffffffff) rx_frames<=rx_frames+1'b1;
                        rx_offset<=0;rx_mismatch<=0;
                    end else begin
                        rx_mismatch<=rx_mismatch || bad_beat || rx_offset>=rx_length;
                        if(rx_offset<=16'hfff7) rx_offset<=rx_offset+16'd8;
                        else begin rx_mismatch<=1;failed<=1;end
                    end
                end
            end
        end
    end
endmodule
`default_nettype wire
