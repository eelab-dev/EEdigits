`timescale 1ns/1ps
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
      @(negedge clk); // hold stb through the ack-cycle posedge where the core commits
      cyc=0; stb=0; we=0;
    end
  endtask
  reg [7:0] rd; integer i, nsck;
  initial begin
    #1 rst=0; #20 rst=1; @(negedge clk);
    wb(1,0,8'h00);            // SPCR: spe=0 -> keep disabled? write enable below
    wb(1,0,8'h40);            // SPE=1, clock div per SPR=00 (div by 2)
    wb(1,2,8'hA5);            // write 0xA5 to SPDR
    nsck=0; i=0;
    // drive MISO with 0x3C, sampled MSB first on falling-to-rising edges
    fork
      begin : drive
        for (i=7;i>=0;i=i-1) begin
          @(posedge sck); // sample edge? wait for SCK rising then present next bit
          miso = (8'h3C >> i) & 1;
        end
      end
    join_none
    repeat(300) @(posedge clk);
    $display("MOSI bits sampled over transfer: see trace; dat_o after read:");
    wb(0,1,0); $display("SPSR=%h", dato);
    wb(0,2,0); rd=dato; $display("RX read=%h (expected 3C) ", rd);
    wb(0,1,0); $display("SPSR=%h", dato);
    $finish;
  end
  // trace MOSI
  always @(posedge sck) if (inta) $display("t=%0t inta", $time);
endmodule
