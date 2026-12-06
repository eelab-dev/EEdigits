`timescale 1ns / 1ps

module three_to_eight_decoder(d, s, en);
  output reg [7:0] d;
  input [2:0] s;
  input en;

  always @(*) begin
    d = 8'h00;
    if (en)
      d = (8'h01 << s);
  end
endmodule
