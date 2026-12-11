`default_nettype none
// BRD1 revision1, read-only local64-byte aperture; not a CDC or host BAR map.
module board_telemetry_registers #(
    parameter integer MONITOR_HZ=125000000,
    parameter integer POLL_CYCLES=125000000,
    parameter integer STARTUP_CYCLES=125000000,
    parameter integer STALE_CYCLES=250000000
)(
    input wire clk,reset_n,
    input wire [5:0] address,
    input wire read,write,
    input wire [31:0] writedata,
    output reg [31:0] readdata,
    output reg readdatavalid,
    output wire waitrequest,
    input wire temperature_valid,power_voltage_valid,remote_diode_qualified,enable,busy,
    input wire signed [15:0] local_temperature_q4,remote_temperature_q4,power_shunt_10uv,
    input wire [7:0] observed_manufacturer,observed_device,temperature_config,temperature_rate,
    input wire [15:0] power_config,power_bus_raw,power_calibration,
    input wire [31:0] temperature_sequence,power_sequence,temperature_age,power_age,error_count,
    input wire [3:0] last_error
);
    assign waitrequest=1'b0;
    wire unused=&{1'b0,writedata};
    wire [31:0] status_word={20'b0,last_error,temperature_config[2],temperature_config[6],
        power_bus_raw[0],busy,enable,remote_diode_qualified,power_voltage_valid,temperature_valid};
    reg [31:0] value;
    always @* begin
        value=0;
        if(address[1:0]==0) begin
            case(address)
                6'h00:value=32'h31445242;
                6'h04:value=1;
                6'h08:value=32'(MONITOR_HZ);
                6'h0c:value=status_word;
                6'h10:value={remote_temperature_q4,local_temperature_q4};
                6'h14:value=temperature_sequence;
                6'h18:value=temperature_age;
                6'h1c:value={observed_device,observed_manufacturer,temperature_rate,temperature_config};
                6'h20:value={power_shunt_10uv,power_bus_raw};
                6'h24:value=power_sequence;
                6'h28:value=power_age;
                6'h2c:value={power_calibration,power_config};
                6'h30:value=error_count;
                6'h34:value=32'(STALE_CYCLES);
                6'h38:value=32'(STARTUP_CYCLES);
                6'h3c:value=32'(POLL_CYCLES);
                default:value=0;
            endcase
        end
    end
    always @(posedge clk) begin
        if(!reset_n) begin readdata<=0;readdatavalid<=0;end
        else begin readdatavalid<=read;readdata<=read && !write ? value : 32'b0;end
    end
endmodule
`default_nettype wire
