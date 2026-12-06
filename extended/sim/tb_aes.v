`timescale 1ns/1ps
// FIPS-197 known-answer tests + latency + back-to-back throughput for Top_PipelinedCipher
module tb;
  reg clk=0, reset=0, dv=0, kv=0; reg [127:0] key=0, pt=0;
  wire vo; wire [127:0] ct;
  Top_PipelinedCipher dut(.clk(clk),.reset(reset),.data_valid_in(dv),.cipherkey_valid_in(kv),.cipher_key(key),.plain_text(pt),.valid_out(vo),.cipher_text(ct));
  always #5 clk=~clk;
  integer cyc=0, t_in, t_out, errs=0, i;
  always @(posedge clk) cyc<=cyc+1;
  task send(input [127:0] k, input [127:0] p);
    begin @(negedge clk); dv=1; kv=1; key=k; pt=p; t_in=cyc; @(negedge clk); dv=0; kv=0; end
  endtask
  reg [127:0] exp_q [0:7]; integer wr=0, rd=0;
  initial begin
    #22 reset=1;
    // single-block KATs with latency measurement
    send(128'h2b7e151628aed2a6abf7158809cf4f3c, 128'h3243f6a8885a308d313198a2e0370734);
    wait(vo); @(negedge clk); t_out=cyc;
    $display("FIPS-197 App.B : ct=%h exp 3925841d02dc09fbdc118597196a0b32 %s | latency (posedge count, input sampled -> valid_out seen) = %0d",
             ct, (ct===128'h3925841d02dc09fbdc118597196a0b32)?"OK":"MISMATCH", t_out-t_in-1);
    if (ct!==128'h3925841d02dc09fbdc118597196a0b32) errs=errs+1;
    repeat(5) @(negedge clk);
    send(128'h000102030405060708090a0b0c0d0e0f, 128'h00112233445566778899aabbccddeeff);
    wait(vo); @(negedge clk);
    $display("FIPS-197 App.C.1: ct=%h exp 69c4e0d86a7b0430d8cdb78070b4c55a %s", ct, (ct===128'h69c4e0d86a7b0430d8cdb78070b4c55a)?"OK":"MISMATCH");
    if (ct!==128'h69c4e0d86a7b0430d8cdb78070b4c55a) errs=errs+1;
    repeat(50) @(negedge clk);
    // back-to-back: 3 different plaintexts on consecutive cycles, same key (key held valid)
    @(negedge clk); kv=1; key=128'h000102030405060708090a0b0c0d0e0f;
    dv=1; pt=128'h00112233445566778899aabbccddeeff;
    @(negedge clk); pt=128'h00000000000000000000000000000000;
    @(negedge clk); pt=128'hffffffffffffffffffffffffffffffff;
    @(negedge clk); dv=0; kv=0;
    $display("back-to-back stream (expect 69c4e0d8..., 0000-key AES(0), AES(ff..)):");
    repeat(60) begin @(posedge clk); #1; if (vo) $display("  valid_out ct=%h", ct); end
    $display("errors=%0d", errs);
    $finish;
  end
endmodule
