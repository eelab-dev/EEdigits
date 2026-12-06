// One Wishbone master, released I2C lines (no external slave or clock stretching).
// Each active transaction holds its address, data and controls for both bus beats.
module repair_i2c;
  (* gclk *) reg clk;
  reg [8:0] tick = 0;
  always @(posedge clk) tick <= tick + 1'b1;
  wire reset = tick == 0;
  wire [6:0] slot = tick[8:2];
  wire request = !reset && slot != 0 && (tick[1:0] < 2);
  reg [2:0] address;
  reg [7:0] data;
  reg write;
  always @* begin
    address = 4;
    data = 0;
    write = 0;
    case (slot)
      1: address = 0; // Read reset prescaler and control before enabling the core.
      2: address = 1;
      3: address = 2;
      4: begin address = 0; write = 1; data = 3; end
      5: begin address = 1; write = 1; data = 0; end
      6: address = 0;
      7: address = 1;
      8: begin address = 2; write = 1; data = 8'hc0; end
      9: address = 2;
      10: begin address = 3; write = 1; data = 8'ha2; end
`ifdef FULL_TRANSFER
      11: address = 4; // Check that a write to TXR alone has not started a transfer.
      12: begin address = 4; write = 1; data = 8'h90; end
`else
      11: begin address = 4; write = 1; data = 8'h90; end // START and write
`endif
      default: ; // Poll the status register.
    endcase
  end
  wire [7:0] read_data;
  wire ack, irq, scl_o, sda_o, scl_release, sda_release;
  i2c_master_top_formal dut (
    .wb_clk_i(clk), .wb_rst_i(reset), .arst_i(!reset), .wb_adr_i(address),
    .wb_dat_i(data), .wb_dat_o(read_data), .wb_cyc_i(request), .wb_stb_i(request),
    .wb_we_i(write), .wb_ack_o(ack), .wb_inta_o(irq),
    .scl_pad_i(scl_release), .sda_pad_i(sda_release), .scl_pad_o(scl_o),
    .sda_pad_o(sda_o), .scl_padoen_o(scl_release), .sda_padoen_o(sda_release)
  );
  always @(posedge clk) begin
    assert(!scl_o && !sda_o);
    if (reset) assert(!irq);
    if (!$initstate) assert(!ack || $past(request && !ack));
    // Design timing guarantees the sampled second beat completes each request.
    if (request && tick[1:0] == 1) assert(ack);
    cover(request && write && ack && address == 4);
    cover(slot >= 12 && request && !write && ack && read_data[1]);
`ifdef FULL_TRANSFER
    cover(slot >= 13 && request && ack && read_data[0] && !read_data[1] && irq);
`endif
  end
`ifdef REVISED
  // OpenCores I2C-Master, sections 3.2.1, 3.2.2 and 3.2.6.
  // Only documented read addresses are sampled, during an acknowledged read.
  always @(posedge clk) begin
    if (request && ack && !write) begin
      case (slot)
        1, 2: assert(read_data == 8'hff);
        3: assert(read_data == 0);
        6: assert(read_data == 3);
        7: assert(read_data == 0);
        9: assert(read_data == 8'hc0);
`ifdef FULL_TRANSFER
        11: assert(!read_data[1]);
`endif
        // At prescale 3, this poll falls within the first byte of this transfer.
        13: assert(read_data[1]);
        default: ;
      endcase
`ifdef FULL_TRANSFER
      // IEN is set; a pending completion interrupt must reach the output.
      if (slot >= 13 && read_data[0]) assert(irq);
`endif
    end
    cover(slot == 13 && request && ack && read_data[1]);
  end
`endif
endmodule
