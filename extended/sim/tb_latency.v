`timescale 1ns/1ps
// Cycles from start to ready for divider_dshift, by operand class.
module tb;
  reg clk=0, rst=0, start=0; reg signed [31:0] n, d;
  wire ready; wire signed [31:0] q, r;
  divider_dshift dut(.i_clk(clk),.i_rst(rst),.i_dividend(n),.i_divisor(d),.i_start(start),.o_ready(ready),.o_quotient(q),.o_remainder(r));
  always #1 clk=~clk;
  integer seed=11, cls, t, cyc, N=1500, i;
  integer hist [0:7];   // <=15,<=20,<=30,<=40,<=60,<=80,<=110,>110
  integer mn, mx, sum;
  reg signed [31:0] a, b;
  function [31:0] rbits(input integer len);
    reg [31:0] x;
    begin x=$random(seed); if (len<32) x = x & ((32'd1<<len)-1); x = x | (32'd1<<(len-1)); rbits=x; end
  endfunction
  function integer bucket(input integer c);
    begin if (c<=15) bucket=0; else if (c<=20) bucket=1; else if (c<=30) bucket=2; else if (c<=40) bucket=3;
          else if (c<=60) bucket=4; else if (c<=80) bucket=5; else if (c<=110) bucket=6; else bucket=7; end
  endfunction
  initial begin
    #5 rst=1; @(posedge clk);
    for (cls=0; cls<3; cls=cls+1) begin
      for (i=0;i<8;i=i+1) hist[i]=0; mn=9999; mx=0; sum=0;
      for (t=0;t<N;t=t+1) begin
        a = rbits(1+($random(seed)&31)); if ($random(seed)&1) a=-a;
        case (cls)
          0: begin b = rbits(32); if ($random(seed)&1) b=-b; end                         // full-width random divisor
          1: begin b = rbits(1+($random(seed)&31)); if ($random(seed)&1) b=-b; end       // any divisor length
          2: begin b = rbits(23+($random(seed)%10 + 10)%10); if ($random(seed)&1) b=-b; end // |d| >= 2^22
        endcase
        if (b==0 || (b & (b-1))==0 && b>0 || (-b & (-b-1))==0 && b<0) b = b+3;
        if (!(a==32'sh80000000 && b==-1)) begin
          @(posedge clk); n=a; d=b; start=1; cyc=0;
          @(posedge clk); while(!ready && cyc<3000) begin @(posedge clk); cyc=cyc+1; end
          hist[bucket(cyc)]=hist[bucket(cyc)]+1; if (cyc<mn) mn=cyc; if (cyc>mx) mx=cyc; sum=sum+cyc;
          @(posedge clk); start=0; @(posedge clk); @(posedge clk);
        end
      end
      $display("class %0d (%s): min=%0d avg=%0d max=%0d | done within: <=15:%0d  <=20:%0d  <=30:%0d  <=40:%0d  <=60:%0d  <=80:%0d  <=110:%0d  >110:%0d  (of %0d)",
        cls, cls==0?"32-bit divisor":cls==1?"any-length divisor":"|d|>=2^22", mn, sum/N, mx, hist[0],hist[1],hist[2],hist[3],hist[4],hist[5],hist[6],hist[7], N);
    end
    $finish;
  end
endmodule
