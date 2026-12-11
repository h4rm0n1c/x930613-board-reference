`timescale 1ns/1ps
`default_nettype none

// Exercise the actual DDR client/guard/allocator/manager path, then cross its
// retirement event into the PCIe clock domain and drain it through the BAR ABI.
module platform_runtime_retirement_event_tb;
    // Cross the old 4-bit simulation boundary and preserve bit 4 end to end.
    localparam [19:0] RETIRED_PAGE = 20'h00010;
    localparam [31:0] DDR_RETIRE_METADATA = 32'h00010202;

    reg afi_clk = 1'b0;
    reg pcie_clk = 1'b0;
    always #7 afi_clk = ~afi_clk;
    always #5 pcie_clk = ~pcie_clk;

    reg afi_reset_n = 1'b0;
    reg pcie_reset_n = 1'b0;
    reg startup_qualified = 1'b0;

    reg allocate_valid = 1'b0;
    wire allocate_ready;
    wire allocation_valid;
    reg allocation_ready = 1'b0;
    wire allocation_success;
    wire [19:0] allocation_page;
    wire [1:0] client_allocate_valid = {1'b0, allocate_valid};
    wire [1:0] client_allocate_ready;
    wire [1:0] client_allocation_valid;
    wire [1:0] client_allocation_ready = {1'b0, allocation_ready};
    wire exhausted;

    assign allocate_ready = client_allocate_ready[0];
    assign allocation_valid = client_allocation_valid[0];

    reg [1:0] client_request_valid = 2'b00;
    wire [1:0] client_request_ready;
    reg [1:0] client_request_write = 2'b00;
    reg [39:0] client_request_page = 40'd0;
    reg [11:0] client_request_word_in_page = 12'd0;
    wire [1:0] client_response_valid;
    reg [1:0] client_response_ready = 2'b00;
    wire [7:0] client_response_error;

    wire runtime_fault_valid, runtime_fault_ready;
    wire [19:0] runtime_fault_page;
    wire runtime_retire_valid, runtime_retire_ready;
    wire [19:0] runtime_retire_page;
    wire runtime_retired_valid, runtime_retired_ready;
    wire [19:0] runtime_retired_page;
    wire runtime_fault_busy, runtime_fault_failed;
    wire service_retire_done_valid;
    wire [19:0] service_retire_done_page;

    wire memory_read, memory_write;
    wire [25:0] memory_address;
    reg memory_waitrequest = 1'b0;
    reg memory_readdatavalid = 1'b0;
    reg [511:0] memory_readdata = 512'd0;
    reg [3:0] memory_readdata_error = 4'd0;
    wire map_ready;
    wire [20:0] bad_page_count, usable_page_count;
    wire retirement_barrier_active;
    wire map_probe_valid, map_probe_ready, map_probe_response_valid, map_probe_bad;
    wire [19:0] map_probe_page;
    wire control_map_probe_valid, control_map_probe_ready;
    wire [19:0] control_map_probe_page;
    wire control_map_probe_response_valid, control_map_probe_bad;

    ddr_multi_client_memory_service #(
        .PAGE_COUNT(1_048_576), .PAGE_ADDR_WIDTH(20), .COUNT_WIDTH(21),
        .WORD_ADDR_WIDTH(26), .CLIENT_COUNT(2)
    ) memory_service (
        .clk(afi_clk), .reset_n(afi_reset_n),
        .startup_qualified(startup_qualified),
        .client_allocate_valid(client_allocate_valid),
        .client_allocate_ready(client_allocate_ready),
        .client_allocation_valid(client_allocation_valid),
        .client_allocation_ready(client_allocation_ready),
        .client_allocation_success(allocation_success),
        .client_allocation_page(allocation_page),
        .exhausted(exhausted),
        .retire_valid(runtime_retire_valid), .retire_ready(runtime_retire_ready),
        .retire_page(runtime_retire_page),
        .retirement_notice_valid(),
        .retirement_notice_ready(1'b1),
        .retirement_notice_page(),
        .retire_done_valid(service_retire_done_valid),
        .retire_done_page(service_retire_done_page),
        .client_request_valid(client_request_valid),
        .client_request_ready(client_request_ready),
        .client_request_write(client_request_write),
        .client_request_page(client_request_page),
        .client_request_word_in_page(client_request_word_in_page),
        .client_request_writedata(1024'd0),
        .client_request_byteenable({128{1'b1}}),
        .client_response_valid(client_response_valid),
        .client_response_ready(client_response_ready),
        .client_response_readdata(),
        .client_response_error(client_response_error),
        .runtime_fault_valid(runtime_fault_valid),
        .runtime_fault_ready(runtime_fault_ready),
        .runtime_fault_page(runtime_fault_page),
        .memory_read(memory_read), .memory_write(),
        .memory_address(memory_address), .memory_writedata(),
        .memory_byteenable(),
        .memory_waitrequest(memory_waitrequest),
        .memory_readdatavalid(memory_readdatavalid),
        .memory_readdata(memory_readdata),
        .memory_readdata_error(memory_readdata_error),
        .map_ready(map_ready), .bad_page_count(bad_page_count),
        .usable_page_count(usable_page_count),
        .allocated_page_limit(),
        .map_probe_valid(map_probe_valid), .map_probe_ready(map_probe_ready),
        .map_probe_page(map_probe_page),
        .map_probe_response_valid(map_probe_response_valid),
        .map_probe_bad(map_probe_bad),
        .retirement_barrier_active(retirement_barrier_active)
    );

    ddr_runtime_fault_manager #(
        .PAGE_ADDR_WIDTH(20), .TIMEOUT_CYCLES(64)
    ) runtime_fault_manager (
        .clk(afi_clk), .reset_n(afi_reset_n),
        .fault_valid(runtime_fault_valid), .fault_ready(runtime_fault_ready),
        .fault_page(runtime_fault_page),
        .retire_valid(runtime_retire_valid), .retire_ready(runtime_retire_ready),
        .retire_page(runtime_retire_page),
        .retire_done_valid(service_retire_done_valid),
        .retire_done_page(service_retire_done_page),
        .retired_valid(runtime_retired_valid), .retired_ready(runtime_retired_ready),
        .retired_page(runtime_retired_page), .busy(runtime_fault_busy),
        .failed(runtime_fault_failed)
    );

    wire [63:0] runtime_record = {
        DDR_RETIRE_METADATA, 12'd0, runtime_retired_page
    };
    wire host_event_valid, host_event_ready;
    wire [63:0] host_event_record;
    platform_event_cdc event_mailbox (
        .source_clk(afi_clk), .source_reset_n(afi_reset_n),
        .source_valid(runtime_retired_valid), .source_ready(runtime_retired_ready),
        .source_record(runtime_record),
        .destination_clk(pcie_clk), .destination_reset_n(pcie_reset_n),
        .destination_valid(host_event_valid), .destination_ready(host_event_ready),
        .destination_record(host_event_record)
    );

    ddr_page_probe_cdc page_probe_mailbox (
        .source_clk(pcie_clk), .source_reset_n(pcie_reset_n),
        .source_valid(control_map_probe_valid),
        .source_ready(control_map_probe_ready),
        .source_page(control_map_probe_page),
        .source_response_valid(control_map_probe_response_valid),
        .source_response_ready(1'b1),
        .source_response_bad(control_map_probe_bad),
        .destination_clk(afi_clk), .destination_reset_n(afi_reset_n),
        .destination_valid(map_probe_valid), .destination_ready(map_probe_ready),
        .destination_page(map_probe_page),
        .destination_response_valid(map_probe_response_valid),
        .destination_response_bad(map_probe_bad)
    );

    reg [1:0] manager_failed_sync = 2'b00;
    always @(posedge pcie_clk or negedge pcie_reset_n) begin
        if (!pcie_reset_n)
            manager_failed_sync <= 2'b00;
        else
            manager_failed_sync <= {manager_failed_sync[0], runtime_fault_failed};
    end

    reg [11:0] address = 12'd0;
    reg read = 1'b0, write = 1'b0;
    reg [31:0] writedata = 32'd0;
    reg [3:0] byteenable = 4'hf;
    wire [31:0] readdata;
    wire readdatavalid, waitrequest;
    wire control_ready, application_ready, memory_enabled, degraded;
    wire event_pending, event_irq;
    platform_control control (
        .clk(pcie_clk), .reset_n(pcie_reset_n),
        .address(address), .read(read), .write(write), .writedata(writedata),
        .byteenable(byteenable), .readdata(readdata),
        .readdatavalid(readdatavalid), .waitrequest(waitrequest),
        .capability_present(9'd0), .capability_valid(9'd0),
        .capability_ready(9'd0), .capability_degraded(9'd0),
        .clocks_ready(1'b1), .ddr_init_done(1'b1), .ddr_cal_success(1'b1),
        .ddr_cal_fail(1'b0), .startup_test_done(startup_qualified),
        .startup_test_fatal(1'b0), .page_map_ready(map_ready),
        .usable_page_count(usable_page_count),
        .bad_page_count(bad_page_count),
        .ddr_manager_fatal(manager_failed_sync[1]),
        .external_event_valid(host_event_valid),
        .external_event_ready(host_event_ready),
        .external_event_record(host_event_record), .platform_fatal(1'b0),
        .capability_warning(1'b0), .thermal_inhibit(1'b0),
        .control_plane_ready(control_ready), .application_ready(application_ready),
        .memory_access_enable(memory_enabled), .degraded(degraded),
        .event_pending(event_pending), .event_irq(event_irq),
        .map_probe_valid(control_map_probe_valid),
        .map_probe_ready(control_map_probe_ready),
        .map_probe_page(control_map_probe_page),
        .map_probe_response_valid(control_map_probe_response_valid),
        .map_probe_bad(control_map_probe_bad),
        .ddr_window_busy(1'b0), .ddr_window_page(), .ddr_window_valid(),
        .ddr_dma_error_valid(1'b0), .ddr_dma_error_code(4'd0),
        .ddr_dma_clear_error(),
        .qsfp_reset_n(), .qsfp_start(), .qsfp_busy(2'b0), .qsfp_valid(2'b0),
        .qsfp_timed_out(2'b0), .qsfp_snapshot(320'b0),
        .allocation_request_valid(), .allocation_request_ready(1'b0),
        .allocation_request_id(), .allocation_result_valid(1'b0),
        .allocation_result_ready(), .allocation_result_id(32'd0),
        .allocation_result_status(2'd0), .allocation_result_page(20'd0),
        .allocation_result_page_valid(1'b0)
    );

    task automatic afi_tick;
        begin @(posedge afi_clk); #1; end
    endtask

    task automatic pcie_tick;
        begin @(posedge pcie_clk); #1; end
    endtask

    task automatic check(input reg condition, input [799:0] label_text);
        if (!condition) begin
            $display("FAIL: %0s", label_text);
            $fatal(1);
        end
    endtask

    task automatic read32(input [11:0] offset, output [31:0] value);
        integer timeout;
        begin
            @(negedge pcie_clk); address = offset; read = 1'b1; write = 1'b0;
            timeout = 0;
            while (waitrequest && timeout < 1000) begin
                pcie_tick(); timeout = timeout + 1;
            end
            if (timeout == 1000)
                $fatal(1, "PCIe control read wait timeout at 0x%03x", offset);
            pcie_tick();
            @(negedge pcie_clk); read = 1'b0;
            timeout = 0;
            while (!readdatavalid && timeout < 8) begin
                pcie_tick(); timeout = timeout + 1;
            end
            check(readdatavalid && !waitrequest, "PCIe control read completes");
            value = readdata;
        end
    endtask

    task automatic acknowledge(input [31:0] seq_value);
        begin
            @(negedge pcie_clk); address = 12'h314; writedata = seq_value;
            byteenable = 4'hf; write = 1'b1; read = 1'b0;
            pcie_tick();
            @(negedge pcie_clk); write = 1'b0;
        end
    endtask

    task automatic read_map_page(input [19:0] page, input expected_bad);
        integer timeout;
        begin
            @(negedge pcie_clk); address = 12'h32c;
            writedata = {12'd0, page}; byteenable = 4'hf;
            write = 1'b1; read = 1'b0;
            pcie_tick();
            @(negedge pcie_clk); write = 1'b0;
            address = 12'h330; read = 1'b1;
            #1;
            timeout = 0;
            while (waitrequest && timeout < 1000) begin
                pcie_tick(); timeout = timeout + 1;
            end
            if (timeout == 1000)
                $fatal(1, "page-map MMIO query timed out for page %0d", page);
            pcie_tick();
            @(negedge pcie_clk); read = 1'b0;
            timeout = 0;
            while (!readdatavalid && timeout < 8) begin
                pcie_tick(); timeout = timeout + 1;
            end
            check(readdatavalid && readdata == {31'd0, expected_bad},
                  "PCIe page-map query returns the DDR bitmap bit");
        end
    endtask

    task automatic allocate_one(input [19:0] expected_page);
        begin
            @(negedge afi_clk); allocate_valid = 1'b1;
            #1;
            while (!allocate_ready) @(negedge afi_clk);
            @(posedge afi_clk); #1;
            @(negedge afi_clk); allocate_valid = 1'b0;
            while (!allocation_valid) @(negedge afi_clk);
            check(allocation_success && allocation_page == expected_page,
                  "allocator returns the expected healthy page");
            allocation_ready = 1'b1;
            @(posedge afi_clk); #1;
            @(negedge afi_clk); allocation_ready = 1'b0;
        end
    endtask

    task automatic drain_startup_events;
        reg [31:0] count;
        reg [31:0] seq_value;
        integer drained;
        begin
            repeat (8) pcie_tick();
            read32(12'h30c, count);
            drained = 0;
            while (count != 0 && drained < 8) begin
                read32(12'h400, seq_value);
                acknowledge(seq_value);
                read32(12'h30c, count);
                drained = drained + 1;
            end
            check(count == 0, "startup health events drain before DBE stimulus");
        end
    endtask

    initial begin
        #20_000_000;
        $fatal(1, "watchdog expired before integrated runtime-retirement test completed");
    end

    reg [31:0] value;
    reg [31:0] expected_runtime_sequence;
    reg [31:0] found_sequence;
    reg found_retirement;
    integer cycles;
    integer drained;
    initial begin
        repeat (3) begin afi_tick(); pcie_tick(); end
        @(negedge afi_clk); afi_reset_n = 1'b1;
        @(negedge pcie_clk); pcie_reset_n = 1'b1;

        wait (map_ready);
        check(map_ready, "bad-page map initializes before application access");
        @(negedge afi_clk); startup_qualified = 1'b1;
        for (cycles = 0; cycles <= RETIRED_PAGE; cycles = cycles + 1)
            allocate_one(cycles[19:0]);
        check(control_ready && application_ready && memory_enabled && !exhausted,
              "qualified memory service reaches application-ready state");

        // Remove reset/startup health records so the DBE event is identifiable.
        drain_startup_events();
        read32(12'h31c, expected_runtime_sequence);

        // Client 0 reads an allocated page and receives a generated-EMIF DBE.
        @(negedge afi_clk);
        client_request_page[19:0] = RETIRED_PAGE;
        client_request_word_in_page[5:0] = 6'd5;
        client_request_write[0] = 1'b0;
        client_request_valid = 2'b01;
        #1;
        for (cycles = 0; cycles < 20 && !client_request_ready[0]; cycles = cycles + 1)
            begin @(negedge afi_clk); #1; end
        check(client_request_ready[0], "DDR client request is accepted");
        @(posedge afi_clk); #1;
        @(negedge afi_clk); client_request_valid = 2'b00;
        for (cycles = 0; cycles < 30 && !memory_read; cycles = cycles + 1)
            afi_tick();
        check(memory_read && !memory_write &&
              memory_address == {RETIRED_PAGE, 6'd5},
              "page above the old 4-bit model reaches the EMIF adapter");
        afi_tick(); // Accept the Avalon read before returning its result.
        @(negedge afi_clk);
        memory_readdata = {16{32'hdeaddead}};
        memory_readdata_error = 4'hf;
        memory_readdatavalid = 1'b1;
        afi_tick();
        @(negedge afi_clk);
        memory_readdatavalid = 1'b0;
        memory_readdata_error = 4'd0;
        check(client_response_valid[0] &&
              client_response_error[3:0] == 4'hf &&
              runtime_fault_valid && runtime_fault_page == RETIRED_PAGE,
              "DBE response and exact page reach the retirement manager input");

        for (cycles = 0; cycles < 20 && !runtime_retire_valid; cycles = cycles + 1)
            afi_tick();
        check(runtime_retire_valid && runtime_retire_page == RETIRED_PAGE,
              "manager requests retirement for the DBE page");
        check(!runtime_retire_ready,
              "retirement waits for the client to accept its DBE response");
        repeat (2) begin
            afi_tick();
            check(client_response_valid[0] && !runtime_retire_ready &&
                  retirement_barrier_active,
                  "held client error keeps the retirement barrier closed");
        end
        read32(12'h30c, value);
        check(value == 0, "host sees no retirement before response drain");

        @(negedge afi_clk); client_response_ready[0] = 1'b1;
        afi_tick();
        @(negedge afi_clk); client_response_ready[0] = 1'b0;
        for (cycles = 0; cycles < 40 && !runtime_retired_valid; cycles = cycles + 1)
            afi_tick();
        check(runtime_retired_valid && runtime_retired_page == RETIRED_PAGE &&
              bad_page_count == 21'd1 && !runtime_fault_failed,
              "DBE page is committed to the shared bad-page map");
        read_map_page(RETIRED_PAGE, 1'b1);
        read_map_page(20'd0, 1'b0);

        found_retirement = 1'b0;
        found_sequence = 32'd0;
        drained = 0;
        for (cycles = 0; cycles < 80 && !found_retirement; cycles = cycles + 1) begin
            read32(12'h30c, value);
            if (value == 0) begin
                pcie_tick();
            end else begin
                read32(12'h400, value);
                if (value != expected_runtime_sequence + drained)
                    $fatal(1, "unexpected event sequence %0d", value);
                found_sequence = value;
                read32(12'h408, value);
                if (value == DDR_RETIRE_METADATA) begin
                    read32(12'h40c, value);
                    if (value == {12'd0, RETIRED_PAGE})
                        found_retirement = 1'b1;
                end
                acknowledge(found_sequence);
                drained = drained + 1;
            end
        end
        check(found_retirement,
              "exact client-fault page reaches the PCIe event window");
        read32(12'h30c, value);
        drained = 0;
        while (value != 0 && drained < 8) begin
            read32(12'h400, found_sequence);
            acknowledge(found_sequence);
            read32(12'h30c, value);
            drained = drained + 1;
        end
        repeat (2) pcie_tick();
        read32(12'h30c, value);
        check(value == 0, "follow-up health events are also drained");
        read32(12'h310, value);
        check(value == 0, "no event was dropped during runtime retirement");
        read32(12'h318, value);
        check(value == 0, "host acknowledgment is accepted");
        check(application_ready && memory_enabled && degraded &&
              !runtime_fault_busy && !runtime_fault_failed &&
              !event_pending && !event_irq,
              "healthy application remains available in degraded memory state");

        $display("PLATFORM_RUNTIME_RETIRE_EVENT_PASS page=0x%05x metadata=0x%08x source=client_dbe clocks=async ack=1",
                 RETIRED_PAGE, DDR_RETIRE_METADATA);
        $finish;
    end
endmodule

`default_nettype wire
