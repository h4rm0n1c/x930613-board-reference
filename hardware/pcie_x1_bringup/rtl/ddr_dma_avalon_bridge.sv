`default_nettype none

// Single-outstanding 64-bit Avalon-MM slave front end for a PCIe DMA master.
// The request/response channel crosses to the DDR AFI clock through
// ddr_dma_client_cdc. Writes remain unaccepted (waitrequest high) until the
// DDR-side response arrives; read responses are returned with readdatavalid.
// Avalon-MM has no standard per-transfer error response on this interface, so
// errors are latched for a BAR/event path and failed reads return zero data.
module ddr_dma_avalon_bridge (
    input  wire        clk,
    input  wire        reset_n,
    input  wire [31:0] av_address,
    input  wire        av_window_enable,
    input  wire        av_window_valid,
    input  wire [19:0] av_window_page,
    input  wire        av_read,
    input  wire        av_write,
    input  wire [63:0] av_writedata,
    input  wire [7:0]  av_byteenable,
    output wire [63:0] av_readdata,
    output wire        av_readdatavalid,
    output reg         av_waitrequest,

    output wire        request_valid,
    input  wire        request_ready,
    output wire        request_write,
    output wire [31:0] request_address,
    output wire [63:0] request_writedata,
    output wire [7:0]  request_byteenable,
    output wire        window_busy,
    input  wire        response_valid,
    output wire        response_ready,
    input  wire [63:0] response_readdata,
    input  wire [3:0]  response_error,

    input  wire        clear_error,
    output reg         operation_error_valid,
    output reg  [3:0]  operation_error_code
);
    localparam [2:0] IDLE = 3'd0;
    localparam [2:0] READ_WAIT = 3'd1;
    localparam [2:0] WRITE_WAIT = 3'd2;
    localparam [2:0] WRITE_ACCEPT = 3'd3;
    localparam [2:0] READ_WINDOW_ERROR = 3'd4;
    localparam [2:0] WRITE_WINDOW_ERROR = 3'd5;
    localparam [2:0] READ_REQUEST = 3'd6;
    localparam [3:0] ERROR_SIMULTANEOUS = 4'd6;
    localparam [3:0] ERROR_WRITE_PROTOCOL = 4'd7;
    localparam [3:0] ERROR_WINDOW_INVALID = 4'd8;

    reg [2:0] state;
    reg [31:0] pending_address;
    reg [63:0] pending_writedata;
    reg [7:0] pending_byteenable;

    wire av_address_valid = !av_window_enable ||
        (av_window_valid && av_address[31:12] == 20'd0);
    wire [31:0] mapped_address = av_window_enable ?
        {av_window_page, av_address[11:0]} : av_address;

    assign request_valid = ((state == READ_REQUEST) &&
                            (!av_window_enable || av_window_valid)) ||
                           ((state == IDLE) && av_write &&
                            !av_read && av_address_valid);
    assign request_write = (state == READ_REQUEST) ? 1'b0 : av_write;
    assign request_address = (state == READ_REQUEST) ? pending_address :
                                                        mapped_address;
    assign request_writedata = (state == READ_REQUEST) ? pending_writedata :
                                                           av_writedata;
    assign request_byteenable = (state == READ_REQUEST) ? pending_byteenable :
                                                            av_byteenable;
    // Also lock the selector while a master is presenting a stalled command.
    // The Avalon command may remain asserted in IDLE until request_ready;
    // changing the page during that interval would retarget the same command.
    assign window_busy = (state != IDLE) || av_read || av_write;
    assign response_ready = (state == READ_WAIT) || (state == WRITE_WAIT);
    assign av_readdata = (state == READ_WINDOW_ERROR || response_error != 4'd0) ?
                         64'd0 : response_readdata;
    assign av_readdatavalid = (state == READ_WINDOW_ERROR) ||
                              ((state == READ_WAIT) && response_valid);

    always @* begin
        av_waitrequest = 1'b0;
        if (state == READ_REQUEST || state == READ_WAIT ||
            state == WRITE_WAIT)
            av_waitrequest = 1'b1;
        else if (state == IDLE && av_read && av_write)
            av_waitrequest = 1'b1;
        // Keep write acceptance independent of the health/window-valid
        // combinational path. Invalid writes are held for one cycle, then
        // accepted from WRITE_WINDOW_ERROR without issuing a DDR request.
        // This bounds the PCIe master response while avoiding a long
        // readiness-to-waitrequest path through generated Qsys logic.
        else if (state == IDLE && av_write)
            av_waitrequest = 1'b1;
    end

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= IDLE;
            pending_address <= 32'd0;
            pending_writedata <= 64'd0;
            pending_byteenable <= 8'd0;
            operation_error_valid <= 1'b0;
            operation_error_code <= 4'd0;
        end else begin
            if (clear_error)
                operation_error_valid <= 1'b0;

            case (state)
                IDLE: begin
                    // Capture every IDLE request. The values are used only
                    // after the accept branches below leave IDLE, and IDLE is
                    // left in exactly the capturing cycle, so the window and
                    // ownership checks stay off these 104 register enables
                    // (Gen3 250-MHz timing, 2026-11-12).
                    if (av_read || av_write) begin
                        pending_address <= av_read ? mapped_address : av_address;
                        pending_writedata <= av_writedata;
                        pending_byteenable <= av_byteenable;
                    end
                    if (av_read && av_write) begin
                        operation_error_valid <= 1'b1;
                        operation_error_code <= ERROR_SIMULTANEOUS;
                    end else if (av_read && !av_address_valid) begin
                        // Complete a bad-window read with zero data instead of
                        // issuing any DDR request or wedging the DMA master.
                        operation_error_valid <= 1'b1;
                        operation_error_code <= ERROR_WINDOW_INVALID;
                        state <= READ_WINDOW_ERROR;
                    end else if (av_write && !av_address_valid) begin
                        // Avalon writes have no response channel. Hold the
                        // command for one cycle, suppress DDR traffic, then
                        // accept it from WRITE_WINDOW_ERROR and expose the
                        // error through the sticky operation status.
                        operation_error_valid <= 1'b1;
                        operation_error_code <= ERROR_WINDOW_INVALID;
                        state <= WRITE_WINDOW_ERROR;
                    end else if (av_read) begin
                        // Accept one Avalon read into a local holding slot.
                        // Downstream FIFO readiness no longer feeds the
                        // upstream waitrequest path; the captured request is
                        // held stable until the PCIe/AFI mailbox accepts it.
                        state <= READ_REQUEST;
                    end else if (av_write && request_valid && request_ready) begin
                        // The Avalon write remains unaccepted until the actual
                        // DDR-side completion is returned below.
                        state <= WRITE_WAIT;
                    end
                end

                READ_WAIT: begin
                    if (response_valid) begin
                        if (response_error != 4'd0) begin
                            operation_error_valid <= 1'b1;
                            operation_error_code <= response_error;
                        end
                        state <= IDLE;
                    end
                end

                READ_REQUEST: begin
                    // If platform readiness drops after the Avalon read was
                    // accepted locally but before the mailbox accepts it,
                    // cancel downstream issue and return a zero/error result.
                    if (av_window_enable && !av_window_valid) begin
                        operation_error_valid <= 1'b1;
                        operation_error_code <= ERROR_WINDOW_INVALID;
                        state <= READ_WINDOW_ERROR;
                    end else if (request_ready) begin
                        state <= READ_WAIT;
                    end
                end

                WRITE_WAIT: begin
                    if (response_valid) begin
                        if (response_error != 4'd0) begin
                            operation_error_valid <= 1'b1;
                            operation_error_code <= response_error;
                        end
                        state <= WRITE_ACCEPT;
                    end
                end

                WRITE_ACCEPT: begin
                    if (!av_write || av_address != pending_address ||
                        av_writedata != pending_writedata ||
                        av_byteenable != pending_byteenable) begin
                        operation_error_valid <= 1'b1;
                        operation_error_code <= ERROR_WRITE_PROTOCOL;
                        // The transfer has already completed downstream. Do
                        // not wedge the PCIe master if it reset or withdrew it.
                        state <= IDLE;
                    end else if (!av_waitrequest) begin
                        state <= IDLE;
                    end
                end

                READ_WINDOW_ERROR: begin
                    state <= IDLE;
                end

                WRITE_WINDOW_ERROR: begin
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
