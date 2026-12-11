`default_nettype none

// Synthesis-only wrapper for estimating the production 4-GiB page bitmap.
// This is not a board top and is never used as a hardware programming image.
module ddr_bad_page_map_resource_top (
    input  wire        clk,
    input  wire        reset_n,
    input  wire        retire_valid,
    input  wire [19:0] retire_page,
    output wire        retire_ready,
    input  wire        lookup_valid,
    input  wire [19:0] lookup_page,
    output wire        lookup_ready,
    output wire        map_ready,
    output wire        lookup_response_valid,
    output wire        lookup_bad,
    output wire [20:0] unique_bad_pages
);
    ddr_bad_page_map #(
        .PAGE_COUNT(1_048_576),
        .PAGE_ADDR_WIDTH(20),
        .COUNT_WIDTH(21)
    ) production_map (
        .clk(clk),
        .reset_n(reset_n),
        .map_ready(map_ready),
        .retire_valid(retire_valid),
        .retire_ready(retire_ready),
        .retire_page(retire_page),
        .retire_response_valid(),
        .retire_response_page(),
        .lookup_valid(lookup_valid),
        .lookup_ready(lookup_ready),
        .lookup_page(lookup_page),
        .lookup_response_valid(lookup_response_valid),
        .lookup_bad(lookup_bad),
        .unique_bad_pages(unique_bad_pages)
    );
endmodule

`default_nettype wire
