`default_nettype none

module darksocv_obs_prove_formal;
  (* gclk *) reg xclk;
  reg xres;
  reg uart_rxd;

  wire uart_txd;
  wire [3:0] led;
  wire [3:0] debug;
  wire formal_wr_obs;
  wire formal_rd_obs;
  wire [31:0] formal_daddr_obs;
  wire [31:0] formal_datao_obs;

  darksocv soc (
      .XCLK(xclk),
      .XRES(xres),
      .UART_RXD(uart_rxd),
      .UART_TXD(uart_txd),
      .LED(led),
        .DEBUG(debug),
        .FORMAL_WR_OBS(formal_wr_obs),
        .FORMAL_RD_OBS(formal_rd_obs),
        .FORMAL_DADDR_OBS(formal_daddr_obs),
        .FORMAL_DATAO_OBS(formal_datao_obs)
  );

  reg [3:0] warmup;

  initial begin
    xclk = 1'b0;
    xres = 1'b1;
    uart_rxd = 1'b1;
    warmup = 4'd8;
  end

  always @($global_clock) xclk <= ~xclk;

  always @(posedge xclk) begin
    if ($initstate) begin
      xres <= 1'b1;
      uart_rxd <= 1'b1;
      warmup <= 4'd8;
    end else begin
      if (warmup != 4'd0) begin
        warmup <= warmup - 4'd1;
        xres <= 1'b1;
      end else begin
        xres <= 1'b0;
      end
      uart_rxd <= $anyseq;
    end
  end

  wire led_wr = formal_wr_obs && formal_daddr_obs[31] && (formal_daddr_obs[3:0] == 4'b1000);

  always @(posedge xclk) begin
    if (warmup == 4'd0) begin
      // Observable handshake: no simultaneous read/write requests.
      assert(!(debug[1] && debug[0]));

      // LED should only change on its mapped IO write operation.
      if (!$initstate && (led != $past(led)))
        assert(led_wr);

      // On a LED write, LED mirrors low nibble of write data.
      if (led_wr)
        assert(led == formal_datao_obs[3:0]);
    end
  end

  always @(posedge xclk) begin
    if (warmup == 4'd0) begin
      cover(debug[1]);
      cover(debug[0]);
      cover(led_wr);
    end
  end
endmodule

`default_nettype wire
