`default_nettype none

// Registered Avalon host boundary with explicit accounting of its added queues.
// A two-entry command FIFO uses registered occupancy for input backpressure;
// downstream waitrequest only advances its read pointer/count, never a wide
// data-register enable. Responses have one register stage. busy covers this
// bridge, not the HIP's internal posted-TLP queues or host-memory visibility.
module dma_host_pipeline #(
    parameter integer DATA_WIDTH = 64,
    parameter integer ADDRESS_WIDTH = 21
) (
    input wire clk,
    input wire reset,
    input wire [ADDRESS_WIDTH-1:0] s_address,
    input wire s_read, s_write,
    input wire [7:0] s_burstcount,
    input wire [DATA_WIDTH-1:0] s_writedata,
    input wire [DATA_WIDTH/8-1:0] s_byteenable,
    output wire s_waitrequest,
    output wire [DATA_WIDTH-1:0] s_readdata,
    output wire s_readdatavalid,
    output wire [ADDRESS_WIDTH-1:0] m_address,
    output wire m_read, m_write,
    output wire [7:0] m_burstcount,
    output wire [DATA_WIDTH-1:0] m_writedata,
    output wire [DATA_WIDTH/8-1:0] m_byteenable,
    input wire m_waitrequest,
    input wire [DATA_WIDTH-1:0] m_readdata,
    input wire m_readdatavalid,
    output wire busy,
    output reg fault
);
    reg [1:0] command_count;
    reg command_read_index, command_write_index;
    localparam integer COMMAND_WIDTH = ADDRESS_WIDTH + DATA_WIDTH + DATA_WIDTH/8 + 10;
    // Explicit flops, not a dynamically addressed memory: a two-command queue
    // must not infer remote M20K input registers on a 250-MHz boundary.
    reg [COMMAND_WIDTH-1:0] command0, command1;
    reg [DATA_WIDTH-1:0] response_data;
    reg response_valid;
    reg [7:0] write_remaining;
    // Assert admission inhibit asynchronously, then release it locally one
    // clock after reset. Do not route the shared reset through combinational
    // backpressure into the upstream DMA's wide FIFO register enables.
    reg admission_ready;
    always @(posedge clk or posedge reset) begin
        if (reset)
            admission_ready <= 1'b0;
        else
            admission_ready <= 1'b1;
    end
    wire invalid_command = (s_read && s_write) ||
        ((s_read || (s_write && write_remaining == 0)) &&
         (s_burstcount == 0 || s_burstcount > 8'd128));
    wire allow_command = !fault && !invalid_command;
    // Backpressure depends only on local registered state. A live command
    // must not feed back through the router into the DMA FIFO write enables.
    // A malformed bus handshake is consumed as a sticky protocol fault, never
    // published to the queue or counted as a memory operation. It has no fake
    // success response; fault/busy retain quarantine until explicit reset.
    assign s_waitrequest = !admission_ready || command_count[1] || fault;
    wire read_accepted = s_read && !s_waitrequest && allow_command;
    wire write_accepted = s_write && !s_waitrequest && allow_command;
    wire write_delivered = m_write && !m_waitrequest;
    // Separate monotonic counters avoid placing command validation, an add,
    // a subtract and sticky-fault logic on one 250-MHz path. Increments use
    // register enables; the debt check depends only on registered counts.
    reg [15:0] read_issued, read_completed, write_issued, write_completed;
    wire read_empty = read_issued == read_completed;
    wire write_empty = write_issued == write_completed;
    wire [15:0] read_debt = read_issued - read_completed;
    wire [15:0] write_debt = write_issued - write_completed;
    // Counters wrap normally over many transfers. Debt must stay in the low
    // half-range: the catalog admits at most 8*128 outstanding read beats,
    // and the command FIFO buffers at most two write beats. At most128
    // beats can be added per cycle, so this guard latches a fault well before
    // a full-range wrap could falsely look empty. It is not a flow-control
    // limit or a claim that the HIP's posted queues have drained.
    reg registered_busy;
    // Current input assertions close the arrival-cycle gap; the registered
    // summary then retains activity through one extra idle cycle. Resetting
    // this observer still cannot establish that downstream DMA has drained.
    assign busy = reset || fault || registered_busy || s_read || s_write || s_readdatavalid;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            read_issued <= 16'd0;
            read_completed <= 16'd0;
            write_issued <= 16'd0;
            write_completed <= 16'd0;
            write_remaining <= 8'd0;
            fault <= 1'b0;
            registered_busy <= 1'b0;
        end else begin
            registered_busy <= (command_count != 0) || !read_empty ||
                !write_empty || (write_remaining != 0) || s_read || s_write ||
                m_read || m_write || s_readdatavalid;
            if (read_accepted)
                read_issued <= read_issued + {8'd0, s_burstcount};
            if (s_readdatavalid)
                read_completed <= read_completed + 16'd1;
            if (write_accepted)
                write_issued <= write_issued + 16'd1;
            if (write_delivered)
                write_completed <= write_completed + 16'd1;
            if (write_accepted)
                write_remaining <= (write_remaining == 0) ?
                    s_burstcount - 8'd1 : write_remaining - 8'd1;
            // A reset is cancellation, not a host DMA drain proof. Accounting
            // faults cannot be cleared by the ordinary DDR error-clear pulse.
            if (invalid_command || (command_count == 3) || read_debt[15] || write_debt[15] ||
                (s_readdatavalid && read_empty) ||
                (write_delivered && write_empty))
                fault <= 1'b1;
        end
    end

    wire command_accepted = read_accepted || write_accepted;
    // Every enqueued entry is exactly one read or write command. Dequeue need
    // not traverse the wide output mux and command flags before count update.
    wire command_delivered = !reset && (command_count != 0) && !m_waitrequest;
    wire queued_read, queued_write;
    assign {m_address, queued_read, queued_write, m_burstcount, m_writedata, m_byteenable} =
        command_read_index ? command1 : command0;
    assign m_read = !reset && (command_count != 0) && queued_read;
    assign m_write = !reset && (command_count != 0) && queued_write;
    // Capture only into a free slot, even without a command. Validity and
    // pointers publish it only on acceptance. This keeps late command-valid /
    // malformed checks out of the wide payload register enable. When full,
    // neither slot changes; occupied data stays stable under backpressure.
    always @(posedge clk) begin
        if (!reset && !command_count[1]) begin
            if (command_write_index)
                command1 <= {s_address, s_read, s_write, s_burstcount, s_writedata, s_byteenable};
            else
                command0 <= {s_address, s_read, s_write, s_burstcount, s_writedata, s_byteenable};
        end
    end
    assign s_readdata = response_data;
    assign s_readdatavalid = response_valid;
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            command_count <= 2'd0;
            command_read_index <= 1'b0;
            command_write_index <= 1'b0;
            response_data <= {DATA_WIDTH{1'b0}};
            response_valid <= 1'b0;
        end else begin
            case ({command_accepted, command_delivered})
                2'b10: command_count <= command_count + 2'd1;
                2'b01: command_count <= command_count - 2'd1;
                default: command_count <= command_count;
            endcase
            if (command_accepted) begin
                command_write_index <= !command_write_index;
            end
            if (command_delivered)
                command_read_index <= !command_read_index;
            response_data <= m_readdata;
            response_valid <= m_readdatavalid;
        end
    end

endmodule

`default_nettype wire
