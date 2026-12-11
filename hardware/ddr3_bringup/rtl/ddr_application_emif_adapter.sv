`timescale 1ns/1ps
`default_nettype none

// Boundary between the health-managed single-word client port and the
// Quartus-generated Catapult EMIF Avalon-MM port. The application path uses
// active-high memory_waitrequest; the generated wrapper exposes active-high
// waitrequest_n (ready). This adapter also prevents commands before the
// supervisor grants application-memory access.
module ddr_application_emif_adapter (
    input  wire         application_enable,

    input  wire         memory_read,
    input  wire         memory_write,
    input  wire [25:0]  memory_address,
    input  wire [511:0] memory_writedata,
    input  wire [63:0]  memory_byteenable,
    output wire         memory_waitrequest,
    output wire         memory_readdatavalid,
    output wire [511:0] memory_readdata,
    output wire [3:0]   memory_readdata_error,

    output wire         emif_beginbursttransfer,
    output wire [25:0]  emif_address,
    output wire [6:0]   emif_burstcount,
    output wire         emif_read,
    output wire         emif_write,
    output wire [511:0] emif_writedata,
    output wire [63:0]  emif_byteenable,
    input  wire         emif_waitrequest_n,
    input  wire         emif_readdatavalid,
    input  wire [511:0] emif_readdata,
    input  wire [3:0]   emif_readdata_error
);
    wire one_operation = memory_read ^ memory_write;
    wire request_enabled = application_enable && one_operation;

    assign emif_beginbursttransfer = request_enabled;
    assign emif_address = request_enabled ? memory_address : 26'b0;
    assign emif_burstcount = request_enabled ? 7'd1 : 7'd0;
    assign emif_read = request_enabled && memory_read;
    assign emif_write = request_enabled && memory_write;
    assign emif_writedata = emif_write ? memory_writedata : 512'b0;
    assign emif_byteenable = emif_write ? memory_byteenable : 64'b0;

    // Avalon requests remain asserted while ready is low; response signals
    // remain visible even if application_enable falls after a request.
    assign memory_waitrequest = !application_enable ||
                                !emif_waitrequest_n ||
                                (memory_read && memory_write);
    assign memory_readdatavalid = emif_readdatavalid;
    assign memory_readdata = emif_readdata;
    assign memory_readdata_error = emif_readdata_error;
endmodule

`default_nettype wire
