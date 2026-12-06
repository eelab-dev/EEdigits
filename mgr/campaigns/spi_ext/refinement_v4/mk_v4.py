# Builds refinement_v4/spi_spec_harness.sv from refinement_v3/spi_spec_harness.sv (each edit must match exactly once).
# Run from mgr/campaigns/spi_ext:  python3 refinement_v4/mk_v4.py
src, dst = 'refinement_v3/spi_spec_harness.sv', 'refinement_v4/spi_spec_harness.sv'
s = open(src, newline='').read().replace('\r\n', '\n')


def rep(a, b):
    global s
    assert s.count(a) == 1, a[:70]
    s = s.replace(a, b)


rep("""//   W3  workload choice: mode 0 (CPOL=CPHA=0), ESPR=00 and SPR in {00, 01}
//       (divide by 2 or 4), the same SPR for every SPCR write   [v3: was SPR=00 only]""",
"""//   W3  workload choice: mode 0 (CPOL=CPHA=0); any legal ESPR/SPR rate
//       [v4: was ESPR=00, SPR in {00,01}; v3: was SPR=00]""")

rep("""//   W6  MISO is a slave that changes only while SCK is low (datasheet 2.2.3)
""", """//   W6  MISO is a slave that changes only while SCK is low (datasheet 2.2.3)
//   W7  SPCR/SPER are not written while a byte is in flight, i.e. from the
//       SPDR write until the received byte is in the RX buffer (the datasheet
//       does not define a rate change during a transfer)          [v4]
""")

rep("""//   A8  progress: an accepted SPDR write completes its 8th SCK rise within
//       8 SCK periods plus a 4-cycle start-up allowance: 20 cycles when dividing
//       by 2, 36 cycles when dividing by 4                       (3.5.2, 4.2.1)  [v2, v3: rate-dependent]
// Out of scope in this harness (stated in the paper): CPOL/CPHA = 1 modes,
// SPR/ESPR clock rates other than the fastest, ICNT interrupt counts,""",
"""//   A8  progress: an accepted SPDR write completes its 8th SCK rise within
//       8 SCK periods + half a period (tail of the previous byte) + 4 cycles,
//       for the rate in effect                                   (3.5.2, 4.2.1)  [v2; v3, v4: rate-dependent]
//   A9  SPIF clear: after SPSR is written with bit 7 set, SPIF reads 0 until
//       the next transfer                                        (3.3.1)  [v4]
//   A10 SCK period: within a transfer, consecutive SCK toggles are exactly half
//       the datasheet divide ratio apart                         (3.5.2)  [v4]
// RTL: run with -D SPI_RATE_FIX (simple_spi_top.v clock-divider table fixed to datasheet 3.5.2).
// Out of scope in this harness (stated in the paper): CPOL/CPHA = 1 modes,
// ICNT interrupt counts,""")

rep("""  reg [5:0] tx_age = 6'd0;                           // v2: cycles since the byte was accepted
  always @(posedge clk)
    if (!m_spe || push || !tx_pend) tx_age <= 6'd0;
    else if (tx_age != 6'd63)       tx_age <= tx_age + 6'd1;
  (* anyconst *) reg f_spr0;                         // v3: SPR = {1'b0, f_spr0}, fixed for the run
""", """  // v4: rate in effect = {ESPR, SPR} from the register model, datasheet 3.5.2 divide ratio
  wire [3:0]  m_rate = {m_sper[1:0], m_spcr[1:0]};
  reg  [12:0] m_div;
  always @* case (m_rate)
    4'b0000: m_div = 13'd2;    4'b0001: m_div = 13'd4;    4'b0010: m_div = 13'd16;   4'b0011: m_div = 13'd32;
    4'b0100: m_div = 13'd8;    4'b0101: m_div = 13'd64;   4'b0110: m_div = 13'd128;  4'b0111: m_div = 13'd256;
    4'b1000: m_div = 13'd512;  4'b1001: m_div = 13'd1024; 4'b1010: m_div = 13'd2048; default: m_div = 13'd4096;
  endcase
  wire [11:0] m_half = m_div[12:1];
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
""")

