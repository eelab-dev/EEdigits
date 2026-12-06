// Map where divider_dshift agrees with Verilog signed '/' and '%' (truncate toward zero,
// remainder takes the dividend's sign).  Rows: dividend bit-length, cols: divisor bit-length.
`timescale 1ns/1ps
module tb;
  reg clk=0, rst=0, start=0; reg signed [31:0] n, d;
  wire ready; wire signed [31:0] q, r;
  divider_dshift dut(.i_clk(clk),.i_rst(rst),.i_dividend(n),.i_divisor(d),.i_start(start),.o_ready(ready),.o_quotient(q),.o_remainder(r));
  always #1 clk=~clk;
  integer ln, ld, t, qok, rok, T, seed;
  reg signed [31:0] a, b;
  function signed [31:0] rnd(input integer len, input integer sd);
    reg [31:0] x; reg signed [31:0] y;
    begin
      x = $random(seed);
      if (len < 32) x = x & ((32'd1 << len) - 1);
      x = x | (32'd1 << (len-1));          // exactly len bits long
      y = x;
      if (len < 32 && ($random(seed) & 1)) y = -y;   // random sign
      rnd = y;
    end
  endfunction
  integer tmo;
  initial begin
    seed = 7; T = 10;
    #5 rst=1; @(posedge clk);
    $display("q-ok (rows: dividend bits 1..32, cols: divisor bits 1..32) '#'=all %0d ok, '.'=none", T);
    for (ln=1; ln<=32; ln=ln+1) begin
      $write("n%2d ", ln);
      for (ld=1; ld<=32; ld=ld+1) begin
        qok=0; rok=0;
        for (t=0; t<T; t=t+1) begin
          a = rnd(ln, seed); b = rnd(ld, seed);
          if (!(a == 32'sh80000000 && b == -1)) begin
            @(posedge clk); n=a; d=b; start=1; tmo=0;
            @(posedge clk); while (!ready && tmo<2000) begin @(posedge clk); tmo=tmo+1; end
            if (q === a/b) qok=qok+1;
            if (r === a%b) rok=rok+1;
            @(posedge clk); start=0; @(posedge clk); @(posedge clk);
          end else begin qok=qok+1; rok=rok+1; end
        end
        $write("%s", (qok==T && rok==T) ? "#" : (qok==T) ? "r" : (rok==T) ? "q" : (qok==0 && rok==0) ? "." : "x");
      end
      $write("\n");
    end
    $display("legend: '#' q and r correct, 'q' only q wrong, 'r' only r wrong, 'x' both sometimes wrong, '.' both always wrong");
    $finish;
  end
endmodule
