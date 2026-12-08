`default_nettype none

module aes128_pipelined_prove_formal;
  localparam int DATA_W = 128;
  localparam int KEY_L = 128;
  localparam int NO_ROUNDS = 10;
  localparam int LATENCY = 41;

  (* gclk *) logic clk;

  logic reset;
  logic data_valid_in;
  logic cipherkey_valid_in;
  logic [KEY_L - 1:0] cipher_key;
  logic [DATA_W - 1:0] plain_text;

  wire valid_out;
  wire [DATA_W - 1:0] cipher_text;

  Top_PipelinedCipher #(
      .DATA_W(DATA_W),
      .KEY_L(KEY_L),
      .NO_ROUNDS(NO_ROUNDS)
  ) dut (
      .clk(clk),
      .reset(reset),
      .data_valid_in(data_valid_in),
      .cipherkey_valid_in(cipherkey_valid_in),
      .cipher_key(cipher_key),
      .plain_text(plain_text),
      .valid_out(valid_out),
      .cipher_text(cipher_text)
  );

  logic [LATENCY - 1:0] launch_pipe;
  logic launch;
  logic seen_launch;

  initial begin
    clk = 1'b0;
    reset = 1'b0;
    data_valid_in = 1'b0;
    cipherkey_valid_in = 1'b0;
    cipher_key = '0;
    plain_text = '0;
    launch_pipe = '0;
  end

  always #5 clk = ~clk;

  always @(posedge clk) begin
    if ($initstate) begin
      reset <= 1'b0;
    end else begin
      reset <= 1'b1;
    end
  end

  always @(posedge clk) begin
    if (!$initstate) begin
      data_valid_in <= $anyseq;
      cipherkey_valid_in <= $anyseq;
      cipher_key <= '0;
      plain_text <= '0;
    end
  end

  assign launch = data_valid_in & cipherkey_valid_in;

  always @(posedge clk) begin
    if (!reset) begin
      launch_pipe <= '0;
      seen_launch <= 1'b0;
    end else begin
      launch_pipe <= {launch_pipe[LATENCY - 2:0], launch};
      if (launch)
        seen_launch <= 1'b1;
    end
  end

  always @(posedge clk) begin
    if (reset) begin
      if (seen_launch)
        assume(!launch);
      if (!$initstate && $past(launch))
        assume(!launch);
    end
  end

  always @(posedge clk) begin
    if (!$initstate && $past(!reset)) begin
      assert(!valid_out);
    end

    if (reset) begin
      assert(valid_out == launch_pipe[LATENCY - 1]);
    end
  end

  always @(posedge clk) begin
    if (reset) begin
      cover(launch);
      cover(valid_out);
    end
  end
endmodule

`default_nettype wire
