`timescale 1ns/1ps
module tb;
  reg CLK=0, EN=0, WE=0; reg [2:0] SELECT=0; reg [13:0] ADDR=0; reg [7:0] DI=0;
  wire [7:0] DO_BUF, REG_EN_DBG;
  memory_bank dut(CLK,EN,WE,SELECT,ADDR,DI,DO_BUF,REG_EN_DBG);
  initial begin
    #1 ADDR=40; DI=8'h10; #1;
    $display("ADDR=%0d DI=%h", ADDR, DI);
    $display("demux.d = %h", dut.demux.d);
    $display("DEC4 out = %b (s=%b en=%b)", {dut.demux.d[4],dut.demux.d[12],dut.demux.d[20],dut.demux.d[28],dut.demux.d[36],dut.demux.d[44],dut.demux.d[52],dut.demux.d[60]}, dut.demux.DEC4.s, dut.demux.DEC4.en);
    $display("DEC0 out = %b (s=%b en=%b)", {dut.demux.d[0],dut.demux.d[8],dut.demux.d[16],dut.demux.d[24],dut.demux.d[32],dut.demux.d[40],dut.demux.d[48],dut.demux.d[56]}, dut.demux.DEC0.s, dut.demux.DEC0.en);
    $display("DI0..DI7 = %h %h %h %h %h %h %h %h", dut.DI0,dut.DI1,dut.DI2,dut.DI3,dut.DI4,dut.DI5,dut.DI6,dut.DI7);
    #20 DI=8'hF0; #1 $display("DI=F0: DI0=%h DI1=%h", dut.DI0, dut.DI1);
    $finish;
  end
endmodule
