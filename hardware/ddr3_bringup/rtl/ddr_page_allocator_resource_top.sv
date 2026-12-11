`default_nettype none

// Synthesis-only wrapper for the production-capacity allocator plus bitmap.
// It has no board pins and is never used as a hardware programming image.
module ddr_page_allocator_resource_top (
    input  wire        clk,
    input  wire        reset_n,
    input  wire        startup_qualified,
    input  wire        allocate_valid,
    output wire        allocate_ready,
    output wire        allocation_valid,
    input  wire        allocation_ready,
    output wire        allocation_success,
    output wire [19:0] allocation_page,
    input  wire        retire_valid,
    output wire        retire_ready,
    input  wire [19:0] retire_page,
    output wire        retirement_notice_valid,
    input  wire        retirement_notice_ready,
    output wire [19:0] retirement_notice_page,
    output wire        map_ready,
    output wire [20:0] bad_page_count,
    output wire [20:0] usable_page_count,
    output wire        exhausted,
    input  wire        health_lookup_valid,
    output wire        health_lookup_ready,
    input  wire [19:0] health_lookup_page,
    output wire        health_lookup_response_valid,
    output wire        health_lookup_bad,
    output wire        retire_done_valid,
    output wire [19:0] retire_done_page
);
    ddr_page_allocator #(
        .PAGE_COUNT(1_048_576),
        .PAGE_ADDR_WIDTH(20),
        .COUNT_WIDTH(21)
    ) production_allocator (
        .clk(clk), .reset_n(reset_n),
        .startup_qualified(startup_qualified),
        .allocate_valid(allocate_valid), .allocate_ready(allocate_ready),
        .allocation_valid(allocation_valid),
        .allocation_ready(allocation_ready),
        .allocation_success(allocation_success),
        .allocation_page(allocation_page),
        .retire_valid(retire_valid), .retire_ready(retire_ready),
        .retire_page(retire_page),
        .retirement_notice_valid(retirement_notice_valid),
        .retirement_notice_ready(retirement_notice_ready),
        .retirement_notice_page(retirement_notice_page),
        .map_ready(map_ready), .bad_page_count(bad_page_count),
        .usable_page_count(usable_page_count), .allocated_page_limit(),
        .exhausted(exhausted),
        .health_lookup_valid(health_lookup_valid),
        .health_lookup_ready(health_lookup_ready),
        .health_lookup_page(health_lookup_page),
        .health_lookup_response_valid(health_lookup_response_valid),
        .health_lookup_bad(health_lookup_bad),
        .map_probe_valid(1'b0), .map_probe_ready(), .map_probe_page(20'd0),
        .map_probe_response_valid(), .map_probe_bad(),
        .retire_done_valid(retire_done_valid),
        .retire_done_page(retire_done_page)
    );
endmodule

`default_nettype wire
