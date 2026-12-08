// SPI clock-rate check: for every legal ESPR/SPR setting (specification 3.5.2, 12 values), enable the core in mode 0, write one byte, and
// measure the SCK period (clk cycles between SCK rising edges) and the transfer length. Expected divide ratios from the specification table.
`timescale 1ns/1ps
module tb_spi_rates;
  reg clk = 0, rst = 0, cyc = 0, stb = 0, we = 0, miso = 0; reg [1:0] adr = 0; reg [7:0] dat = 0;
  wire [7:0] dat_o; wire ack, inta, sck, mosi;
  simple_spi_top dut(.clk_i(clk), .rst_i(rst), .cyc_i(cyc), .stb_i(stb), .adr_i(adr), .we_i(we), .dat_i(dat), .dat_o(dat_o),
                     .ack_o(ack), .inta_o(inta), .sck_o(sck), .mosi_o(mosi), .miso_i(miso));
  always #5 clk = ~clk;
  task wr(input [1:0] a, input [7:0] d); begin
    @(negedge clk); cyc = 1; stb = 1; we = 1; adr = a; dat = d;
    @(posedge clk); while (!ack) @(posedge clk);
    @(negedge clk); cyc = 0; stb = 0; we = 0; end endtask
  integer cnt, i, rises, first, last, errors; reg p_sck; reg [3:0] espr;
  integer expdiv [0:11];
  initial begin
    expdiv[0]=2; expdiv[1]=4; expdiv[2]=16; expdiv[3]=32; expdiv[4]=8; expdiv[5]=64; expdiv[6]=128; expdiv[7]=256;
    expdiv[8]=512; expdiv[9]=1024; expdiv[10]=2048; expdiv[11]=4096; errors = 0;
    repeat (3) @(posedge clk); rst = 1;
    for (i = 0; i < 12; i = i + 1) begin
      espr = i;
      wr(2'b00, 8'h00);                              // SPE = 0: reset FIFOs and state
      wr(2'b11, {6'b000000, espr[3:2]});             // SPER: ESPR
      wr(2'b00, {2'b01, 4'b0000, espr[1:0]});        // SPCR: SPE = 1, mode 0, SPR
      wr(2'b10, 8'hA5);                              // start a transfer
      cnt = 0; rises = 0; first = -1; last = -1; p_sck = sck;
      while (rises < 8 && cnt < 70000) begin
        @(posedge clk); cnt = cnt + 1;
        if (sck && !p_sck) begin rises = rises + 1; if (first < 0) first = cnt; last = cnt; end
        p_sck = sck;
      end
      $display("ESPR/SPR=%b: SCK period = %0d cycles (specification divide-by %0d) %s", espr, (last - first) / 7, expdiv[i],
               ((last - first) / 7 == expdiv[i]) ? "OK" : "MISMATCH");
      if ((last - first) / 7 != expdiv[i]) errors = errors + 1;
      repeat (expdiv[i] + 4) @(posedge clk);         // let the last half period finish
    end
    $display("rates checked: 12, mismatches: %0d", errors);
    $finish;
  end
endmodule
