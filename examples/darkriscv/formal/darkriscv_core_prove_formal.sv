`default_nettype none

module darkriscv_core_prove_formal;
  (* gclk *) reg clk;

  reg res;
  reg hlt;
  reg [31:0] idata;
  reg [31:0] datai;

  wire [31:0] iaddr;
  wire [31:0] datao;
  wire [31:0] daddr;
  wire [2:0] dlen;
  wire rw;
  wire [3:0] debug;

  darkriscv dut (
      .CLK(clk),
      .RES(res),
      .HLT(hlt),
      .IDATA(idata),
      .IADDR(iaddr),
      .DATAI(datai),
      .DATAO(datao),
      .DADDR(daddr),
      .DLEN(dlen),
      .RW(rw),
      .DEBUG(debug)
  );

  reg [2:0] warmup;

  initial begin
    clk = 1'b0;
    res = 1'b1;
    hlt = 1'b0;
    idata = 32'h0000_0013;
    datai = 32'h0000_0000;
    warmup = 3'd4;
  end

  always @($global_clock) clk <= ~clk;

  always @(posedge clk) begin
    if ($initstate) begin
      res <= 1'b1;
      hlt <= 1'b0;
      idata <= 32'h0000_0013;
      datai <= 32'h0000_0000;
      warmup <= 3'd4;
    end else begin
      if (warmup != 3'd0) begin
        warmup <= warmup - 3'd1;
        res <= 1'b1;
      end else begin
        res <= 1'b0;
      end

      hlt <= $anyseq;
      idata <= $anyseq;
      datai <= $anyseq;
    end
  end

  always @(posedge clk) begin
    if (warmup == 3'd0) begin
      // Zero-or-one-hot transfer width coding.
      assert((dlen & (dlen - 3'b001)) == 3'b000);

      // Decode should never mark load and store simultaneously.
      assert(!(debug[1] && debug[0]));

      // In FLEXBUZZ mode RW is the inverse of store decode bit.
      assert(rw == !debug[1]);

      // Any data-length request implies a memory-class operation.
      if (dlen != 3'b000)
        assert(debug[1] || debug[0]);
    end
  end

  always @(posedge clk) begin
    if (warmup == 3'd0) begin
      cover(debug[1]);
      cover(debug[0]);
      cover(dlen == 3'b001);
      cover(dlen == 3'b010);
      cover(dlen == 3'b100);
    end
  end
endmodule

`default_nettype wire
