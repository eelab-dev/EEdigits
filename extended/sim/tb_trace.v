`timescale 1ns/1ps
module tb;
  reg clk=0, rst=0, start=0; reg [31:0] n, d;
  wire ready; wire [31:0] q, r;
  divider_dshift dut(.i_clk(clk),.i_rst(rst),.i_dividend(n),.i_divisor(d),.i_start(start),.o_ready(ready),.o_quotient(q),.o_remainder(r));
  always #5 clk=~clk;
  integer cyc;
  always @(posedge clk) if (rst && cyc < 60) begin
    $display("c%0d st=%0d sr=%0d sdata=%h shifted=%0d ct=%0d DR=%h PR=%h", cyc, dut.state, dut.state_reg, dut.sdata, dut.shifted, dut.ct, dut.DR, dut.PR);
  end
  always @(posedge clk) cyc <= cyc + 1;
  initial begin
    cyc = 0; n = 100; d = 7;
    #12 rst=1; #2 start=1;
    wait(ready); #1 $display("DONE q=%0d r=%0d", $signed(q), $signed(r));
    $finish;
  end
endmodule
