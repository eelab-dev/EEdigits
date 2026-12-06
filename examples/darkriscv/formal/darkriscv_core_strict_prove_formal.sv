`default_nettype none

module darkriscv_core_strict_prove_formal;
  (* gclk *) reg clk;

  localparam logic [6:0] OpJal  = 7'b1101111;
  localparam logic [6:0] OpJalr = 7'b1100111;
  localparam logic [6:0] OpBcc  = 7'b1100011;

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
  reg [3:0] settle;

  initial begin
    clk = 1'b0;
    res = 1'b1;
    hlt = 1'b0;
    idata = 32'h0000_0013;
    datai = 32'h0000_0000;
    warmup = 3'd4;
    settle = 4'd0;
  end

  always @($global_clock) clk <= ~clk;

  always @(posedge clk) begin
    if ($initstate) begin
      res <= 1'b1;
      hlt <= 1'b0;
      idata <= 32'h0000_0013;
      datai <= 32'h0000_0000;
      warmup <= 3'd4;
      settle <= 4'd0;
    end else begin
      if (warmup != 3'd0) begin
        warmup <= warmup - 3'd1;
        res <= 1'b1;
      end else begin
        res <= 1'b0;
        if (settle != 4'd15)
          settle <= settle + 4'd1;
      end

      hlt <= $anyseq;
      idata <= $anyseq;
      datai <= $anyseq;
    end
  end

  always @(posedge clk) begin
    if (warmup == 3'd0) begin
      // Stage A assumptions: aligned instruction stream.
      assume(idata[1:0] == 2'b11);

      // Stage B assumptions: remove explicit control-flow ops for linear-flow checks.
      assume(idata[6:0] != OpJal);
      assume(idata[6:0] != OpJalr);
      assume(idata[6:0] != OpBcc);
    end
  end

  always @(posedge clk) begin
    if (warmup == 3'd0) begin
      // Baseline interface safety checks.
      assert((dlen & (dlen - 3'b001)) == 3'b000);
      assert(!(debug[1] && debug[0]));
      assert(rw == !debug[1]);
      if (dlen != 3'b000)
        assert(debug[1] || debug[0]);

      // Strict temporal check #1: halt should freeze fetch address.
      if (!$initstate && $past(hlt))
        assert(iaddr == $past(iaddr));

      // Strict temporal check #2: in steady, non-halt, non-flush windows and
      // under linear-flow assumptions, fetch either holds or advances by one word.
      // This captures 3-stage pipeline fetch behavior without over-constraining
      // every cycle to strictly +4 progression.
      if (!$initstate && settle >= 4'd6 && !debug[3] && !$past(debug[3]) &&
          !hlt && !$past(hlt) && !debug[2] && !$past(debug[2]))
        assert(iaddr == $past(iaddr) || iaddr == $past(iaddr) + 32'd4);

      // Word alignment should always hold for instruction fetch.
      assert(iaddr[1:0] == 2'b00);
    end
  end

  always @(posedge clk) begin
    if (warmup == 3'd0) begin
      cover(!hlt && !debug[2] && !debug[3]);
      cover($past(!hlt && !debug[2] && !debug[3]) &&
            (iaddr == $past(iaddr) + 32'd4));
      cover(hlt && $past(hlt) && (iaddr == $past(iaddr)));
    end
  end
endmodule

`default_nettype wire
