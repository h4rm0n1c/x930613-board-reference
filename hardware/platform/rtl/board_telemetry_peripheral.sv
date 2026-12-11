`default_nettype none
// One board-clock domain. Integrators provide reviewed open-drain pad glue,
// a real segment lease and a host bus clock crossing. No Qsys/BAR assignment.
module board_telemetry_peripheral #(
    parameter integer MONITOR_HZ=125000000,
    parameter integer PHASE_TICKS=6250,
    parameter integer DEADLINE_TICKS=12500000,
    parameter integer POLL_CYCLES=125000000,
    parameter integer STARTUP_CYCLES=125000000,
    parameter integer STALE_CYCLES=250000000
)(
    input wire clk,reset_n,enable,
    input wire scl_in,sda_in,
    output wire scl_low,sda_low,
    input wire [5:0] address,
    input wire read,write,
    input wire [31:0] writedata,
    output wire [31:0] readdata,
    output wire readdatavalid,waitrequest,
    output wire temperature_valid,power_voltage_valid,batch_done
);
    wire signed [15:0] local_temperature_q4,remote_temperature_q4,power_shunt_10uv;
    wire [7:0] observed_manufacturer,observed_device,temperature_config,temperature_rate;
    wire [15:0] power_config,power_bus_raw,power_calibration,power_bus_mv;
    wire [31:0] temperature_sequence,power_sequence,temperature_age,power_age,error_count;
    wire remote_diode_qualified,busy;
    wire [3:0] last_error;
    wire unused=&{1'b0,power_bus_mv};
    board_telemetry_service #(.PHASE_TICKS(PHASE_TICKS),.DEADLINE_TICKS(DEADLINE_TICKS),
        .POLL_CYCLES(POLL_CYCLES),.STARTUP_CYCLES(STARTUP_CYCLES),.STALE_CYCLES(STALE_CYCLES))
        service(.clk(clk),.reset_n(reset_n),.enable(enable),.scl_in(scl_in),.sda_in(sda_in),
        .scl_low(scl_low),.sda_low(sda_low),.temperature_valid(temperature_valid),
        .power_voltage_valid(power_voltage_valid),.local_temperature_q4(local_temperature_q4),
        .remote_temperature_q4(remote_temperature_q4),.remote_diode_qualified(remote_diode_qualified),
        .observed_manufacturer(observed_manufacturer),.observed_device(observed_device),
        .temperature_config(temperature_config),.temperature_rate(temperature_rate),
        .power_config(power_config),.power_bus_raw(power_bus_raw),.power_calibration(power_calibration),
        .power_shunt_10uv(power_shunt_10uv),.power_bus_mv(power_bus_mv),
        .temperature_sequence(temperature_sequence),.power_sequence(power_sequence),
        .temperature_age(temperature_age),.power_age(power_age),.error_count(error_count),
        .last_error(last_error),.busy(busy),.batch_done(batch_done));
    board_telemetry_registers #(.MONITOR_HZ(MONITOR_HZ),.POLL_CYCLES(POLL_CYCLES),
        .STARTUP_CYCLES(STARTUP_CYCLES),.STALE_CYCLES(STALE_CYCLES))
        registers(.clk(clk),.reset_n(reset_n),.address(address),.read(read),.write(write),
        .writedata(writedata),.readdata(readdata),.readdatavalid(readdatavalid),.waitrequest(waitrequest),
        .temperature_valid(temperature_valid),.power_voltage_valid(power_voltage_valid),
        .remote_diode_qualified(remote_diode_qualified),.enable(enable),.busy(busy),
        .local_temperature_q4(local_temperature_q4),.remote_temperature_q4(remote_temperature_q4),
        .power_shunt_10uv(power_shunt_10uv),.observed_manufacturer(observed_manufacturer),
        .observed_device(observed_device),.temperature_config(temperature_config),.temperature_rate(temperature_rate),
        .power_config(power_config),.power_bus_raw(power_bus_raw),.power_calibration(power_calibration),
        .temperature_sequence(temperature_sequence),.power_sequence(power_sequence),
        .temperature_age(temperature_age),.power_age(power_age),.error_count(error_count),.last_error(last_error));
endmodule
`default_nettype wire
