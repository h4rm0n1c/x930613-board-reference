`timescale 1ns/1ps
module dma_host_pipeline_tb;
parameter integer DATA_WIDTH=128;
localparam integer BYTES=DATA_WIDTH/8;
reg clk=0; always #5 clk=~clk;
reg reset=1;
reg [20:0] s_address=0;
reg s_read=0,s_write=0;
reg [7:0] s_burstcount=1;
reg [DATA_WIDTH-1:0] s_writedata=0;
reg [BYTES-1:0] s_byteenable={BYTES{1'b1}};
wire s_waitrequest,s_readdatavalid;
wire [DATA_WIDTH-1:0] s_readdata;
wire [20:0] m_address;
wire m_read,m_write;
wire [7:0] m_burstcount;
wire [DATA_WIDTH-1:0] m_writedata;
wire [BYTES-1:0] m_byteenable;
reg m_waitrequest=0,m_readdatavalid=0;
reg [DATA_WIDTH-1:0] m_readdata=0;
wire busy,fault;
dma_host_pipeline #(.DATA_WIDTH(DATA_WIDTH)) dut(.*);
integer expected_write=0,actual_write=0,accepted_write=0;
integer expected_read=0,actual_read=0,accepted_read=0;
integer source_beat=0,remaining=0,cycle=0;
reg exercise=0,stall_writes=0,respond_reads=0;
reg [DATA_WIDTH-1:0] held_data;
reg [20:0] held_address;
reg [7:0] held_burst;
reg held_read,held_write,was_stalled=0;
reg [BYTES-1:0] held_be;
function automatic [DATA_WIDTH-1:0] pattern(input integer n);
 for(integer i=0;i<BYTES;i=i+1)pattern[i*8+:8]=8'((n*31+i*7)^32'h69);
endfunction
always @(posedge clk) begin
 if(reset) begin
  was_stalled<=0;
 end else if(exercise) begin
  if(was_stalled && {m_address,m_read,m_write,m_burstcount,m_byteenable,m_writedata} !==
      {held_address,held_read,held_write,held_burst,held_be,held_data})
   $fatal(1,"command changed under downstream backpressure");
  was_stalled <= (m_read||m_write)&&m_waitrequest;
  held_address<=m_address;held_read<=m_read;held_write<=m_write;
  held_burst<=m_burstcount;held_be<=m_byteenable;held_data<=m_writedata;
  if(s_write&&!s_waitrequest)accepted_write=accepted_write+1;
  if(m_write&&!m_waitrequest) begin
   if(actual_write>=expected_write || m_writedata!==pattern(actual_write) || m_byteenable!={BYTES{1'b1}})
    $fatal(1,"lost/duplicated/corrupt write beat %0d",actual_write);
   actual_write=actual_write+1;
  end
  if(s_read&&!s_waitrequest)accepted_read=accepted_read+32'(s_burstcount);
  if(m_read&&!m_waitrequest) begin
   if(remaining!=0)$fatal(1,"unexpected overlapping request in fixture");
   remaining=32'(m_burstcount);
  end
  if(s_readdatavalid) begin
   if(actual_read>=expected_read || s_readdata!==pattern(actual_read))$fatal(1,"read response lost/duplicated/corrupt");
   actual_read=actual_read+1;
  end
  if((accepted_write!=actual_write || accepted_read!=actual_read) && !busy)
   $fatal(1,"queued command/response falsely reported idle");
  if(fault)$fatal(1,"accounting fault on legal traffic");
 end
end
always @(negedge clk) begin
 if(exercise&&!reset)begin
  cycle=cycle+1;
  m_waitrequest=stall_writes || (cycle%11<4);
  m_readdatavalid=0;
  if(respond_reads && remaining>0 && cycle%5!=0)begin
   m_readdatavalid=1;m_readdata=pattern(source_beat);source_beat=source_beat+1;remaining=remaining-1;
  end
 end
end
task fresh;
 begin
  exercise=0;reset=1;s_read=0;s_write=0;m_readdatavalid=0;m_waitrequest=0;
  repeat(4)@(negedge clk);reset=0;repeat(4)@(negedge clk);
  expected_write=0;actual_write=0;accepted_write=0;
  expected_read=0;actual_read=0;accepted_read=0;source_beat=0;remaining=0;cycle=0;
  if(busy||fault)$fatal(1,"reset did not clear queues");
 end
endtask
task drain;
 integer n;
 begin
  n=0;
  while(busy && n<4000)begin @(negedge clk);n=n+1;end
  if(busy||fault)$fatal(1,"pipeline did not drain");
  repeat(8)@(negedge clk);
 end
endtask
integer lengths[0:2];integer k,n,wrap_burst,wait_cycles,debt_requests;
initial begin
 lengths[0]=1;lengths[1]=4;lengths[2]=127;
 // A reset asserted between clocks must immediately inhibit admission. Hold
 // a legal request across release: it may enter only after the first release
 // edge, then must be delivered exactly once, with no stale queue replay.
 fresh();exercise=1;expected_write=1;stall_writes=1;respond_reads=0;
 @(negedge clk);#1;reset=1;s_write=1;s_burstcount=1;s_writedata=pattern(0);
 #1;if(!s_waitrequest||m_read||m_write)$fatal(1,"asynchronous reset admitted work");
 @(negedge clk);#1;reset=0;
 #1;if(!s_waitrequest)$fatal(1,"reset release admitted before local clock");
 @(posedge clk);if(!s_waitrequest)$fatal(1,"first release edge accepted early");
 @(negedge clk);#1;if(s_waitrequest)$fatal(1,"local admission did not release");
 @(posedge clk);
 @(negedge clk);#1;s_write=0;stall_writes=0;
 drain();if(actual_write!=1||accepted_write!=1)$fatal(1,"reset release duplicated/lost held request");
 for(k=0;k<3;k=k+1)begin
  fresh();expected_write=lengths[k];exercise=1;stall_writes=0;respond_reads=0;
  for(n=0;n<lengths[k];n=n+1)begin
   @(negedge clk);#1;s_write=1;s_burstcount=(n==0)?8'(lengths[k]):8'd0;s_writedata=pattern(n);
   @(posedge clk);while(s_waitrequest)@(posedge clk);
  end
  @(negedge clk);#1;s_write=0;
  drain();
  if(actual_write!=lengths[k]||accepted_write!=lengths[k])$fatal(1,"write totals");
  fresh();expected_read=lengths[k];exercise=1;respond_reads=1;
  @(negedge clk);#1;s_read=1;s_burstcount=8'(lengths[k]);
  @(posedge clk);while(s_waitrequest)@(posedge clk);
  @(negedge clk);#1;s_read=0;
  drain();
  if(actual_read!=lengths[k]||accepted_read!=lengths[k])$fatal(1,"read totals");
 end
 // Idle payload changes may preload only a free slot, never overwrite an
 // occupied command or falsely enqueue work. Exercise this with one entry
 // stalled while its other slot is free and continuously captures new data.
 fresh();exercise=1;expected_write=1;stall_writes=1;respond_reads=0;
 @(negedge clk);#1;s_write=1;s_burstcount=1;s_writedata=pattern(0);
 @(posedge clk);while(s_waitrequest)@(posedge clk);
 @(negedge clk);#1;s_write=0;
 for(n=0;n<12;n=n+1)begin
  @(negedge clk);#1;s_address=21'(n*16);s_writedata=pattern(n+700);
  s_byteenable=BYTES'(n);s_burstcount=8'(n);
 end
 if(accepted_write!=1||actual_write!=0||!busy)$fatal(1,"idle capture changed queue ownership");
 s_byteenable={BYTES{1'b1}};stall_writes=0;drain();
 if(actual_write!=1)$fatal(1,"idle capture damaged occupied command");
 // Accepted writes can remain downstream after the master itself is done.
 fresh();exercise=1;expected_write=2;stall_writes=1;
 @(negedge clk);#1;s_write=1;s_burstcount=2;s_writedata=pattern(0);
 @(posedge clk);while(s_waitrequest)@(posedge clk);
 @(negedge clk);#1;s_writedata=pattern(1);
 @(posedge clk);while(s_waitrequest)@(posedge clk);
 @(negedge clk);#1;s_write=0;
 repeat(8)@(negedge clk);
 if(!busy||actual_write!=0||accepted_write!=2)$fatal(1,"accepted is not delivered");
 stall_writes=0;drain();if(actual_write!=2)$fatal(1,"delayed write drain");
 // Reset is cancellation and must not re-emit a buffered command later.
 fresh();exercise=1;expected_write=1;stall_writes=1;
 @(negedge clk);#1;s_write=1;s_burstcount=1;s_writedata=pattern(0);
 @(posedge clk);while(s_waitrequest)@(posedge clk);
 @(negedge clk);#1;s_write=0;repeat(3)@(negedge clk);if(!busy)$fatal(1,"missing pending state");
 fresh();exercise=1;stall_writes=0;repeat(12)@(negedge clk);
 if(m_read||m_write||s_readdatavalid||busy)$fatal(1,"reset replayed work");
 // More than65536 real accepted/delivered beats in each direction, without
 // resetting the observer. Counter rollover must preserve busy and payloads.
 fresh();exercise=1;stall_writes=0;respond_reads=0;
 for(wrap_burst=0;wrap_burst<520;wrap_burst=wrap_burst+1)begin
  expected_write=expected_write+127;
  for(n=0;n<127;n=n+1)begin
   @(negedge clk);#1;s_write=1;s_burstcount=(n==0)?8'd127:8'd0;
   s_writedata=pattern(wrap_burst*127+n);
   @(posedge clk);while(s_waitrequest)@(posedge clk);
  end
  @(negedge clk);#1;s_write=0;
 end
 drain();
 if(actual_write!=66040||accepted_write!=66040)$fatal(1,"write rollover lost work");
 fresh();exercise=1;stall_writes=0;respond_reads=1;
 for(wrap_burst=0;wrap_burst<520;wrap_burst=wrap_burst+1)begin
  expected_read=expected_read+127;
  @(negedge clk);#1;s_read=1;s_burstcount=127;
  @(posedge clk);while(s_waitrequest)@(posedge clk);
  @(negedge clk);#1;s_read=0;
  wait_cycles=0;
  while(actual_read!=expected_read&&wait_cycles<1000)begin
   @(negedge clk);wait_cycles=wait_cycles+1;
  end
  if(actual_read!=expected_read)$fatal(1,"read rollover burst failed to complete");
 end
 drain();
 if(actual_read!=66040||accepted_read!=66040)$fatal(1,"read rollover lost work");
 // Deliberately violate the catalog's eight-pending-read contract. The debt
 // guard must inhibit further work before modulo accounting can look empty.
 fresh();s_read=1;s_burstcount=128;debt_requests=0;
 for(n=0;n<600;n=n+1)begin
  @(posedge clk);
  if(!s_waitrequest)debt_requests=debt_requests+1;
  if(debt_requests>0&&!busy)$fatal(1,"excess debt falsely looked idle");
  @(negedge clk);
 end
 s_read=0;repeat(8)@(negedge clk);
 if(!fault||!busy||debt_requests*128>=65536)
  $fatal(1,"excess debt did not fail closed before wrap");
 // Backpressure cannot depend combinationally on the live command. Invalid
 // handshakes are consumed as protocol faults, not published memory work.
 for(k=0;k<5;k=k+1)begin
  fresh();s_read=(k<2||k==4);s_write=(k>=2);
  s_burstcount=(k==1||k==3)?8'd129:((k==4)?8'd1:8'd0);
  #1;if(s_waitrequest)$fatal(1,"live malformed command fed back into readiness");
  @(posedge clk);#1;
  if(!fault||!busy||!s_waitrequest||m_read||m_write||s_readdatavalid)
   $fatal(1,"malformed handshake published work or lost quarantine");
  @(negedge clk);s_read=0;s_write=0;
  repeat(4)@(negedge clk);
  if(!fault||!busy||m_read||m_write)$fatal(1,"bad command not retained");
  s_read=1;s_burstcount=1;repeat(4)@(negedge clk);
  if(!s_waitrequest||m_read)$fatal(1,"fault did not inhibit new work");
 end
 // A malformed request must not erase or duplicate an already owned command.
 fresh();m_waitrequest=1;s_write=1;s_burstcount=1;s_writedata=pattern(0);
 @(posedge clk);if(s_waitrequest)$fatal(1,"valid setup command stalled");
 @(negedge clk);s_write=0;s_read=1;s_burstcount=0;
 #1;if(s_waitrequest)$fatal(1,"malformed request bypassed registered readiness");
 @(posedge clk);#1;
 if(!fault||!m_write||m_writedata!==pattern(0))$fatal(1,"fault damaged owned command");
 @(negedge clk);s_read=0;m_waitrequest=0;
 @(posedge clk);if(!m_write||m_writedata!==pattern(0))$fatal(1,"owned command failed to drain");
 @(negedge clk);repeat(4)@(negedge clk);
 if(m_read||m_write||!fault||!busy)$fatal(1,"fault replayed command or cleared quarantine");
 fresh();m_readdatavalid=1;m_readdata=0;
 @(negedge clk);m_readdatavalid=0;repeat(5)@(negedge clk);
 if(!fault||!busy)$fatal(1,"unsolicited response was mistaken for idle");
 $display("DMA_HOST_PIPELINE_PASS width=%0d bursts1_4_127 backpressure queued_busy reset_cancel registered_backpressure malformed_quarantine_owned_drain sticky_response_fault wrap66040_both_directions debt_guard_before_wrap",DATA_WIDTH);
 $finish;
end
initial begin #3000000;$fatal(1,"timeout");end
endmodule
