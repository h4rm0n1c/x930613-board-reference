`default_nettype none
// Coherent temperature publication into an independently running board domain.
// Both domains share reset; integration synchronizes its release at monitor_clk.
// ADC clock generation, held-bundle timing constraints and host registers remain
// integration responsibilities. This block does not choose thermal thresholds.
module temperature_service #(
    parameter integer SOURCE_TO_MONITOR_RATIO=125,
    parameter integer CLEAR_CYCLES=2,
    parameter integer CONVERSION_TIMEOUT_CYCLES=200_000,
    parameter integer REFRESH_INTERVAL_CYCLES=1_000_000,
    parameter integer SOURCE_STALE_CYCLES=2_000_000,
    parameter integer POLL_CYCLES=1_250_000,
    parameter integer CAPTURE_TIMEOUT_CYCLES=125_000,
    parameter integer STALE_CYCLES=250_000_000,
    parameter integer HEARTBEAT_BITS=8,
    parameter integer CLOCK_TIMEOUT_CYCLES=125_000
) (
    input wire reset_n, monitor_clk, sample_clk,
    input wire sensor_done,
    input wire [7:0] sensor_raw,
    output wire sensor_ce, sensor_clear,
    output wire sample_valid,
    output reg [7:0] sample_raw,
    output wire signed [8:0] temperature_c,
    output wire within_characterized_range,
    output reg [31:0] sample_sequence, sample_age_cycles,
    output reg conversion_busy, conversion_timed_out,
    output reg [31:0] conversion_timeout_count,
    output wire clock_live,
    output wire [31:0] clock_age_cycles,
    output wire capture_pending,
    output reg capture_timed_out,
    output reg recovery_pending
);
    localparam integer POLL_BITS=(POLL_CYCLES<2)?1:$clog2(POLL_CYCLES);
    reg [POLL_BITS-1:0] poll_timer;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
    reg source_reset_sync1,source_reset_sync2;
    wire source_valid,source_busy,source_timeout;
    wire [7:0] source_raw;
    wire [31:0] source_sequence,source_age,source_timeout_count;
    wire [127:0] source_bundle={16'b0,source_timeout_count,source_age,
        source_sequence,5'b0,source_busy,source_timeout,source_valid,source_raw};
    wire [127:0] captured;
    wire capture_ready,capture_done,capture_valid,capture_timeout;
    wire request=capture_ready && poll_timer==0;
    wire [31:0] captured_sequence=captured[47:16];
    // Conservatively include the entire bounded mailbox latency. Repeated
    // captures of one conversion must never make that conversion younger.
    wire [63:0] captured_age=64'(captured[79:48])*64'(SOURCE_TO_MONITOR_RATIO)
                            +64'(CAPTURE_TIMEOUT_CYCLES);
    reg accepted,seen_sequence,ever_clock_live;
    reg [31:0] last_sequence;
    assign sample_valid=accepted && clock_live && !recovery_pending &&
                        sample_age_cycles<32'(STALE_CYCLES);
    assign temperature_c=$signed({1'b0,sample_raw})-9'sd128;
    assign within_characterized_range=sample_valid && sample_raw>=88 && sample_raw<=228;
    initial if(SOURCE_TO_MONITOR_RATIO<1 || POLL_CYCLES<2 || STALE_CYCLES<2 ||
               CAPTURE_TIMEOUT_CYCLES>=STALE_CYCLES)
        $fatal(1,"invalid temperature publication parameters");
    always @(posedge sample_clk or negedge reset_n) begin
        if(!reset_n) begin source_reset_sync1<=0;source_reset_sync2<=0;end
        else begin source_reset_sync1<=1;source_reset_sync2<=source_reset_sync1;end
    end
    temperature_acquisition #(.CLEAR_CYCLES(CLEAR_CYCLES),
        .CONVERSION_TIMEOUT_CYCLES(CONVERSION_TIMEOUT_CYCLES),
        .REFRESH_INTERVAL_CYCLES(REFRESH_INTERVAL_CYCLES),
        .STALE_CYCLES(SOURCE_STALE_CYCLES)) acquisition (
        .clk(sample_clk),.reset_n(source_reset_sync2),.sensor_done(sensor_done),
        .sensor_raw(sensor_raw),.sensor_ce(sensor_ce),.sensor_clear(sensor_clear),
        .busy(source_busy),.sample_valid(source_valid),.sample_update(),
        .sample_raw(source_raw),.temperature_c(),.within_characterized_range(),
        .sample_sequence(source_sequence),.sample_age_cycles(source_age),
        .timed_out(source_timeout),.timeout_count(source_timeout_count));
    clock_domain_snapshot #(.WIDTH(128),.TIMEOUT_CYCLES(CAPTURE_TIMEOUT_CYCLES))
        publication (.reset_n(reset_n),.monitor_clk(monitor_clk),.request(request),
        .ready(capture_ready),.busy(capture_pending),.done(capture_done),
        .valid(capture_valid),.timed_out(capture_timeout),.rejected(),
        .snapshot(captured),.sample_clk(sample_clk),.sample(source_bundle));
    source_clock_monitor #(.HEARTBEAT_BITS(HEARTBEAT_BITS),
        .TIMEOUT_CYCLES(CLOCK_TIMEOUT_CYCLES)) activity (
        .reset_n(reset_n),.monitor_clk(monitor_clk),.sample_clk(sample_clk),
        .clock_live(clock_live),.age_cycles(clock_age_cycles),
        .window_edges(),.window_sequence());
    always @(posedge monitor_clk or negedge reset_n) begin
        if(!reset_n) begin
            poll_timer<=0;sample_raw<=0;sample_sequence<=0;
            sample_age_cycles<=32'hffffffff;conversion_busy<=0;
            conversion_timed_out<=0;conversion_timeout_count<=0;
            accepted<=0;seen_sequence<=0;last_sequence<=0;
            ever_clock_live<=0;capture_timed_out<=0;recovery_pending<=0;
        end else begin
            if(request) poll_timer<=POLL_BITS'(POLL_CYCLES-1);
            else if(poll_timer!=0) poll_timer<=poll_timer-1'b1;
            if(sample_age_cycles!=32'hffffffff) sample_age_cycles<=sample_age_cycles+1'b1;
            if(clock_live) ever_clock_live<=1;
            if(capture_done) begin
                capture_timed_out<=capture_timeout;
                if(!capture_valid) accepted<=0;
                else begin
                    conversion_busy<=captured[10];
                    conversion_timed_out<=captured[9];
                    conversion_timeout_count<=captured[111:80];
                    if(!captured[8] || captured[9]) accepted<=0;
                    if(clock_live && recovery_pending) begin
                        // Establish the post-clock-recovery sequence floor;
                        // only a later conversion can restore usable data.
                        last_sequence<=captured_sequence;seen_sequence<=1;
                        recovery_pending<=0;accepted<=0;
                    end else if(!seen_sequence || captured_sequence!=last_sequence) begin
                        last_sequence<=captured_sequence;seen_sequence<=1;
                        sample_raw<=captured[7:0];sample_sequence<=captured_sequence;
                        sample_age_cycles<=(|captured_age[63:32]) ? 32'hffffffff : captured_age[31:0];
                        accepted<=captured[8] && !captured[9] && clock_live;
                    end
                end
            end
            if(ever_clock_live && !clock_live) begin accepted<=0;recovery_pending<=1;end
        end
    end
endmodule
`default_nettype wire
