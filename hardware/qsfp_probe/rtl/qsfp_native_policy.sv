`default_nettype none
// Board-clock-domain controls for separately generated vendor reset IP.
// A stopped/absent host can never leave a diagnostic transmitter armed forever.
// Unknown board routes are disallowed by default; a target must explicitly set
// ROUTED_TX_MASK from its reviewed pin evidence before accepting an arm request.
// TX lease renewal is deliberate, not implicit in status reads or RX startup.
// Receiver/PLL service survives host reset; only TX permission is revoked.
module qsfp_native_policy #(
    parameter [7:0] ROUTED_TX_MASK=8'h00,
    parameter integer TX_LEASE_CYCLES=125000000
) (
    input wire clk,reset_n,host_present,
    input wire start_rx,stop,arm_tx,
    input wire [7:0] requested_tx_mask,
    input wire [7:0] pll_locked_async,tx_cal_busy_async,
    input wire reconfig_busy_async,
    output reg rx_enabled,
    output reg [7:0] armed_tx_mask,
    output wire pll_reset,rx_reset,
    output wire [7:0] tx_reset,
    output wire [7:0] eligible_tx_mask,
    output reg accepted,rejected,lease_expired,
    output reg [7:0] fault_mask,
    output reg [31:0] fault_count,reject_count
);
    localparam integer LEASE_WIDTH=(TX_LEASE_CYCLES<2)?1:$clog2(TX_LEASE_CYCLES+1);
    initial if(TX_LEASE_CYCLES<2) $fatal(1,"invalid TX lease");
    wire host_reset_n=reset_n && host_present;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg host_sync1,host_sync2;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg [7:0] pll_sync1,pll_sync2,cal_sync1,cal_sync2;
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    reg reconfig_sync1,reconfig_sync2;
    reg [LEASE_WIDTH-1:0] lease_remaining;
    wire [7:0] failed_lanes=armed_tx_mask & ~eligible_tx_mask;
    assign eligible_tx_mask=ROUTED_TX_MASK & pll_sync2 & ~cal_sync2 & {8{!reconfig_sync2}};
    assign pll_reset=!reset_n || !rx_enabled;
    assign rx_reset=pll_reset;
    assign tx_reset=~(armed_tx_mask & eligible_tx_mask &
                     {8{reset_n && host_present && host_sync2 && rx_enabled}});
    always @(posedge clk or negedge host_reset_n) begin
        if(!host_reset_n) begin host_sync1<=0;host_sync2<=0;end
        else begin host_sync1<=1;host_sync2<=host_sync1;end
    end
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            pll_sync1<=0;pll_sync2<=0;cal_sync1<=8'hff;cal_sync2<=8'hff;
            reconfig_sync1<=1;reconfig_sync2<=1;
        end else begin
            pll_sync1<=pll_locked_async;pll_sync2<=pll_sync1;
            cal_sync1<=tx_cal_busy_async;cal_sync2<=cal_sync1;
            reconfig_sync1<=reconfig_busy_async;reconfig_sync2<=reconfig_sync1;
        end
    end
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            rx_enabled<=0;armed_tx_mask<=0;lease_remaining<=0;
            accepted<=0;rejected<=0;lease_expired<=0;fault_mask<=0;
            fault_count<=0;reject_count<=0;
        end else begin
            accepted<=0;rejected<=0;
            if(failed_lanes!=0) begin
                fault_mask<=fault_mask|failed_lanes;
                if(fault_count!=32'hffffffff) fault_count<=fault_count+1'b1;
            end
            if(stop) begin
                rx_enabled<=0;armed_tx_mask<=0;lease_remaining<=0;
                accepted<=1;
            end else begin
                if(!host_sync2) begin armed_tx_mask<=0;lease_remaining<=0;end
                else if(armed_tx_mask!=0) begin
                    if(lease_remaining<=1) begin
                        armed_tx_mask<=0;lease_remaining<=0;lease_expired<=1;
                    end else begin
                        lease_remaining<=lease_remaining-1'b1;
                        armed_tx_mask<=armed_tx_mask & ~failed_lanes;
                    end
                end
                if(start_rx || arm_tx) begin
                    if(!host_sync2 || (start_rx && arm_tx) ||
                       (arm_tx && (!rx_enabled || (requested_tx_mask & ~eligible_tx_mask)!=0))) begin
                        rejected<=1;
                        if(reject_count!=32'hffffffff) reject_count<=reject_count+1'b1;
                    end else begin
                        accepted<=1;
                        if(start_rx) rx_enabled<=1;
                        else begin
                            armed_tx_mask<=requested_tx_mask;
                            lease_remaining<=LEASE_WIDTH'(TX_LEASE_CYCLES);
                            lease_expired<=0;
                        end
                    end
                end
            end
        end
    end
endmodule
`default_nettype wire
