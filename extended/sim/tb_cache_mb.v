`timescale 1ns/1ps
// Self-checking test of memory_bank. Inputs change at the falling edge (held through the
// next rising edge, where control samples, and the next falling edge, where the RAMs sample).
module tb;
  reg CLK=0, EN=0, WE=0; reg [2:0] SELECT=0; reg [13:0] ADDR=0; reg [7:0] DI=0;
  wire [7:0] DO_BUF, REG_EN_DBG;
  memory_bank dut(CLK,EN,WE,SELECT,ADDR,DI,DO_BUF,REG_EN_DBG);
  always #5 CLK=~CLK;
  integer i, errs=0, checks=0;
  reg [7:0] model [0:16383];
  task cyc(input en, input we, input [2:0] sel, input [13:0] a, input [7:0] d);
    begin @(negedge CLK); EN<=en; WE<=we; SELECT<=sel; ADDR<=a; DI<=d; end
  endtask
  initial begin
    for (i=0;i<16384;i=i+1) model[i]=0;
    // warm-up: always @(*) in three_to_eight_decoder does not run at time 0, so toggle DI/ADDR once
    #1 DI=8'hFF; ADDR=14'h3fff; #1 DI=8'h00; ADDR=0; #1;
    // write phase: 8 bytes in row 5 (addresses 5*8+k) and 2 bytes elsewhere
    for (i=0;i<8;i=i+1) begin cyc(1,1,0,5*8+i, 8'h10+i); model[5*8+i]=8'h10+i; end
    cyc(1,1,0,14'h1ff8, 8'hAA); model[14'h1ff8]=8'hAA;       // row 1023 bank 0
    cyc(1,1,0,14'h3fff, 8'h5C); model[14'h3fff]=8'h5C;       // last row, bank 7
    // burst-read row 5: select each bank in turn while WE=0, check one cycle later
    for (i=0;i<8;i=i+1) begin
      cyc(1,0,i[2:0],5*8,0);                 // read cycle: RAMs latch the row at the NEXT falling edge
      cyc(0,0,i[2:0],0,0);                   // idle cycle, SELECT held, WE=0 so the buffer drives
      @(posedge CLK); #1;
      checks=checks+1;
      if (DO_BUF !== model[5*8+i]) begin errs=errs+1; $display("MISMATCH row5 sel=%0d got %h exp %h REG_EN=%h", i, DO_BUF, model[5*8+i], REG_EN_DBG); end
    end
    // read the two other cells
    cyc(1,0,0,14'h1ff8,0); cyc(0,0,0,0,0); @(posedge CLK); #1; checks=checks+1; if (DO_BUF!==8'hAA) begin errs=errs+1; $display("MISMATCH 1ff8 got %h", DO_BUF); end
    cyc(1,0,7,14'h3fff,0); cyc(0,0,7,0,0); @(posedge CLK); #1; checks=checks+1; if (DO_BUF!==8'h5C) begin errs=errs+1; $display("MISMATCH 3fff got %h", DO_BUF); end
    // untouched cell reads zero
    cyc(1,0,3,14'h0123,0); cyc(0,0,3,0,0); @(posedge CLK); #1; checks=checks+1; if (DO_BUF!==model[(14'h0123 & 14'h3ff8)+3]) begin errs=errs+1; $display("MISMATCH untouched row got %h", DO_BUF); end
    // WE=1 tri-states the output
    cyc(1,1,0,14'h0007,8'h77); @(posedge CLK); #1; $display("WE=1: DO_BUF=%b (expect z)", DO_BUF);
    $display("checks=%0d errors=%0d", checks, errs);
    $finish;
  end
endmodule
