// Wrapper with the original (unmutated) Top_PipelinedCipher port widths, for structural comparison of port-widened mutants.
module wrap(input clk, reset, data_valid_in, cipherkey_valid_in, input [127:0] cipher_key, plain_text,
            output valid_out, output [127:0] cipher_text);
  Top_PipelinedCipher dut(.clk(clk), .reset(reset), .data_valid_in(data_valid_in), .cipherkey_valid_in(cipherkey_valid_in),
                          .cipher_key(cipher_key), .plain_text(plain_text), .valid_out(valid_out), .cipher_text(cipher_text));
endmodule
