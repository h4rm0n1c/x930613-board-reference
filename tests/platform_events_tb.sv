`timescale 1ns/1ps
module platform_events_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset_n = 0, event_valid = 0, pop = 0;
    reg [95:0] event_data = 0;
    reg [31:0] pop_sequence = 0;
    wire [127:0] head_data;
    wire [3:0] count;
    wire [31:0] dropped, rejected, next_sequence;
    wire pending, event_ready;
    platform_events dut (.*);
    task check;
        input condition;
        input [799:0] label;
        if (!condition) begin $display("EVENT_FAIL %0s", label); $fatal(1); end
    endtask
    task tick;
        @(posedge clk); #1;
    endtask
    task send;
        input [31:0] payload;
        begin
            @(negedge clk); event_data = {32'd77, 32'd1, payload}; event_valid = 1;
            tick(); @(negedge clk); event_valid = 0;
        end
    endtask
    task acknowledge;
        input [31:0] seq;
        begin
            @(negedge clk); pop_sequence = seq; pop = 1;
            tick(); @(negedge clk); pop = 0;
        end
    endtask
    integer i;
    initial begin
        tick(); tick(); reset_n = 1; tick();
        check(!pending && count == 0 && head_data == 0, "empty/reset");
        acknowledge(0); check(rejected == 1 && count == 0, "empty pop rejected");
        for (i=0; i<8; i=i+1) send(32'(i));
        check(count == 8 && pending && head_data[127:96] == 0, "fill");
        repeat (3) tick();
        check(count == 8 && head_data[31:0] == 0, "stable head without acknowledgement");
        send(8); check(dropped == 1 && next_sequence == 9 && count == 8, "overflow counted");
        acknowledge(99); check(rejected == 2 && count == 8, "stale token rejected");
        @(negedge clk); pop_sequence = 0; pop = 1; event_valid = 1;
        event_data = {32'd88, 32'd2, 32'd9}; tick();
        @(negedge clk); pop = 0; event_valid = 0;
        check(count == 7 && dropped == 2 && next_sequence == 10 &&
              head_data[127:96] == 1,
              "full queue pops and drops concurrent newest attempt");
        for (i=1; i<8; i=i+1) begin
            check(head_data[127:96] == 32'(i) && head_data[31:0] == 32'(i), "FIFO order");
            acknowledge(32'(i));
        end
        check(!pending && head_data == 0, "drain survivors after full-queue drop");
        // Exercise pointer wrap and simultaneous ingress/pop when partly full.
        for (i=0; i<20; i=i+1) begin
            send(32'(i)); acknowledge(32'(10+i));
            check(count == 0, "pointer wrap");
        end
        send(42);
        @(negedge clk); pop_sequence = 30; pop = 1; event_valid = 1;
        event_data = {32'd99, 32'd1, 32'd43}; tick();
        @(negedge clk); pop = 0; event_valid = 0;
        check(count == 1 && head_data[127:96] == 31 && head_data[31:0] == 43,
              "partly full simultaneous pop/ingress");
        @(negedge clk); reset_n = 0; tick();
        check(count == 0 && dropped == 0 && rejected == 0 && next_sequence == 0,
              "reset discards queued records and counters");
        @(negedge clk); reset_n = 1;
        send(7); check(count == 1 && head_data[127:96] == 0, "new epoch after reset");
        $display("PLATFORM_EVENTS_PASS overflow stale_pop simultaneous fifo_wrap reset");
        $finish;
    end
endmodule
