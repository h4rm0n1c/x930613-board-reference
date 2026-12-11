`default_nettype none
`timescale 1ns/1ps

// Normalize the direction-specific 32-bit status words from the Quartus 25.1
// Stratix V native HIP into the operation gate's ID/success contract.
// Read status bit 8 is desc_completed. Write status bit 18 is desc_error;
// write valid indicates the final posted TLP was emitted, not host-memory ack.
module dma_hip_status_normalizer (
    input  wire        write_direction,
    input  wire        read_status_valid,
    input  wire [31:0] read_status_data,
    input  wire        write_status_valid,
    input  wire [31:0] write_status_data,
    output wire        status_valid,
    output wire [7:0]  status_id,
    output wire        status_success
);
    assign status_valid = write_direction ? write_status_valid : read_status_valid;
    assign status_id = write_direction ? write_status_data[7:0] : read_status_data[7:0];
    assign status_success = write_direction ? !write_status_data[18] : read_status_data[8];
endmodule

`default_nettype wire
