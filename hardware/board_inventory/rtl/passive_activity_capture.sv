// Autonomous finite input-only observation; read selector has no control path.
module passive_activity_capture #(
    parameter integer PAD_COUNT = 565,
    parameter integer DETAIL_COUNT = 19,
    parameter integer EARLY_CYCLES = 125000,
    parameter integer LATE_CYCLES = 125000000,
    parameter integer EVENT_DEPTH = 32
)(
    input wire clk,
    input wire [PAD_COUNT-1:0] pads,
    input wire [DETAIL_COUNT-1:0] detail,
    input wire [7:0] page,
    output reg [127:0] data,
    output wire done
);
    localparam integer WORDS = (PAD_COUNT+127)/128;
    localparam integer DETAIL_BASE = 1+6*WORDS;
    localparam integer EVENT_BASE = DETAIL_BASE+2*DETAIL_COUNT;
    (* preserve, altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) reg [PAD_COUNT-1:0] meta=0, synced=0;
    (* preserve, altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *) reg [DETAIL_COUNT-1:0] dmeta=0, dsync=0;
    reg [PAD_COUNT-1:0] previous=0;
    reg [DETAIL_COUNT-1:0] dprevious=0;
    (* preserve *) reg finished=0;
    assign done=finished;
    (* preserve *) reg [2:0] warmup=0;
    (* preserve *) reg phase=0;
    reg [31:0] tick=0;
    reg [PAD_COUNT-1:0] high_seen[0:1], low_seen[0:1], changed[0:1];
    reg [31:0] high_count[0:2*DETAIL_COUNT-1];
    reg [31:0] edge_count[0:2*DETAIL_COUNT-1];
    reg [31:0] first_edge[0:2*DETAIL_COUNT-1];
    reg [31:0] last_edge[0:2*DETAIL_COUNT-1];
    reg [127:0] events[0:2*EVENT_DEPTH-1];
    reg [15:0] used[0:1];
    reg [1:0] overflow=0;
    wire [DETAIL_COUNT-1:0] delta = dsync ^ dprevious;
    wire [PAD_COUNT-1:0] broad_delta = synced ^ previous;
    // The first sample establishes a baseline. Later windows include the edge
    // from the preceding window's last sample, attributed to their tick zero.
    wire edges_valid = phase || tick != 0;
    integer i;
    initial begin
        for (integer k=0;k<2;k=k+1) begin
            high_seen[k]=0; low_seen[k]=0; changed[k]=0; used[k]=0;
        end
        for (integer k=0;k<2*DETAIL_COUNT;k=k+1) begin
            high_count[k]=0; edge_count[k]=0;
            first_edge[k]=32'hffffffff; last_edge[k]=32'hffffffff;
        end
        for (integer k=0;k<2*EVENT_DEPTH;k=k+1) events[k]=0;
    end
    always @(posedge clk) begin
        meta<=pads; synced<=meta; dmeta<=detail; dsync<=dmeta;
        previous<=synced; dprevious<=dsync;
        if (warmup<4) warmup<=warmup+1'b1;
        else if (!finished) begin
            high_seen[phase]<=high_seen[phase] | synced;
            low_seen[phase]<=low_seen[phase] | ~synced;
            if (edges_valid) changed[phase]<=changed[phase] | broad_delta;
            for (i=0;i<DETAIL_COUNT;i=i+1) begin
                if (dsync[i]) high_count[(phase ? DETAIL_COUNT : 0)+i]<=high_count[(phase ? DETAIL_COUNT : 0)+i]+1'b1;
                if (edges_valid && delta[i]) begin
                    edge_count[(phase ? DETAIL_COUNT : 0)+i]<=edge_count[(phase ? DETAIL_COUNT : 0)+i]+1'b1;
                    if (edge_count[(phase ? DETAIL_COUNT : 0)+i]==0) first_edge[(phase ? DETAIL_COUNT : 0)+i]<=tick;
                    last_edge[(phase ? DETAIL_COUNT : 0)+i]<=tick;
                end
            end
            if (edges_valid && |delta) begin
                if (int'(used[phase])<EVENT_DEPTH) begin
                    // word0 time;word1 snapshot;word2 changed mask;word3 valid/phase.
                    events[(phase ? EVENT_DEPTH : 0)+int'(used[phase])]<={31'd0,phase,{{(32-DETAIL_COUNT){1'b0}},delta},{{(32-DETAIL_COUNT){1'b0}},dsync},tick};
                    used[phase]<=used[phase]+1'b1;
                end else overflow[phase]<=1;
            end
            if ((!phase && tick==EARLY_CYCLES-1) || (phase && tick==LATE_CYCLES-1)) begin
                tick<=0;
                if (phase) finished<=1;
                else phase<=1;
            end else tick<=tick+1'b1;
        end
    end
    integer selected, bank, word_index, kind, offset;
    reg [PAD_COUNT+127:0] expanded;
    always @* begin
        data=0; expanded=0;
        selected=int'(page); bank=0; word_index=0; kind=0; offset=0;
        if (selected==0) data={32'(LATE_CYCLES),32'(EARLY_CYCLES),28'd0,overflow,phase,done,32'h50414350};
        else if (selected<DETAIL_BASE) begin
            offset=selected-1;
            bank=offset/(3*WORDS); kind=(offset/WORDS)%3; word_index=offset%WORDS;
            case(kind)
                0: expanded={{128{1'b0}},high_seen[bank]};
                1: expanded={{128{1'b0}},low_seen[bank]};
                2: expanded={{128{1'b0}},changed[bank]};
                default: expanded=0;
            endcase
            data=expanded[word_index*128+:128];
        end else if(selected<EVENT_BASE) begin
            offset=selected-DETAIL_BASE;
            data={last_edge[offset],first_edge[offset],edge_count[offset],high_count[offset]};
        end else if(selected<EVENT_BASE+2*EVENT_DEPTH) data=events[selected-EVENT_BASE];
        else if(selected==255) data={32'(EVENT_DEPTH),used[1],used[0],32'(DETAIL_COUNT),32'(PAD_COUNT)};
    end
endmodule
