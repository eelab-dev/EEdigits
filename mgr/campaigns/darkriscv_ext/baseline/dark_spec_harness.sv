// Initial formal harness for the DarkRISCV core (darkriscv.v), written from the RISC-V base ISA (RV32I/RV32E).
//
// SPECIFICATION: the project README (architecture: 3-stage pipeline, 2-clock flush after a taken branch, 16 registers
// with RV32E, reset PC 0, reset SP 8192, FLEXBUZZ data bus with DLEN/RW) and the RISC-V unprivileged ISA, RV32I base
// instructions, which the README names as its reference.  The README itself says csr*, e* and fence* are not implemented.
//
// ONE-INSTRUCTION MICRO-TEST.  After power-on the core clears its registers for 15 cycles (XRES) and then flushes two
// cycles, so the first instruction that really executes is the one presented at step 17 (it executes at step 18, PC = 0).
// The instruction under test `inst` (symbolic, constant over time) is presented at step 17; at step 18 a
// "SW rs2,0(x0)" is presented, which exposes the result of an ALU / LUI / AUIPC / LOAD instruction on DATAO at step 19.
// Register state at that moment is the reset state: x0 = 0, x2 = 8192 (__RESETSP__), every other register 0.
// One BMC step = one clock cycle.  Depth 20 is exactly enough (steps 0..19).
//
// OPTIONAL HEAVIER VARIANT (-DFV_SYMOPS, depth 23): the two source operands are no longer the reset values but two free 32-bit words
// loaded by "LW x3,0(x0)" (step 17) and "LW x4,0(x0)" (step 18); the instruction under test then executes at step 20, reads x3/x4 (rs1=x3,
// rs2=x4 are assumed) and the store follows at step 21.  This exercises signed and unsigned semantics on negative register values,
// which the default operand values (0 and 8192, never negative) cannot.
//
// ASSUMPTIONS (explicit because the spec leaves them open or the core does not implement them)
//   H0  RES = 0 and HLT = 0 (power-on reset only; no wait states); DATAI is free at every step
//   H1  inst is an implemented base opcode: LUI, AUIPC, JAL, JALR, BRANCH, LOAD, STORE, OP-IMM, OP
//   H2  RV32E: rd, rs1, rs2 fields that are used are x0..x15 (bit 4 = 0)
//   H3  legal encodings only: JALR funct3 = 0; branch funct3 not 2/3; load funct3 in {0,1,2,4,5}; store funct3 in {0,1,2};
//       shift-immediate funct7 = 0 (SLLI), 0 or 0100000 (SRLI/SRAI); OP funct7 = 0 (or 0100000 for ADD/SUB and SRL/SRA)
//   H4  control transfers go to 4-byte-aligned targets (the core has no misaligned-fetch exception; JALR does not clear bit 0)
//   H5  FLEXBUZZ contract: the data bus returns the addressed byte/halfword in the low lanes
// ASSERTIONS (from the ISA)
//   I1  LUI, AUIPC, LOAD, OP-IMM, OP: the result written to rd (read back by the store; x0 reads 0) equals the ISA result
//   I2  LOAD: DADDR = rs1 + sext(imm), RW = read, DLEN = access size
//   I3  STORE: DADDR = rs1 + sext(imm), DATAO = rs2, RW = write, DLEN = access size
//   I4  BRANCH: next fetch address = taken ? PC + imm : fall-through; a taken branch squashes the following instruction,
//       a not-taken one does not
//   I5  JAL: next fetch address = PC + imm, following instruction squashed;  JALR: next fetch address = rs1 + imm, squashed
`default_nettype none
module dark_spec_harness (
    input wire        clk,
    input wire [31:0] datai
);
`ifdef FV_SYMOPS
  localparam [4:0] E = 5'd20;        // step at which the instruction under test executes
  localparam SYM = 1;
