`timescale 1ns/1ps
// Timeline of darkriscv (3-stage, RV32E, FLEXBUZZ) after power-on: when does XRES drop, when does an instruction
// presented on IDATA execute, and where do its effects show on the ports.
module tb;
  reg CLK=0, RES=0, HLT=0; reg [31:0] IDATA=0, DATAI=0;
  wire [31:0] IADDR, DATAO, DADDR; wire [2:0] DLEN; wire RW; wire [3:0] DEBUG;
  darkriscv dut(.CLK(CLK),.RES(RES),.HLT(HLT),.IDATA(IDATA),.IADDR(IADDR),.DATAI(DATAI),.DATAO(DATAO),.DADDR(DADDR),.DLEN(DLEN),.RW(RW),.FINISH_REQ(1'b0),.DEBUG(DEBUG));
  always #5 CLK=~CLK;
  integer cyc=0;
  always @(posedge CLK) cyc<=cyc+1;
  // instruction schedule: ADDI x5,x0,0x123 ; then SW x5,0(x0)
  localparam ADDI_X5 = 32'h12300293;   // addi x5, x0, 0x123
  localparam SW_X5   = 32'h00502023;   // sw   x5, 0(x0)
  always @(negedge CLK) begin
    IDATA <= 32'h00000013;             // nop (addi x0,x0,0)
    if (cyc==22) IDATA <= ADDI_X5;
    if (cyc==23) IDATA <= SW_X5;
  end
  always @(negedge CLK) if (cyc<=30)
    $display("cyc=%0d XRES=%b FLUSH=%0d IDATA=%h | DADDR=%h DATAO=%h DLEN=%b RW=%b IADDR=%h", cyc, dut.XRES, dut.FLUSH, IDATA, DADDR, DATAO, DLEN, RW, IADDR);
  initial begin #400; $finish; end
endmodule
