// Differential-simulation testbench for AES mutants: identical pseudo-random stimulus for baseline and mutant builds.
// Random launches (both valids, one-sided valids, idle), random keys and plaintexts, and random asynchronous reset pulses mid-stream.
// Prints one line per cycle: "<cycle> <valid_out> <cipher_text>". Compare two runs with diff. Seed: +seed=<n> (default 1).
`timescale 1ns/1ps
module tb_aes_diff;
  reg clk = 0, reset = 0, dv = 0, kv = 0; reg [127:0] key = 0, pt = 0;
  wire vo; wire [127:0] ct;
  Top_PipelinedCipher dut(.clk(clk), .reset(reset), .data_valid_in(dv), .cipherkey_valid_in(kv),
                          .cipher_key(key), .plain_text(pt), .valid_out(vo), .cipher_text(ct));
  integer seed, cyc, r, rst_left;
  always #5 clk = ~clk;
  initial begin
    if (!$value$plusargs("seed=%d", seed)) seed = 1;
    rst_left = 2;
    for (cyc = 0; cyc < 20000; cyc = cyc + 1) begin
      @(negedge clk);
      // reset: initial 2 cycles, then a 1-3 cycle pulse with probability 1/400 per cycle
      if (rst_left == 0 && ($random(seed) % 400) == 0) rst_left = 1 + ({$random(seed)} % 3);
      reset = (rst_left == 0);
      if (rst_left > 0) rst_left = rst_left - 1;
      r = {$random(seed)} % 8;                       // 0-3: launch, 4: data valid only, 5: key valid only, 6-7: idle
      dv = (r <= 4); kv = (r <= 3) || (r == 5);
      key = {$random(seed), $random(seed), $random(seed), $random(seed)};
      pt  = {$random(seed), $random(seed), $random(seed), $random(seed)};
      @(posedge clk); #1 $display("%0d %b %h", cyc, vo, ct);
    end
    $finish;
  end
endmodule
