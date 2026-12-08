// Initial formal harness for Top_PipelinedCipher (OpenCores "AES pipelined cipher", Amr Salah, rev 0.0).
//
// SPECIFICATION: AES_Pipelined_Cipher.pdf (module description, interface, architecture, "Latency = 41 clock cycles",
// one 128-bit block per clock) and release_notes.txt ("Functionally Verified using AESVS document test vectors",
// standard doc FIPS 197).  The functional reference is therefore FIPS-197.  Two FIPS-197 known-answer vectors are used
// (simulation of the RTL against both and a back-to-back stream: extended/sim/tb_aes.v, 0 errors):
//   V_B  App. B   key 2b7e151628aed2a6abf7158809cf4f3c  pt 3243f6a8885a308d313198a2e0370734  ct 3925841d02dc09fbdc118597196a0b32
//   V_C  App. C.1 key 000102030405060708090a0b0c0d0e0f  pt 00112233445566778899aabbccddeeff  ct 69c4e0d86a7b0430d8cdb78070b4c55a
//
// DEPTH: the spec latency is 41 register stages, so no output exists before step 42; ANY property about the output
// needs k > 42.  The frozen depth is therefore 45 (steps 0..44: launches at steps 1..3 are observed), not 20.
// One BMC step = one clock cycle.  Reset is asynchronous active low.
//
// ASSUMPTIONS
//   S0  reset low at step 0 only; no launch while in reset
//   S1  a "launch" is data_valid_in & cipherkey_valid_in (the first AddRoundKey needs both).  By default every launch
//       carries the single vector V_B (sel is assumed 0).  With -DFV_TWO_VEC each launch carries V_B or V_C, selected
//       freely every cycle by `sel`: several different blocks are then in flight at once (much heavier for the solvers).
//       The buses are driven from `sel` at every step, also when no launch happens (constants only, no free data/key)
//   S2  by default exactly one launch, at step 1 (data_valid_in = cipherkey_valid_in = 1 only at step 1).  With
//       -DFV_FREE_LAUNCH both valids are free every cycle, so any interleaving of launches, one-sided valids and
//       idle cycles is explored (heavy: the solvers can no longer fold the data path as constants)
// ASSERTIONS
//   V1  valid_out(t) == launch(t-41) for t >= 42, and valid_out == 0 before (latency 41, throughput one block/clock)
//   V2  whenever valid_out is high, cipher_text is the FIPS-197 ciphertext of the block launched 41 cycles earlier
`default_nettype none
module aes_spec_harness (
    input wire clk,
    input wire reset,
    input wire dv,
    input wire kv,
    input wire sel
);
  localparam [127:0] KEY_B = 128'h2b7e151628aed2a6abf7158809cf4f3c;
  localparam [127:0] PT_B  = 128'h3243f6a8885a308d313198a2e0370734;
  localparam [127:0] CT_B  = 128'h3925841d02dc09fbdc118597196a0b32;
  localparam [127:0] KEY_C = 128'h000102030405060708090a0b0c0d0e0f;
  localparam [127:0] PT_C  = 128'h00112233445566778899aabbccddeeff;
  localparam [127:0] CT_C  = 128'h69c4e0d86a7b0430d8cdb78070b4c55a;
  localparam LAT = 41;

  wire [127:0] cipher_key  = sel ? KEY_C : KEY_B;
  wire [127:0] plain_text  = sel ? PT_C  : PT_B;
  wire         valid_out;
  wire [127:0] cipher_text;

  Top_PipelinedCipher dut (.clk(clk), .reset(reset), .data_valid_in(dv), .cipherkey_valid_in(kv),
                           .cipher_key(cipher_key), .plain_text(plain_text),
                           .valid_out(valid_out), .cipher_text(cipher_text));

  reg [6:0] f_step = 7'd0;
  always @(posedge clk) if (f_step != 7'd127) f_step <= f_step + 7'd1;
  always @* begin
    if (f_step == 7'd0) assume (!reset); else assume (reset);               // S0
    if (!reset) assume (!dv && !kv);                                        // S0
  end

`ifndef FV_FREE_LAUNCH
  always @* begin                                                            // S2 default: one launch at step 1
    if (f_step == 7'd1) assume (dv && kv); else assume (!dv && !kv);
  end
`endif
`ifndef FV_TWO_VEC
  always @* assume (!sel);                                                   // S1 default: single vector
`endif
  wire launch = dv & kv;
  reg [LAT-1:0] lh = '0;       // lh[j] = launch  j+1 cycles ago
  reg [LAT-1:0] sh = '0;       // sh[j] = sel     j+1 cycles ago
  always @(posedge clk) begin
    lh <= {lh[LAT-2:0], launch};
    sh <= {sh[LAT-2:0], sel};
  end

  // V1
  always @* if (f_step >= 7'd1) assert (valid_out == lh[LAT-1]);
  // V2
  always @* if (f_step >= 7'd1 && valid_out) assert (cipher_text == (sh[LAT-1] ? CT_C : CT_B));

`ifdef FV_COVER
  always @* begin
    cover (valid_out && !sh[LAT-1]);                       // a V_B block comes out
`ifdef FV_FREE_LAUNCH
    cover (valid_out && lh[LAT-2]);                        // two blocks out on consecutive cycles
`endif
`ifdef FV_TWO_VEC
    cover (valid_out &&  sh[LAT-1]);                       // a V_C block comes out
    cover (valid_out && lh[LAT-2] && (sh[LAT-1] != sh[LAT-2]));  // ... of different vectors
`endif
  end
`endif
endmodule
`default_nettype wire
