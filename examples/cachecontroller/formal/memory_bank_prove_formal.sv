`default_nettype none

module memory_bank_prove_formal;
  (* gclk *) logic clk;

  logic en;
  logic we;
  logic [2:0] select;
  logic [13:0] addr;
  logic [7:0] di;
  logic tx_valid;
  wire [7:0] do_buf;
  wire [7:0] reg_en_dbg;

  memory_bank dut (
      .CLK(clk),
      .EN(en),
      .WE(we),
      .SELECT(select),
      .ADDR(addr),
      .DI(di),
        .DO_BUF(do_buf),
        .REG_EN_DBG(reg_en_dbg)
  );

  initial begin
    clk = 1'b0;
    en = 1'b0;
    we = 1'b0;
    select = 3'b000;
    addr = 14'h0000;
    di = 8'h00;
    tx_valid = 1'b0;
  end

  always @($global_clock) clk <= ~clk;

  always @(negedge clk) begin
    if (!$initstate) begin
      if (tx_valid) begin
        assert(reg_en_dbg == 8'h00 || reg_en_dbg == 8'hFF ||
               ((reg_en_dbg & (reg_en_dbg - 8'h01)) == 8'h00));
      end

      en <= $anyseq;
      we <= $anyseq;
      select <= $anyseq;
      addr <= $anyseq;
      di <= $anyseq;

      // Legal sequence assumption: read mux select tracks the same bank slice.
      assume(select == addr[2:0]);

      tx_valid <= 1'b1;
    end
  end

  always @(posedge clk) begin
    cover(en && we);
    cover(en && !we);
  end
endmodule

`default_nettype wire
