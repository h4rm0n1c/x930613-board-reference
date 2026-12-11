`timescale 1ns/1ps
`default_nettype none

module platform_allocation_path_tb;
    reg pcie_clk = 1'b0;
    reg afi_clk = 1'b0;
    always #5 pcie_clk = ~pcie_clk;
    always #7 afi_clk = ~afi_clk;

    reg pcie_reset_n = 1'b0;
    reg afi_reset_n = 1'b0;
    reg allocator_startup_qualified = 1'b0;
    reg memory_ready = 1'b0;

    reg [11:0] control_address = 12'd0;
    reg control_read = 1'b0;
    reg control_write = 1'b0;
    reg [31:0] control_writedata = 32'd0;
    reg [3:0] control_byteenable = 4'hf;
    wire [31:0] control_readdata;
    wire control_readdatavalid, control_waitrequest;
    wire control_request_valid, control_request_ready;
    wire [31:0] control_request_id;
    wire control_result_valid, control_result_ready;
    wire [31:0] control_result_id;
    wire [1:0] control_result_status;
    wire [19:0] control_result_page;
    wire control_result_page_valid;

    platform_control #(.IMAGE_ID(32'h02000003),
                       .ALLOCATION_SERVICE_PRESENT(1'b1)) control (
        .clk(pcie_clk), .reset_n(pcie_reset_n),
        .address(control_address), .read(control_read), .write(control_write),
        .writedata(control_writedata), .byteenable(control_byteenable),
        .readdata(control_readdata), .readdatavalid(control_readdatavalid),
        .waitrequest(control_waitrequest),
        .capability_present(9'b000100011), .capability_valid(9'b000100011),
        .capability_ready(9'b000100011), .capability_degraded(9'd0),
        .clocks_ready(1'b1), .ddr_init_done(1'b1), .ddr_cal_success(1'b1),
        .ddr_cal_fail(1'b0), .startup_test_done(1'b1),
        .startup_test_fatal(1'b0), .page_map_ready(1'b1),
        .usable_page_count(21'd16), .bad_page_count(21'd0),
        .ddr_manager_fatal(1'b0), .external_event_valid(1'b0),
        .external_event_ready(), .external_event_record(64'd0),
        .platform_fatal(1'b0), .capability_warning(1'b0),
        .thermal_inhibit(1'b0), .control_plane_ready(),
        .application_ready(), .memory_access_enable(), .degraded(),
        .event_pending(), .event_irq(), .map_probe_valid(),
        .map_probe_ready(1'b0), .map_probe_page(),
        .map_probe_response_valid(1'b0), .map_probe_bad(1'b0),
        .ddr_window_busy(1'b0), .ddr_window_page(), .ddr_window_valid(),
        .ddr_dma_error_valid(1'b0), .ddr_dma_error_code(4'd0),
        .ddr_dma_clear_error(),
        .qsfp_reset_n(), .qsfp_start(), .qsfp_busy(2'b0), .qsfp_valid(2'b0),
        .qsfp_timed_out(2'b0), .qsfp_snapshot(320'b0),
        .allocation_request_valid(control_request_valid),
        .allocation_request_ready(control_request_ready),
        .allocation_request_id(control_request_id),
        .allocation_result_valid(control_result_valid),
        .allocation_result_ready(control_result_ready),
        .allocation_result_id(control_result_id),
        .allocation_result_status(control_result_status),
        .allocation_result_page(control_result_page),
        .allocation_result_page_valid(control_result_page_valid)
    );

    wire ledger_request_valid, ledger_request_ready;
    wire [31:0] ledger_request_id;
    wire ledger_result_valid, ledger_result_ready;
    wire [31:0] ledger_result_id;
    wire [1:0] ledger_result_status;
    wire [19:0] ledger_result_page;
    wire ledger_result_page_valid;
    ddr_allocation_result_cdc #(.PAGE_ADDR_WIDTH(20)) allocation_cdc (
        .source_clk(pcie_clk), .source_reset_n(pcie_reset_n),
        .source_request_valid(control_request_valid),
        .source_request_ready(control_request_ready),
        .source_request_id(control_request_id),
        .source_result_valid(control_result_valid),
        .source_result_ready(control_result_ready),
        .source_result_id(control_result_id),
        .source_result_status(control_result_status),
        .source_result_page(control_result_page),
        .source_result_page_valid(control_result_page_valid),
        .destination_clk(afi_clk), .destination_reset_n(afi_reset_n),
        .ledger_request_valid(ledger_request_valid),
        .ledger_request_ready(ledger_request_ready),
        .ledger_request_id(ledger_request_id),
        .ledger_result_valid(ledger_result_valid),
        .ledger_result_ready(ledger_result_ready),
        .ledger_result_id(ledger_result_id),
        .ledger_result_status(ledger_result_status),
        .ledger_result_page(ledger_result_page),
        .ledger_result_page_valid(ledger_result_page_valid)
    );

    wire ledger_allocate_valid, ledger_allocate_ready;
    wire ledger_allocation_ready;
    wire [1:0] client_allocate_valid = {ledger_allocate_valid, allocate_client0};
    wire [1:0] client_allocate_ready;
    wire [1:0] client_allocation_valid;
    wire [1:0] client_allocation_ready =
        {ledger_allocation_ready, allocate_client0_response_ready};
    wire client_allocation_success;
    wire [19:0] client_allocation_page;
    reg allocate_client0 = 1'b0;
    reg allocate_client0_response_ready = 1'b0;
    wire exhausted;
    wire [1:0] client_request_ready;
    wire [1:0] client_response_valid;
    wire [1023:0] client_response_data;
    wire [7:0] client_response_error;
    wire runtime_fault_valid;
    wire [19:0] runtime_fault_page;
    wire memory_read, memory_write;
    wire [25:0] memory_address;
    wire [511:0] memory_writedata;
    wire [63:0] memory_byteenable;
    wire map_ready;
    wire [20:0] bad_count, usable_count;
    wire [20:0] allocated_limit;
    wire retire_ready, retirement_notice_valid, retire_done_valid;
    wire [19:0] retirement_notice_page, retire_done_page;
    wire map_probe_ready, map_probe_response_valid, map_probe_bad;
    wire retirement_barrier_active;
    wire [1:0] client_request_valid = 2'b00;
    wire [1:0] client_request_write = 2'b00;
    wire [39:0] client_request_page = 40'd0;
    wire [11:0] client_request_word = 12'd0;
    wire [1023:0] client_request_writedata = 1024'd0;
    wire [127:0] client_request_byteenable = 128'd0;
    wire [1:0] client_response_ready = 2'b00;

    ddr_allocation_result_ledger #(.PAGE_ADDR_WIDTH(20)) ledger (
        .clk(afi_clk), .reset_n(afi_reset_n), .memory_ready(memory_ready),
        .request_valid(ledger_request_valid),
        .request_ready(ledger_request_ready), .request_id(ledger_request_id),
        .allocate_valid(ledger_allocate_valid),
        .allocate_ready(client_allocate_ready[1]),
        .allocation_ready(ledger_allocation_ready),
        .allocation_valid(client_allocation_valid[1]),
        .allocation_success(client_allocation_success),
        .allocation_page(client_allocation_page),
        .result_valid(ledger_result_valid), .result_ready(ledger_result_ready),
        .result_id(ledger_result_id), .result_status(ledger_result_status),
        .result_page(ledger_result_page),
        .result_page_valid(ledger_result_page_valid), .busy()
    );

    ddr_multi_client_memory_service #(
        .PAGE_COUNT(1_048_576), .PAGE_ADDR_WIDTH(20), .COUNT_WIDTH(21),
        .WORD_ADDR_WIDTH(26), .CLIENT_COUNT(2)
    ) service (
        .clk(afi_clk), .reset_n(afi_reset_n),
        .startup_qualified(allocator_startup_qualified),
        .client_allocate_valid(client_allocate_valid),
        .client_allocate_ready(client_allocate_ready),
        .client_allocation_valid(client_allocation_valid),
        .client_allocation_ready(client_allocation_ready),
        .client_allocation_success(client_allocation_success),
        .client_allocation_page(client_allocation_page), .exhausted(exhausted),
        .retire_valid(1'b0), .retire_ready(retire_ready), .retire_page(20'd0),
        .retirement_notice_valid(retirement_notice_valid),
        .retirement_notice_ready(1'b1),
        .retirement_notice_page(retirement_notice_page),
        .retire_done_valid(retire_done_valid), .retire_done_page(retire_done_page),
        .client_request_valid(client_request_valid),
        .client_request_ready(client_request_ready),
        .client_request_write(client_request_write),
        .client_request_page(client_request_page),
        .client_request_word_in_page(client_request_word),
        .client_request_writedata(client_request_writedata),
        .client_request_byteenable(client_request_byteenable),
        .client_response_valid(client_response_valid),
        .client_response_ready(client_response_ready),
        .client_response_readdata(client_response_data),
        .client_response_error(client_response_error),
        .runtime_fault_valid(runtime_fault_valid), .runtime_fault_ready(1'b1),
        .runtime_fault_page(runtime_fault_page),
        .memory_read(memory_read), .memory_write(memory_write),
        .memory_address(memory_address), .memory_writedata(memory_writedata),
        .memory_byteenable(memory_byteenable), .memory_waitrequest(1'b0),
        .memory_readdatavalid(1'b0), .memory_readdata(512'd0),
        .memory_readdata_error(4'd0), .map_ready(map_ready),
        .bad_page_count(bad_count), .usable_page_count(usable_count),
        .allocated_page_limit(allocated_limit), .map_probe_valid(1'b0),
        .map_probe_ready(map_probe_ready), .map_probe_page(20'd0),
        .map_probe_response_valid(map_probe_response_valid),
        .map_probe_bad(map_probe_bad),
        .retirement_barrier_active(retirement_barrier_active)
    );

    task automatic write_register(input [11:0] offset, input [31:0] value);
        begin
            @(negedge pcie_clk);
            control_address = offset;
            control_writedata = value;
            control_byteenable = 4'hf;
            control_read = 1'b0;
            control_write = 1'b1;
            @(posedge pcie_clk); #1;
            @(negedge pcie_clk); control_write = 1'b0;
        end
    endtask

    task automatic read_register(input [11:0] offset, output reg [31:0] value);
        integer cycles;
        begin
            @(negedge pcie_clk);
            control_address = offset;
            control_read = 1'b1;
            control_write = 1'b0;
            #1;
            cycles = 0;
            while (control_waitrequest && cycles < 1000) begin
                @(posedge pcie_clk); #1; cycles = cycles + 1;
            end
            if (cycles == 1000)
                $fatal(1, "BAR read wait timeout at offset 0x%03x", offset);
            @(posedge pcie_clk); #1;
            @(negedge pcie_clk); control_read = 1'b0;
            cycles = 0;
            while (!control_readdatavalid && cycles < 8) begin
                @(posedge pcie_clk); #1; cycles = cycles + 1;
            end
            if (!control_readdatavalid)
                $fatal(1, "missing BAR read response at offset 0x%03x", offset);
            value = control_readdata;
        end
    endtask

    task automatic allocate_client_zero;
        begin
            @(negedge afi_clk); allocate_client0 = 1'b1;
            #1;
            while (!client_allocate_ready[0]) @(negedge afi_clk);
            @(posedge afi_clk); #1;
            @(negedge afi_clk); allocate_client0 = 1'b0;
            while (!client_allocation_valid[0]) @(negedge afi_clk);
            if (!client_allocation_success || client_allocation_page != 0)
                $fatal(1, "internal client-0 allocation failed");
            allocate_client0_response_ready = 1'b1;
            @(posedge afi_clk); #1;
            @(negedge afi_clk); allocate_client0_response_ready = 1'b0;
        end
    endtask

    task automatic submit_request(input [31:0] id);
        begin
            write_register(12'h340, id);
            write_register(12'h344, 32'h414c4c4f);
        end
    endtask

    task automatic wait_result(input [31:0] id, input [1:0] status,
                               input [19:0] page, input page_valid);
        integer cycles;
        reg [31:0] value;
        begin
            cycles = 0;
            value = 0;
            while ((value & 32'h10) == 0 && cycles < 300) begin
                read_register(12'h348, value);
                cycles = cycles + 1;
            end
            if ((value & 32'h10) == 0)
                $fatal(1, "allocation result did not appear for request %0d", id);
            read_register(12'h34c, value);
            if (value !== id)
                $fatal(1, "allocation result id=%0d expected=%0d", value, id);
            read_register(12'h350, value);
            if (value[1:0] !== status)
                $fatal(1, "allocation status=%0d expected=%0d", value[1:0], status);
            read_register(12'h354, value);
            if (value[19:0] !== page)
                $fatal(1, "allocation page=%0d expected=%0d", value[19:0], page);
            read_register(12'h348, value);
            if (value[1] !== page_valid)
                $fatal(1, "allocation page-valid=%b expected=%b", value[4], page_valid);
        end
    endtask

    task automatic acknowledge_result(input [31:0] id);
        reg [31:0] value;
        begin
            @(negedge pcie_clk);
            control_address = 12'h358;
            control_writedata = id;
            control_byteenable = 4'hf;
            control_read = 1'b0;
            control_write = 1'b1;
            // The BAR write is accepted on this edge; the matching result
            // acknowledgment is forwarded to the AFI mailbox one cycle later.
            @(posedge pcie_clk); #1;
            if (!control_result_ready)
                $fatal(1, "matching allocation acknowledgment was not accepted");
            @(posedge pcie_clk); #1;
            @(negedge pcie_clk); control_write = 1'b0;
            repeat (6) @(negedge afi_clk);
            if (ledger_result_valid)
                $fatal(1, "AFI ledger did not consume acknowledged result");
            read_register(12'h348, value);
            if (value[3]) $fatal(1, "BAR retained acknowledged allocation result");
        end
    endtask

    initial begin
        repeat (3) @(posedge pcie_clk);
        pcie_reset_n = 1'b1;
        afi_reset_n = 1'b1;
        wait (map_ready);
        allocator_startup_qualified = 1'b1;
        wait (usable_count == 21'd1_048_576);
        allocate_client_zero();

        memory_ready = 1'b0;
        submit_request(32'd40);
        wait_result(40, 2'd3, 20'd0, 1'b0);
        acknowledge_result(40);
        if (allocated_limit != 1)
            $fatal(1, "NOT_READY request consumed a page");

        memory_ready = 1'b1;
        submit_request(32'd41);
        wait_result(41, 2'd0, 20'd1, 1'b1);
        acknowledge_result(41);
        if (allocated_limit != 2)
            $fatal(1, "first PCIe allocation did not consume exactly one page");

        submit_request(32'd41);
        wait_result(41, 2'd0, 20'd1, 1'b1);
        acknowledge_result(41);
        if (allocated_limit != 2)
            $fatal(1, "same-ID replay consumed a second page");

        submit_request(32'd40);
        wait_result(40, 2'd2, 20'd0, 1'b0);
        acknowledge_result(40);
        if (allocated_limit != 2)
            $fatal(1, "stale allocation request consumed a page");

        allocator_startup_qualified = 1'b0;
        submit_request(32'd42);
        wait (ledger_allocate_valid);
        if (client_allocate_ready[1])
            $fatal(1, "allocator accepted while startup gate was closed");
        pcie_reset_n = 1'b0;
        repeat (3) @(negedge afi_clk);
        if (!ledger_allocate_valid || ledger_result_valid)
            $fatal(1, "PCIe reset cancelled AFI-owned pending allocation");
        pcie_reset_n = 1'b1;
        allocator_startup_qualified = 1'b1;
        wait_result(42, 2'd0, 20'd2, 1'b1);
        acknowledge_result(42);
        if (allocated_limit != 3)
            $fatal(1, "reset-before-grant path did not allocate exactly once");

        submit_request(32'd43);
        wait (ledger_result_valid);
        pcie_reset_n = 1'b0;
        repeat (3) @(negedge afi_clk);
        if (!ledger_result_valid || allocated_limit != 4)
            $fatal(1, "PCIe reset discarded an accepted AFI result");
        pcie_reset_n = 1'b1;
        wait_result(43, 2'd0, 20'd3, 1'b1);
        acknowledge_result(43);
        if (allocated_limit != 4)
            $fatal(1, "reset-after-grant path allocated more than once");

        $display("PLATFORM_ALLOCATION_PATH_PASS bar_submit=1 async_clocks=1 not_ready=1 grant=1 idempotent_retry=1 stale_rejected=1 reset_before_grant=1 reset_before_ack=1 owner_frontier=1");
        $finish;
    end

    initial begin
        #15000000;
        $fatal(1, "platform allocation path timeout");
    end
endmodule

`default_nettype wire
