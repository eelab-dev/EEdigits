`timescale 1ns/1ps
// Differential simulation: baseline divider (module divider_dshift) vs a mutant renamed to divider_mut.
// Random requests under the harness protocol; all outputs compared every cycle.
module tb;
  reg clk=0, rst=0, start=0; reg [31:0] n=0, d=1;
  wire r0, r1; wire [31:0] q0, q1, m0, m1;
  divider_dshift g(.i_clk(clk),.i_rst(rst),.i_dividend(n),.i_divisor(d),.i_start(start),.o_ready(r0),.o_quotient(q0),.o_remainder(m0));
  divider_mut    u(.i_clk(clk),.i_rst(rst),.i_dividend(n),.i_divisor(d),.i_start(start),.o_ready(r1),.o_quotient(q1),.o_remainder(m1));
  always #1 clk=~clk;
  integer seed=9, t, cyc, diffs=0, ndiv=0;
  always @(negedge clk) if (rst && (r0!==r1 || q0!==q1 || m0!==m1)) begin diffs=diffs+1; if (diffs<3) $display("DIFF t=%0t r %b/%b q %h/%h rem %h/%h", $time, r0,r1,q0,q1,m0,m1); end
  initial begin
    #5 rst=1;
    for (t=0;t<20000;t=t+1) begin
      @(negedge clk); n=$random(seed); d=$random(seed); if ($random(seed)&1) d = d >>> ($random(seed)&31);
      if (d==0) d=3; start=1; cyc=0;
      @(negedge clk); while(!r0 && cyc<400) begin @(negedge clk); cyc=cyc+1; end
      @(negedge clk); start=0; ndiv=ndiv+1; repeat($random(seed)&3) @(negedge clk);
    end
    $display("divisions=%0d output differences=%0d", ndiv, diffs);
    $finish;
  end
endmodule
