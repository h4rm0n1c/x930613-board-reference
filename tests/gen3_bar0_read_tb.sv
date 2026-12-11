`timescale 1ns/1ps
// HIP-facing application and generated BAR0 fabric exploratory harness.
module gen3_bar0_read_tb;
  reg clk=0; always #2 clk=~clk;
  reg refclk=0; always #5 refclk=~refclk;
  reg perst_n=0, boot_done=0, serdes_pll_locked=0, pld_clk_inuse=0, hip_reset_status=1;
  reg [4:0] ltssm=0;
  wire hip_npor_n, top_app_reset_n, avmm_rstn;
  wire [9:0] rstn={10{avmm_rstn}};
  pcie_reset_release_sync hip_release(.clk(refclk), .async_reset_n(perst_n && boot_done), .reset_n(hip_npor_n));
  pcie_reset_release_sync app_release(.clk(clk), .async_reset_n(hip_npor_n), .reset_n(top_app_reset_n));
  gen3_hip_reset hip_reset(.coreclkout(clk), .reset_status_int(hip_reset_status), .serdes_pll_locked(serdes_pll_locked), .pld_clk_inuse(pld_clk_inuse), .dlup_exit(1'b1), .l2_exit(1'b1), .ltssmstate(ltssm), .avmm_rstn(avmm_rstn));
  integer cycle=0;
  always @(posedge clk) cycle <= cycle+1;
  always @(posedge hip_npor_n) $display("RESET_RELEASE hip_npor cycle=%0d",cycle);
  always @(posedge top_app_reset_n) $display("RESET_RELEASE top_app cycle=%0d",cycle);
  always @(posedge avmm_rstn) $display("RESET_RELEASE avmm_rstn cycle=%0d",cycle);
  always @(negedge fabric.rst_controller_reset_out_reset) $display("RESET_RELEASE control cycle=%0d",cycle);
  reg [3:0] cfg_add=0; reg [31:0] cfg_ctl=0; reg [15:0] cfg_sts=0;
  integer cfg_div=0;
  always @(negedge clk) if (avmm_rstn) begin
    if (cfg_div==7) begin cfg_div=0; cfg_add=cfg_add+1; end else cfg_div=cfg_div+1;
    case(cfg_add)
      4'h0: cfg_ctl=32'h20200000;
      4'h3: cfg_ctl=32'h00000200;
      4'hf: cfg_ctl=32'h00000040;
      default: cfg_ctl=0;
    endcase
  end
  reg [255:0] rxdata=0; reg rxvalid=0, rxsop=0, rxeop=0;
  reg txready=1;
  reg [1:0] rxempty=0; reg [7:0] rxbar=1;
  wire rxready, txvalid, txsop, txeop; wire [255:0] txdata; wire [1:0] txempty;
  wire dma_read, dma_write;
  wire [31:0] addr, wd; wire [3:0] be; wire rd, wr;
  wire rvalid; wire [31:0] rdata; wire waitreq;
  reg [31:0] last_read_data; reg saw_response=0;
  reg parallel_active=0; reg [7:0] pending_tags=0; integer parallel_done=0;
  integer i; reg saw_read=0; reg [31:0] bar_base=32'hf7000000;
  altpcieav_256_app #(.DEVICE_FAMILY("Stratix V"), .DMA_WIDTH(256), .DMA_BE_WIDTH(32), .DMA_BRST_CNT_W(5),
    .RDDMA_AVL_ADDR_WIDTH(12), .WRDMA_AVL_ADDR_WIDTH(12), .BAR0_SIZE_MASK(12), .BAR0_TYPE(32),
    .BAR1_SIZE_MASK(0), .BAR2_SIZE_MASK(0), .BAR3_SIZE_MASK(0), .BAR4_SIZE_MASK(0), .BAR5_SIZE_MASK(0),
    .BAR1_TYPE(1), .BAR2_TYPE(1), .BAR3_TYPE(1), .BAR4_TYPE(1), .BAR5_TYPE(1), .WRDMA_VERSION_2(1),
    .dma_use_scfifo_ext(0), .enable_rxm_burst_hwtcl(0), .enable_cra_hwtcl(1)) dut (
    .Clk_i(clk), .Rstn_i(rstn), .HipRxStReady_o(rxready), .HipRxStData_i(rxdata), .HipRxStBe_i(32'hffffffff),
    .HipRxStEmpty_i(rxempty), .HipRxStErr_i(1'b0), .HipRxStSop_i(rxsop), .HipRxStEop_i(rxeop),
    .HipRxStValid_i(rxvalid), .HipRxStBarDec1_i(rxbar), .HipTxStReady_i(txready),
    .HipTxStData_o(txdata), .HipTxStSop_o(txsop), .HipTxStEop_o(txeop), .HipTxStEmpty_o(txempty), .HipTxStValid_o(txvalid),
    .AvWrDmaRead_o(dma_read), .AvRdDmaWrite_o(dma_write),
    .AvWrDmaWaitRequest_i(1'b0), .AvWrDmaReadDataValid_i(1'b0), .AvWrDmaReadData_i(256'b0), .AvRdDmaWaitRequest_i(1'b0),
    .AvRxmWrite_0_o(wr), .AvRxmAddress_0_o(addr), .AvRxmWriteData_0_o(wd), .AvRxmByteEnable_0_o(be),
    .AvRxmWaitRequest_0_i(waitreq), .AvRxmRead_0_o(rd), .AvRxmReadData_0_i(rdata), .AvRxmReadDataValid_0_i(rvalid),
    .AvRxmWaitRequest_1_i(1'b0), .AvRxmReadData_1_i(32'b0), .AvRxmReadDataValid_1_i(1'b0),
    .AvRxmWaitRequest_2_i(1'b0), .AvRxmReadData_2_i(32'b0), .AvRxmReadDataValid_2_i(1'b0),
    .AvRxmWaitRequest_3_i(1'b0), .AvRxmReadData_3_i(32'b0), .AvRxmReadDataValid_3_i(1'b0),
    .AvRxmWaitRequest_4_i(1'b0), .AvRxmReadData_4_i(32'b0), .AvRxmReadDataValid_4_i(1'b0),
    .AvRxmWaitRequest_5_i(1'b0), .AvRxmReadData_5_i(32'b0), .AvRxmReadDataValid_5_i(1'b0),
    .AvHPRxmWaitRequest_i(1'b0), .AvHPRxmReadData_i(256'b0), .AvHPRxmReadDataValid_i(1'b0),
    .AvTxsChipSelect_i(1'b0), .AvTxsWrite_i(1'b0), .AvTxsAddress_i('0), .AvTxsWriteData_i(32'b0), .AvTxsByteEnable_i(4'b0), .AvTxsRead_i(1'b0),
    .AvCraChipSelect_i(1'b0), .AvCraRead_i(1'b0), .AvCraWrite_i(1'b0), .AvCraWriteData_i(32'b0), .AvCraAddress_i(10'b0), .AvCraByteEnable_i(4'b0),
    .AvRdDmaRxData_i(160'b0), .AvRdDmaRxValid_i(1'b0), .AvWrDmaRxData_i(160'b0), .AvWrDmaRxValid_i(1'b0),
    .IntxReq_i(1'b0), .HipCfgAddr_i(cfg_add), .HipCfgCtl_i(cfg_ctl), .TLCfgSts_i(cfg_sts), .Ltssm_i(ltssm), .CurrentSpeed_i(2'd2), .LaneAct_i(4'd8),
    .ko_cpl_spc_header(8'hff), .ko_cpl_spc_data(12'hfff));
  always @(posedge clk) begin
    if(parallel_active && txvalid) begin
      if(txdata[79:72] < 8'h80 || txdata[79:72] > 8'h87 || !pending_tags[txdata[74:72]] ||
         txdata[47:45] !== 0 || txdata[31:24] !== 8'h4a || txdata[127:96] !== 32'h50544143)
        $fatal(1,"unexpected parallel completion %h pending=%h",txdata,pending_tags);
      pending_tags[txdata[74:72]] = 0; parallel_done = parallel_done+1;
    end
    if (rstn[0] && (dma_read === 1'b1 || dma_write === 1'b1))
      $fatal(1, "DMA master request despite idle descriptors");
    if(rd && !waitreq) saw_read <= 1;
    if(rvalid) begin last_read_data <= rdata; saw_response <= 1; end

  end
  gen3_fabric fabric(.clk(clk), .reset(~rstn[0]), .addr(addr), .wr(wr), .rd(rd), .wd(wd), .be(be), .waitreq(waitreq), .rvalid(rvalid), .rdata(rdata));
  task automatic read_word(input [31:0] offset, input [31:0] expected, input [7:0] tag, input integer upper);
    reg [255:0] hdr;
    begin
      saw_read=0;
      while (!rxready) @(negedge clk);
      hdr=0; hdr[31:0]=32'h00000001; hdr[63:32]={16'h1234,tag,8'h0f}; hdr[95:64]=bar_base + offset;
      rxdata=upper ? hdr << 128 : hdr;
      rxvalid=1; rxsop=1; rxeop=1; rxempty=2'b10;
      @(negedge clk); rxvalid=0; rxsop=0; rxeop=0;
      for(i=0;i<1000;i=i+1) begin
        @(negedge clk);
        if(txvalid) begin
          if (!txsop || !txeop || txdata[31:24] !== 8'h4a || txdata[9:0] !== 10'd1 || txdata[47:45] !== 3'b000 || txdata[95:80] !== 16'h1234 || txdata[79:72] !== tag || txdata[127:96] !== expected)
            $fatal(1,"bad completion offset=%h data=%h", offset, txdata);
          $display("BAR0_READ_PASS offset=%0d value=%h", offset, expected);
          disable read_word;
        end
      end
      $fatal(1,"timeout offset=%h upper=%d saw_read=%b rx_count=%d side_count=%d tx_count=%d",offset,upper,saw_read,dut.rx_fifo_count,dut.tx_side_fifo_count,dut.tx_fifo_count);
    end
  endtask
  task automatic raw_read(input integer off, input integer length, input [3:0] first_be, input [3:0] last_be, input [7:0] tag, input integer expect_abort);
    integer n, bitno, first, last, bytes, mismatch;
    reg [255:0] hdr;
    begin
      saw_read=0; saw_response=0;
      while (!rxready) @(negedge clk);
      hdr=0; hdr[31:0]=length; hdr[63:32]={16'h1234,tag,last_be,first_be}; hdr[95:64]=bar_base + (off & 32'hfffffffc);
      rxdata=hdr; rxvalid=1; rxsop=1; rxeop=1; rxempty=2'b10;
      @(negedge clk); rxvalid=0; rxsop=0; rxeop=0;
      for(n=0;n<2000;n=n+1) begin
        @(negedge clk);
        if(txvalid) begin
          if(txdata[95:80] !== 16'h1234 || txdata[79:72] !== tag || !txsop || !txeop)
            $fatal(1,"completion identity off=%h len=%0d tx=%h",off,length,txdata);
          if(expect_abort) begin
            if(txdata[47:45] !== 3'b100 || txdata[31:24] !== 8'h0a || saw_read)
              $fatal(1,"unexpected wide response off=%h len=%0d status=%b read=%b tx=%h",off,length,txdata[47:45],saw_read,txdata);
          end else begin
            first=0; while(first<4 && !first_be[first]) first=first+1;
            last=3; while(last>first && !first_be[last]) last=last-1;
            bytes=last-first+1;
            if(txdata[47:45] !== 0 || txdata[31:24] !== 8'h4a || txdata[9:0] !== 1 || txdata[43:32] !== bytes || txdata[70:64] !== ((off & 124) + first) || !saw_response)
              $fatal(1,"BAD_CPL off=%h len=%0d be=%h response=%b tx=%h",off,length,first_be,saw_response,txdata);
            mismatch=0;
            for(bitno=0;bitno<32;bitno=bitno+1)
              if ((last_read_data[bitno] === 1'b0 || last_read_data[bitno] === 1'b1) && txdata[96+bitno] !== last_read_data[bitno]) mismatch=1;
            if(mismatch) $fatal(1,"DATA_MISMATCH off=%h expected=%h tx=%h",off,last_read_data,txdata);
          end
          disable raw_read;
        end
      end
      $fatal(1,"TIMEOUT off=%h len=%0d read=%b response=%b wait=%b rxm_state=%b rx_fifo=%d side_fifo=%d tx_fifo=%d",off,length,saw_read,saw_response,waitreq,dut.rxm_master.rxm_state,dut.rx_fifo_count,dut.tx_side_fifo_count,dut.tx_fifo_count);
    end
  endtask
  task automatic parallel_reads;
    integer j, timeout_cycles;
    begin
      pending_tags=8'hff; parallel_done=0; parallel_active=1;
      for(j=0;j<8;j=j+1) begin
        while (!rxready) @(negedge clk);
        rxdata=0; rxdata[31:0]=1; rxdata[63:32]={16'h1234,(8'h80 | j[7:0]),8'h0f}; rxdata[95:64]=bar_base;
        rxvalid=1; rxsop=1; rxeop=1; rxempty=2;
        @(negedge clk);
      end
      rxvalid=0; rxsop=0; rxeop=0;
      for(timeout_cycles=0;timeout_cycles<2000 && parallel_done<8;timeout_cycles=timeout_cycles+1) @(negedge clk);
      parallel_active=0;
      if(parallel_done != 8 || pending_tags != 0) $fatal(1,"parallel timeout completions=%0d pending=%h",parallel_done,pending_tags);
      $display("PARALLEL_PASS requests=8 responses=%0d",parallel_done);
    end
  endtask
  initial begin #20000000; $fatal(1,"global reset or test timeout"); end
  initial begin
    repeat(4) @(negedge refclk); perst_n=1; boot_done=1;
    wait(hip_npor_n); repeat(8) @(negedge clk); pld_clk_inuse=1; serdes_pll_locked=1;
    repeat(40) @(negedge clk); hip_reset_status=0; ltssm=5'h0f;
    wait(avmm_rstn); wait(!fabric.rst_controller_reset_out_reset);
    repeat(1200) @(negedge clk);
    if(dut.cfg_bus_dev !== 13'h040 || dut.cfg_dev_csr !== 32'h00002020 || dut.pci_cmd_reg !== 32'h00000002)
      $fatal(1,"config decode busdev=%h devcsr=%h command=%h", dut.cfg_bus_dev, dut.cfg_dev_csr, dut.pci_cmd_reg);
    $display("CFG_PASS busdev=%h devcsr=%h command=%h",dut.cfg_bus_dev,dut.cfg_dev_csr,dut.pci_cmd_reg);
    if ($test$plusargs("parallel")) begin
      parallel_reads();
      read_word(0,32'h50544143,8'hfe,0);
    end else if ($test$plusargs("sweep")) begin
      for (integer pos=0;pos<4096;pos=pos+1)
        raw_read(pos,1,4'b0001 << (pos % 4),0,pos % 256,0);
      for (integer pos=0;pos<4096;pos=pos+4)
        raw_read(pos,1,4'hf,0,pos % 256,0);
      parallel_reads();
      read_word(0,32'h50544143,8'hfe,0);
      $display("SWEEP_PASS byte_offsets=4096 dword_offsets=1024");
    end else if ($test$plusargs("wide")) begin
      for (integer len=2;len<=8;len=len*2)
        for (integer pos=0;pos<32;pos=pos+4) begin
          for(integer f=0;f<4;f=f+1) for(integer l=0;l<4;l=l+1) begin
            reg [3:0] fb,lb;
            case(f) 0:fb=15;1:fb=14;2:fb=12;3:fb=8; endcase
            case(l) 0:lb=1;1:lb=3;2:lb=7;3:lb=15; endcase
            raw_read(pos,len,fb,lb,pos+len+f+l,1);
          end
          $display("WIDE_ABORT offset=%h len=%0d be_variants=16",pos,len);
        end
      read_word(0,32'h50544143,8'hfe,0);
      $display("WIDE_CHARACTERIZATION_PASS");
    end else if ($test$plusargs("upper")) read_word(0,32'h50544143,8'h5a,1);
    else begin
      read_word(0,32'h50544143,8'h5a,0);
      read_word(4,32'd7,8'h5b,0);
      read_word(8,32'd64,8'h5c,0);
      read_word(12,32'd4096,8'h5d,0);
      // Forced BAR hit illustrates the fabric's address truncation; it does not
      // model the HIP's responsibility to reject addresses outside BAR0.
      bar_base=32'h1357a000;
      read_word(0,32'h50544143,8'h60,0);
      bar_base=32'hf7001000;
      read_word(0,32'h50544143,8'h61,0);
      bar_base=32'hf7000000;
      txready=0;
      fork
        begin repeat(50) @(negedge clk); txready=1; end
        begin read_word(0,32'h50544143,8'h5e,0); end
      join
    end
    $display("GEN3_BAR0_PASS"); $finish;
  end
endmodule
