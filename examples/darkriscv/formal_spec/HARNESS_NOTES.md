# darkriscv core: initial formal harness from the RISC-V ISA

Frozen: `dark_spec_harness.sv` (sha256 `a5d5d12f...b6c7`), default configuration `dark_spec_bmc_k20.sby` (Yices, k=20) and the optional symbolic-operand
variant `dark_spec_symops_bmc_k23.sby` (`-DFV_SYMOPS`, k=23). Pristine copies (your sweeps edit the other files in place):
`dark_spec_bmc_k20_frozen_yices.sby`, `dark_spec_symops_bmc_k23_frozen_yices.sby`.
Golden runs (Yices, one run each, with the RTL fix defined): default k=20 PASS 4 s; symops k=23 PASS 7 s. Covers: 12/12 reachable in both (steps 18/19 and 20/21).
Without the fix (`dark_spec_nofix_bmc_k20.sby`, `dark_spec_symops_nofix_bmc_k23.sby`) both FAIL in 3-4 s on the SLTIU assertion (see section 4).

## 1. Reference
- README.md of the project (architecture: 2/3-stage pipeline, FLUSH after a taken branch, RV32E option, reset PC 0, reset SP 8192, FLEXBUZZ bus) and the RISC-V
  unprivileged ISA, RV32I base, which the README names as its reference ([1], "implements most of RV32I (missing csr*, e* and fence*)").
- Active configuration (rtl/config.vh): `__3STAGE__`, `__RV32E__`, `__FLEXBUZZ__`, `__PERFMETER__` (simulation only); not active: threading, MAC, RMW, harvard.
- The old harness (`formal/darkriscv_core_prove_formal.sv`, earlier session) only checked interface shape (DLEN one-hot, DEBUG exclusivity, RW == !DEBUG[1]); it
  says nothing about what instructions do, so it was not reused.

## 2. Checks on the RTL
iverilog and Yosys elaborate cleanly; Verible: only style findings. Timeline measured in simulation (`extended/sim/tb_dark_timeline.v`): XRES stays 1 for 15 cycles after
power-on (registers cleared one per cycle, x2 gets 8192), FLUSH counts 2,1,0, so the first executing instruction is the one presented at step 17 (executes at step 18, PC 0).
Dependent instructions work back to back (no interlock); a store presented one step after an ALU instruction shows the result on DATAO one step later. This is why depth 20
is the smallest depth that fits "instruction + store", and why k=20 can only hold ONE instruction of work.
Conformance simulation (`extended/sim/tb_dark_isa.v`, 30000 random single instructions across 9 classes against a golden RV32I model): 20 mismatches, all SLTIU with a negative
immediate; with the fix, 0 mismatches.

## 3. Harness design
One-instruction micro-test: a symbolic instruction (`anyconst`) executes at step 18 with the reset register state (x0 = 0, x2 = 8192, others 0); a "SW" at step 18 exposes
ALU/LUI/AUIPC/LOAD results on DATAO at step 19; loads/stores are checked at step 18 on DADDR/DATAO/DLEN/RW; branches/jumps at step 19 on IADDR and on squashing of the next
instruction. Assumptions H0-H5 (power-on reset only, implemented opcodes only, RV32E registers, legal encodings, aligned control-transfer targets, FLEXBUZZ bus contract) are
listed in the harness header. `FV_SYMOPS`: operands come from two free words loaded by LW (rs1 = x3, rs2 = x4), instruction executes at step 20, depth 23.

## 4. DUT finding and fix (the only RTL change)
SLTIU: the RV32I spec sign-extends the immediate and then compares unsigned. The core compared against the zero-extended immediate (`U2REGX = XMCC ? UIMM : U2REG`).
Counterexample found by the formal run: `sltiu` with rs1 = x2 (8192) and immediate -2040 (inst 0x80813693): spec 1, core 0. Fix, guarded by `DARKRISCV_SLTIU_FIX`
in rtl/darkriscv.v: `U2REGX = XMCC ? SIMM : U2REG`. U2REGX is also used by SUB/BLTU (register path, unaffected) and by shifts (only bits [4:0], identical). The default build (macro not
defined) is unchanged; the frozen `.sby` files define the macro. The unfixed variants are kept as evidence.

## 5. Iteration log
1. Simulation with an external RES pulse produced many mismatches involving x15: an external RES does not clear x15 (XRES lags RESMODE by one cycle, so the first reset
   count, 15, is not applied to the register file); at power-on (what the formal model uses) all registers are cleared. This is an RTL observation, not fixed, and avoided by H0 (RES = 0).
2. First formal run of the unfixed RTL: FAIL on SLTIU in 3 s (expected). With the fix: PASS.
3. FV_SYMOPS first failed even with the fix: my reference computed `$signed(a) >>> shamt` inside a conditional with an unsigned branch, which Verilog evaluates unsigned (logical shift).
   The DUT output (0xffa51964 for 0xa5196480 >>> 8) was correct. Fixed in the harness (separate signed wires `sra_i`, `sra_r`) and in the simulation testbench. The light harness had not
   noticed because its operand values (0 and 8192) are never negative.
4. Sanity controls (not a mutation study): wrong ADDI expectation fails (default); BLT replaced by <= in the RTL fails the branch assertion (default); a logical-shift expectation for
   SRAI fails in the symops variant (it passed in the default variant for the reason in item 3, which is a coverage limit of the default variant).

## 6. Not covered
Default variant: signed/unsigned behaviour on register operands (values are 0 or 8192); link values of JAL/JALR (the following store is squashed); register-to-register hazards; more than one instruction.
Both: CSR/fence/MAC/threading, interrupts, wait states (HLT), external RES, misaligned targets and accesses, the full 16x32-bit register file contents, instruction sequences.

## 7. Structural metrics (real pipeline, scratch copy; top = darkriscv)
D_A 0.253, D_M 0.422, W 21 (W_norm 0.328), D_R 1024 bits (D_R_norm 0.001; the two 16x32-bit register files), I_C 0.047, CHI_NORM 0.319, 154 logic cells.
Selector: Yices through rule 2 (D_M > 0.35).
