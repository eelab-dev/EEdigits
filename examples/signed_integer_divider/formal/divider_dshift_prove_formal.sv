`default_nettype none

module divider_dshift_prove_formal;
  (* gclk *) logic clk_i;

  logic i_rst;
  logic [31:0] i_dividend;
  logic [31:0] i_divisor;
  logic i_start;

  logic o_ready;
  logic [31:0] o_quotient;
  logic [31:0] o_remainder;

  divider_dshift dut (
    .i_clk(clk_i),
    .i_rst(i_rst),
    .i_dividend(i_dividend),
    .i_divisor(i_divisor),
    .i_start(i_start),
    .o_ready(o_ready),
    .o_quotient(o_quotient),
    .o_remainder(o_remainder)
  );

  initial begin
    clk_i = 1'b0;
    i_dividend = 32'd0;
    i_divisor = 32'd0;
    i_start = 1'b0;
    i_rst = 1'b0;
  end

  always #5 clk_i = ~clk_i;

  always_ff @(posedge clk_i) begin
    if ($initstate) begin
      i_rst <= 1'b0;
    end else begin
      i_rst <= 1'b1;
    end
  end

  always_ff @(posedge clk_i) begin
    if (i_rst) begin
      i_dividend <= 32'd0;
      i_divisor <= 32'd0;
      i_start <= 1'b0;
    end
  end

  always_comb begin
    assert((!i_rst) || (!i_start));
    assert((!i_rst) || (!o_ready));
    assert((!i_rst) || (o_quotient == 32'd0));
    assert((!i_rst) || (o_remainder == 32'd0));
  end
endmodule

`default_nettype wire
