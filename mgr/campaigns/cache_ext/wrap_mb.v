// Wrapper with the original (unmutated) port widths, used to compare baseline and port-widened mutants after flattening.
module wrap(input CLK, EN, WE, input [2:0] SELECT, input [13:0] ADDR, input [7:0] DI, output [7:0] DO_BUF, output [7:0] REG_EN_DBG);
  memory_bank dut(.CLK(CLK), .EN(EN), .WE(WE), .SELECT(SELECT), .ADDR(ADDR), .DI(DI), .DO_BUF(DO_BUF), .REG_EN_DBG(REG_EN_DBG));
endmodule
