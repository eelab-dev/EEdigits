// Spec-derived formal harness for simple_spi_top (OpenCores SPI core datasheet rev 0.1).
// Clause numbers (e.g. "3.2.3") refer to simple_spi.pdf.
//
// Assumptions (A-side) describe the legal bus/slave environment:
//   W0  reset is low for the first two steps, then high (datasheet 2.1.2)
//   W1  stb implies cyc; no bus activity during reset; a request is held
//       until acknowledged (classic WISHBONE master, datasheet 2.1.4-2.1.5)
//   W2  reserved ESPR = 11xx is never written (datasheet 3.5.2 NOTE)
//   W3  workload choice: mode 0 (CPOL=CPHA=0); any legal ESPR/SPR rate
//       [v4: was ESPR=00, SPR in {00,01}; v3: was SPR=00]
//   W4  one byte in flight; the host reads each received byte before the next
//       write and only writes while SPE=1 (avoids FIFO overrun, datasheet 3.4.2)
//   W5  the RX buffer is only read when a received byte is present (the
//       datasheet does not define reads of an empty buffer); v4: the byte is
//       present from half an SCK period + 2 cycles after the 8th rise (4.2.2)
//   W6  MISO is a slave that changes only while SCK is low (datasheet 2.2.3)
//   W7  SPCR/SPER are not written while a byte is in flight, i.e. from the
//       SPDR write until the received byte is in the RX buffer (the datasheet
//       does not define a rate change during a transfer)          [v4]
//
// Assertions (G-side) are the spec clauses in scope:
//   A1  ack/sck/mosi are low after reset                         (2.1.2)
//   A2  reset values of SPCR, SPSR, SPER read back                (3.2, 3.3, 3.5)  [v2: full SPSR byte]
//   A3  SPCR and SPER read back what the host wrote              (3.2, 3.5)
//   A4  MSTR bit reads as 1                                       (3.2.3)
//   A5  interrupt only when SPIE was set                          (3.2.1, 3.3.1)
//   A6  disabled core (SPE=0) keeps SCK and MOSI low             (3.2.2)
//   A7a MOSI carries the written byte MSB first, one bit per SCK rise (4.1)
//   A7b a read of the RX buffer returns the byte received on MISO (4.2.2)
//   A8  progress: an accepted SPDR write completes its 8th SCK rise within
//       8 SCK periods + half a period (tail of the previous byte) + 4 cycles,
//       for the rate in effect                                   (3.5.2, 4.2.1)  [v2; v3, v4: rate-dependent]
//   A9  SPIF clear: after SPSR is written with bit 7 set, SPIF reads 0 until
//       the next transfer                                        (3.3.1)  [v4]
//   A10 SCK period: within a transfer, consecutive SCK toggles are exactly half
//       the datasheet divide ratio apart                         (3.5.2)  [v4]
// RTL: run with -D SPI_RATE_FIX (simple_spi_top.v clock-divider table fixed to datasheet 3.5.2).
// Out of scope in this harness (stated in the paper): CPOL/CPHA = 1 modes,
// ICNT interrupt counts,
// SPSR WCOL/FIFO-full flags, read-buffer overrun, multi-byte FIFO occupancy.
`default_nettype none

module spi_spec_harness (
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
  // Step counter (saturates at 3) and previous-step registers
  // ------------------------------------------------------------------
  reg [1:0] f_step = 2'd0;
  always @(posedge clk) if (f_step != 2'd3) f_step <= f_step + 2'd1;

  reg       p_rst, p_ack, p_sck, p_miso, p_cyc, p_stb, p_we, p_pop;
  reg [1:0] p_adr;
  reg [7:0] p_dat, p_m_spcr, p_m_sper, p_rx;

  wire wb_acc = cyc_i & stb_i;
  wire wb_wr  = wb_acc & we_i;
  wire wb_rd  = wb_acc & ~we_i;

  // ------------------------------------------------------------------
  // Reference model of the host-visible registers (datasheet 3.2, 3.5)
  // ------------------------------------------------------------------
  reg [7:0] m_spcr = 8'h10;
  reg [7:0] m_sper = 8'h00;
  wire      m_spe  = m_spcr[6];

  always @(posedge clk) begin
    if (!rst_i) begin
      m_spcr <= 8'h10;
      m_sper <= 8'h00;
    end else if (wb_wr) begin
      if (adr_i == 2'b00) m_spcr <= dat_i | 8'h10;   // MSTR forced to 1 (3.2.3)
      if (adr_i == 2'b11) m_sper <= dat_i;
    end
  end

  // ------------------------------------------------------------------
  // Transfer scoreboard for one byte in flight
  // ------------------------------------------------------------------
  // ack_o has no defined value before the first reset step, so gate on f_step
  wire push = (f_step >= 2'd2) & wb_wr & (adr_i == 2'b10) & ack_o;   // SPDR write accepted
  wire pop  = (f_step >= 2'd2) & wb_rd & (adr_i == 2'b10) & ack_o;   // RX buffer read accepted
  wire rise = sck_o & ~p_sck;                        // SCK rising edge this step

  reg       tx_pend = 1'b0;
  reg [7:0] tx_byte;
  reg [2:0] nb = 3'd0;                               // SCK rises seen in this byte
  reg [7:0] rx_sh;
  reg [7:0] rx_byte;
  reg       rx_flag = 1'b0;
  reg [11:0] rx_age = 12'd0;                        // v4: 12 bits (was 2)
  wire      rx_complete = rise & tx_pend & (nb == 3'd7);
  // v4: rate in effect = {ESPR, SPR} from the register model, datasheet 3.5.2 divide ratio
  wire [3:0]  m_rate = {m_sper[1:0], m_spcr[1:0]};
  reg  [12:0] m_div;
  always @* case (m_rate)
    4'b0000: m_div = 13'd2;    4'b0001: m_div = 13'd4;    4'b0010: m_div = 13'd16;   4'b0011: m_div = 13'd32;
    4'b0100: m_div = 13'd8;    4'b0101: m_div = 13'd64;   4'b0110: m_div = 13'd128;  4'b0111: m_div = 13'd256;
    4'b1000: m_div = 13'd512;  4'b1001: m_div = 13'd1024; 4'b1010: m_div = 13'd2048; default: m_div = 13'd4096;
  endcase
  wire [11:0] m_half = m_div[12:1];
  wire        rx_ok = rx_flag & (rx_age >= m_half + 12'd2);   // byte visible in RX buffer (v4: half a period after the 8th rise)
  reg [15:0] tx_age = 16'd0;                         // v2: cycles since the byte was accepted (v4: 16 bits)
  always @(posedge clk)
    if (!m_spe || push || !tx_pend) tx_age <= 16'd0;
    else if (tx_age != 16'hFFFF)    tx_age <= tx_age + 16'd1;
  // v4: SCK toggle spacing within a transfer
  wire       tog = (sck_o != p_sck);
  reg [11:0] since_tog = 12'd0;                      // steps since the last SCK toggle (saturating)
  reg        tog_seen  = 1'b0;                       // first toggle of the current byte seen
  always @(posedge clk) begin
    since_tog <= tog ? 12'd1 : (since_tog != 12'hFFF ? since_tog + 12'd1 : since_tog);
    if (push || !m_spe) tog_seen <= 1'b0; else if (tog && tx_pend) tog_seen <= 1'b1;
  end
  // v4: SPIF clear-on-write-1 model. SPIF is only expected to stay 0 when no transfer is finishing:
  // it is set at the falling SCK edge after the 8th rise, i.e. up to half a period after rx_complete.
  wire       spsr_wr_clr = (f_step >= 2'd2) & wb_wr & (adr_i == 2'b01) & ack_o & dat_i[7];
  reg [11:0] since_rx = 12'hFFF;                     // steps since the last completed byte (saturating)
  reg        clr_pend = 1'b0, p_clr_pend = 1'b0;
  always @(posedge clk) begin
    since_rx <= rx_complete ? 12'd0 : (since_rx != 12'hFFF ? since_rx + 12'd1 : since_rx);
    if (!m_spe || push) clr_pend <= 1'b0;
    else if (spsr_wr_clr) clr_pend <= !tx_pend && (since_rx >= m_half + 12'd4);
    p_clr_pend <= clr_pend;                          // dat_o is registered: a read sees the clear one step later
  end

  always @(posedge clk) begin
    if (!m_spe) begin                                // SPE cleared resets FIFOs (3.4.1)
      tx_pend <= 1'b0;
      nb      <= 3'd0;
      rx_flag <= 1'b0;
      rx_age  <= 12'd0;
    end else begin
      if (push) begin
        tx_pend <= 1'b1;
        tx_byte <= dat_i;
        nb      <= 3'd0;
      end
      if (rise & tx_pend) begin
        nb    <= nb + 3'd1;
        rx_sh <= {rx_sh[6:0], miso_i};
        if (rx_complete) begin
          tx_pend <= 1'b0;
          rx_byte <= {rx_sh[6:0], miso_i};
          rx_flag <= 1'b1;
          rx_age  <= 12'd0;
        end
      end else if (rx_flag && rx_age != 12'hFFF) begin
        rx_age <= rx_age + 12'd1;
      end
      if (pop) begin
        rx_flag <= 1'b0;
        rx_age  <= 12'd0;
      end
    end
  end

  // ------------------------------------------------------------------
  // Previous-step copies
  // ------------------------------------------------------------------
  always @(posedge clk) begin
    p_rst    <= rst_i;
    p_ack    <= ack_o;
    p_sck    <= sck_o;
    p_miso   <= miso_i;
    p_cyc    <= cyc_i;
    p_stb    <= stb_i;
    p_we     <= we_i;
    p_adr    <= adr_i;
    p_dat    <= dat_i;
    p_m_spcr <= m_spcr;
    p_m_sper <= m_sper;
    p_pop    <= pop;
    p_rx     <= rx_byte;
  end

  // ------------------------------------------------------------------
  // Assumptions (legal environment and workload)
  // ------------------------------------------------------------------
  // W0 reset window
  always @* begin
    if (f_step == 2'd0 || f_step == 2'd1) assume (!rst_i);
    else                                  assume (rst_i);
  end
  // W1 WISHBONE master: strobe needs cycle, no bus traffic in reset,
  //    request held until acknowledged
  always @* begin
    if (stb_i) assume (cyc_i);
    if (!rst_i) assume (!stb_i);
    if (f_step >= 2'd2 && p_cyc && p_stb && !p_ack && !p_rst) begin
      assume (cyc_i && stb_i);
      assume (we_i == p_we);
      assume (adr_i == p_adr);
      assume (dat_i == p_dat);
    end
  end
  // W2 + W3 writes: reserved ESPR never written; mode 0 and fastest rate
  always @* begin
    if (wb_wr && adr_i == 2'b00) assume (dat_i[3:2] == 2'b00);   // v4: mode 0, SPR free
    if (wb_wr && adr_i == 2'b11) assume (dat_i[1:0] != 2'b11);   // v4: any legal ESPR (W2)
    if (wb_wr && (adr_i == 2'b00 || adr_i == 2'b11)) assume (!tx_pend && !(rx_flag && !rx_ok));   // W7 (v4)
  end
  // W4 one byte in flight, SPE on, RX read before next write
  always @* if (wb_wr && adr_i == 2'b10) begin
    assume (m_spe);
    assume (!tx_pend);
    assume (!rx_flag);
  end
  // W5 RX buffer only read when a byte is present
  always @* if (wb_rd && adr_i == 2'b10) assume (rx_ok);
  // W6 MISO only changes while SCK is low
  always @* if (sck_o && f_step >= 2'd1) assume (miso_i == p_miso);

  // ------------------------------------------------------------------
  // Assertions (spec clauses)
  // ------------------------------------------------------------------
  // A1 (2.1.2) reset clears the acknowledge; SCK and MOSI idle after reset
  always @* if (f_step >= 2'd1 && !p_rst) assert (!ack_o);
  always @* if (f_step >= 2'd2 && !p_rst) assert (!sck_o && !mosi_o);

  // A2 (3.2, 3.3, 3.5) reset values, observed on the bus after two reset steps
  always @* begin
    if (f_step == 2'd2 && p_adr == 2'd0) assert (dat_o == 8'h10);
    if (f_step == 2'd2 && p_adr == 2'd1) assert (dat_o == 8'h05);   // v2: full byte (was bits 3:0)
    if (f_step == 2'd2 && p_adr == 2'd3) assert (dat_o == 8'h00);
  end

  // A3 (3.2, 3.5) registers read back what the host wrote
  always @* begin
    if (f_step >= 2'd2 && p_adr == 2'd0) assert (dat_o == p_m_spcr);
    if (f_step >= 2'd2 && p_adr == 2'd3) assert (dat_o == p_m_sper);
  end

  // A4 (3.2.3) MSTR is always set
  always @* if (f_step >= 2'd2 && p_adr == 2'd0) assert (dat_o[4]);

  // A5 (3.2.1, 3.3.1) interrupt only when SPIE was enabled
  always @* if (f_step >= 2'd2 && inta_o) assert (p_m_spcr[7]);

  // A6 (3.2.2) disabled core keeps SCK and MOSI low
  always @* if (f_step >= 2'd2 && !p_m_spcr[6]) assert (!sck_o && !mosi_o);

  // A7a (4.1) MOSI carries the written byte MSB first, sampled on SCK rise
  always @* if (f_step >= 2'd2 && rise && tx_pend) assert (mosi_o == tx_byte[3'd7 - nb]);

  // A8 (3.5.2, 4.2.1) v2: the transfer of an accepted byte completes within 20 cycles
  always @* if (f_step >= 2'd2 && tx_pend) assert (tx_age <= {m_div, 3'b000} + {4'b0000, m_half} + 16'd4);   // v4

  // A9 (3.3.1) v4: SPIF reads 0 after it was cleared by writing SPSR with bit 7 set, until the next transfer
  always @* if (f_step >= 2'd2 && p_adr == 2'd1 && clr_pend && p_clr_pend) assert (!dat_o[7]);

  // A10 (3.5.2) v4: SCK toggles are m_half cycles apart within a transfer (first toggle excluded: start-up latency)
  always @* if (f_step >= 2'd2 && tx_pend && tog_seen) begin
    if (tog) assert (since_tog == m_half);
    else     assert (since_tog <  m_half);
  end

  // A7b (4.2.2) the read buffer returns the byte received on MISO
  always @* if (f_step >= 2'd3 && p_pop) assert (dat_o == p_rx);

`ifdef FV_COVER
  reg seen_spif = 1'b0;
  always @(posedge clk) if (f_step >= 2'd2 && p_adr == 2'd1 && dat_o[7]) seen_spif <= 1'b1;
  // Reachability: each assertion's trigger must be reachable
  always @* begin
    cover (push);
    cover (rx_complete);
    cover (pop);
    cover ((f_step >= 2'd2) && inta_o);
    cover (rx_complete && m_div == 13'd2);             // v4: completed bytes per rate (A8)
    cover (rx_complete && m_div == 13'd4);
    cover (rx_complete && m_div == 13'd8);
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd2);    // v4: A10 triggers per rate
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd4);
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd8);
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd16);
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd32);
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd64);
    cover (f_step >= 2'd2 && p_adr == 2'd1 && dat_o[7]);                     // v4: SPIF observed set
    cover (f_step >= 2'd2 && p_adr == 2'd1 && clr_pend && p_clr_pend && seen_spif);        // v4: A9 trigger after SPIF was set
    cover (f_step == 2'd2 && p_adr == 2'd1);            // v2: A2 SPSR reset-read trigger
  end
`endif
endmodule

`default_nettype wire
