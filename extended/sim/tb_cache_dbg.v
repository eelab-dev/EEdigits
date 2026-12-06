`timescale 1ns/1ps
module tb;
  reg CLK=0, EN=0, WE=0; reg [2:0] SELECT=0; reg [13:0] ADDR=0; reg [7:0] DI=0;
  wire [7:0] DO_BUF, REG_EN_DBG;
  memory_bank dut(CLK,EN,WE,SELECT,ADDR,DI,DO_BUF,REG_EN_DBG);
  always #5 CLK=~CLK;
  task cyc(input en, input we, input [2:0] sel, input [13:0] a, input [7:0] d);
    begin @(negedge CLK); EN<=en; WE<=we; SELECT<=sel; ADDR<=a; DI<=d; end
  endtask
  always @(negedge CLK) #1 $display("t=%0t EN=%b WE=%b ADDR=%0d DI=%h | REG_EN=%h bank0: RAM[5]=%h REG_ADDR=%h DO0=%h | DI0=%h", $time, EN, WE, ADDR, DI, REG_EN_DBG, dut.bank0.RAM[5], dut.bank0.REG_ADDR, dut.bank0.DO, dut.DI0);
  initial begin
    cyc(1,1,0,40,8'h10);
    cyc(1,1,0,41,8'h11);
    cyc(0,0,0,0,0);
    cyc(1,0,0,40,0);
    cyc(0,0,0,0,0);
    @(negedge CLK); @(negedge CLK);
    $finish;
  end
endmodule
