`timescale 1ns/1ps
// Random single-instruction conformance test of darkriscv (RV32E, 3-stage, FLEXBUZZ) against RV32I semantics.
// After reset: x0=0, x2=8192 (RESETSP), every other register 0.  One instruction executes at "step 18" with PC=0,
// followed by SW rs2,0(x0), which exposes the result on DATAO one step later.
// Class codes: 0 LUI, 1 AUIPC, 2 JAL, 3 JALR, 4 BRANCH, 5 LOAD, 6 STORE, 7 OP-IMM, 8 OP.
module tb;
  reg CLK=0, RES=0, HLT=0; reg [31:0] IDATA=0, DATAI=0;
  wire [31:0] IADDR, DATAO, DADDR; wire [2:0] DLEN; wire RW; wire [3:0] DEBUG;
  darkriscv dut(.CLK(CLK),.RES(RES),.HLT(HLT),.IDATA(IDATA),.IADDR(IADDR),.DATAI(DATAI),.DATAO(DATAO),.DADDR(DADDR),.DLEN(DLEN),.RW(RW),.FINISH_REQ(1'b0),.DEBUG(DEBUG));
  always #5 CLK=~CLK;
  integer seed=42;
  function [31:0] val(input [4:0] r); val = (r==5'd2) ? 32'd8192 : 32'd0; endfunction
  function [31:0] sext12(input [11:0] x); sext12 = {{20{x[11]}}, x}; endfunction

  integer cls; reg [31:0] inst;
  reg [4:0] rd, rs1, rs2; reg [2:0] f3; reg [31:0] r;
  task gen;
    begin
      r = $random(seed); rd=r[4:0]&5'd15; rs1=r[9:5]&5'd15; rs2=r[14:10]&5'd15;
      if (rd==15) rd=1; if (rs1==15) rs1=1; if (rs2==15) rs2=1;   // x15 is not cleared by an external RES (see notes)
      cls = ($random(seed) & 32'h7fffffff) % 9;
      inst = $random(seed);
      case (cls)
        0: begin inst[6:0]=7'b0110111; inst[11:7]=rd; end
        1: begin inst[6:0]=7'b0010111; inst[11:7]=rd; end
        2: begin inst[6:0]=7'b1101111; inst[11:7]=rd; inst[21]=1'b0; end
        3: begin inst[6:0]=7'b1100111; inst[11:7]=rd; inst[19:15]=rs1; inst[14:12]=3'b000; inst[21:20]=2'b00; end
        4: begin inst[6:0]=7'b1100011; inst[19:15]=rs1; inst[24:20]=rs2;
             f3 = ($random(seed)&7); while (f3==2||f3==3) f3=($random(seed)&7);
             inst[14:12]=f3; inst[8]=1'b0; end
        5: begin inst[6:0]=7'b0000011; inst[11:7]=rd; inst[19:15]=rs1;
             f3 = ($random(seed)&7); while (f3==3||f3==6||f3==7) f3=($random(seed)&7);
             inst[14:12]=f3; end
        6: begin inst[6:0]=7'b0100011; inst[19:15]=rs1; inst[24:20]=rs2;
             inst[14:12]=(($random(seed)&32'h7fffffff)%3); end
        7: begin inst[6:0]=7'b0010011; inst[11:7]=rd; inst[19:15]=rs1;
             f3 = ($random(seed)&7); inst[14:12]=f3;
             if (f3==3'b001) inst[31:25]=7'b0000000;
             if (f3==3'b101) inst[31:25]=($random(seed)&1) ? 7'b0100000 : 7'b0000000; end
        8: begin inst[6:0]=7'b0110011; inst[11:7]=rd; inst[19:15]=rs1; inst[24:20]=rs2;
             f3 = ($random(seed)&7); inst[14:12]=f3;
             inst[31:25] = ((f3==3'b000||f3==3'b101) && ($random(seed)&1)) ? 7'b0100000 : 7'b0000000; end
      endcase
    end
  endtask

  reg [31:0] a, b, imm_i, imm_s, imm_b, imm_u, imm_j, exp_rd;
  reg taken; reg signed [31:0] sa, sb, sra;
  task expect_calc;
    reg [4:0] sh;
    begin
      a = val(inst[19:15]); b = val(inst[24:20]); sa=a; sb=b;
      imm_i = sext12(inst[31:20]); imm_s = sext12({inst[31:25],inst[11:7]});
      imm_b = {{19{inst[31]}}, inst[31], inst[7], inst[30:25], inst[11:8], 1'b0};
      imm_u = {inst[31:12], 12'b0};
      imm_j = {{11{inst[31]}}, inst[31], inst[19:12], inst[20], inst[30:21], 1'b0};
      exp_rd = 0; taken = 0;
      case (cls)
        0: exp_rd = imm_u;
        1: exp_rd = 32'd0 + imm_u;
        4: case (inst[14:12])
             3'b000: taken = (a==b);  3'b001: taken = (a!=b);
             3'b100: taken = (sa<sb); 3'b101: taken = (sa>=sb);
             3'b110: taken = (a<b);   3'b111: taken = (a>=b);
           endcase
        7: begin sh = inst[24:20]; sra = sa >>> sh;
             case (inst[14:12])
               3'b000: exp_rd = a + imm_i;
               3'b010: exp_rd = (sa < $signed(imm_i)) ? 1 : 0;
               3'b011: exp_rd = (a < imm_i) ? 1 : 0;      // immediate sign-extended, then compared unsigned
               3'b100: exp_rd = a ^ imm_i;  3'b110: exp_rd = a | imm_i;  3'b111: exp_rd = a & imm_i;
               3'b001: exp_rd = a << sh;
               3'b101: exp_rd = inst[30] ? sra : (a >> sh);
             endcase end
        8: begin sh = b[4:0]; sra = sa >>> sh;
             case (inst[14:12])
               3'b000: exp_rd = inst[30] ? a - b : a + b;
               3'b001: exp_rd = a << sh;
               3'b010: exp_rd = (sa < sb) ? 1 : 0;
               3'b011: exp_rd = (a < b) ? 1 : 0;
               3'b100: exp_rd = a ^ b;
               3'b101: exp_rd = inst[30] ? sra : (a >> sh);
               3'b110: exp_rd = a | b;  3'b111: exp_rd = a & b;
             endcase end
      endcase
    end
  endtask

  integer trial, bad_total=0, nchk=0; integer bad_cls[0:8]; integer ci; integer shown[0:8];
  reg [31:0] sw_inst, ld_data, exp_load, exp_iaddr, iaddr18, seen_daddr, seen_datao;
  reg [2:0] seen_dlen; reg seen_rw; reg ok;
  initial begin
    for (ci=0; ci<9; ci=ci+1) begin bad_cls[ci]=0; shown[ci]=0; end
    @(negedge CLK);
    for (trial=0; trial<30000; trial=trial+1) begin
      gen; expect_calc;
      RES=1; @(negedge CLK); RES=0; IDATA=32'h00000013;
      while (dut.XRES !== 1'b1) @(negedge CLK);                    // wait until the reset is really in effect
      while (!(dut.XRES==0 && dut.FLUSH==1)) @(negedge CLK);       // then until the pipeline is about to run ("step 17")
      DATAI = $random(seed);
      sw_inst = {7'd0, ((cls==0||cls==1||cls==5||cls==7||cls==8) ? inst[11:7] : 5'd2), 5'd0, 3'b010, 5'd0, 7'b0100011};
      IDATA = inst;
      @(negedge CLK);                                   // step 18: the instruction executes
      iaddr18 = IADDR; seen_daddr = DADDR; seen_datao = DATAO; seen_dlen = DLEN; seen_rw = RW;
      DATAI = $random(seed); ld_data = DATAI;           // bus value present at the end of step 18 (load data)
      IDATA = sw_inst;
      @(negedge CLK);                                   // step 19: store of the result / redirected IADDR
      nchk = nchk + 1; ok = 1;
      case (cls)
        0,1,7,8: if (DATAO !== ((inst[11:7]==0) ? 32'd0 : exp_rd) || DLEN !== 3'b100 || RW !== 1'b0) ok = 0;
        4: begin exp_iaddr = taken ? (32'd0 + imm_b) : (iaddr18 + 32'd4);
                 if (IADDR !== exp_iaddr) ok = 0;
                 if (taken) begin if (DLEN !== 3'b000) ok = 0; end else begin if (DLEN !== 3'b100) ok = 0; end end
        2: begin if (IADDR !== (32'd0 + imm_j)) ok = 0; if (DLEN !== 3'b000) ok = 0; end
        3: begin if (IADDR !== ((a + imm_i) & 32'hffff_fffe)) ok = 0; if (DLEN !== 3'b000) ok = 0; end
        5: begin
             if (seen_daddr !== (a + imm_i) || seen_rw !== 1'b1) ok = 0;
             case (inst[13:12]) 2'd0: if (seen_dlen !== 3'b001) ok=0; 2'd1: if (seen_dlen !== 3'b010) ok=0; default: if (seen_dlen !== 3'b100) ok=0; endcase
             case (inst[14:12])
               3'd0: exp_load = {{24{ld_data[7]}},  ld_data[7:0]};
               3'd1: exp_load = {{16{ld_data[15]}}, ld_data[15:0]};
               3'd2: exp_load = ld_data;
               3'd4: exp_load = {24'd0, ld_data[7:0]};
               default: exp_load = {16'd0, ld_data[15:0]};
             endcase
             if (DATAO !== ((inst[11:7]==0) ? 32'd0 : exp_load)) ok = 0;
           end
        6: begin if (seen_daddr !== (a + imm_s) || seen_datao !== b || seen_rw !== 1'b0) ok = 0;
                 case (inst[14:12]) 3'd0: if (seen_dlen !== 3'b001) ok=0; 3'd1: if (seen_dlen !== 3'b010) ok=0; default: if (seen_dlen !== 3'b100) ok=0; endcase end
      endcase
      if (!ok) begin
        bad_total=bad_total+1; bad_cls[cls]=bad_cls[cls]+1;
        if (shown[cls] < 2) begin shown[cls]=shown[cls]+1;
          $display("MISMATCH cls=%0d inst=%h (f3=%0d rs1=x%0d rs2=x%0d rd=x%0d): DATAO=%h IADDR=%h DLEN=%b | exp_rd=%h exp_load=%h taken=%b",
                   cls, inst, inst[14:12], inst[19:15], inst[24:20], inst[11:7], DATAO, IADDR, DLEN, exp_rd, exp_load, taken);
        end
      end
    end
    $display("trials=%0d mismatches=%0d by class: LUI %0d AUIPC %0d JAL %0d JALR %0d BRANCH %0d LOAD %0d STORE %0d OPIMM %0d OP %0d",
             nchk, bad_total, bad_cls[0],bad_cls[1],bad_cls[2],bad_cls[3],bad_cls[4],bad_cls[5],bad_cls[6],bad_cls[7],bad_cls[8]);
    $finish;
  end
endmodule
