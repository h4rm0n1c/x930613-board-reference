`timescale 1ns/1ps
module platform_event_cdc_tb;
    reg source_clk = 0, destination_clk = 0;
    always #5 source_clk = ~source_clk;
    always #7 destination_clk = ~destination_clk;
    reg source_reset_n = 0, destination_reset_n = 0;
    reg source_valid = 0;
    wire source_ready;
    reg [63:0] source_record = 0;
    wire destination_valid;
    reg destination_ready = 0;
    wire [63:0] destination_record;
    integer received = 0;
    integer i;

    platform_event_cdc dut (.*);

    always @(posedge destination_clk) begin
        if (destination_reset_n && destination_valid && destination_ready) begin
            if (destination_record[31:0] != received ||
                destination_record[63:32] != ~received[31:0])
                $fatal(1, "CDC event order/data mismatch got=%h expected=%0d",
                       destination_record, received);
            received <= received + 1;
        end
    end

    task automatic send(input integer value);
        begin
            @(negedge source_clk);
            source_record = {~value[31:0], value[31:0]};
            source_valid = 1;
            do @(posedge source_clk); while (!source_ready);
            @(negedge source_clk); source_valid = 0;
        end
    endtask

    initial begin
        repeat (3) @(posedge source_clk);
        source_reset_n = 1;
        destination_reset_n = 1;
        @(negedge source_clk);
        source_record = {~32'd0, 32'd0};
        source_valid = 1;
        do @(posedge source_clk); while (!source_ready);
        @(negedge source_clk); source_valid = 0;
        repeat (4) begin
            @(posedge source_clk);
            if (source_ready)
                $fatal(1, "CDC mailbox released its source before destination acceptance");
        end
        wait (destination_valid);
        if (destination_record[31:0] != 0)
            $fatal(1, "CDC mailbox changed held record under backpressure");
        @(negedge destination_clk); destination_ready = 1;
        wait (received == 1);
        for (i = 1; i < 9; i = i + 1) begin
            send(i);
            wait (received == i + 1);
        end

        // A source-domain reset while a record is pending must asynchronously
        // clear the mailbox, then release the destination only on its clock.
        @(negedge destination_clk); destination_ready = 0;
        send(9);
        wait (destination_valid);
        @(negedge source_clk); source_reset_n = 0;
        repeat (3) @(posedge destination_clk);
        if (destination_valid || source_ready)
            $fatal(1, "CDC mailbox did not remain reset or discarded pending event");
        @(negedge source_clk); source_reset_n = 1;
        wait (source_ready);
        repeat (3) @(posedge destination_clk);
        if (destination_valid)
            $fatal(1, "CDC mailbox replayed an event across source reset");
        @(negedge destination_clk); destination_ready = 1;
        send(9);
        wait (received == 10);
        repeat (3) @(posedge destination_clk);
        if (destination_valid) $fatal(1, "CDC mailbox retained an unexpected record");
        $display("PLATFORM_EVENT_CDC_PASS records=10 mailbox_hold=1 ordering=1 reset_drop=1");
        $finish;
    end
endmodule
