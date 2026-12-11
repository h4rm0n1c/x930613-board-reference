`default_nettype none

// Experimental 0.7 control window (0.8 with optional QSFP diagnostics).
// Addresses are bytes, all reads are 32-bit.
// Every input is synchronous to clk. Physical PCIe routing is outside this block.
module platform_control #(
    parameter [31:0] IMAGE_ID = 32'd0,
    parameter [31:0] MAP_PROBE_TIMEOUT_CYCLES = 32'd125000,
    parameter ALLOCATION_SERVICE_PRESENT = 1'b0,
    parameter DDR_DMA_SERVICE_PRESENT = 1'b0,
    parameter [31:0] DDR_DMA_NATIVE_BEAT_BYTES = 32'd0,
    parameter QSFP_DIAGNOSTICS_PRESENT = 1'b0,
    parameter QSFP_NATIVE_PRESENT = 1'b0,
    parameter QSFP_PACKETS_PRESENT = 1'b0,
    parameter TEMPERATURE_PRESENT = 1'b0
) (
    input wire clk,
    input wire reset_n,
    input wire [11:0] address,
    input wire read,
    input wire write,
    input wire [31:0] writedata,
    input wire [3:0] byteenable,
    output reg [31:0] readdata,
    output reg readdatavalid,
    output wire waitrequest,
    input wire [8:0] capability_present,
    input wire [8:0] capability_valid,
    input wire [8:0] capability_ready,
    input wire [8:0] capability_degraded,
    input wire clocks_ready,
    input wire ddr_init_done,
    input wire ddr_cal_success,
    input wire ddr_cal_fail,
    input wire startup_test_done,
    input wire startup_test_fatal,
    input wire page_map_ready,
    input wire [20:0] usable_page_count,
    input wire [20:0] bad_page_count,
    input wire ddr_manager_fatal,
    input wire external_event_valid,
    output wire external_event_ready,
    input wire [63:0] external_event_record,
    input wire platform_fatal,
    input wire capability_warning,
    input wire thermal_inhibit,
    output wire control_plane_ready,
    output wire application_ready,
    output wire memory_access_enable,
    output wire degraded,
    output wire event_pending,
    output wire event_irq,
    output wire map_probe_valid,
    input wire map_probe_ready,
    output wire [19:0] map_probe_page,
    input wire map_probe_response_valid,
    input wire map_probe_bad,
    input wire ddr_window_busy,
    output reg [19:0] ddr_window_page,
    output wire ddr_window_valid,
    output wire allocation_request_valid,
    input wire allocation_request_ready,
    output wire [31:0] allocation_request_id,
    input wire allocation_result_valid,
    output wire allocation_result_ready,
    input wire [31:0] allocation_result_id,
    input wire [1:0] allocation_result_status,
    input wire [19:0] allocation_result_page,
    input wire allocation_result_page_valid,
    input wire ddr_dma_error_valid,
    input wire [3:0] ddr_dma_error_code,
    output wire ddr_dma_clear_error,
    output wire qsfp_reset_n,
    output wire [1:0] qsfp_start,
    input wire [1:0] qsfp_busy,
    input wire [1:0] qsfp_valid,
    input wire [1:0] qsfp_timed_out,
    input wire [319:0] qsfp_snapshot
);
    localparam [31:0] EVENT_TEST_MAGIC = 32'h54534554; // "TEST"
    localparam [31:0] EVENT_TEST_PAYLOAD = 32'h45565454; // "EVTT"
    localparam [31:0] ALLOCATION_SUBMIT_MAGIC = 32'h414c4c4f; // "ALLO"
    wire [2:0] startup_state;
    wire [3:0] failure_code;
    platform_supervisor supervisor (
        .clk(clk), .reset_n(reset_n), .clocks_ready(clocks_ready),
        .ddr_init_done(ddr_init_done), .ddr_cal_success(ddr_cal_success),
        .ddr_cal_fail(ddr_cal_fail), .startup_test_done(startup_test_done),
        .startup_test_fatal(startup_test_fatal), .page_map_ready(page_map_ready),
        .usable_page_count(usable_page_count), .bad_page_count(bad_page_count),
        .ddr_manager_fatal(ddr_manager_fatal), .platform_fatal(platform_fatal),
        .capability_warning(capability_warning), .thermal_inhibit(thermal_inhibit),
        .startup_state(startup_state), .failure_code(failure_code),
        .control_plane_ready(control_plane_ready), .application_ready(application_ready),
        .memory_access_enable(memory_access_enable), .degraded(degraded)
    );

    wire [31:0] health = {18'd0, (startup_state == 3'd5),
        thermal_inhibit, degraded, memory_access_enable,
        application_ready, control_plane_ready, failure_code, 1'b0, startup_state};
    reg [31:0] previous_health, timestamp;
    reg [19:0] selected_map_page;
    reg ddr_window_configured;
    reg ddr_window_config_error;
    reg [1:0] map_probe_state;
    reg map_probe_response_bad;
    reg map_probe_timed_out;
    reg [31:0] map_probe_elapsed;
    localparam [1:0] MAP_IDLE = 2'd0;
    localparam [1:0] MAP_REQUEST = 2'd1;
    localparam [1:0] MAP_WAIT = 2'd2;
    localparam [1:0] MAP_RESPONSE = 2'd3;
    localparam [31:0] MAP_PROBE_TIMEOUT_LIMIT =
        MAP_PROBE_TIMEOUT_CYCLES == 0 ? 32'd1 : MAP_PROBE_TIMEOUT_CYCLES;
    reg event_test_pending;
    reg [31:0] event_test_accepted;
    reg [31:0] allocation_id_register;
    reg [31:0] allocation_command_id;
    reg allocation_id_armed;
    reg allocation_request_pending;
    reg allocation_request_inflight;
    reg [31:0] allocation_rejected_commands;
    reg allocation_rejected_increment_pending;
    reg allocation_ack_candidate_pending;
    reg allocation_ack_candidate_valid;
    reg [31:0] allocation_ack_candidate_id;
    reg health_seen;
    wire health_changed = !health_seen || health != previous_health;
    wire write_accepted = write && !waitrequest;
    assign ddr_dma_clear_error = write_accepted && address == 12'h364 &&
        byteenable == 4'hf && writedata == 32'h434c4541; // "CLEA"
    wire event_test_write = write_accepted && byteenable == 4'hf &&
                            address == 12'h320 &&
                            writedata == EVENT_TEST_MAGIC;
    wire event_test_start = event_test_write && event_count == 0 &&
                            !event_test_pending;
    wire allocation_id_write = write_accepted && address == 12'h340;
    wire allocation_submit_write = write_accepted && address == 12'h344;
    wire allocation_ack_write = write_accepted && address == 12'h358;
    wire allocation_ack_candidate_match =
        allocation_ack_candidate_valid &&
        allocation_ack_candidate_id == allocation_result_id;
    wire allocation_ack_accepted = ALLOCATION_SERVICE_PRESENT &&
        allocation_ack_candidate_pending && allocation_ack_candidate_match;
    wire allocation_id_accepted = ALLOCATION_SERVICE_PRESENT &&
        byteenable == 4'hf && !allocation_request_pending &&
        !allocation_request_inflight && !allocation_result_valid;
    wire allocation_submit_accepted = ALLOCATION_SERVICE_PRESENT &&
        byteenable == 4'hf && writedata == ALLOCATION_SUBMIT_MAGIC &&
        allocation_id_armed && !allocation_request_pending &&
        !allocation_request_inflight && !allocation_result_valid;
    wire allocation_rejected_command = ALLOCATION_SERVICE_PRESENT &&
        ((allocation_id_write && !allocation_id_accepted) ||
         (allocation_submit_write && !allocation_submit_accepted) ||
         (allocation_ack_candidate_pending && !allocation_ack_accepted));
    wire event_pop = write_accepted && byteenable == 4'hf && address == 12'h314;
    // The pop is registered before the sequence compare and the 128-bit head
    // update, so the bus decode and the queue update get separate 250-MHz
    // cycles (Gen3 seed sweep 2026-11-13: cmd_address -> events.head_data).
    // While it is pending, every access waits one cycle, so no read or write
    // can observe the queue before the pop commits.
    reg event_pop_q;
    reg [31:0] event_pop_sequence_q;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            event_pop_q <= 1'b0;
            event_pop_sequence_q <= 32'd0;
        end else begin
            event_pop_q <= event_pop;
            if (event_pop) event_pop_sequence_q <= writedata;
        end
    end
    // Keep host pop acceptance out of the event-record write-enable path.
    // A full queue releases backpressure after the pop commits, so external
    // mailbox producers retain their record for the following cycle.
    wire event_slot_available = event_count < 8;
    wire external_event_emit = external_event_valid && event_slot_available;
    wire health_event_emit = !external_event_valid && health_changed &&
                             event_slot_available;
    wire event_test_emit = !external_event_valid && !health_changed &&
                           event_test_pending && event_slot_available;
    wire event_valid = external_event_emit || health_event_emit || event_test_emit;
    assign external_event_ready = event_slot_available;
    wire [7:0] severity = startup_state == 3'd5 ? 8'd2 : (degraded ? 8'd1 : 8'd0);
    wire [127:0] event_head;
    wire [3:0] event_count;
    wire [31:0] event_dropped, event_rejected, event_sequence;
    platform_events events (
        .clk(clk), .reset_n(reset_n), .event_valid(event_valid),
        .event_data(external_event_emit ? {timestamp, external_event_record} :
                    (health_event_emit ?
                    {timestamp, 8'd0, severity, 8'd0, 8'd1, health} :
                    {timestamp, 8'd0, 8'd0, 8'd0, 8'hfe, EVENT_TEST_PAYLOAD})),
        .event_ready(), .pop(event_pop_q),
        .pop_sequence(event_pop_sequence_q), .head_data(event_head), .count(event_count),
        .dropped(event_dropped), .rejected(event_rejected),
        .next_sequence(event_sequence), .pending(event_pending)
    );
    // The event queue remains the source of truth; the PCIe integration may
    // route this level to the HIP interrupt input. The host drains and
    // acknowledges records through the existing sequence-checked BAR ABI.
    assign event_irq = event_pending;
    assign allocation_request_valid = ALLOCATION_SERVICE_PRESENT &&
                                      allocation_request_pending;
    assign allocation_request_id = allocation_command_id;
    assign allocation_result_ready = allocation_ack_accepted;
    // Keep the aperture fail-closed if the platform later loses DDR readiness.
    assign ddr_window_valid = DDR_DMA_SERVICE_PRESENT &&
                              ddr_window_configured && memory_access_enable;
    assign map_probe_valid = (map_probe_state == MAP_REQUEST);
    assign map_probe_page = selected_map_page;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            previous_health <= 0; timestamp <= 0; health_seen <= 0;
            event_test_pending <= 0; event_test_accepted <= 0;
            allocation_id_register <= 32'd0;
            allocation_command_id <= 32'd0;
            allocation_id_armed <= 1'b0;
            allocation_request_pending <= 1'b0;
            allocation_request_inflight <= 1'b0;
            allocation_rejected_commands <= 32'd0;
            allocation_rejected_increment_pending <= 1'b0;
            allocation_ack_candidate_pending <= 1'b0;
            allocation_ack_candidate_valid <= 1'b0;
            allocation_ack_candidate_id <= 32'd0;
            selected_map_page <= 20'd0;
            ddr_window_page <= 20'd0;
            ddr_window_configured <= 1'b0;
            ddr_window_config_error <= 1'b0;
            map_probe_state <= MAP_IDLE;
            map_probe_response_bad <= 1'b0;
            map_probe_timed_out <= 1'b0;
            map_probe_elapsed <= 32'd0;
        end else begin
            timestamp <= timestamp + 32'd1;
            if (health_event_emit) begin
                previous_health <= health;
                health_seen <= 1;
            end
            if (event_test_start) begin
                event_test_pending <= 1;
                event_test_accepted <= event_test_accepted + 32'd1;
            end else if (event_test_emit) begin
                event_test_pending <= 0;
            end
            // Keep the wide result-ID comparison off the saturating counter
            // update path. One event per clock is retained, including
            // back-to-back rejected writes.
            allocation_rejected_increment_pending <= allocation_rejected_command;
            if (allocation_rejected_increment_pending &&
                allocation_rejected_commands != 32'hffff_ffff)
                allocation_rejected_commands <= allocation_rejected_commands + 1'b1;
            if (allocation_id_write) begin
                if (allocation_id_accepted) begin
                    allocation_id_register <= writedata;
                    allocation_id_armed <= 1'b1;
                end
            end
            if (allocation_submit_write) begin
                if (allocation_submit_accepted) begin
                    allocation_command_id <= allocation_id_register;
                    allocation_request_pending <= 1'b1;
                    allocation_request_inflight <= 1'b1;
                    allocation_id_armed <= 1'b0;
                end
            end
            if (allocation_request_pending && allocation_request_ready)
                allocation_request_pending <= 1'b0;
            if (allocation_ack_candidate_pending && allocation_ack_accepted)
                allocation_request_inflight <= 1'b0;
            if (allocation_ack_write) begin
                allocation_ack_candidate_pending <= 1'b1;
                allocation_ack_candidate_valid <= byteenable == 4'hf &&
                    allocation_result_valid;
                // Capture BAR write data first. Compare this local register
                // against the stable mailbox result during the drain cycle.
                allocation_ack_candidate_id <= writedata;
            end else if (allocation_ack_candidate_pending) begin
                allocation_ack_candidate_pending <= 1'b0;
                allocation_ack_candidate_valid <= 1'b0;
            end
            if (write_accepted && address == 12'h32c) begin
                if (byteenable[0]) selected_map_page[7:0] <= writedata[7:0];
                if (byteenable[1]) selected_map_page[15:8] <= writedata[15:8];
                // The 20-bit page selector occupies only the low nibble of
                // byte lane 2; lane 3 and the upper nibble are reserved.
                if (byteenable[2]) selected_map_page[19:16] <= writedata[19:16];
            end
            if (write_accepted && address == 12'h334) begin
                // The DMA aperture exposes one 4-KiB page at a time. A
                // selection is committed atomically only after DDR is
                // application-ready and the Avalon target has no request in
                // flight. The host driver must also wait for the DMA engine
                // itself to become idle between page transactions.
                if (DDR_DMA_SERVICE_PRESENT &&
                    byteenable == 4'hf && writedata[31:20] == 12'd0 &&
                    memory_access_enable && !ddr_window_busy) begin
                    ddr_window_page <= writedata[19:0];
                    ddr_window_configured <= 1'b1;
                    ddr_window_config_error <= 1'b0;
                end else begin
                    ddr_window_config_error <= 1'b1;
                end
            end

            if (map_probe_state == MAP_IDLE && read && address == 12'h330 &&
                page_map_ready) begin
                map_probe_timed_out <= 1'b0;
                map_probe_elapsed <= 32'd0;
            end else if (map_probe_state == MAP_REQUEST ||
                         map_probe_state == MAP_WAIT) begin
                if (map_probe_elapsed < MAP_PROBE_TIMEOUT_LIMIT)
                    map_probe_elapsed <= map_probe_elapsed + 32'd1;
            end else begin
                map_probe_elapsed <= 32'd0;
            end

            case (map_probe_state)
                MAP_IDLE: begin
                    if (read && address == 12'h330 && page_map_ready)
                        map_probe_state <= MAP_REQUEST;
                end
                MAP_REQUEST: begin
                    if (map_probe_ready)
                        map_probe_state <= MAP_WAIT;
                    else if (map_probe_elapsed >= MAP_PROBE_TIMEOUT_LIMIT - 32'd1) begin
                        map_probe_state <= MAP_RESPONSE;
                        map_probe_response_bad <= 1'b0;
                        map_probe_timed_out <= 1'b1;
                    end
                end
                MAP_WAIT: begin
                    if (map_probe_response_valid) begin
                        map_probe_state <= MAP_RESPONSE;
                        map_probe_response_bad <= map_probe_bad;
                    end else if (map_probe_elapsed >= MAP_PROBE_TIMEOUT_LIMIT - 32'd1) begin
                        map_probe_state <= MAP_RESPONSE;
                        map_probe_response_bad <= 1'b0;
                        map_probe_timed_out <= 1'b1;
                    end
                end
                MAP_RESPONSE: begin
                    if (read && address == 12'h330 && !waitrequest)
                        map_probe_state <= MAP_IDLE;
                end
                default: map_probe_state <= MAP_IDLE;
            endcase
        end
    end

    // Export the exact Qsys control reset, including HIP/core reset events.
    assign qsfp_reset_n = reset_n;

    // Raw diagnostic service only. PHY reset controls are deliberately absent.
    // All result inputs are coherent source-clock mailbox outputs.
    reg [31:0] qsfp_sequence [0:1];
    reg [31:0] qsfp_rejected [0:1];
    // Service present, PHY resets held, map unverified, consuming captures.
    localparam [3:0] QSFP_DIAGNOSTIC_PROPERTIES = 4'b1111;
    wire [1:0] qsfp_command;
    genvar q;
    generate for (q = 0; q < 2; q = q + 1) begin : qsfp_commands
        assign qsfp_command[q] = (QSFP_DIAGNOSTICS_PRESENT != 0) && write_accepted &&
            address == (12'h500 + 12'(q * 64));
        assign qsfp_start[q] = qsfp_command[q] && byteenable == 4'hf &&
            writedata == 32'h534e4150 && !qsfp_busy[q] && !qsfp_timed_out[q];
        always @(posedge clk or negedge reset_n) begin
            if (!reset_n) begin
                qsfp_sequence[q] <= 0;
                qsfp_rejected[q] <= 0;
            end else if (qsfp_command[q]) begin
                if (qsfp_start[q]) qsfp_sequence[q] <= qsfp_sequence[q] + 1'b1;
                else qsfp_rejected[q] <= qsfp_rejected[q] + 1'b1;
            end
        end
    end endgenerate
    wire qsfp_read = (QSFP_DIAGNOSTICS_PRESENT != 0) && address[11:7] == 5'b01010;
    wire qsfp_index = address[6];
    reg [31:0] qsfp_data, qsfp_data_stage;
    always @* begin
        qsfp_data = 0;
        case (address[5:2])
            4'h1: qsfp_data = {25'd0, qsfp_timed_out[qsfp_index],
                qsfp_valid[qsfp_index], qsfp_busy[qsfp_index], QSFP_DIAGNOSTIC_PROPERTIES};
            4'h2: qsfp_data = qsfp_sequence[qsfp_index];
            4'h3: qsfp_data = qsfp_rejected[qsfp_index];
            4'h4: qsfp_data = qsfp_snapshot[qsfp_index * 160 +: 32];
            4'h5: qsfp_data = qsfp_snapshot[qsfp_index * 160 + 32 +: 32];
            4'h6: qsfp_data = qsfp_snapshot[qsfp_index * 160 + 64 +: 32];
            4'h7: qsfp_data = qsfp_snapshot[qsfp_index * 160 + 96 +: 32];
            4'h8: qsfp_data = qsfp_snapshot[qsfp_index * 160 + 128 +: 32];
            4'h9: qsfp_data = 1; // Candidate map revision, not verified applicability.
            4'ha: qsfp_data = 125000000;
            default: qsfp_data = 0;
        endcase
    end

    wire [9:0] word_address = address[11:2];
    reg [31:0] fixed_data, capability_data, health_core_data;
    reg [31:0] health_window_data, health_allocation_data, event_data;
    reg [3:0] capability_flags;
    integer capability_slot;
    wire aligned_read = address[1:0] == 2'b00;
    wire fixed_read = word_address[9:4] == 6'd0;
    localparam DMA_PROFILE_PRESENT = (DDR_DMA_SERVICE_PRESENT != 0) &&
        (DDR_DMA_NATIVE_BEAT_BYTES == 8 || DDR_DMA_NATIVE_BEAT_BYTES == 16);
    wire capability_read = word_address[9:6] == 4'd1 &&
                           word_address[5:0] < 6'd36;
    wire health_read = word_address[9:5] == 5'd6 &&
                       word_address[4:0] <= 5'd24;
    wire event_read = word_address[9:2] == 8'h40;
    reg [31:0] fixed_data_stage, capability_data_stage;
    reg [31:0] health_core_data_stage, health_window_data_stage;
    reg [31:0] health_allocation_data_stage, event_data_stage;
    reg [6:0] read_select_stage;
    reg read_response_pending;

    always @* begin
        fixed_data = 32'd0;
        case (word_address[3:0])
            4'h0: fixed_data = 32'h50544143; // CATP
            4'h1: fixed_data = (QSFP_PACKETS_PRESENT != 0) ? 32'd11 : (TEMPERATURE_PRESENT != 0) ? 32'd10 : (QSFP_NATIVE_PRESENT != 0) ? 32'd9 :
                ((QSFP_DIAGNOSTICS_PRESENT != 0) ? 32'd8 : 32'd7);
            4'h2: fixed_data = 32'd64;
            4'h3: fixed_data = (TEMPERATURE_PRESENT != 0) ? 32'd16384 : (QSFP_NATIVE_PRESENT != 0) ? 32'd8192 : 32'd4096;
            4'h4: fixed_data = 32'h100;
            4'h5: fixed_data = 32'd9;
            4'h6: fixed_data = 32'd16;
            4'h7: fixed_data = 32'h300;
            4'h8: fixed_data = IMAGE_ID;
            4'h9: fixed_data = 32'h400;
            4'ha: fixed_data = 32'd16;
            // PCIe capability interface 0.2 owns this read-only header suffix.
            4'hb: fixed_data = DMA_PROFILE_PRESENT ? 32'h31414d44 : 32'd0; // DMA1
            4'hc: fixed_data = DMA_PROFILE_PRESENT ? DDR_DMA_NATIVE_BEAT_BYTES : 32'd0;
            4'hd: fixed_data = DMA_PROFILE_PRESENT ? (32'd127 * DDR_DMA_NATIVE_BEAT_BYTES) : 32'd0;
            4'he: fixed_data = DMA_PROFILE_PRESENT ?
                (DDR_DMA_NATIVE_BEAT_BYTES == 16 ? 32'h800 : 32'h400) : 32'd0;
            4'hf: fixed_data = DMA_PROFILE_PRESENT ? 32'h100000 : 32'd0;
            default: fixed_data = 32'd0;
        endcase

        capability_data = 32'd0;
        capability_slot = 0;
        capability_flags = 4'd0;
        if (capability_read) begin
            capability_slot = int'(word_address[5:2]);
            capability_flags[0] = capability_present[capability_slot];
            capability_flags[1] = capability_present[capability_slot] &&
                                  capability_valid[capability_slot];
            capability_flags[2] = capability_flags[1] &&
                                  capability_ready[capability_slot];
            capability_flags[3] = capability_flags[1] &&
                                  capability_degraded[capability_slot];
            if (((QSFP_DIAGNOSTICS_PRESENT != 0) || (QSFP_NATIVE_PRESENT != 0) || (QSFP_PACKETS_PRESENT != 0)) &&
                (capability_slot == 2 || capability_slot == 3))
                capability_flags = 4'b0001; // Implemented diagnostics; no measured link claim.
            if (capability_slot == 8)
                capability_flags = {event_dropped != 0, 3'b111};
            case (word_address[1:0])
                2'd0: capability_data = 32'(capability_slot + 1);
                2'd1: capability_data =
                    ((capability_slot == 0) && DMA_PROFILE_PRESENT) ? 32'd2 :
                    ((QSFP_PACKETS_PRESENT != 0) && (capability_slot == 2 || capability_slot == 3)) ? 32'd4 :
                    ((QSFP_NATIVE_PRESENT != 0) && (capability_slot == 2 || capability_slot == 3)) ? 32'd3 :
                    (capability_slot == 8 ||
                     ((QSFP_DIAGNOSTICS_PRESENT != 0) && (capability_slot == 2 || capability_slot == 3)) ||
                     (capability_slot == 1 && ALLOCATION_SERVICE_PRESENT)) ?
                    32'd2 : 32'd1;
                2'd2: capability_data = {28'd0, capability_flags};
                default: capability_data = ((TEMPERATURE_PRESENT != 0) && capability_slot == 4) ? 32'h00402000 :
                    (((QSFP_NATIVE_PRESENT != 0) || (QSFP_PACKETS_PRESENT != 0)) && (capability_slot == 2 || capability_slot == 3)) ?
                    (capability_slot == 2 ? 32'h05001000 : 32'h04001500) : capability_slot == 8 ?
                                           32'h00100400 :
                    ((QSFP_DIAGNOSTICS_PRESENT != 0) && capability_slot == 2 ? 32'h00400500 :
                    ((QSFP_DIAGNOSTICS_PRESENT != 0) && capability_slot == 3 ? 32'h00400540 : 32'd0));
            endcase
        end

        health_core_data = 32'd0;
        case (word_address[2:0])
            3'h0: health_core_data = health;
            3'h1: health_core_data = {11'd0, usable_page_count};
            3'h2: health_core_data = {11'd0, bad_page_count};
            3'h3: health_core_data = {28'd0, event_count};
            3'h4: health_core_data = event_dropped;
            3'h6: health_core_data = event_rejected;
            3'h7: health_core_data = event_sequence;
            default: health_core_data = 32'd0;
        endcase

        health_window_data = 32'd0;
        case (word_address[2:0])
            3'h1: health_window_data = event_test_accepted;
            3'h3: health_window_data = {12'd0, selected_map_page};
            3'h4: health_window_data = {30'd0, map_probe_timed_out,
                                         map_probe_response_bad};
            3'h5: health_window_data = {11'd0, ddr_window_valid,
                                         ddr_window_page};
            3'h6: health_window_data = {28'd0, (DDR_DMA_SERVICE_PRESENT != 0),
                                         ddr_window_busy,
                                         ddr_window_config_error,
                                         ddr_window_valid};
            default: health_window_data = 32'd0;
        endcase

        health_allocation_data = 32'd0;
        case (word_address[3:0])
            4'h0: health_allocation_data = allocation_id_register;
            4'h1: health_allocation_data = 32'd0;
            4'h2: health_allocation_data = {
                27'd0,
                (ALLOCATION_SERVICE_PRESENT && allocation_result_valid),
                (ALLOCATION_SERVICE_PRESENT && allocation_request_inflight),
                (ALLOCATION_SERVICE_PRESENT && allocation_request_pending),
                (ALLOCATION_SERVICE_PRESENT && allocation_result_page_valid),
                (ALLOCATION_SERVICE_PRESENT != 0)};
            4'h3: health_allocation_data = allocation_result_id;
            4'h4: health_allocation_data = {30'd0, allocation_result_status};
            4'h5: health_allocation_data = {12'd0, allocation_result_page};
            4'h6: health_allocation_data = 32'd0;
            4'h7: health_allocation_data = allocation_rejected_commands;
            4'h8: health_allocation_data = {27'd0, ddr_dma_error_valid,
                                             ddr_dma_error_code};
            default: health_allocation_data = 32'd0;
        endcase

        event_data = 32'd0;
        case (word_address[1:0])
            2'h0: event_data = event_head[127:96];
            2'h1: event_data = event_head[95:64];
            2'h2: event_data = event_head[63:32];
            2'h3: event_data = event_head[31:0];
            default: event_data = 32'd0;
        endcase
    end
    assign waitrequest =
        (read && address == 12'h330 && page_map_ready &&
         (map_probe_state != MAP_RESPONSE)) ||
        (read && address == 12'h35c &&
         (allocation_ack_candidate_pending || allocation_rejected_increment_pending)) ||
        (write && allocation_ack_candidate_pending) ||
        ((read || write) && event_pop_q);
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            readdata <= 32'd0;
            readdatavalid <= 1'b0;
            read_response_pending <= 1'b0;
            read_select_stage <= 7'd0;
            qsfp_data_stage <= 0;
            fixed_data_stage <= 32'd0;
            capability_data_stage <= 32'd0;
            health_core_data_stage <= 32'd0;
            health_window_data_stage <= 32'd0;
            health_allocation_data_stage <= 32'd0;
            event_data_stage <= 32'd0;
        end else begin
            readdatavalid <= read_response_pending;
            readdata <= read_response_pending ?
                (({32{read_select_stage[0]}} & fixed_data_stage) |
                 ({32{read_select_stage[1]}} & capability_data_stage) |
                 ({32{read_select_stage[2]}} & health_core_data_stage) |
                 ({32{read_select_stage[3]}} & health_window_data_stage) |
                 ({32{read_select_stage[4]}} & health_allocation_data_stage) |
                 ({32{read_select_stage[5]}} & event_data_stage) |
                 ({32{read_select_stage[6]}} & qsfp_data_stage)) : 32'd0;
            read_response_pending <= read && !waitrequest;
            if (read && !waitrequest) begin
                read_select_stage <= {
                    qsfp_read,
                    event_read,
                    health_read && word_address[4],
                    health_read && word_address[4:3] == 2'b01,
                    health_read && word_address[4:3] == 2'b00,
                    capability_read,
                    fixed_read} & {7{aligned_read}};
                fixed_data_stage <= fixed_data;
                capability_data_stage <= capability_data;
                health_core_data_stage <= health_core_data;
                health_window_data_stage <= health_window_data;
                health_allocation_data_stage <= health_allocation_data;
                event_data_stage <= event_data;
                qsfp_data_stage <= qsfp_data;
            end
        end
    end

endmodule
`default_nettype wire
