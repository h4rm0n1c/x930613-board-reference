`timescale 1ns/1ps
`default_nettype none

// Translate one byte-addressed 64-bit DMA beat into the health-managed
// 512-bit DDR client interface. This block belongs in the DDR/AFI clock
// domain; PCIe clock crossing and burst splitting are separate boundaries.
// The supplied logical-page lookup must return only pages owned by this DMA
// client. The downstream memory service independently rejects bad/retired
// physical pages.
//
// DMA_DATA_WIDTH 512 (Gen3 line target): each request is one whole 64-byte
// line, address[5:0] must be zero, and data/byteenable pass through unshifted.
module ddr_dma_client_adapter #(
    parameter integer LOGICAL_PAGE_ADDR_WIDTH = 20,
    parameter integer PHYSICAL_PAGE_ADDR_WIDTH = 20,
    parameter integer DMA_DATA_WIDTH = 64
) (
    input  wire                                      clk,
    input  wire                                      reset_n,
    input  wire                                      memory_ready,

    input  wire                                      dma_request_valid,
    output wire                                      dma_request_ready,
    input  wire                                      dma_request_write,
    input  wire [31:0]                               dma_request_address,
    input  wire [DMA_DATA_WIDTH-1:0]                 dma_request_writedata,
    input  wire [DMA_DATA_WIDTH/8-1:0]               dma_request_byteenable,
    output reg                                       dma_response_valid,
    input  wire                                      dma_response_ready,
    output reg  [DMA_DATA_WIDTH-1:0]                 dma_response_readdata,
    output reg  [3:0]                                dma_response_error,

    output wire                                      page_lookup_valid,
    input  wire                                      page_lookup_ready,
    output wire [LOGICAL_PAGE_ADDR_WIDTH-1:0]        page_lookup_logical_page,
    input  wire                                      page_lookup_response_valid,
    input  wire                                      page_lookup_owned,
    input  wire [PHYSICAL_PAGE_ADDR_WIDTH-1:0]      page_lookup_physical_page,

    output wire                                      memory_request_valid,
    input  wire                                      memory_request_ready,
    output wire                                      memory_request_write,
    output wire [PHYSICAL_PAGE_ADDR_WIDTH-1:0]      memory_request_page,
    output wire [5:0]                                memory_request_word_in_page,
    output wire [511:0]                              memory_request_writedata,
    output wire [63:0]                               memory_request_byteenable,
    input  wire                                      memory_response_valid,
    output wire                                      memory_response_ready,
    input  wire [511:0]                              memory_response_readdata,
    input  wire [3:0]                                memory_response_error
);
    localparam [2:0] IDLE          = 3'd0;
    localparam [2:0] PAGE_LOOKUP   = 3'd1;
    localparam [2:0] PAGE_WAIT     = 3'd2;
    localparam [2:0] DDR_REQUEST   = 3'd3;
    localparam [2:0] DDR_WAIT      = 3'd4;
    localparam [2:0] DMA_RESPONSE  = 3'd5;
    localparam [3:0] ERROR_NOT_OWNED = 4'd4;
    localparam [3:0] ERROR_ALIGNMENT = 4'd5;

    localparam LINE_MODE = DMA_DATA_WIDTH == 512;
    reg [2:0] state;
    reg request_write_q;
    reg [31:3] request_address_q;
    reg [DMA_DATA_WIDTH-1:0] request_writedata_q;
    reg [DMA_DATA_WIDTH/8-1:0] request_byteenable_q;
    reg [PHYSICAL_PAGE_ADDR_WIDTH-1:0] physical_page_q;

    wire [LOGICAL_PAGE_ADDR_WIDTH-1:0] logical_page =
        request_address_q[12 +: LOGICAL_PAGE_ADDR_WIDTH];
    wire [2:0] lane = request_address_q[5:3];
    wire [511:0] shifted_writedata;
    wire [63:0] shifted_byteenable;
    wire misaligned;
    generate
        if (LINE_MODE) begin : g_line
            assign shifted_writedata = request_writedata_q;
            assign shifted_byteenable = request_byteenable_q;
            assign misaligned = dma_request_address[5:0] != 6'd0;
        end else begin : g_beat
            assign shifted_writedata = {448'b0, request_writedata_q} << (lane * 64);
            assign shifted_byteenable = {56'b0, request_byteenable_q} << (lane * 8);
            assign misaligned = dma_request_address[2:0] != 3'b000;
        end
    endgenerate

    assign dma_request_ready = reset_n && memory_ready && (state == IDLE);
    assign page_lookup_valid = (state == PAGE_LOOKUP);
    assign page_lookup_logical_page = logical_page;
    assign memory_request_valid = (state == DDR_REQUEST);
    assign memory_request_write = request_write_q;
    assign memory_request_page = physical_page_q;
    assign memory_request_word_in_page = request_address_q[11:6];
    assign memory_request_writedata = shifted_writedata;
    assign memory_request_byteenable = request_write_q ? shifted_byteenable : 64'hffff_ffff_ffff_ffff;
    assign memory_response_ready = (state == DDR_WAIT);

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= IDLE;
            request_write_q <= 1'b0;
            request_address_q <= 29'd0;
            request_writedata_q <= {DMA_DATA_WIDTH{1'b0}};
            request_byteenable_q <= {(DMA_DATA_WIDTH/8){1'b0}};
            physical_page_q <= {PHYSICAL_PAGE_ADDR_WIDTH{1'b0}};
            dma_response_valid <= 1'b0;
            dma_response_readdata <= {DMA_DATA_WIDTH{1'b0}};
            dma_response_error <= 4'd0;
        end else begin
            case (state)
                IDLE: begin
                    if (dma_request_valid && dma_request_ready) begin
                        request_write_q <= dma_request_write;
                        request_address_q <= dma_request_address[31:3];
                        request_writedata_q <= dma_request_writedata;
                        request_byteenable_q <= dma_request_byteenable;
                        dma_response_readdata <= {DMA_DATA_WIDTH{1'b0}};
                        dma_response_error <= 4'd0;
                        if (misaligned) begin
                            dma_response_error <= ERROR_ALIGNMENT;
                            dma_response_valid <= 1'b1;
                            state <= DMA_RESPONSE;
                        end else begin
                            state <= PAGE_LOOKUP;
                        end
                    end
                end

                PAGE_LOOKUP: begin
                    if (page_lookup_valid && page_lookup_ready)
                        state <= PAGE_WAIT;
                end

                PAGE_WAIT: begin
                    if (page_lookup_response_valid) begin
                        if (!page_lookup_owned) begin
                            dma_response_error <= ERROR_NOT_OWNED;
                            dma_response_valid <= 1'b1;
                            state <= DMA_RESPONSE;
                        end else begin
                            physical_page_q <= page_lookup_physical_page;
                            state <= DDR_REQUEST;
                        end
                    end
                end

                DDR_REQUEST: begin
                    if (memory_request_valid && memory_request_ready)
                        state <= DDR_WAIT;
                end

                DDR_WAIT: begin
                    if (memory_response_valid) begin
                        dma_response_readdata <= LINE_MODE ?
                            memory_response_readdata[DMA_DATA_WIDTH-1:0] :
                            memory_response_readdata[lane * 64 +: 64];
                        dma_response_error <= memory_response_error;
                        dma_response_valid <= 1'b1;
                        state <= DMA_RESPONSE;
                    end
                end

                DMA_RESPONSE: begin
                    if (dma_response_valid && dma_response_ready) begin
                        dma_response_valid <= 1'b0;
                        state <= IDLE;
                    end
                end

                default: begin
                    state <= IDLE;
                    dma_response_valid <= 1'b0;
                    dma_response_error <= ERROR_ALIGNMENT;
                end
            endcase
        end
    end
endmodule

`default_nettype wire
