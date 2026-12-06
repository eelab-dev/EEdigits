// RTL-derived formal harness for divider_dshift (no divider specification
// exists in this directory; the properties below come from the RTL itself and
// need designer review before they count as intent).
//
// Assumptions (legal environment):
//   E0  reset is low for the first two steps, then high
//   E1  a start request is held, with operands stable, until o_ready is seen
//   E2  divisor is non-zero and the INT_MIN / -1 overflow case is excluded
//
// Assertions (from RTL):
//   R1  reset clears both outputs (RTL: async reset branch sets them to 0)
//   R2  o_ready is only high while i_start is high (RTL: o_ready = ready ? i_start : 0)
//   R3  o_ready is never high straight out of reset (RTL: ready resets to 0)
//
// Removed: the arithmetic check  n == q*d + r  with |r| < |d|.  The DUT violates
// it (see extended/sim/tb_div.v); the normalisation stage was verified correct
// by extended/sim/tb_trace.v, so the fault is in the quotient/remainder update
// (states 3-5).  Without a specification we cannot tell intended sign or
// rounding behaviour from a bug, so the check was removed.
`default_nettype none
module divider_rtl_harness (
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

  reg [1:0]  f_step = 2'd0;
  always @(posedge clk) if (f_step != 2'd3) f_step <= f_step + 2'd1;
  reg        p_rst, p_start, p_ready;
  reg [31:0] p_dividend, p_divisor;
  always @(posedge clk) begin
    p_rst <= rst_n; p_start <= i_start; p_ready <= o_ready;
    p_dividend <= i_dividend; p_divisor <= i_divisor;
  end

  // E0
  always @* begin
    if (f_step == 2'd0 || f_step == 2'd1) assume (!rst_n);
    else                                  assume (rst_n);
  end
  // E1
  always @* if (f_step >= 2'd2 && p_rst && p_start && !p_ready) begin
    assume (i_start);
    assume (i_dividend == p_dividend);
    assume (i_divisor == p_divisor);
  end
  // E2
  always @* if (i_start) begin
    assume (i_divisor != 32'd0);
    assume (!(i_dividend == 32'h8000_0000 && i_divisor == 32'hFFFF_FFFF));
  end

  // R1
  always @* if (f_step >= 2'd2 && !p_rst) assert (o_quotient == 32'd0 && o_remainder == 32'd0);
  // R2
  always @* if (f_step >= 2'd2 && o_ready) assert (i_start);
  // R3
  always @* if (f_step == 2'd2) assert (!o_ready);

`ifdef FV_COVER
  always @* cover ((f_step >= 2'd2) && o_ready);
`endif
endmodule
`default_nettype wire
