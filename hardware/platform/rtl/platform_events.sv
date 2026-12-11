`default_nettype none
// Eight records, drop newest when full. Reads never acknowledge an event.
// One serialized host consumer pops only the sequence it actually observed.
module platform_events (
    input wire clk,
    input wire reset_n,
    input wire event_valid,
    input wire [95:0] event_data,
    output wire event_ready,
    input wire pop,
    input wire [31:0] pop_sequence,
    output reg [127:0] head_data,
    output reg [3:0] count,
    output reg [31:0] dropped,
    output reg [31:0] rejected,
    output reg [31:0] next_sequence,
    output wire pending
);
    reg [127:0] records [0:7];
    reg [2:0] head, tail;
    wire accept_pop = pop && (count != 0) &&
                      (pop_sequence == head_data[127:96]);
    assign event_ready = count < 8;
    // An event attempt that sees a full queue is drop-newest even when a pop
    // commits on this edge. This keeps the pop token off the record write path.
    wire accept_event = event_valid && (count < 8);
    assign pending = count != 0;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            head <= 0; tail <= 0; count <= 0;
            dropped <= 0; rejected <= 0; next_sequence <= 0;
            head_data <= 0;
        end else begin
            if (accept_pop) begin
                head <= head + 3'd1;
                if (count > 1)
                    head_data <= records[head + 3'd1];
                else if (accept_event)
                    // A one-entry pop+push installs the newly queued record.
                    head_data <= {next_sequence, event_data};
                else
                    head_data <= 0;
            end else if (accept_event && count == 0) begin
                head_data <= {next_sequence, event_data};
            end
            if (pop && !accept_pop && rejected != 32'hffffffff)
                rejected <= rejected + 32'd1;
            if (event_valid) begin
                // Sequence includes dropped attempts, so losses create gaps.
                next_sequence <= next_sequence + 32'd1;
                if (accept_event) begin
                    records[tail] <= {next_sequence, event_data};
                    tail <= tail + 3'd1;
                end else if (dropped != 32'hffffffff) begin
                    dropped <= dropped + 32'd1;
                end
            end
            case ({accept_event, accept_pop})
                2'b10: count <= count + 4'd1;
                2'b01: count <= count - 4'd1;
                default: count <= count;
            endcase
        end
    end
endmodule
`default_nettype wire
