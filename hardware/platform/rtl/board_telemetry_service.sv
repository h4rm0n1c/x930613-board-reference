`default_nettype none
// Board-clock telemetry publication over the bounded sensor-only reader.
// enable is a caller-owned bus lease, not a hardware host-ownership detector.
// A withdrawn lease drains at most the current transaction and invalidates data.
module board_telemetry_service #(
    parameter integer PHASE_TICKS=6250,
    parameter integer DEADLINE_TICKS=12500000,
    parameter integer POLL_CYCLES=125000000,
    parameter integer STARTUP_CYCLES=125000000,
    parameter integer STALE_CYCLES=250000000
)(
    input wire clk,reset_n,enable,
    input wire scl_in,sda_in,
    output wire scl_low,sda_low,
    output reg temperature_valid,power_voltage_valid,
    output reg signed [15:0] local_temperature_q4,remote_temperature_q4,
    output wire remote_diode_qualified,
    output reg [7:0] observed_manufacturer,observed_device,
    output reg [7:0] temperature_config,temperature_rate,
    output reg [15:0] power_config,power_bus_raw,power_calibration,
    output reg signed [15:0] power_shunt_10uv,
    output wire [15:0] power_bus_mv,
    output reg [31:0] temperature_sequence,power_sequence,
    output reg [31:0] temperature_age,power_age,error_count,
    output reg [3:0] last_error,
    output wire busy,
    output reg batch_done
);
    localparam [1:0] IDLE=0,ISSUE=1,WAIT=2;
    reg [1:0] state;
    reg [3:0] slot;
    reg [31:0] poll,startup;
    reg [15:0] local_pair;
    reg [7:0] temp_bytes[0:3];
    reg [15:0] power_words[0:3];
    wire req_ready,resp_valid,resp_stop;
    wire [15:0] data;
    wire [3:0] error_code;
    reg [7:0] pointer;
    wire power_slot=slot>=8;
    assign busy=state!=IDLE;
    assign remote_diode_qualified=1'b0; // Route and open-diode status unqualified.
    assign power_bus_mv={3'b0,power_bus_raw[15:3]}<<2;
    initial if(POLL_CYCLES<1 || STALE_CYCLES<=POLL_CYCLES || STARTUP_CYCLES<4)
        $fatal(1,"invalid board telemetry publication periods");
    always @* begin
        case(slot)
            0:pointer=8'hfe;1:pointer=8'hff;2:pointer=3;3:pointer=4;
            4:pointer=0;5:pointer=8'h15;6:pointer=1;7:pointer=8'h10;
            8:pointer=0;9:pointer=1;10:pointer=2;11:pointer=5;
            default:pointer=0;
        endcase
    end
    board_sensor_read #(.PHASE_TICKS(PHASE_TICKS),.DEADLINE_TICKS(DEADLINE_TICKS)) reader(
        .clk(clk),.reset_n(reset_n),.request_valid(enable && state==ISSUE),
        .request_ready(req_ready),.request_address(power_slot ? 7'h41 : 7'h4c),
        .request_register(pointer),.request_word(power_slot || slot==4 || slot==6),.response_valid(resp_valid),
        .response_ready(1'b1),.response_data(data),.response_error(error_code),
        .response_stop(resp_stop),.scl_in(scl_in),.sda_in(sda_in),
        .scl_low(scl_low),.sda_low(sda_low));
    function automatic signed [15:0] convert_q4(input [7:0] hi,lo,input extended);
        reg signed [15:0] value;
        begin
            value=extended ? $signed({4'b0,hi,lo[7:4]}) :
                $signed({{4{hi[7]}},hi,lo[7:4]});
            convert_q4=extended ? value-16'sd1024 : value;
        end
    endfunction
    task automatic fault(input [3:0] code);
        begin
            last_error<=code;
            if(error_count!=32'hffffffff) error_count<=error_count+1'b1;
            if(power_slot) begin power_voltage_valid<=0;state<=IDLE;poll<=0;batch_done<=1;end
            else begin temperature_valid<=0;slot<=8;state<=ISSUE;end
        end
    endtask
    always @(posedge clk) begin
        if(!reset_n) begin
            state<=IDLE;slot<=0;poll<=32'(POLL_CYCLES-1);startup<=0;local_pair<=0;
            temperature_valid<=0;power_voltage_valid<=0;
            local_temperature_q4<=0;remote_temperature_q4<=0;
            temperature_config<=0;temperature_rate<=0;
            observed_manufacturer<=0;observed_device<=0;
            power_config<=0;power_bus_raw<=0;power_calibration<=0;power_shunt_10uv<=0;
            temperature_sequence<=0;power_sequence<=0;
            temperature_age<=32'hffffffff;power_age<=32'hffffffff;
            error_count<=0;last_error<=0;
            batch_done<=0;
            for(integer i=0;i<4;i=i+1) temp_bytes[i]<=0;
            for(integer i=0;i<4;i=i+1) power_words[i]<=0;
        end else begin
            batch_done<=0;
            if(startup!=32'(STARTUP_CYCLES-1)) startup<=startup+1'b1;
            if(temperature_age!=32'hffffffff) temperature_age<=temperature_age+1'b1;
            if(power_age!=32'hffffffff) power_age<=power_age+1'b1;
            if(temperature_age>=32'(STALE_CYCLES-1)) temperature_valid<=0;
            if(power_age>=32'(STALE_CYCLES-1)) power_voltage_valid<=0;
            if(!enable) begin temperature_valid<=0;power_voltage_valid<=0;end
            case(state)
                IDLE: if(enable && startup==32'(STARTUP_CYCLES-1)) begin
                    if(poll==32'(POLL_CYCLES-1)) begin slot<=0;state<=ISSUE;poll<=0;end
                    else poll<=poll+1'b1;
                end
                ISSUE: if(!enable) begin state<=IDLE;poll<=32'(POLL_CYCLES-1);end
                    else if(req_ready) state<=WAIT;
                WAIT: if(resp_valid) begin
                    if(error_code==0 && resp_stop) begin
                        if(slot==0) observed_manufacturer<=data[7:0];
                        if(slot==1) observed_device<=data[7:0];
                    end
                    if(!enable) begin
                        state<=IDLE;poll<=32'(POLL_CYCLES-1);
                        if(error_code!=0 || !resp_stop) begin
                            last_error<=error_code!=0 ? error_code : 4'd6;
                            if(error_count!=32'hffffffff) error_count<=error_count+1'b1;
                        end
                    end
                    else if(error_code!=0 || !resp_stop) fault(error_code!=0 ? error_code : 4'd6);
                    else if(slot==0 && data[7:0]!=8'h55) fault(8);
                    else if(slot==1 && data[7:0]!=8'h12) fault(8);
                    else begin
                        if(power_slot) power_words[slot[1:0]]<=data;
                        else if(slot==4) local_pair<=data;
                        else if(slot<4) temp_bytes[slot[1:0]]<=data[7:0];
                        if(slot==6) begin
                            // Each pair arrives in one sensor-supported word
                            // transaction. Publication is atomic across pairs;
                            // age measures read completion, not ADC conversion.
                            local_temperature_q4<=convert_q4(local_pair[15:8],local_pair[7:0],temp_bytes[2][2]);
                            remote_temperature_q4<=convert_q4(data[15:8],data[7:0],temp_bytes[2][2]);
                            temperature_config<=temp_bytes[2];temperature_rate<=temp_bytes[3];
                            // TI rate codes07..0F select8Hz. Slower settings
                            // remain visible but need a separate freshness policy.
                            temperature_valid<=!temp_bytes[2][6] && temp_bytes[3]>=7 && temp_bytes[3]<=15;
                            temperature_sequence<=temperature_sequence+1'b1;temperature_age<=0;
                        end
                        if(slot==11) begin
                            power_config<=power_words[0];power_shunt_10uv<=$signed(power_words[1]);
                            power_bus_raw<=power_words[2];power_calibration<=data;
                            // Only the measured default both-channel continuous
                            // mode with conversion-ready yields qualified voltage.
                            power_voltage_valid<=power_words[0][2:0]==7 && power_words[2][1];
                            power_sequence<=power_sequence+1'b1;power_age<=0;
                            state<=IDLE;poll<=0;
                            batch_done<=1;
                        end else begin
                            slot<=slot==4 ? 4'd6 : slot==6 ? 4'd8 : slot+1'b1;
                            state<=ISSUE;
                        end
                    end
                end
                default: begin state<=IDLE;temperature_valid<=0;power_voltage_valid<=0;end
            endcase
        end
    end
endmodule
`default_nettype wire