`else
  localparam [4:0] E = 5'd18;
  localparam SYM = 0;
`endif
  (* anyconst *) reg [31:0] inst;

  reg [4:0] f_step = 5'd0;
  always @(posedge clk) if (f_step != 5'd31) f_step <= f_step + 5'd1;

  // opcode classes
  wire [6:0] opc = inst[6:0];
  wire c_lui   = (opc == 7'b0110111);
  wire c_auipc = (opc == 7'b0010111);
  wire c_jal   = (opc == 7'b1101111);
  wire c_jalr  = (opc == 7'b1100111);
  wire c_br    = (opc == 7'b1100011);
  wire c_load  = (opc == 7'b0000011);
  wire c_store = (opc == 7'b0100011);
  wire c_opimm = (opc == 7'b0010011);
  wire c_op    = (opc == 7'b0110011);
  wire wb_class = c_lui | c_auipc | c_load | c_opimm | c_op;

  wire [2:0] f3 = inst[14:12];
  wire [6:0] f7 = inst[31:25];
  wire [4:0] rd = inst[11:7], rs1 = inst[19:15], rs2 = inst[24:20];

  // ---- assumptions on the instruction (H1-H4)
  always @* begin
    assume (c_lui || c_auipc || c_jal || c_jalr || c_br || c_load || c_store || c_opimm || c_op);   // H1
    if (c_lui || c_auipc || c_jal || c_jalr || c_load || c_opimm || c_op) assume (!rd[4]);           // H2
    if (c_jalr || c_br || c_load || c_store || c_opimm || c_op)           assume (!rs1[4]);
    if (c_br || c_store || c_op)                                          assume (!rs2[4]);
    if (c_jalr)  assume (f3 == 3'b000);                                                              // H3
    if (c_br)    assume (f3 != 3'b010 && f3 != 3'b011);
    if (c_load)  assume (f3 == 3'd0 || f3 == 3'd1 || f3 == 3'd2 || f3 == 3'd4 || f3 == 3'd5);
    if (c_store) assume (f3 == 3'd0 || f3 == 3'd1 || f3 == 3'd2);
    if (c_opimm && f3 == 3'b001) assume (f7 == 7'b0000000);
    if (c_opimm && f3 == 3'b101) assume (f7 == 7'b0000000 || f7 == 7'b0100000);
    if (c_op) assume (f7 == 7'b0000000 || (f7 == 7'b0100000 && (f3 == 3'b000 || f3 == 3'b101)));
    if (c_br)   assume (inst[8] == 1'b0);                                                            // H4: imm[1] = 0
    if (c_jal)  assume (inst[21] == 1'b0);
    if (c_jalr) assume (inst[21:20] == 2'b00);
  end

  always @* if (SYM) begin                                                   // FV_SYMOPS: operands come from x3 and x4
    if (c_jalr || c_br || c_load || c_store || c_opimm || c_op) assume (rs1 == 5'd3);
    if (c_br || c_store || c_op) assume (rs2 == 5'd4);
    if (c_jalr) assume (((ldA + imm_i) & 32'd3) == 32'd0);                  // H4 for a symbolic JALR base
  end

  // ---- the instruction stream: inst at step 17, SW at step 18, NOPs otherwise
  wire [4:0]  sw_rs2  = wb_class ? rd : 5'd2;
  wire [31:0] sw_inst = {7'd0, sw_rs2, 5'd0, 3'b010, 5'd0, 7'b0100011};      // sw sw_rs2, 0(x0)
  wire [31:0] lw_x3 = {12'd0, 5'd0, 3'b010, 5'd3, 7'b0000011};               // lw x3,0(x0)
  wire [31:0] lw_x4 = {12'd0, 5'd0, 3'b010, 5'd4, 7'b0000011};               // lw x4,0(x0)
  wire [31:0] idata   = (f_step == E - 5'd1) ? inst : (f_step == E) ? sw_inst :
                        (SYM && f_step == 5'd17) ? lw_x3 : (SYM && f_step == 5'd18) ? lw_x4 : 32'h00000013;

  wire [31:0] iaddr, datao, daddr;
  wire [2:0]  dlen;
  wire        rw;
  wire [3:0]  debug;
  darkriscv dut (.CLK(clk), .RES(1'b0), .HLT(1'b0), .IDATA(idata), .IADDR(iaddr), .DATAI(datai),
                 .DATAO(datao), .DADDR(daddr), .DLEN(dlen), .RW(rw), .DEBUG(debug));

  // history: fetch addresses and data-bus value of the previous step
  reg [31:0] p1 = 32'd0, p2 = 32'd0, p3 = 32'd0, datai_q = 32'd0;
  always @(posedge clk) begin p1 <= iaddr; p2 <= p1; p3 <= p2; datai_q <= datai; end
  // p3 at step 19 = IADDR(16) = PC of the instruction executing at step 18; p1 at step 19 = IADDR(18)

  reg [31:0] ldA = 32'd0, ldB = 32'd0;                       // free words loaded into x3 and x4 (FV_SYMOPS)
  always @(posedge clk) begin if (f_step == 5'd18) ldA <= datai; if (f_step == 5'd19) ldB <= datai; end

  // ---- ISA reference
  function [31:0] rv(input [4:0] r);                 // register file right after the reset sequence
    rv = (r[3:0] == 4'd2) ? 32'd8192 : 32'd0;
  endfunction
  wire [31:0] a = SYM ? ldA : rv(rs1), b = SYM ? ldB : rv(rs2);
  wire signed [31:0] sa = a, sb = b;
  wire [31:0] imm_i = {{20{inst[31]}}, inst[31:20]};
  wire [31:0] imm_s = {{20{inst[31]}}, inst[31:25], inst[11:7]};
  wire [31:0] imm_b = {{19{inst[31]}}, inst[31], inst[7], inst[30:25], inst[11:8], 1'b0};
  wire [31:0] imm_u = {inst[31:12], 12'b0};
  wire [31:0] imm_j = {{11{inst[31]}}, inst[31], inst[19:12], inst[20], inst[30:21], 1'b0};

  // arithmetic right shifts in their own signed wires: inside a conditional with an unsigned branch they would be evaluated unsigned
  wire signed [31:0] sra_i = sa >>> inst[24:20];
  wire signed [31:0] sra_r = sa >>> b[4:0];
  reg [31:0] alu_i, alu_r, ld_ext, exp_wb;
  reg        taken;
  always @* begin
    case (f3)                                                             // OP-IMM
      3'b000: alu_i = a + imm_i;
      3'b010: alu_i = (sa < $signed(imm_i)) ? 32'd1 : 32'd0;
      3'b011: alu_i = (a < imm_i) ? 32'd1 : 32'd0;                        // imm sign-extended, compared unsigned
      3'b100: alu_i = a ^ imm_i;
      3'b110: alu_i = a | imm_i;
      3'b111: alu_i = a & imm_i;
      3'b001: alu_i = a << inst[24:20];
      default: alu_i = inst[30] ? sra_i : (a >> inst[24:20]);
    endcase
    case (f3)                                                             // OP
      3'b000: alu_r = inst[30] ? (a - b) : (a + b);
      3'b001: alu_r = a << b[4:0];
      3'b010: alu_r = (sa < sb) ? 32'd1 : 32'd0;
      3'b011: alu_r = (a < b) ? 32'd1 : 32'd0;
      3'b100: alu_r = a ^ b;
      3'b110: alu_r = a | b;
      3'b111: alu_r = a & b;
      default: alu_r = inst[30] ? sra_r : (a >> b[4:0]);
    endcase
    case (f3)                                                             // LOAD, data bus value of step 18
      3'd0:    ld_ext = {{24{datai_q[7]}},  datai_q[7:0]};
      3'd1:    ld_ext = {{16{datai_q[15]}}, datai_q[15:0]};
      3'd2:    ld_ext = datai_q;
      3'd4:    ld_ext = {24'd0, datai_q[7:0]};
      default: ld_ext = {16'd0, datai_q[15:0]};
    endcase
    exp_wb = c_lui ? imm_u : c_auipc ? (p3 + imm_u) : c_load ? ld_ext : c_opimm ? alu_i : alu_r;
    case (f3)                                                             // BRANCH
      3'b000: taken = (a == b);
      3'b001: taken = (a != b);
      3'b100: taken = (sa < sb);
      3'b101: taken = (sa >= sb);
      3'b110: taken = (a < b);
      default: taken = (a >= b);
    endcase
  end
  wire [2:0] exp_dlen = (f3[1:0] == 2'd0) ? 3'b001 : (f3[1:0] == 2'd1) ? 3'b010 : 3'b100;

  // ---- assertions
  always @* begin
    if (f_step == E) begin
      if (c_load)  assert (daddr == a + imm_i && rw && dlen == exp_dlen);                       // I2
      if (c_store) assert (daddr == a + imm_s && datao == b && !rw && dlen == exp_dlen);        // I3
    end
    if (f_step == E + 5'd1) begin
      if (wb_class) assert (datao == ((rd == 5'd0) ? 32'd0 : exp_wb) && dlen == 3'b100 && !rw); // I1
      if (c_br) begin                                                                           // I4
        assert (iaddr == (taken ? (p3 + imm_b) : (p1 + 32'd4)));
        assert (dlen == (taken ? 3'b000 : 3'b100));
      end
      if (c_jal)  assert (iaddr == p3 + imm_j && dlen == 3'b000);                               // I5
      if (c_jalr) assert (iaddr == ((a + imm_i) & 32'hffff_fffe) && dlen == 3'b000);
    end
  end

`ifdef FV_COVER
  always @* begin
    cover (f_step == E + 5'd1 && c_lui   && rd != 5'd0);
    cover (f_step == E + 5'd1 && c_auipc && rd != 5'd0);
    cover (f_step == E + 5'd1 && c_load  && rd != 5'd0);
    cover (f_step == E + 5'd1 && c_opimm && rd != 5'd0);
    cover (f_step == E + 5'd1 && c_op    && rd != 5'd0);
    cover (f_step == E && c_store);
    cover (f_step == E + 5'd1 && c_br && taken);
    cover (f_step == E + 5'd1 && c_br && !taken);
    cover (f_step == E + 5'd1 && c_jal);
    cover (f_step == E + 5'd1 && c_jalr);
    cover (f_step == E + 5'd1 && c_opimm && f3 == 3'b011 && a != 32'd0 && inst[31]);   // SLTIU, non-zero source, negative immediate
    cover (f_step == E + 5'd1 && c_op && f3 == 3'b101 && inst[30] && a != 32'd0);       // SRA on a non-zero value
  end
`endif
endmodule
`default_nettype wire
