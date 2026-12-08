`default_nettype none

module simple_spi_top_prove_formal;
  (* gclk *) logic clk_i;

  logic rst_i;
  logic cyc_i;
  logic stb_i;
  logic we_i;
  logic [1:0] adr_i;
  logic [7:0] dat_i;
  logic miso_i;

  logic [7:0] dat_o;
  logic ack_o;
  logic inta_o;
  logic sck_o;
  logic mosi_o;

  simple_spi_top dut (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .cyc_i(cyc_i),
      .stb_i(stb_i),
      .adr_i(adr_i),
      .we_i(we_i),
      .dat_i(dat_i),
      .dat_o(dat_o),
      .ack_o(ack_o),
      .inta_o(inta_o),
      .sck_o(sck_o),
      .mosi_o(mosi_o),
      .miso_i(miso_i)
  );

  initial begin
    clk_i = 1'b0;
    cyc_i = 1'b0;
    stb_i = 1'b0;
    we_i = 1'b0;
    adr_i = 2'b00;
    dat_i = 8'h00;
    miso_i = 1'b0;
    rst_i = 1'b0;
  end
  always #5 clk_i = ~clk_i;

  // Reset pulse: hold reset low for the first cycle, then deassert it.
  always_ff @(posedge clk_i) begin
    if ($initstate) begin
      rst_i <= 1'b0;
    end else begin
      rst_i <= 1'b1;
    end
  end

  always_comb begin
    assert((!rst_i) || (!ack_o));
    assert((!rst_i) || (!inta_o));
    assert((!rst_i) || (!sck_o));
  end
endmodule

`default_nettype wire
