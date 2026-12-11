`default_nettype none

// No-burst Avalon-MM target around the PCIe-clocked single-beat DMA front end.
// The generated Qsys interconnect must split wider bursts before this target.
// The DDR-side client is exported as a conduit for a separate AFI-domain
// adapter; this module does not connect to or access DDR on its own.
module ddr_dma_avalon_target #(
    parameter integer HOST_PIPELINE_PRESENT = 0,
    parameter integer DDR_PIPELINE_PRESENT = 0
) (
    input  wire        clk,
    input  wire        reset_n,
    input  wire [11:0] address,
    input  wire [19:0] window_page,
    input  wire        window_valid,
    output wire        window_busy,
    input  wire        host_path_busy,
    input  wire        host_path_fault,
    input  wire        ddr_path_busy,
    input  wire        ddr_path_fault,
    input  wire        read,
    input  wire        write,
    input  wire [63:0] writedata,
    input  wire [7:0]  byteenable,
    output wire [63:0] readdata,
    output wire        readdatavalid,
    output wire        waitrequest,

    output wire        request_valid,
    input  wire        request_ready,
    output wire        request_write,
    output wire [31:0] request_address,
    output wire [63:0] request_writedata,
    output wire [7:0]  request_byteenable,
    input  wire        response_valid,
    output wire        response_ready,
    input  wire [63:0] response_readdata,
    input  wire [3:0]  response_error,
    input  wire        clear_error,
    output wire        operation_error_valid,
    output wire [3:0]  operation_error_code
);
    wire ddr_busy, ddr_error_valid;
    wire [3:0] ddr_error_code;
    wire host_fault = (HOST_PIPELINE_PRESENT != 0) && host_path_fault;
    wire pipeline_fault = host_fault || ((DDR_PIPELINE_PRESENT != 0) && ddr_path_fault);
    assign window_busy = ddr_busy || ((HOST_PIPELINE_PRESENT != 0) && host_path_busy) ||
        ((DDR_PIPELINE_PRESENT != 0) && ddr_path_busy) || pipeline_fault;
    assign operation_error_valid = ddr_error_valid || pipeline_fault;
    assign operation_error_code = ddr_error_valid ? ddr_error_code : (pipeline_fault ? 4'd15 : 4'd0);
    ddr_dma_avalon_bridge bridge (
        .clk(clk), .reset_n(reset_n),
        .av_address({20'd0, address}), .av_window_enable(1'b1),
        .av_window_valid(window_valid), .av_window_page(window_page),
        .av_read(read), .av_write(write),
        .av_writedata(writedata), .av_byteenable(byteenable),
        .av_readdata(readdata), .av_readdatavalid(readdatavalid),
        .av_waitrequest(waitrequest),
        .request_valid(request_valid), .request_ready(request_ready),
        .request_write(request_write), .request_address(request_address),
        .request_writedata(request_writedata),
        .request_byteenable(request_byteenable),
        .window_busy(ddr_busy),
        .response_valid(response_valid), .response_ready(response_ready),
        .response_readdata(response_readdata),
        .response_error(response_error), .clear_error(clear_error),
        .operation_error_valid(ddr_error_valid),
        .operation_error_code(ddr_error_code)
    );
endmodule

`default_nettype wire
