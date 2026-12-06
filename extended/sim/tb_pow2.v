`timescale 1ns/1ps
module tb;
  reg clk=0, rst=0, start=0; reg signed [31:0] n, d;
  wire ready; wire signed [31:0] q, r;
  divider_dshift dut(.i_clk(clk),.i_rst(rst),.i_dividend(n),.i_divisor(d),.i_start(start),.o_ready(ready),.o_quotient(q),.o_remainder(r));
  always #1 clk=~clk;
  integer tmo, k, j, nbad;
  reg signed [31:0] dv [0:5];
  task div(input signed [31:0] a, input signed [31:0] b);
    begin
      @(posedge clk); n=a; d=b; start=1; tmo=0;
      @(posedge clk); while (!ready && tmo<2000) begin @(posedge clk); tmo=tmo+1; end
      if (q !== a/b || r !== a%b) begin nbad=nbad+1; $display("BAD  n=-2^%0d (%0d) / d=%0d : got q=%0d r=%0d  exp q=%0d r=%0d", k,a,b,q,r,a/b,a%b); end
      @(posedge clk); start=0; @(posedge clk); @(posedge clk);
    end
  endtask
  initial begin
    nbad=0; dv[0]=32'sd1073741824; dv[1]=32'sd33554432; dv[2]=32'sd5000000; dv[3]=32'sd12582913; dv[4]=32'sd4194304; dv[5]=32'sd2147483647;
    #5 rst=1; @(posedge clk);
    for (j=0;j<6;j=j+1) for (k=0;k<32;k=k+1) begin
      div(-(32'sd1 <<< k) , dv[j]);       // note k=31 gives INT_MIN
      div(-(32'sd1 <<< k) , -dv[j]);
    end
    $display("total bad = %0d of %0d", nbad, 6*32*2);
    $finish;
  end
endmodule