rep("""    if (wb_wr && adr_i == 2'b00) assume (dat_i[3:0] == {3'b000, f_spr0});   // v3
    if (wb_wr && adr_i == 2'b11) assume (dat_i[1:0] == 2'b00);""",
"""    if (wb_wr && adr_i == 2'b00) assume (dat_i[3:2] == 2'b00);   // v4: mode 0, SPR free
    if (wb_wr && adr_i == 2'b11) assume (dat_i[1:0] != 2'b11);   // v4: any legal ESPR (W2)
    if (wb_wr && (adr_i == 2'b00 || adr_i == 2'b11)) assume (!tx_pend && !(rx_flag && !rx_ok));   // W7 (v4)""")

rep("""  always @* if (f_step >= 2'd2 && tx_pend) assert (tx_age <= (f_spr0 ? 6'd35 : 6'd19));   // v3""",
"""  always @* if (f_step >= 2'd2 && tx_pend) assert (tx_age <= {m_div, 3'b000} + {4'b0000, m_half} + 16'd4);   // v4

  // A9 (3.3.1) v4: SPIF reads 0 after it was cleared by writing SPSR with bit 7 set, until the next transfer
  always @* if (f_step >= 2'd2 && p_adr == 2'd1 && clr_pend && p_clr_pend) assert (!dat_o[7]);

  // A10 (3.5.2) v4: SCK toggles are m_half cycles apart within a transfer (first toggle excluded: start-up latency)
  always @* if (f_step >= 2'd2 && tx_pend && tog_seen) begin
    if (tog) assert (since_tog == m_half);
    else     assert (since_tog <  m_half);
  end""")

rep("""    cover (rx_complete && !f_spr0 && tx_age == 6'd16);   // v2/v3: latency probes for A8
    cover (rx_complete && !f_spr0 && tx_age != 6'd16);
    cover (rx_complete &&  f_spr0 && tx_age <= 6'd31);
    cover (rx_complete &&  f_spr0 && tx_age == 6'd32);
    cover (rx_complete &&  f_spr0 && tx_age == 6'd33);
    cover (rx_complete &&  f_spr0 && tx_age >= 6'd34);""",
"""    cover (rx_complete && m_div == 13'd2);             // v4: completed bytes per rate (A8)
    cover (rx_complete && m_div == 13'd4);
    cover (rx_complete && m_div == 13'd8);
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd2);    // v4: A10 triggers per rate
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd4);
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd8);
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd16);
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd32);
    cover (f_step >= 2'd2 && tx_pend && tog_seen && tog && m_div == 13'd64);
    cover (f_step >= 2'd2 && p_adr == 2'd1 && dat_o[7]);                     // v4: SPIF observed set
    cover (f_step >= 2'd2 && p_adr == 2'd1 && clr_pend && p_clr_pend && seen_spif);        // v4: A9 trigger after SPIF was set""")

rep("""`ifdef FV_COVER
  // Reachability""", """`ifdef FV_COVER
  reg seen_spif = 1'b0;
  always @(posedge clk) if (f_step >= 2'd2 && p_adr == 2'd1 && dat_o[7]) seen_spif <= 1'b1;
  // Reachability""")

# v4: W5 rate-aware. The received byte enters the RX FIFO at the end of the transfer, half an SCK period after the 8th rise.
rep("""  reg [1:0] rx_age = 2'd0;""", """  reg [11:0] rx_age = 12'd0;                        // v4: 12 bits (was 2)""")
rep("""  wire      rx_ok = rx_flag & (rx_age >= 2'd2);      // byte visible in RX buffer
""", "")
rep("""  wire [11:0] m_half = m_div[12:1];
""", """  wire [11:0] m_half = m_div[12:1];
  wire        rx_ok = rx_flag & (rx_age >= m_half + 12'd2);   // byte visible in RX buffer (v4: half a period after the 8th rise)
""")
s = s.replace("rx_age  <= 2'd0;", "rx_age  <= 12'd0;")
rep("""      end else if (rx_flag && rx_age != 2'd3) begin
        rx_age <= rx_age + 2'd1;""", """      end else if (rx_flag && rx_age != 12'hFFF) begin
        rx_age <= rx_age + 12'd1;""")
rep("""//   W5  the RX buffer is only read when a received byte is present (the
//       datasheet does not define reads of an empty buffer)""", """//   W5  the RX buffer is only read when a received byte is present (the
//       datasheet does not define reads of an empty buffer); v4: the byte is
//       present from half an SCK period + 2 cycles after the 8th rise (4.2.2)""")

open(dst, 'w', newline='\n').write(s)
print("written", dst)
