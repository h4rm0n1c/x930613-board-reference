`default_nettype none
// Reusable, bounded sensor register reads. Pointer bytes only: no data writes,
// EEPROM/clock addressing, retry or bus-clear. Caller owns request arbitration.
// Low-enable outputs require separately reviewed physical open-drain buffers.
module board_sensor_read #(
    parameter integer PHASE_TICKS=6250,
    parameter integer DEADLINE_TICKS=12500000,
    // Opt-in finite QSFP identification profile. Default sensor whitelist stays
    // unchanged. Both profiles transmit pointer bytes only, never data writes.
    parameter integer QSFP_IDENTITY_ONLY=0
)(
    input wire clk,reset_n,
    input wire request_valid,
    output wire request_ready,
    input wire [6:0] request_address,
    input wire [7:0] request_register,
    input wire request_word,
    output reg response_valid,
    input wire response_ready,
    output reg [15:0] response_data,
    output reg [3:0] response_error,
    output reg response_stop,
    input wire scl_in,sda_in,
    output reg scl_low=0,sda_low=0
);
    // Errors: 0 success;1 denied request;2 idle deadline;3 active deadline;
    // 4 arbitration/unexpected low;5 address/pointer NACK;6 STOP not released.
    localparam [4:0] IDLE=0,QUIET=1,START=2,LOW=3,RISE=4,HIGH=5,FALL=6,
        RESTART_LOW=7,RESTART_RISE=8,RESTART_HIGH=9,RESTART_HOLD=10,
        STOP_LOW=11,STOP_RISE=12,STOP_HIGH=13,STOP_RELEASE=14,STOP_WAIT=15;
    localparam [2:0] TX_WRITE=0,ACK_WRITE=1,TX_POINTER=2,ACK_POINTER=3,
        TX_READ=4,ACK_READ=5,RX_DATA=6,MASTER_ACK=7;
    reg [4:0] state;
    reg [2:0] stage;
    reg [1:0] scl_sync,sda_sync;
    reg [31:0] phase,elapsed;
    reg [2:0] bit_index;
    reg [7:0] tx_byte,rx_byte,pointer;
    reg [6:0] address_latched;
    reg word_latched,second_byte;
    wire scl=scl_sync[1],sda=sda_sync[1];
    wire tx_stage=stage==TX_WRITE || stage==TX_POINTER || stage==TX_READ;
    wire target_ack=stage==ACK_WRITE || stage==ACK_POINTER || stage==ACK_READ;
    wire final_byte=!word_latched || second_byte;
    wire phase_end=phase==32'(PHASE_TICKS-1);
    wire sensor_permitted=(request_address==7'h4c && request_word &&
        (request_register==0 || request_register==1)) ||
        (request_address==7'h4c && !request_word &&
        (request_register==8'hfe || request_register==8'hff ||
         request_register==8'h03 || request_register==8'h04 ||
         request_register==8'h00 || request_register==8'h15 ||
         request_register==8'h01 || request_register==8'h10)) ||
        (request_address==7'h41 && request_word &&
        (request_register==0 || request_register==1 ||
         request_register==2 || request_register==5));
    wire identity_permitted=request_address==7'h50 && !request_word &&
        (request_register<=2 || request_register==127 ||
         (request_register>=128 && request_register<=223));
    wire permitted=QSFP_IDENTITY_ONLY==1 ? identity_permitted : sensor_permitted;
    assign request_ready=state==IDLE && !response_valid;
    initial if(PHASE_TICKS<4 || DEADLINE_TICKS<=PHASE_TICKS*128 ||
               (QSFP_IDENTITY_ONLY!=0 && QSFP_IDENTITY_ONLY!=1))
        $fatal(1,"invalid board sensor timing parameters");
    always @(posedge clk) begin
        if(!reset_n) begin scl_sync<=0;sda_sync<=0;end
        else begin scl_sync<={scl_sync[0],scl_in};sda_sync<={sda_sync[0],sda_in};end
    end
    task automatic finish(input [3:0] error_code);
        begin
            response_error<=error_code;response_valid<=1;
            scl_low<=0;sda_low<=0;state<=IDLE;
            // Partial bytes are never published on failure.
            if(error_code!=0) response_data<=0;
        end
    endtask
    always @(posedge clk) begin
        if(!reset_n) begin
            state<=IDLE;stage<=TX_WRITE;scl_low<=0;sda_low<=0;
            response_valid<=0;response_data<=0;response_error<=0;response_stop<=0;
            phase<=0;elapsed<=0;bit_index<=7;tx_byte<=0;rx_byte<=0;
            pointer<=0;address_latched<=0;word_latched<=0;second_byte<=0;
        end else begin
            if(response_valid && response_ready) response_valid<=0;
            if(state==IDLE) begin
                scl_low<=0;sda_low<=0;
                if(request_valid && request_ready) begin
                    response_data<=0;response_error<=0;response_stop<=0;
                    phase<=0;elapsed<=0;second_byte<=0;rx_byte<=0;
                    pointer<=request_register;address_latched<=request_address;
                    word_latched<=request_word;stage<=TX_WRITE;bit_index<=7;
                    tx_byte<={request_address,1'b0};
                    if(!permitted) finish(1);else state<=QUIET;
                end
            end else if(elapsed==32'(DEADLINE_TICKS-1)) begin
                finish(state==QUIET ? 4'd2 : 4'd3);
            end else begin
                elapsed<=elapsed+1'b1;
                case(state)
                    // Require a complete quiet phase before START. A busy bus
                    // is observed without driving, until the total deadline.
                    QUIET: if(!scl || !sda) phase<=0;
                        else if(phase_end) begin phase<=0;sda_low<=1;state<=START;end
                        else phase<=phase+1'b1;
                    START: if(phase_end) begin phase<=0;scl_low<=1;state<=LOW;end
                        else phase<=phase+1'b1;
                    LOW: begin
                        sda_low<=tx_stage ? !tx_byte[bit_index] :
                            stage==MASTER_ACK && !final_byte;
                        if(phase_end) begin phase<=0;state<=RISE;end
                        else phase<=phase+1'b1;
                    end
                    RISE: begin
                        scl_low<=0;
                        if(scl) begin phase<=0;state<=HIGH;end
                    end
                    HIGH: begin
                        // A second master may shorten the shared high phase.
                        // Sample once while high; follow an early falling edge
                        // rather than clocking a second rising edge for this bit.
                        if(!scl) begin phase<=0;state<=FALL;end
                        // Losing arbitration never generates STOP onto the
                        // winning master. Also check released final NACK.
                        else if((tx_stage && tx_byte[bit_index] && !sda) ||
                           (stage==MASTER_ACK && final_byte && !sda)) finish(4);
                        else begin
                            if(phase==0) begin
                                if(stage==RX_DATA) rx_byte<={rx_byte[6:0],sda};
                                if(target_ack && sda) response_error<=5;
                            end
                            if(phase_end) begin phase<=0;state<=FALL;end
                            else phase<=phase+1'b1;
                        end
                    end
                    FALL: begin
                        scl_low<=1;phase<=0;state<=LOW;
                        if(target_ack && response_error!=0) state<=STOP_LOW;
                        else case(stage)
                            TX_WRITE,TX_POINTER,TX_READ: begin
                                if(bit_index==0) stage<=stage+1'b1;
                                else bit_index<=bit_index-1'b1;
                            end
                            ACK_WRITE: begin stage<=TX_POINTER;tx_byte<=pointer;bit_index<=7;end
                            ACK_POINTER: begin sda_low<=0;state<=RESTART_LOW;end
                            ACK_READ: begin stage<=RX_DATA;bit_index<=7;rx_byte<=0;end
                            RX_DATA: if(bit_index==0) begin
                                stage<=MASTER_ACK;
                                response_data<=word_latched && !second_byte ?
                                    {rx_byte,8'b0} : {response_data[15:8],rx_byte};
                            end else bit_index<=bit_index-1'b1;
                            MASTER_ACK: if(final_byte) state<=STOP_LOW;
                                else begin second_byte<=1;stage<=RX_DATA;bit_index<=7;rx_byte<=0;end
                            default: finish(4);
                        endcase
                    end
                    RESTART_LOW: begin
                        sda_low<=0;
                        if(phase_end) begin phase<=0;state<=RESTART_RISE;end
                        else phase<=phase+1'b1;
                    end
                    RESTART_RISE: begin
                        scl_low<=0;
                        if(scl) begin phase<=0;state<=RESTART_HIGH;end
                    end
                    RESTART_HIGH: if(!sda) finish(4);
                        else if(phase_end) begin phase<=0;sda_low<=1;state<=RESTART_HOLD;end
                        else phase<=phase+1'b1;
                    RESTART_HOLD: if(phase_end) begin
                        phase<=0;scl_low<=1;stage<=TX_READ;
                        tx_byte<={address_latched,1'b1};bit_index<=7;state<=LOW;
                    end else phase<=phase+1'b1;
                    STOP_LOW: begin
                        // FALL has already lowered SCL. Never assert SDA for
                        // STOP while the preceding ACK clock is still high.
                        sda_low<=1;
                        if(phase_end) begin phase<=0;state<=STOP_RISE;end
                        else phase<=phase+1'b1;
                    end
                    STOP_RISE: begin
                        scl_low<=0;
                        if(scl) begin phase<=0;state<=STOP_HIGH;end
                    end
                    STOP_HIGH: if(phase_end) begin phase<=0;sda_low<=0;state<=STOP_RELEASE;end
                        else phase<=phase+1'b1;
                    STOP_RELEASE: begin phase<=0;state<=STOP_WAIT;end
                    STOP_WAIT: if(phase_end) begin
                        response_stop<=scl && sda;
                        finish((!scl || !sda) ? 4'd6 : response_error);
                    end else phase<=phase+1'b1;
                    default: finish(4);
                endcase
            end
        end
    end
endmodule
`default_nettype wire
