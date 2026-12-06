`timescale 1ns/1ps
module tb;
  reg clk=0, rst=0, start=0; reg signed [31:0] n, d;
  wire ready; wire signed [31:0] q, r;
  divider_dshift dut(.i_clk(clk),.i_rst(rst),.i_dividend(n),.i_divisor(d),.i_start(start),.o_ready(ready),.o_quotient(q),.o_remainder(r));
  always #5 clk=~clk;
  task div(input signed [31:0] a, input signed [31:0] b);
    integer t;
    begin
      n=a; d=b; start=1; t=0;
      while (!ready && t<400) begin @(posedge clk); t=t+1; end
      $display("%0d / %0d -> q=%0d r=%0d  (cycles=%0d)  expect q=%0d r=%0d %s", a,b,q,r,t,a/b,a%b,
               (q==a/b && r==a%b)?"OK":"MISMATCH");
      @(posedge clk); start=0; repeat(4) @(posedge clk);
    end
  endtask
  initial begin
    #12 rst=1; repeat(2) @(posedge clk);
    div(-1073741824, 1073741824);
    div(100, 7); div(-100, 7); div(100, -7); div(-100,-7);
    div(7,100); div(1073741824,1073741824); div(-1073741824,-1073741824);
    div(12,4); div(-12,4); div(2147483647,1); div(-2147483647,-1);
    $finish;
  end
endmodule
