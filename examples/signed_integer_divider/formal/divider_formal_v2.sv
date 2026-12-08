// Revised formal harness for divider_dshift (extended solver-selection study).
// Replaces the constant-input harness: operands/start are free, with a
// hold-until-ready request protocol.  One BMC step = one clock.
//   RST_ONCE  reset only at step 0         (else rst_n may re-assert)
//   DV_SPEC   check n == q*d + r, |r|<|d|  (else only cover/handshake checks)
//   DV_COVER  reachability cover of a completed division
`default_nettype none
module divider_formal_v2 (
    input wire        clk,
    input wire        rst_n,
    input wire [31:0] i_dividend,
    input wire [31:0] i_divisor,
    input wire        i_start
);
  wire        o_ready;
  wire [31:0] o_quotient, o_remainder;
  divider_dshift dut (.i_clk(clk), .i_rst(rst_n), .i_dividend(i_dividend),
      .i_divisor(i_divisor), .i_start(i_start), .o_ready(o_ready),
      .o_quotient(o_quotient), .o_remainder(o_remainder));

  reg f_past_valid = 1'b0;
  always @(posedge clk) f_past_valid <= 1'b1;
  reg p_rst_n, p_start, p_ready;
  reg [31:0] p_dividend, p_divisor;
  always @(posedge clk) begin
    p_rst_n <= rst_n; p_start <= i_start; p_ready <= o_ready;
    p_dividend <= i_dividend; p_divisor <= i_divisor;
  end

  always @* if (!f_past_valid) assume (!rst_n);
`ifdef RST_ONCE
  always @* if (f_past_valid) assume (rst_n);
`endif
  // request held, operands stable, until o_ready has been seen
  always @* if (f_past_valid && p_rst_n && p_start && !p_ready) begin
    assume (i_start);
    assume (i_dividend == p_dividend);
    assume (i_divisor == p_divisor);
  end
  // no divide by zero, no INT_MIN / -1 overflow
  always @* if (i_start) begin
    assume (i_divisor != 32'd0);
    assume (!(i_dividend == 32'h8000_0000 && i_divisor == 32'hFFFF_FFFF));
  end

`ifdef DV_SPEC
  wire signed [63:0] n = $signed(i_dividend);
  wire signed [63:0] d = $signed(i_divisor);
  wire signed [63:0] q = $signed(o_quotient);
  wire signed [63:0] r = $signed(o_remainder);
  wire signed [63:0] ad = d[63] ? -d : d;
  wire signed [63:0] ar = r[63] ? -r : r;
  always @* if (o_ready) begin
    assert (q * d + r == n);
    assert (ar < ad);
  end
`endif
`ifdef DV_COVER
  always @* cover (o_ready);
`endif
endmodule
`default_nettype wire
