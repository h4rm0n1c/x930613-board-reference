`timescale 1ns/1ps
module platform_control_tb #(parameter bit DMA_SERVICE_PRESENT = 1'b1, parameter DMA_PROFILE_BYTES = 0, parameter QSFP_SERVICE_PRESENT = 1'b0, parameter QSFP_NATIVE_PRESENT = 1'b0, parameter QSFP_PACKETS_PRESENT = 1'b0, parameter TEMPERATURE_PRESENT = 1'b0);
    localparam [31:0] DMA_PRESENT_FLAG = DMA_SERVICE_PRESENT ? 32'd8 : 32'd0;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset_n = 0;
    reg [11:0] address = 0;
    reg read = 0;
    reg write = 0;
    reg [31:0] writedata = 0;
    reg [3:0] byteenable = 4'hf;
    wire event_pending, event_irq;
    wire [31:0] readdata;
    wire readdatavalid, waitrequest, control_ready, app_ready, memory_enabled, degraded;
    reg [8:0] present = 0, valid = 0, ready = 0, warning = 0;
    reg clocks = 0, init_done = 0, cal_ok = 0, cal_fail = 0;
    reg test_done = 0, test_fatal = 0, map_ready = 0;
    reg [20:0] good_pages = 0, bad_pages = 0;
    reg manager_fatal = 0, fatal = 0, capability_warning = 0, thermal = 0;
    reg external_event_valid = 0;
    reg [63:0] external_event_record = 0;
    wire external_event_ready;
    wire map_probe_valid;
    reg map_probe_ready = 0;
    wire [19:0] map_probe_page;
    reg map_probe_response_valid = 0;
    reg map_probe_bad = 0;
    reg ddr_window_busy = 0;
    wire [19:0] ddr_window_page;
    wire ddr_window_valid;
    wire allocation_request_valid;
    reg allocation_request_ready = 0;
    wire [31:0] allocation_request_id;
    reg allocation_result_valid = 0;
    wire allocation_result_ready;
    reg [31:0] allocation_result_id = 0;
    reg [1:0] allocation_result_status = 0;
    reg [19:0] allocation_result_page = 0;
    reg allocation_result_page_valid = 0;
    reg dma_error_valid = 0;
    reg [3:0] dma_error_code = 0;
    wire dma_clear_error;
    wire qsfp_reset_n;
    wire [1:0] qsfp_start;
    reg [1:0] qsfp_busy = 0, qsfp_valid = 0, qsfp_timeout = 0;
    reg [319:0] qsfp_snapshot = 0;
    integer qsfp_starts0 = 0, qsfp_starts1 = 0;
    always @(posedge clk) begin
        if (qsfp_start[0]) qsfp_starts0 <= qsfp_starts0 + 1;
        if (qsfp_start[1]) qsfp_starts1 <= qsfp_starts1 + 1;
    end
    platform_control #(.IMAGE_ID(32'h12345678),
                       .ALLOCATION_SERVICE_PRESENT(1'b1),
                       .QSFP_DIAGNOSTICS_PRESENT(QSFP_SERVICE_PRESENT),
                       .QSFP_NATIVE_PRESENT(QSFP_NATIVE_PRESENT),
                       .TEMPERATURE_PRESENT(TEMPERATURE_PRESENT),
                       .QSFP_PACKETS_PRESENT(QSFP_PACKETS_PRESENT),
                       .DDR_DMA_SERVICE_PRESENT(DMA_SERVICE_PRESENT),
                       .DDR_DMA_NATIVE_BEAT_BYTES(DMA_PROFILE_BYTES),
                       .MAP_PROBE_TIMEOUT_CYCLES(16)) dut (
        .qsfp_reset_n(qsfp_reset_n), .qsfp_start(qsfp_start), .qsfp_busy(qsfp_busy), .qsfp_valid(qsfp_valid),
        .qsfp_timed_out(qsfp_timeout), .qsfp_snapshot(qsfp_snapshot),
        .clk(clk), .reset_n(reset_n), .address(address), .read(read),
        .write(write), .writedata(writedata), .byteenable(byteenable),
        .readdata(readdata), .readdatavalid(readdatavalid), .waitrequest(waitrequest),
        .capability_present(present), .capability_valid(valid),
        .capability_ready(ready), .capability_degraded(warning),
        .clocks_ready(clocks), .ddr_init_done(init_done), .ddr_cal_success(cal_ok),
        .ddr_cal_fail(cal_fail), .startup_test_done(test_done),
        .startup_test_fatal(test_fatal), .page_map_ready(map_ready),
        .usable_page_count(good_pages), .bad_page_count(bad_pages),
        .ddr_manager_fatal(manager_fatal),
        .external_event_valid(external_event_valid),
        .external_event_ready(external_event_ready),
        .external_event_record(external_event_record),
        .platform_fatal(fatal),
        .capability_warning(capability_warning), .thermal_inhibit(thermal),
        .control_plane_ready(control_ready), .application_ready(app_ready),
        .memory_access_enable(memory_enabled), .degraded(degraded),
        .event_pending(event_pending), .event_irq(event_irq),
        .map_probe_valid(map_probe_valid), .map_probe_ready(map_probe_ready),
        .map_probe_page(map_probe_page),
        .map_probe_response_valid(map_probe_response_valid),
        .map_probe_bad(map_probe_bad),
        .ddr_window_busy(ddr_window_busy),
        .ddr_window_page(ddr_window_page),
        .ddr_window_valid(ddr_window_valid),
        .allocation_request_valid(allocation_request_valid),
        .allocation_request_ready(allocation_request_ready),
        .allocation_request_id(allocation_request_id),
        .allocation_result_valid(allocation_result_valid),
        .allocation_result_ready(allocation_result_ready),
        .allocation_result_id(allocation_result_id),
        .allocation_result_status(allocation_result_status),
        .allocation_result_page(allocation_result_page),
        .allocation_result_page_valid(allocation_result_page_valid),
        .ddr_dma_error_valid(dma_error_valid),
        .ddr_dma_error_code(dma_error_code),
        .ddr_dma_clear_error(dma_clear_error)
    );
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            map_probe_response_valid <= 1'b0;
            map_probe_bad <= 1'b0;
        end else begin
            map_probe_response_valid <= map_probe_valid && map_probe_ready;
            if (map_probe_valid && map_probe_ready)
                map_probe_bad <= map_probe_page == 20'd7;
        end
    end
    task tick;
        @(posedge clk); #1;
    endtask
    task pop_event;
        input [31:0] token;
        input [3:0] enables;
        begin
            @(negedge clk); read=0; address=12'h314; writedata=token;
            byteenable=enables; write=1; tick();
            @(negedge clk); write=0;
            // The registered pop commits on the following edge.
            tick();
        end
    endtask
    task write_event_test;
        input [31:0] token;
        input [3:0] enables;
        begin
            @(negedge clk); read=0; address=12'h320; writedata=token;
            byteenable=enables; write=1; tick();
            @(negedge clk); write=0;
        end
    endtask
    task check;
        input condition;
        input [799:0] label;
        if (!condition) begin $display("FAIL: %0s", label); $fatal(1); end
    endtask
    task expect_read;
        input [11:0] offset;
        input [31:0] expected;
        integer wait_cycles;
        begin
            @(negedge clk); address = offset; read = 1;
            #1;
            wait_cycles = 0;
            while (waitrequest) begin
                tick();
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > 16) $fatal(1, "control read wait timeout");
            end
            tick();
            if (readdatavalid)
                $fatal(1, "BAR response arrived before the declared two-cycle minimum");
            @(negedge clk); read = 0; address = 0;
            wait_cycles = 0;
            while (!readdatavalid) begin
                @(negedge clk);
                wait_cycles = wait_cycles + 1;
                if (wait_cycles > 4) $fatal(1, "control response timeout");
            end
            if (!readdatavalid || waitrequest || readdata != expected) begin
                $display("control read mismatch offset=%03x expected=%08x got=%08x valid=%b wait=%b",
                         offset, expected, readdata, readdatavalid, waitrequest);
                $fatal(1, "control register value or response timing");
            end
        end
    endtask
    task write_map_page;
        input [19:0] page;
        input [3:0] enables;
        begin
            @(negedge clk); address=12'h32c; writedata={12'd0,page};
            byteenable=enables; write=1; read=0; tick();
            @(negedge clk); write=0;
        end
    endtask
    task write_ddr_window;
        input [31:0] value;
        input [3:0] enables;
        begin
            @(negedge clk); address=12'h334; writedata=value;
            byteenable=enables; write=1; read=0; tick();
            @(negedge clk); write=0;
        end
    endtask
    task write_control_word;
        input [11:0] offset;
        input [31:0] value;
        input [3:0] enables;
        begin
            @(negedge clk); address=offset; writedata=value;
            byteenable=enables; write=1; read=0;
            #1;
            while (waitrequest) tick();
            tick();
            @(negedge clk); write=0;
        end
    endtask
    task expect_map_page;
        input [19:0] page;
        input expected_bad;
        begin
            write_map_page(page, 4'hf);
            @(negedge clk); address=12'h330; read=1; write=0;
            #1;
            if (!waitrequest) $fatal(1, "map read did not wait for bitmap result");
            while (!map_probe_valid) @(negedge clk);
            if (map_probe_page !== page)
                $fatal(1, "map query page=%0d expected=%0d", map_probe_page, page);
            while (waitrequest) @(negedge clk);
            tick();
            @(negedge clk); read = 0; address = 0;
            while (!readdatavalid) @(negedge clk);
            if (readdata !== {31'd0,expected_bad})
                $fatal(1, "map query page=%0d expected bad=%b got=%b",
                       page, expected_bad, readdata[0]);
            read=0; address=0;
        end
    endtask
    integer f, i, response_count;
    reg [1023:0] capture_path;
    initial begin
        tick(); tick();
        check(!readdatavalid && readdata == 0, "reset clears response");
        check(!qsfp_reset_n, "mailbox shares asserted control reset");
        @(negedge clk); reset_n = 1;
        #1; check(qsfp_reset_n, "mailbox shares released control reset");
        if (DMA_PROFILE_BYTES != 0) begin
            expect_read(12'h104, DMA_SERVICE_PRESENT ? 2 : 1);
            expect_read(12'h02c, DMA_SERVICE_PRESENT ? 32'h31414d44 : 0);
            expect_read(12'h030, DMA_SERVICE_PRESENT ? DMA_PROFILE_BYTES : 0);
            expect_read(12'h034, DMA_SERVICE_PRESENT ? 127 * DMA_PROFILE_BYTES : 0);
            expect_read(12'h038, DMA_SERVICE_PRESENT ? (DMA_PROFILE_BYTES == 16 ? 32'h800 : 32'h400) : 0);
            expect_read(12'h03c, DMA_SERVICE_PRESENT ? 32'h100000 : 0);
            write_control_word(12'h030, 32'hffffffff, 4'hf);
            expect_read(12'h030, DMA_SERVICE_PRESENT ? DMA_PROFILE_BYTES : 0);
            $display("PLATFORM_DMA_PROFILE_PASS beat_bytes=%0d present=%0d readonly=1", DMA_PROFILE_BYTES, DMA_SERVICE_PRESENT);
            $finish;
        end
        if (TEMPERATURE_PRESENT != 0) begin
            expect_read(12'h004, (QSFP_PACKETS_PRESENT != 0) ? 11 : 10); expect_read(12'h00c, 16384);
            present=9'h010;
            expect_read(12'h140, 5); expect_read(12'h144, 1);
            expect_read(12'h148, 1); expect_read(12'h14c, 32'h00402000);
            valid=9'h010;ready=9'h010;expect_read(12'h148, 7);
            valid=0;expect_read(12'h148, 1);
            // Temperature does not hide the selected QSFP interface.
            if(QSFP_PACKETS_PRESENT != 0) begin
                expect_read(12'h124, 4);expect_read(12'h12c, 32'h05001000);
                expect_read(12'h134, 4);expect_read(12'h13c, 32'h04001500);
            end else if(QSFP_NATIVE_PRESENT != 0) begin
                expect_read(12'h124, 3);expect_read(12'h12c, 32'h05001000);
            end else if(QSFP_SERVICE_PRESENT != 0) begin
                expect_read(12'h124, 2);expect_read(12'h12c, 32'h00400500);
            end else expect_read(12'h12c, 0);
            $display("PLATFORM_TEMPERATURE_PASS ABI010 window discovery invalidation coexistence");
            $finish;
        end
        if (QSFP_NATIVE_PRESENT != 0) begin
            expect_read(12'h004, 9); expect_read(12'h00c, 8192);
            expect_read(12'h124, 3); expect_read(12'h128, 1);
            expect_read(12'h12c, 32'h05001000);
            expect_read(12'h134, 3); expect_read(12'h138, 1);
            expect_read(12'h13c, 32'h04001500);
            // The old consuming/reset-held mailbox cannot be commanded.
            write_control_word(12'h500, 32'h534e4150, 4'hf);
            expect_read(12'h504, 0);
            check(qsfp_starts0 == 0 && qsfp_starts1 == 0, "native mode cannot access old CSR service");
            $display("PLATFORM_QSFP_NATIVE_PASS ABI09 larger_window distinct_capabilities legacy_inactive");
            $finish;
        end
        if (QSFP_SERVICE_PRESENT != 0) begin
            expect_read(12'h004, 8);
            expect_read(12'h124, 2); expect_read(12'h128, 1);
            expect_read(12'h12c, 32'h00400500);
            expect_read(12'h134, 2); expect_read(12'h138, 1);
            expect_read(12'h13c, 32'h00400540);
            expect_read(12'h504, 15); expect_read(12'h544, 15);
            repeat (10) tick();
            check(qsfp_starts0 == 0 && qsfp_starts1 == 0, "reads do not capture");
            write_control_word(12'h500, 32'h534e4150, 4'hf);
            expect_read(12'h508, 1);
            check(qsfp_starts0 == 1 && qsfp_starts1 == 0, "only explicit cage 0 capture");
            qsfp_busy = 1;
            write_control_word(12'h500, 32'h534e4150, 4'hf);
            write_control_word(12'h540, 32'h534e4150, 4'h1);
            write_control_word(12'h540, 32'h0, 4'hf);
            expect_read(12'h50c, 1); expect_read(12'h54c, 2);
            expect_read(12'h504, 31);
            qsfp_busy = 0; qsfp_valid = 1;
            qsfp_snapshot[159:0] = {32'h17,32'h16,32'h15,32'h14,32'h13};
            expect_read(12'h504, 47);
            expect_read(12'h510, 32'h13); expect_read(12'h520, 32'h17);
            expect_read(12'h550, 0); expect_read(12'h524, 1);
            expect_read(12'h528, 125000000);
            write_control_word(12'h540, 32'h534e4150, 4'hf);
            expect_read(12'h548, 1);
            check(qsfp_starts1 == 1, "cage 1 independently captured");
            qsfp_timeout = 2;
            write_control_word(12'h540, 32'h534e4150, 4'hf);
            expect_read(12'h54c, 3); expect_read(12'h544, 79);
            expect_read(12'h505, 0); expect_read(12'h580, 0);
            @(negedge clk); reset_n=0; tick(); tick();
            @(negedge clk); reset_n=1;
            expect_read(12'h508, 0); expect_read(12'h54c, 0);
            $display("PLATFORM_QSFP_PASS explicit_only independent_ports busy_reject timeout_fence raw_words reset_held");
            $finish;
        end
        // An absent service cannot command a CSR read or disclose stale inputs.
        qsfp_snapshot = {320{1'b1}};
        write_control_word(12'h500, 32'h534e4150, 4'hf);
        expect_read(12'h504, 0); expect_read(12'h510, 0);
        check(qsfp_starts0 == 0, "absent QSFP service rejects capture");
        if (!DMA_SERVICE_PRESENT) begin
            clocks=1; init_done=1; cal_ok=1; test_done=1; map_ready=1;
            good_pages=1024;
            repeat (6) tick();
            check(memory_enabled, "absent DMA test has qualified memory");
            expect_read(12'h338, 0);
            write_ddr_window(32'd42, 4'hf);
            expect_read(12'h338, 2);
            expect_read(12'h334, 0);
            check(!ddr_window_valid, "absent target cannot open a window onto on-chip RAM");
            $display("PLATFORM_DMA_ABSENT_PASS memory_ready=1 presence=0 selector_rejected=1");
            $finish;
        end
        expect_read(12'h000, 32'h50544143);
        check(event_pending && event_irq, "queued health event raises interrupt level");
        expect_read(12'h004, 7);
        expect_read(12'h014, 9);
        expect_read(12'h114, 2);
        expect_read(12'h001, 0);
        expect_read(12'hfff, 0);
        expect_read(12'h024, 32'h400);
        expect_read(12'h30c, 1);
        expect_read(12'h334, 0);
        expect_read(12'h338, DMA_PRESENT_FLAG | 0);
        expect_read(12'h400, 0);
        expect_read(12'h400, 0);
        expect_read(12'h30c, 1);
        write_event_test(32'h54534554, 4'hf);
        expect_read(12'h324, 0);
        pop_event(99, 4'hf);
        check(event_pending && event_irq, "stale acknowledgement keeps interrupt asserted");
        expect_read(12'h318, 1);
        pop_event(0, 4'h1);
        expect_read(12'h30c, 1);
        pop_event(0, 4'hf);
        check(!event_pending && !event_irq, "draining final event clears interrupt level");
        expect_read(12'h30c, 0);
        write_event_test(32'h54534554, 4'h1);
        expect_read(12'h324, 0);
        expect_read(12'h30c, 0);
        write_event_test(32'hdeadbeef, 4'hf);
        expect_read(12'h324, 0);
        write_event_test(32'h54534554, 4'hf);
        expect_read(12'h324, 1);
        check(event_pending && event_irq, "self-test event raises interrupt level");
        expect_read(12'h30c, 1);
        expect_read(12'h400, 1);
        expect_read(12'h408, 32'h000000fe);
        expect_read(12'h40c, 32'h45565454);
        pop_event(1, 4'hf);
        check(!event_pending && !event_irq, "self-test event acknowledgment clears interrupt");
        write_map_page(20'habcde, 4'hf);
        write_map_page(20'h00000, 4'h8);
        expect_read(12'h32c, 32'h000abcde);
        write_map_page(20'h50000, 4'h4);
        expect_read(12'h32c, 32'h0005bcde);
        @(negedge clk);
        external_event_record = {8'd0, 8'd1, 8'd2, 8'd2, 12'd0, 20'd42};
        external_event_valid = 1;
        check(external_event_ready, "runtime retirement event can enter an empty queue");
        tick();
        @(negedge clk); external_event_valid = 0;
        expect_read(12'h30c, 1);
        expect_read(12'h400, 2);
        expect_read(12'h408, 32'h00010202);
        expect_read(12'h40c, 42);
        pop_event(2, 4'hf);
        check(!event_pending, "runtime retirement event is sequence-acknowledged");
        for (i = 0; i < 8; i = i + 1) begin
            @(negedge clk);
            external_event_record = {8'd0, 8'd1, 8'd2, 8'd2,
                                     12'd0, 20'(100 + i)};
            external_event_valid = 1;
            check(external_event_ready, "external events fill available slots");
            tick();
            @(negedge clk); external_event_valid = 0;
        end
        @(negedge clk);
        external_event_record = {8'd0, 8'd1, 8'd2, 8'd2, 12'd0, 20'd108};
        external_event_valid = 1;
        check(!external_event_ready, "full host event queue backpressures retirement source");
        @(negedge clk); address = 12'h314; writedata = 3; write = 1;
        #1;
        check(!external_event_ready,
              "full queue keeps event source blocked until matching pop commits");
        tick();
        @(negedge clk); write = 0;
        tick(); // the registered pop commits on this edge
        check(external_event_ready, "committed host pop releases event source");
        tick();
        @(negedge clk); external_event_valid = 0;
        expect_read(12'h30c, 8);
        expect_read(12'h310, 0);
        for (i = 4; i <= 10; i = i + 1) pop_event(i, 4'hf);
        expect_read(12'h400, 11);
        expect_read(12'h40c, 108);
        pop_event(11, 4'hf);
        // False ready inputs must never advertise an absent service as ready.
        ready = 9'h1ff; warning = 9'h1ff;
        expect_read(12'h108, 0);
        present[0] = 1;
        expect_read(12'h108, 1);
        valid[0] = 1;
        expect_read(12'h108, 15);
        expect_read(12'h180, 9);
        expect_read(12'h188, 7);
        @(negedge clk); read = 0;
        tick(); check(!readdatavalid, "idle has no response");
        clocks = 1; tick(); init_done = 1; cal_ok = 1; tick();
        write_ddr_window(32'd9, 4'hf);
        expect_read(12'h334, 0);
        expect_read(12'h338, DMA_PRESENT_FLAG | 2);
        test_done = 1; good_pages = 100; tick();
        expect_read(12'h300, 32'h00000b64); // map invalid, non-memory service alive
        map_ready = 1; bad_pages = 2; tick();
        expect_read(12'h300, 32'h00000f03);
        write_ddr_window(32'd9, 4'hf);
        check(ddr_window_valid && ddr_window_page == 20'd9,
              "ready DDR accepts a page-window selection");
        expect_read(12'h334, 32'h00100009);
        expect_read(12'h338, DMA_PRESENT_FLAG | 1);
        ddr_window_busy = 1;
        write_ddr_window(32'd10, 4'hf);
        check(ddr_window_page == 20'd9 && ddr_window_valid,
              "busy target rejects selector change without retargeting");
        expect_read(12'h338, DMA_PRESENT_FLAG | 7);
        ddr_window_busy = 0;
        write_ddr_window(32'h0010_000b, 4'hf);
        check(ddr_window_page == 20'd9, "reserved selector bits are rejected");
        write_ddr_window(32'd11, 4'h1);
        check(ddr_window_page == 20'd9, "partial selector writes are rejected");
        write_ddr_window(32'd11, 4'hf);
        check(ddr_window_page == 20'd11 && ddr_window_valid,
              "idle target accepts a full-width selector update");
        expect_read(12'h338, DMA_PRESENT_FLAG | 1);
        expect_read(12'h304, 100);
        expect_read(12'h308, 2);
        write_control_word(12'h340, 32'h0000002a, 4'hf);
        expect_read(12'h340, 32'h0000002a);
        write_control_word(12'h344, 32'h414c4c4f, 4'hf);
        check(allocation_request_valid && allocation_request_id == 32'h2a,
              "allocation submit holds its request until AFI accepts it");
        expect_read(12'h348, 32'h0000000d);
        allocation_request_ready = 1;
        tick();
        check(!allocation_request_valid, "allocation request retires on mailbox handshake");
        expect_read(12'h348, 32'h00000009);
        allocation_request_ready = 0;
        allocation_result_id = 32'h2a;
        allocation_result_status = 2'd0;
        allocation_result_page = 20'h12345;
        allocation_result_page_valid = 1;
        allocation_result_valid = 1;
        expect_read(12'h34c, 32'h2a);
        expect_read(12'h350, 0);
        expect_read(12'h354, 32'h00012345);
        expect_read(12'h348, 32'h1b);
        write_control_word(12'h358, 32'h2b, 4'hf);
        check(!allocation_result_ready && allocation_result_valid,
              "mismatched allocation acknowledgment retains the result");
        write_control_word(12'h358, 32'h2c, 4'hf);
        check(!allocation_result_ready && allocation_result_valid,
              "mismatched allocation acknowledgments retain the result");
        expect_read(12'h35c, 2);
        dma_error_valid = 1'b1;
        dma_error_code = 4'h8;
        expect_read(12'h360, 32'h00000018);
        @(negedge clk); address=12'h364; writedata=32'h434c4541;
        byteenable=4'hf; write=1; read=0; #1;
        check(dma_clear_error, "DMA clear uses the exact full-word command");
        tick(); @(negedge clk); write=0;
        write_control_word(12'h364, 32'h434c4541, 4'h1);
        check(!dma_clear_error, "partial DMA clear writes are rejected");
        write_control_word(12'h358, 32'h2a, 4'hf);
        check(allocation_result_ready, "matching allocation acknowledgment reaches AFI");
        tick();
        @(negedge clk); allocation_result_valid=0;
        allocation_result_page_valid=0;
        expect_read(12'h348, 1);
        map_probe_ready = 1;
        expect_map_page(20'd7, 1'b1);
        expect_map_page(20'd6, 1'b0);
        map_probe_ready = 0;
        write_map_page(20'd9, 4'hf);
        @(negedge clk); address = 12'h330; read = 1; write = 0;
        #1;
        while (waitrequest) @(negedge clk);
        tick();
        @(negedge clk); read = 0; address = 0;
        while (!readdatavalid) @(negedge clk);
        check(readdatavalid && readdata == 2,
              "stalled map service returns bounded timeout status");
        read = 0; address = 0; map_probe_ready = 1;
        thermal = 1; #1;
        check(!memory_enabled && !app_ready && control_ready, "thermal gate preserves control");
        check(!ddr_window_valid, "DDR window closes immediately when memory is inhibited");
        expect_read(12'h300, 32'h00001903);
        thermal = 0; fatal = 1; tick(); fatal = 0; tick();
        expect_read(12'h300, 32'h00002155);
        check(!app_ready && !memory_enabled && control_ready, "latched fatal preserves diagnosis");
        @(negedge clk); reset_n = 0; read = 0; tick();
        reset_n = 1; tick(); tick(); tick();
        present = 9'b000100011; valid = present; ready = present; warning = 9'b000000010;
        expect_read(12'h300, 32'h00000f03);
        write_ddr_window(32'd42, 4'hf);
        expect_read(12'h334, 32'h0010002a);
        expect_read(12'h338, DMA_PRESENT_FLAG | 1);
        if (!$value$plusargs("capture=%s", capture_path)) $fatal(1, "missing capture path");
        f = $fopen(capture_path, "wb");
        if (f == 0) $fatal(1, "cannot open capture");
        response_count = 0;
        for (i = 0; i < 4096; i = i + 4) begin
            @(negedge clk); address = 12'(i); read = 1;
            #1;
            // Consume responses as they arrive, including while the map
            // status register holds the next read in waitrequest.
            while (waitrequest) begin
                tick();
                if (readdatavalid) begin
                    $fwrite(f, "%c%c%c%c", readdata[7:0], readdata[15:8],
                            readdata[23:16], readdata[31:24]);
                    response_count = response_count + 1;
                end
            end
            tick();
            if (readdatavalid) begin
                $fwrite(f, "%c%c%c%c", readdata[7:0], readdata[15:8],
                        readdata[23:16], readdata[31:24]);
                response_count = response_count + 1;
            end
        end
        @(negedge clk); read = 0; address = 0;
        while (response_count < 1024) begin
            tick();
            if (readdatavalid) begin
                $fwrite(f, "%c%c%c%c", readdata[7:0], readdata[15:8],
                        readdata[23:16], readdata[31:24]);
                response_count = response_count + 1;
            end
        end
        if (response_count != 1024)
            $fatal(1, "capture response count=%0d expected 1024", response_count);
        $fclose(f);
        $display("PLATFORM_CONTROL_PASS discovery health absent_flags reset capture");
        $finish;
    end
endmodule
