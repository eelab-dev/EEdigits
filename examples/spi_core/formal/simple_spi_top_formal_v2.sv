// Revised formal harness for simple_spi_top (extended solver-selection study).
//
// Differences from simple_spi_top_prove_formal.sv (kept untouched):
//   * No clk generator: `clk` is a top-level input, one BMC step = one clock.
//     (the original `always #5` is ignored by Yosys and left clk_i undriven)
//   * All Wishbone / SPI inputs are free; legality is expressed as assumptions
//     that are selectable by macro so that the *workload* can be varied on the
//     same RTL.
//   * Reset: step 0 is always in reset; RST_ONCE keeps it released afterwards,
//     otherwise rst_i may be re-asserted at any step (async-reset behaviour).
//   * Properties check behaviour, not constant idle state.
//
// Workload macros (pass with `read -formal -D<MACRO> ...`):
//   RST_ONCE     reset only at step 0                      (else free reset)
//   WB_LEGAL     master holds cyc/stb and request until ack
//   FV_REGMAP    register-map / handshake / idle-engine properties
//   FV_XFER      TX/RX data scoreboard (single byte in flight)
//   FV_RXRULE    RX data register read only when a received byte is present
//   FV_ICNT0     SPER interrupt-count bits held at 0 (adds interrupt check)
//   FV_MODE0     writes to SPCR restricted to CPOL=CPHA=0
//   FV_FASTCLK   writes restrict clock-rate bits to the fastest divisor
//   FV_COVER     add reachability covers (use with mode cover)
`default_nettype none

module simple_spi_top_formal_v2 (
    input wire       clk,
    input wire       rst_i,
    input wire       cyc_i,
    input wire       stb_i,
    input wire       we_i,
    input wire [1:0] adr_i,
    input wire [7:0] dat_i,
    input wire       miso_i
);
  wire [7:0] dat_o;
  wire       ack_o, inta_o, sck_o, mosi_o;

  simple_spi_top dut (
      .clk_i(clk), .rst_i(rst_i), .cyc_i(cyc_i), .stb_i(stb_i),
      .adr_i(adr_i), .we_i(we_i), .dat_i(dat_i), .dat_o(dat_o),
      .ack_o(ack_o), .inta_o(inta_o), .sck_o(sck_o), .mosi_o(mosi_o),
      .miso_i(miso_i)
  );

  // ------------------------------------------------------------------
  // Bookkeeping
  // ------------------------------------------------------------------
  reg f_past_valid = 1'b0;
  always @(posedge clk) f_past_valid <= 1'b1;

  wire wb_acc = cyc_i & stb_i;
  wire wb_wr  = wb_acc & we_i;

  // ------------------------------------------------------------------
  // Reset assumptions: active-low async reset, asserted at step 0
  // ------------------------------------------------------------------
  always @* if (!f_past_valid) assume (!rst_i);
`ifdef RST_ONCE
  always @* if (f_past_valid) assume (rst_i);
`endif

  // ------------------------------------------------------------------
  // Reference model of the two host-writable registers
  // ------------------------------------------------------------------
  reg [7:0] s_spcr, s_sper;
  always @(posedge clk or negedge rst_i)
    if (!rst_i) begin
      s_spcr <= 8'h10;
      s_sper <= 8'h00;
    end else if (wb_wr) begin
      if (adr_i == 2'b00) s_spcr <= dat_i | 8'h10;
      if (adr_i == 2'b11) s_sper <= dat_i;
    end
  wire s_spe  = s_spcr[6];
  wire s_spie = s_spcr[7];

`ifdef FV_MODE0
  always @* if (wb_wr && adr_i == 2'b00) assume (dat_i[3:2] == 2'b00);
`endif
`ifdef FV_FASTCLK
  always @* begin
    if (wb_wr && adr_i == 2'b00) assume (dat_i[1:0] == 2'b00);
    if (wb_wr && adr_i == 2'b11) assume (dat_i[1:0] == 2'b00);
  end
