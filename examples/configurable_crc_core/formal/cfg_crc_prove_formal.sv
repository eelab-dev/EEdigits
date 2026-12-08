`default_nettype none

module cfg_crc_prove_formal;
  localparam int DATW = 6;
  localparam logic [DATW - 1:0] COFF = 6'b10_0101;

  (* gclk *) logic clk;
  logic rst;
  logic rst_syn;
  logic crc_en;
  logic dat_i;
  logic [DATW - 2:0] dat_o;

  cfg_crc #(
      .datw(DATW),
      .coff(COFF)
  ) dut (
      .clk(clk),
      .rst(rst),
      .rst_syn(rst_syn),
      .crc_en(crc_en),
      .dat_i(dat_i),
      .dat_o(dat_o)
  );

  function automatic logic [DATW - 2:0] crc_step(
      input logic [DATW - 2:0] state_in,
      input logic data_in
  );
    logic lsb;
    logic [DATW - 2:0] next_state;
    int idx;
    begin
      lsb = data_in ^ state_in[DATW - 2];
      next_state[0] = lsb;
      for (idx = 0; idx <= DATW - 3; idx = idx + 1) begin
        if (COFF[idx + 1])
          next_state[idx + 1] = state_in[idx] ^ lsb;
        else
          next_state[idx + 1] = state_in[idx];
      end
      crc_step = next_state;
    end
  endfunction

  initial begin
    clk = 1'b0;
    rst = 1'b1;
    rst_syn = 1'b0;
    crc_en = 1'b0;
    dat_i = 1'b0;
  end

  always #5 clk = ~clk;

  always_ff @(posedge clk) begin
    if ($initstate) begin
      rst <= 1'b1;
    end else begin
      rst <= 1'b0;
    end
  end

  always_ff @(posedge clk) begin
    if (!$initstate) begin
      rst_syn <= $anyseq;
      crc_en <= $anyseq;
      dat_i <= $anyseq;
    end
  end

  always_ff @(posedge clk) begin
    if (!$initstate && $past(rst || rst_syn)) begin
      assert(dat_o == '0);
    end

    if (!$initstate && !$past(rst || rst_syn) && $past(crc_en)) begin
      assert(dat_o == crc_step($past(dat_o), $past(dat_i)));
    end

    if (!$initstate && !$past(rst || rst_syn) && !$past(crc_en)) begin
      assert(dat_o == $past(dat_o));
    end
  end

  always_ff @(posedge clk) begin
    cover(!rst && !rst_syn && crc_en);
  end
endmodule

`default_nettype wire
