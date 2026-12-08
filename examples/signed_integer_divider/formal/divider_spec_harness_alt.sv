// Initial formal harness for divider_dshift (OpenCores "signed_integer_divider").
//
// SPECIFICATION STATUS: no datasheet exists.  The only reference is the author's
// testbench (freecores/signed_integer_divider, divider_tb.v), whose scoreboard
// defines the intended arithmetic: divide the magnitudes, negate the quotient
// when the operand signs differ, and give the remainder the dividend's sign.
// That is truncate-toward-zero division (the same as Verilog's signed '/' and '%').
// The same testbench defines the protocol: start is raised with the operands and
// held until ready; the results are checked when ready is seen; start is then
// dropped before new operands are presented.
// See HARNESS_NOTES.md in this directory for every decision and its evidence.
//
// ASSUMPTIONS
//   E0  reset low for steps 0 and 1, then high
//   E1  protocol: a start request is held, operands stable, until o_ready is seen
//   E1b protocol: start is dropped in the step after o_ready has been seen
//   E2  divisor is non-zero and the overflow case INT_MIN / -1 is excluded
//       (the author's testbench never exercises either)
//   E3  (parameter DLOG, default 0) optional workload restriction |divisor| >= 2^DLOG
//   E4  (parameter NOPOW2, default 0) optional restriction |divisor| not a power of two
// ASSERTIONS (always on)
//   R1  |remainder| < |divisor|                        (author's scoreboard)
//   R2  remainder is 0 or has the dividend's sign      (author's scoreboard)
//   Z1  reset clears both outputs                      (RTL, async-reset branch)
//   Z2  o_ready only while i_start is high             (RTL: o_ready = ready ? i_start : 0)
//   Z3  o_ready is low straight after reset            (RTL: ready resets to 0)
// OPT-IN ASSERTIONS (not in the frozen harness; see HARNESS_NOTES.md)
//   FV_Q0   quotient fits in 33-DLOG signed bits (needs DLOG >= 22 to be a useful bound)
//   FV_Q1   n == q*d + r  (full identity; intractable at k=20 for all four solvers)
//   FV_Q1LOW low-LOWM-bit congruence of Q1 (also intractable at k=20 for yices)
`default_nettype none
module divider_spec_harness_alt #(
    parameter DLOG   = 0,
    parameter NOPOW2 = 0,
    parameter LOWM   = 16
) (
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

  reg [1:0] f_step = 2'd0;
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
  // E1b
  always @* if (f_step >= 2'd2 && p_rst && p_start && p_ready) assume (!i_start);
  // E2
  wire signed [63:0] d64  = $signed(i_divisor);
  wire signed [63:0] ad64 = d64[63] ? -d64 : d64;
  always @* if (i_start) begin
    assume (i_divisor != 32'd0);
    assume (!(i_dividend == 32'h8000_0000 && i_divisor == 32'hFFFF_FFFF));
  end
  // E3
  always @* if (i_start && DLOG > 0) assume (ad64 >= (64'sd1 <<< DLOG));
  // E4
  always @* if (i_start && NOPOW2 != 0) assume ((ad64 & (ad64 - 64'sd1)) != 64'sd0);

  wire chk = (f_step >= 2'd2) && o_ready;
  wire signed [32:0] r33 = $signed(o_remainder);
  wire signed [32:0] d33 = $signed(i_divisor);
  // ALT shape for R1: four sign cases, signed compares and one add; no absolute values
  wire sr = r33[32];
  wire sd = d33[32];
  wire r1_ok = (!sr && !sd) ? (r33 < d33) :
               (!sr &&  sd) ? ((r33 + d33) < 33'sd0) :
               ( sr && !sd) ? ((r33 + d33) > 33'sd0) :
                              (r33 > d33);
  always @* if (chk) assert (r1_ok);                                                    // R1
  always @* if (chk) assert (o_remainder == 32'd0 || o_remainder[31] == i_dividend[31]);  // R2
  always @* if (f_step >= 2'd2 && !p_rst) assert (o_quotient == 32'd0 && o_remainder == 32'd0); // Z1
  always @* if (f_step >= 2'd2 && o_ready) assert (i_start);                              // Z2
  always @* if (f_step == 2'd2) assert (!o_ready);                                        // Z3

`ifdef FV_Q0
  localparam QW = 33 - DLOG;
  wire signed [QW-1:0] qn = o_quotient[QW-1:0];
  always @* if (chk) assert (o_quotient == {{(32-QW){qn[QW-1]}}, qn});                    // Q0
`endif
`ifdef FV_Q1
  localparam QX = 33 - DLOG;
  wire signed [QX-1:0]  qx   = o_quotient[QX-1:0];
  wire signed [QX+31:0] prod = qx * $signed(i_divisor);
  wire signed [QX+32:0] lhs  = $signed(i_dividend);
  wire signed [QX+32:0] rhs  = prod + $signed(o_remainder);
  always @* if (chk) assert (lhs == rhs);                                                 // Q1
`endif
`ifdef FV_Q1LOW
  wire [LOWM-1:0] pl = o_quotient[LOWM-1:0] * i_divisor[LOWM-1:0];
  wire [LOWM-1:0] nl = i_dividend[LOWM-1:0] - o_remainder[LOWM-1:0];
  always @* if (chk) assert (pl == nl);                                                   // Q1L
`endif

`ifdef FV_COVER
  always @* begin
    cover (chk);                                       // a result is checked
    cover (chk && o_quotient != 32'd0);                // ... with a non-zero quotient
    cover (chk && i_dividend[31] && !i_divisor[31]);   // sign mix: neg / pos
    cover (chk && !i_dividend[31] && i_divisor[31]);   // sign mix: pos / neg
    cover (chk && i_dividend[31] && i_divisor[31]);    // neg / neg
    cover (chk && o_remainder != 32'd0);               // non-zero remainder
  end
`endif
endmodule
`default_nettype wire