`endif

  // previous-cycle copies ($past is not usable in combinational blocks here)
  reg p_ack_o;
  reg [1:0] p_adr_i;
  reg [7:0] p_dat_i;
  reg p_miso_i;
  reg p_mosi_o;
  reg p_rst_i;
  reg [7:0] p_s_spcr;
  reg p_s_spe;
  reg [7:0] p_s_sper;
  reg p_s_spie;
  reg p_sck_o;
  reg p_wb_acc;
  reg p_wb_wr;
  reg p_we_i;
  always @(posedge clk) begin
    p_ack_o <= ack_o;
    p_adr_i <= adr_i;
    p_dat_i <= dat_i;
    p_miso_i <= miso_i;
    p_mosi_o <= mosi_o;
    p_rst_i <= rst_i;
    p_s_spcr <= s_spcr;
    p_s_spe <= s_spe;
    p_s_sper <= s_sper;
    p_s_spie <= s_spie;
    p_sck_o <= sck_o;
    p_wb_acc <= wb_acc;
    p_wb_wr <= wb_wr;
    p_we_i <= we_i;
  end

  // ------------------------------------------------------------------
  // Wishbone master legality (optional)
  // ------------------------------------------------------------------
  always @* if (stb_i) assume (cyc_i);
`ifdef WB_LEGAL
  // A request that has not yet been acknowledged is held, unchanged.
  always @* begin
    if (f_past_valid && p_rst_i && p_wb_acc && !p_ack_o) begin
      assume (wb_acc);
      assume (adr_i == p_adr_i);
      assume (we_i  == p_we_i);
      assume (dat_i == p_dat_i);
    end
  end
