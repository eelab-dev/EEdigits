`timescale 1ns/1ps
// (1) cfg_crc as CRC-7 vs the author's generated crc_7 (differential, random stimulus, rst_syn unused)
// (2) cfg_crc (CRC-7 and the default CRC-5 config) vs textbook polynomial division of the whole message
module tb;
  reg clk=0, rst=1, rst_syn=0, crc_en=0, dat_i=0;
  wire [6:0] o7, r7;
  wire [4:0] o5;
  cfg_crc #(.datw(8), .coff(8'b1000_1001)) d7(.clk(clk),.rst(rst),.rst_syn(rst_syn),.crc_en(crc_en),.dat_i(dat_i),.dat_o(o7));
  crc_7 ref7(.clk(clk),.rst(rst),.crc_en(crc_en),.sda_i(dat_i),.crc_o(r7));
  cfg_crc #(.datw(6), .coff(6'b10_0101)) d5(.clk(clk),.rst(rst),.rst_syn(rst_syn),.crc_en(crc_en),.dat_i(dat_i),.dat_o(o5));
  always #5 clk=~clk;
  integer seed=5, i, n, bad1=0, bad2=0, bad3=0, checks=0;
  reg [63:0] msg; integer cnt;
  // textbook division: remainder of (M(x) * x^r) by G(x), G given with its leading term
  function [7:0] divrem(input [63:0] m, input integer len, input [8:0] g, input integer r);
    reg [127:0] t; integer b;
    begin
      t = {64'b0, m} << r;
      for (b=len+r-1; b>=r; b=b-1) if (t[b]) t = t ^ ({119'b0,g} << (b-r));
      divrem = t[7:0];
    end
  endfunction
  initial begin
    msg=0; cnt=0;
    #12 rst=0;
    for (n=0; n<200000; n=n+1) begin
      @(negedge clk);
      if (($random(seed) & 63)==0) begin rst=1; msg=0; cnt=0; end else rst=0;
      crc_en = $random(seed); dat_i = $random(seed); rst_syn = 0;
      @(posedge clk); #1;
      if (rst) begin msg=0; cnt=0; end
      else if (crc_en && cnt<60) begin msg={msg[62:0],dat_i}; cnt=cnt+1; end   // dat_i/crc_en as sampled at this posedge
      #1; checks=checks+1;
      if (!rst && o7 !== r7) begin bad1=bad1+1; if (bad1<4) $display("DIFF vs crc_7 at n=%0d: cfg=%b ref=%b", n, o7, r7); end
      if (!rst && cnt<60 && {1'b0,o7} !== divrem(msg,cnt,9'h089,7)) begin bad2=bad2+1; if (bad2<4) $display("DIV7 mismatch n=%0d cnt=%0d cfg=%b div=%b", n,cnt,o7,divrem(msg,cnt,9'h089,7)); end
      if (!rst && cnt<60 && {3'b0,o5} !== divrem(msg,cnt,9'h025,5)) begin bad3=bad3+1; if (bad3<4) $display("DIV5 mismatch n=%0d cnt=%0d cfg=%b div=%b", n,cnt,o5,divrem(msg,cnt,9'h025,5)); end
    end
    $display("cycles=%0d  diff-vs-crc_7 mismatches=%0d | division(CRC-7) mismatches=%0d | division(CRC-5 default) mismatches=%0d", checks,bad1,bad2,bad3);
    $finish;
  end
endmodule
