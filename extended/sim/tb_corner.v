`timescale 1ns/1ps
module tb;
  reg clk=0, rst=0, start=0; reg signed [31:0] n, d;
  wire ready; wire signed [31:0] q, r;
  divider_dshift dut(.i_clk(clk),.i_rst(rst),.i_dividend(n),.i_divisor(d),.i_start(start),.o_ready(ready),.o_quotient(q),.o_remainder(r));
  always #1 clk=~clk;
  integer tmo, bad;
  task div(input signed [31:0] a, input signed [31:0] b);
    begin
      @(posedge clk); n=a; d=b; start=1; tmo=0;
      @(posedge clk); while (!ready && tmo<2000) begin @(posedge clk); tmo=tmo+1; end
      if (q !== a/b || r !== a%b) begin bad=bad+1; $display("BAD  %0d / %0d : got q=%0d r=%0d  exp q=%0d r=%0d", a,b,q,r,a/b,a%b); end
      else $display("ok   %0d / %0d : q=%0d r=%0d", a,b,q,r);
      @(posedge clk); start=0; @(posedge clk); @(posedge clk);
    end
  endtask
  initial begin
    bad=0; #5 rst=1; @(posedge clk);
    div(-32'sd1073741824,  32'sd1073741824);   // -d / d
    div( 32'sd1073741824, -32'sd1073741824);   //  d /-d
    div(-32'sd1073741824, -32'sd1073741824);   // -d /-d
    div( 32'sd1073741824,  32'sd1073741824);   //  d / d
    div(-32'sd5000000,  32'sd5000000);         // -d / d  (d ~ 2^22.3)
    div( 32'sd5000000, -32'sd5000000);
    div(-32'sd10000000, 32'sd5000000);         // -2d / d
    div(-32'sd15000000, 32'sd5000000);         // -3d / d
    div( 32'sd15000000,-32'sd5000000);
    div(-32'sd2000000000, 32'sd1000000000);
    div(-32'sd2000000001, 32'sd1000000000);    // not exact
    div(-32'sd1999999999, 32'sd1000000000);
    div(-32'sd1000000001, 32'sd1000000000);    // just past -d
    div(-32'sd999999999,  32'sd1000000000);    // just short of -d
    div(-32'sd1000000000, 32'sd1000000000);
    div(-32'sd1000000000, 32'sd999999999);
    div(-32'sd1000000000, 32'sd1000000001);
    $display("bad=%0d", bad);
    $finish;
  end
endmodule
