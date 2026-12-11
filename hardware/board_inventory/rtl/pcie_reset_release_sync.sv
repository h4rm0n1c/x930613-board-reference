`default_nettype none

// Assert the PCIe core reset asynchronously, then release it on the PCIe core
// clock so HIP recovery timing is met on every edge of coreclkout.
module pcie_reset_release_sync (
    input  wire clk,
    input  wire async_reset_n,
    output wire reset_n
);
    (* preserve *)
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
    reg [1:0] release_pipe = 2'b00;

    always @(posedge clk or negedge async_reset_n) begin
        if (!async_reset_n)
            release_pipe <= 2'b00;
        else
            release_pipe <= {release_pipe[0], 1'b1};
    end

    assign reset_n = release_pipe[1];
endmodule

`default_nettype wire
