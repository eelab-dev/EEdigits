`timescale 1ns/1ps
// Latency (cycles from the first cycle start is high to o_ready) for operand classes usable in a k=20 progress check.
module tb;
  reg clk=0, rst=0, start=0; reg signed [31:0] n, d;
  wire ready; wire signed [31:0] q, r;
  divider_dshift dut(.i_clk(clk),.i_rst(rst),.i_dividend(n),.i_divisor(d),.i_start(start),.o_ready(ready),.o_quotient(q),.o_remainder(r));
  always #1 clk=~clk;
  integer seed=3, t, cyc, cls, mx, mn; reg [31:0] x, y;
  initial begin
    #5 rst=1; @(posedge clk);
    for (cls=0; cls<3; cls=cls+1) begin
      mx=0; mn=9999;
      for (t=0;t<4000;t=t+1) begin
        x=$random(seed); y=$random(seed);
        case (cls)
          0: begin y = y | 32'h4000_0000; y[31]=0; end              // |d| in [2^30, 2^31), positive
          1: begin y = y | 32'h4000_0000; y[31]=0; if ($random(seed)&1) y=-y; end   // |d| >= 2^30, either sign
          2: begin y = y | 32'h4000_0000; y[31]=0; if ($random(seed)&1) y=-y; x = x & 32'h3fff_ffff; if ($random(seed)&1) x=-x; end // + |n| < 2^30
        endcase
        if ((y & (y-1))==0) y = y ^ 32'h0000_0003;                 // not a power of two
        @(posedge clk); n=x; d=y; start=1; cyc=0;
        @(posedge clk); while(!ready && cyc<500) begin @(posedge clk); cyc=cyc+1; end
        if (cyc>mx) mx=cyc; if (cyc<mn) mn=cyc;
        @(posedge clk); start=0; @(posedge clk); @(posedge clk);
      end
      $display("class %0d: latency min=%0d max=%0d (cycles after the first start cycle)", cls, mn, mx);
    end
    $finish;
  end
endmodule
