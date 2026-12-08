`timescale 1ns/1ps
module tb;
  reg [31:0] a, b; reg c; wire [31:0] s; wire co;
  adder_32bit add(.i_a(a), .i_b(b), .i_c(c), .o_s(s), .o_c(co));
  reg [31:0] din; wire [31:0] dout; wire [4:0] sh;
  shifter shf(.i_data(din), .o_data(dout), .o_shifted(sh));
  integer i, badadd, badsh;
  reg [32:0] rsum;
  initial begin
    badadd=0; badsh=0;
    for (i=0;i<20000;i=i+1) begin
      a=$random; b=$random; c=$random;
      #1; rsum = {1'b0,a} + {1'b0,b} + c;
      if ({co,s} !== rsum) begin badadd=badadd+1; if (badadd<4) $display("ADD a=%h b=%h c=%b got %h%h exp %h", a,b,c,co,s,rsum); end
    end
    $display("adder mismatches: %0d / 20000", badadd);
    // shifter: find what it computes first
    din = 32'h00000001; #1; $display("shifter(1) -> out=%h sh=%0d", dout, sh);
    din = 32'h00010000; #1; $display("shifter(0x10000) -> out=%h sh=%0d", dout, sh);
    din = 32'h00000100; #1; $display("shifter(0x100) -> out=%h sh=%0d", dout, sh);
    din = 32'h80000000; #1; $display("shifter(0x80000000) -> out=%h sh=%0d", dout, sh);
    din = 32'h00000007; #1; $display("shifter(7) -> out=%h sh=%0d", dout, sh);
    $finish;
  end
endmodule
