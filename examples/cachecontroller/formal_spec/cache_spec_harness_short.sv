// Initial formal harness for memory_bank (OpenCores "DirectMappedCacheController", data array).
//
// SPECIFICATION STATUS: the shipped spec (DirectMappedCacheController Specifications v0.1.dot) is the
// OpenCores template; its only real text is a three-line feature list (direct mapped, configurable
// address/line size/number of lines, non-pipelined, no cache flush).  Intent is therefore reconstructed from
//   (a) comments in memory_bank.v: "disable all banks", "enable required single bank for normal write",
//       "enable all banks for burst read";
//   (b) the author's t_memory_bank.v (writes to ADDR 0..3, then burst reads with SELECT 0..7; no checks);
//   (c) the structure: ADDR = {row[13:3], bank[2:0]}, 8 banks x 2048 x 8 bit; a write goes to the single bank
//       ADDR[2:0]; a read enables all 8 banks (one 8-byte line) and SELECT picks the byte on DO_BUF.
// NOTE: three_to_eight_decoder.v is not in the public repo (reconstructed locally); the write-data routing
// (bank k receives DI when ADDR[2:0]==k) depends on that reconstruction.
// See HARNESS_NOTES.md for every decision and the evidence.
//
// CLOCKING: RAMs sample on the falling edge, bank enables on the rising edge, so the flow uses
// clk2fflogic with a harness-toggled clock; ONE BMC STEP = ONE HALF CLOCK CYCLE (k=20 -> 10 cycles).
// Stimulus changes only on the falling edge, so control (rising edge) and RAMs (next falling edge) see
// stable inputs for the whole cycle.  The harness itself has NO edge-triggered blocks: it updates every
// global step from registered previous-step inputs and explicit edge wires, and the checks are plain
// combinational assertions, so that the timing relation to the DUT is explicit (see HARNESS_NOTES.md).
//
// ASSUMPTIONS
//   S1  inputs change only at falling edges and are otherwise free (EN, WE, SELECT, ADDR, DI)
//   S2  initial state: REG_EN = 0 (RTL initial block); RAM contents are ARBITRARY (RTL tweak: RAMB16_S8.v skips
//       its zero-initialisation loop when FORMAL_NO_MEMINIT is defined; the default build is unchanged).
//       The zero-initialised model made the proof far slower (2048 init constraints per bank, 8 banks).
//       There is no reset.
//   S0  start-up: no access (EN=0) during the first four steps.  The formal clock model can produce a
//       spurious first edge, so the first inputs would otherwise arrive together with the first rising
//       edge (found in the cover traces); assertions and covers only count from steady state.
// ASSERTIONS
//   C1  data integrity at one adversarially chosen address T (anyconst): once T has been written, whenever the
//       buffer is driven (WE=0), SELECT == T[2:0] and the bank's latched row == T[13:3], DO_BUF equals the last
//       byte written to T.  Covers read-after-write, bank isolation, row isolation, burst-read lane
//       select, and that disabled cycles change nothing.
//   C2  bank-enable decode: REG_EN_DBG = 0x00 if EN=0; one-hot(ADDR[2:0]) if EN&WE; 0xFF if EN&!WE
//       (from the comments in memory_bank.v).  REG_EN_DBG is an observability port added locally.
`default_nettype none
module cache_spec_harness_short;
  (* gclk *) logic clk;

  logic       en;
  logic       we;
  logic [2:0] select;
  logic [13:0] addr;
  logic [7:0] di;
  wire  [7:0] do_buf;
  wire  [7:0] reg_en_dbg;

  memory_bank dut (.CLK(clk), .EN(en), .WE(we), .SELECT(select), .ADDR(addr),
                   .DI(di), .DO_BUF(do_buf), .REG_EN_DBG(reg_en_dbg));

  initial begin
    clk = 1'b0; en = 1'b0; we = 1'b0; select = 3'd0; addr = 14'd0; di = 8'd0;
  end
  always @($global_clock) clk <= ~clk;

  // explicit clock-edge wires and start-up counter
  reg       clk_q = 1'b0;
  reg [2:0] nstep = 3'd0;
  always @($global_clock) begin
    clk_q <= clk;
    if (nstep != 3'd7) nstep <= nstep + 3'd1;
  end
  wire negedge_now = clk_q && !clk;
  wire steady      = (nstep >= 3'd4);
  always @* if (!steady) assume (!en);                         // S0

  // S1: new free inputs only at falling edges.  The registered update below is loaded while clk is high,
  // so the new values become visible in the step where clk falls (the DUT samples the old ones there).
  always @($global_clock) if (clk) begin
    en <= $anyseq; we <= $anyseq; select <= $anyseq; addr <= $anyseq; di <= $anyseq;
  end

  // inputs as they were in the previous step (what the DUT sampled at an edge)
  reg        p_en = 1'b0, p_we = 1'b0;
  reg [13:0] p_addr = 14'd0;
  reg [7:0]  p_di = 8'd0;
  always @($global_clock) begin p_en <= en; p_we <= we; p_addr <= addr; p_di <= di; end

  // tracked address T (adversarial constant) and the scoreboard of its bank
  (* anyconst *) reg [13:0] t_addr;
  wire [2:0]  t_bank = t_addr[2:0];
  wire [10:0] t_row  = t_addr[13:3];
  reg [7:0]  t_val     = 8'd0;    // last byte written to T (valid when t_known)
  reg        t_known   = 1'b0;    // T has been written at least once
  reg        lat_valid = 1'b0;    // REG_ADDR of the tracked bank loaded at least once
  reg [10:0] lat_row   = 11'd0;   // row latched in REG_ADDR of the tracked bank
  reg        fresh     = 1'b0;    // the most recent falling edge was a write to T

  // RAMB16_S8 at a falling edge: if (EN) begin if (WE) RAM[ADDR] <= DI; REG_ADDR <= ADDR; end
  wire ram_w = negedge_now && p_en &&  p_we && (p_addr[2:0] == t_bank);  // write to the tracked bank
  wire ram_r = negedge_now && p_en && !p_we;                             // burst read: all banks latch the row
  wire [10:0] lat_row_n   = (ram_w || ram_r) ? p_addr[13:3] : lat_row;
  wire        lat_valid_n = lat_valid || ram_w || ram_r;
  wire        t_wr_n      = ram_w && (p_addr[13:3] == t_row);
  wire [7:0]  t_val_n     = t_wr_n ? p_di : t_val;
  wire        t_known_n   = t_known || t_wr_n;
  wire fresh_n = negedge_now ? t_wr_n : fresh;
  always @($global_clock) begin fresh <= fresh_n; lat_row <= lat_row_n; lat_valid <= lat_valid_n; t_val <= t_val_n; t_known <= t_known_n; end

  // C1: data integrity at T whenever the buffer is driven (WE=0) and SELECT picks T's bank
`ifndef NO_C1
  always @* if (steady && fresh_n && !we && select == t_bank)
    assert (do_buf == t_val_n);
`endif

  // C2: bank-enable decode, checked while the clock is high (REG_EN was updated at the rising edge)
`ifndef NO_C2
  always @* if (steady && clk)
    assert (reg_en_dbg == (!en ? 8'h00 : we ? (8'h01 << addr[2:0]) : 8'hFF));
`endif

`ifdef FV_COVER
  always @* begin
    cover (steady && t_known_n && lat_valid_n && !we && select == t_bank && lat_row_n == t_row);        // C1 trigger
    cover (steady && t_known_n && lat_valid_n && !we && select == t_bank && lat_row_n == t_row && t_val_n != 8'h00); // ... with non-zero data
    cover (steady && ram_w && p_addr == t_addr);                                                       // write to T
    cover (steady && ram_r && p_addr[13:3] == t_row);                                                  // burst read of T's row
    cover (steady && clk && en && we);                                                                 // C2 write case
    cover (steady && clk && en && !we);                                                                // C2 read case
  end
`endif
endmodule
`default_nettype wire
