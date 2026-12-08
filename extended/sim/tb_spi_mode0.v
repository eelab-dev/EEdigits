`timescale 1ns/1ps
// Checks SPI mode 0 (CPOL=0, CPHA=0) against the specification:
//  MOSI must be stable at SCK rising edges; MSB first.  MISO is driven
//  on SCK falling edges and must be captured on rising edges.
module tb;
  reg clk=0, rst=0, cyc=0, stb=0, we=0, miso=0; reg [1:0] adr=0; reg [7:0] dat=0;
  wire [7:0] dato; wire ack, inta, sck, mosi;
  simple_spi_top dut(.clk_i(clk),.rst_i(rst),.cyc_i(cyc),.stb_i(stb),.adr_i(adr),.we_i(we),
    .dat_i(dat),.dat_o(dato),.ack_o(ack),.inta_o(inta),.sck_o(sck),.mosi_o(mosi),.miso_i(miso));
  always #5 clk=~clk;
  task wb(input w, input [1:0] a, input [7:0] d);
    begin
      @(negedge clk); cyc=1; stb=1; we=w; adr=a; dat=d;
      @(negedge clk); while(!ack) @(negedge clk);
      @(negedge clk); cyc=0; stb=0; we=0;
    end
  endtask
  reg [7:0] mosi_bits, miso_src; integer n, nrise;
  initial begin
    miso_src = 8'h3C; n=0; nrise=0; mosi_bits=0;
    #1 rst=0; #20 rst=1; @(negedge clk);
    wb(1,0,8'h40);     // SPE=1, SPR=00 (fastest)
    wb(1,3,8'h00);     // SPER=0
    wb(1,2,8'hA5);     // SPDR: queue 0xA5
    repeat(200) @(posedge clk);
  end
  // on each SCK falling edge, present next MISO bit (MSB first)
  always @(negedge sck) if (nrise < 8) begin miso = miso_src[7-nrise]; end
  // on each SCK rising edge, sample MOSI and count bits
  always @(posedge sck) begin
    mosi_bits = {mosi_bits[6:0], mosi};
    nrise = nrise + 1;
    if (nrise == 8) $display("MOSI bits (MSB first) = %h (expect a5)", mosi_bits);
  end
  initial begin
    #3000;
    $display("RX check:"); wb(0,1,0); $display("SPSR=%h", dato);
    wb(0,2,0); $display("RX byte=%h (expect 3c)", dato);
    $finish;
  end
endmodule