`endif

  // ------------------------------------------------------------------
  // FV_REGMAP : handshake, register read-back, idle engine
  // ------------------------------------------------------------------
`ifdef FV_REGMAP
  // R1  asynchronous reset is visible on ack_o immediately
  always @* if (!rst_i) assert (!ack_o);

  // R2  single-cycle registered acknowledge, never two in a row
  always @* begin
    if (f_past_valid && p_rst_i && rst_i)
      assert (ack_o == (p_wb_acc && !p_ack_o));
  end

  // R3  SPCR / SPER read-back through dat_o (registered one cycle later)
  always @* begin
    if (f_past_valid) begin
      if (p_adr_i == 2'b00) assert (dat_o == p_s_spcr);
      if (p_adr_i == 2'b11) assert (dat_o == p_s_sper);
    end
  end

  // R4  master-mode bit can never be read back as zero
  always @* if (f_past_valid && p_adr_i == 2'b00) assert (dat_o[4]);

  // R5  interrupt only when SPIE was enabled in the previous cycle
  always @* if (f_past_valid && inta_o) assert (p_s_spie);

  // R6  engine disabled => SCK and MOSI idle low
  always @* if (f_past_valid && !p_s_spe) assert (!sck_o && !mosi_o);
`endif

  // ------------------------------------------------------------------
  // FV_XFER : serial data scoreboard (mode 0 pin-level monitor)
  //   Single byte in flight: a second data-register write is excluded
  //   until the received byte has been read back.
  // ------------------------------------------------------------------
`ifdef FV_XFER
  wire push = wb_acc & (adr_i == 2'b10) & ack_o & we_i & s_spe;
  wire pop  = wb_acc & (adr_i == 2'b10) & ack_o & ~we_i;

  reg       tx_valid = 1'b0;
  reg [7:0] tx_byte;
  reg [3:0] nfall = 4'd0;
  reg [7:0] tx_sr, rx_sr, rx_byte;
  reg [1:0] rx_age = 2'd0;      // cycles since last bit, saturating at 3
  reg       rx_valid = 1'b0;

  // falling SCK edge caused by a transfer step (not by SPE going low)
  wire fall = f_past_valid && p_rst_i && p_s_spe &&
              p_sck_o && !sck_o;
  wire [7:0] tx_full = {tx_sr[6:0], p_mosi_o};
  wire [7:0] rx_full = {rx_sr[6:0], p_miso_i};

  always @* if (push) assume (!tx_valid);
`ifdef FV_RXRULE
  // Software contract: the RX data register is only read when a received byte
  // is present.  The core has no empty guard on pop, so an empty-FIFO read
  // moves the read pointer past the entry written by the next transfer.
  always @* if (pop) assume (rx_valid && rx_age == 2'd3);
`endif

  always @(posedge clk) begin
    if (!rst_i || !s_spe) begin
      tx_valid <= 1'b0; nfall <= 4'd0; rx_valid <= 1'b0; rx_age <= 2'd0;
    end else begin
      if (push) begin tx_valid <= 1'b1; tx_byte <= dat_i; end
      if (fall) begin
        tx_sr <= tx_full; rx_sr <= rx_full;
        nfall <= (nfall == 4'd7) ? 4'd0 : nfall + 4'd1;
        if (nfall == 4'd7) begin rx_byte <= rx_full; rx_age <= 2'd0; end
      end
      if (fall && nfall == 4'd7) rx_valid <= 1'b1;
      else if (rx_age != 2'd3) rx_age <= rx_age + 2'd1;
      if (pop && rx_valid && rx_age == 2'd3) begin rx_valid <= 1'b0; tx_valid <= 1'b0; end
    end
  end

  // X1  a transfer is only ever seen for a byte that was written
  always @* if (fall) assert (tx_valid);

  // X2  the 8 bits shifted out equal the byte written (MSB first)
  always @* if (fall && nfall == 4'd7) assert (tx_full == tx_byte);

  // X3  byte read back from the RX FIFO equals the 8 bits sampled on MISO
  always @* if (pop && rx_valid && rx_age == 2'd3) assert (dat_o == rx_byte);

  // X4  (FV_FASTCLK) mid-byte, SCK must toggle again within 3 cycles; a
  //     short transfer (fewer than 8 bits) leaves SCK idle and violates this
`ifdef FV_FASTCLK
  reg [2:0] gap = 3'd0;
  always @(posedge clk) begin
    if (!rst_i || !s_spe || nfall == 4'd0 || fall || (sck_o && !p_sck_o)) gap <= 3'd0;
    else if (gap != 3'd7) gap <= gap + 3'd1;
  end
  always @* if (nfall != 4'd0) assert (gap <= 3'd3);
`endif

  // X5  (FV_ICNT0) an interrupt follows a completed transfer 2 cycles after
  //     the last SCK fall when SPIE is set and the host does not touch
  //     SPCR/SPSR in between (spif -> inta_o pipeline)
`ifdef FV_ICNT0
  always @* if (wb_wr && adr_i == 2'b11) assume (dat_i[7:6] == 2'b00);
  wire host_cfg_wr = wb_wr && (adr_i[1] == 1'b0);
  reg arm1 = 1'b0, arm2 = 1'b0;
  always @(posedge clk) begin
    arm1 <= rst_i && fall && nfall == 4'd7 && s_spie && !host_cfg_wr;
    arm2 <= rst_i && arm1 && s_spie && s_spe && !host_cfg_wr;
  end
  always @* if (arm2) assert (inta_o);
`endif
`endif

  // ------------------------------------------------------------------
  // Reachability covers (confirm the properties are not vacuous)
  // ------------------------------------------------------------------
`ifdef FV_COVER
  always @* begin
    cover (f_past_valid && ack_o && p_wb_wr && p_adr_i == 2'b00);
    cover (f_past_valid && inta_o);
`ifdef FV_XFER
    cover (push);
    cover (fall && nfall == 4'd7);
    cover (pop && rx_valid && rx_age == 2'd3);
`endif
  end
`endif
endmodule

`default_nettype wire
