# memory_bank (OpenCores DirectMappedCacheController data array): initial formal harness, no usable spec

Frozen: `cache_spec_harness.sv` (sha256 `318482a7...3f48`), `cache_spec_bmc_k20.sby` (Bitwuzla, k=20),
`cache_spec_cover_k20.sby`. Golden run: Bitwuzla k=20, one run, PASS in 12.7 s. Covers: 6/6 reachable (steps 5-6).
Yices did NOT finish on the same file (still on step 18 of 20 after > 17 min; run stopped).
One BMC step is half a clock cycle (k=20 is 10 clock cycles).

## 1. What reference we had
- `DirectMappedCacheController Specifications v0.1.dot` is the OpenCores template. Its only real text:
  "Direct mapped cache with configurable address size, line size and number of cache lines; Non Pipelined
  architecture; No Cache flush". All other text is template placeholder ("[This section describes...]", foo_pad_o, ...).
- Public origin: OpenCores project "cachecontroller" (github.com/freecores/cachecontroller: `doc/` holds only the .dot;
  `rtl/verilog/` holds exactly RAMB16_S8.v, bufif0_8bit.v, eight_to_one_mux_8bit.v, memory_bank.v,
  one_to_eight_demux_8bit.v, t_memory_bank.v). opencores.org and allaboutcircuits could not be fetched.
- `three_to_eight_decoder.v` is NOT in the public repo. The local file is a reconstruction (d = en ? 1<<s : 0). The
  write-data routing (bank k gets DI when ADDR[2:0]==k) depends on it; the harness would expose a wrong reconstruction.
- Other local changes made before this work: fallback `define`s in memory_bank.v, and the debug port REG_EN_DBG.
- So intent is reconstructed from: (a) comments in memory_bank.v ("enable required single bank for normal write",
  "enable all banks for burst read"); (b) the author's t_memory_bank.v (writes then burst reads, no checks);
  (c) structure: ADDR = {row[13:3], bank[2:0]}, 8 banks x 2048 x 8 bit; writes hit one bank; a read enables all 8 banks
  (an 8-byte line) and SELECT picks the byte on DO_BUF.

## 2. Checks on the RTL before writing any harness
- iverilog and Yosys elaborate; Verible: no non-style findings.
- Simulation (`extended/sim/tb_cache_mb.v`): 8 bytes written in one row and read back lane by lane, end-of-memory rows, an
  untouched cell, and WE=1 giving high-Z: 11 checks, 0 errors (after fixing my own testbench: input races, and one
  simulation artifact, see below).
- Simulation artifact: `three_to_eight_decoder` uses `always @(*)`, which does not run at time 0, so decoder outputs stay X
  until their inputs toggle. Yosys treats it as combinational logic; the formal flow is unaffected.

## 3. Decisions
| ID | Choice | Why |
|---|---|---|
| S0 | EN=0 for the first four steps | the formal clock model produces a spurious first edge; first accesses would coincide with the first rising edge |
| S1 | inputs change only at falling edges, otherwise free | RAMs sample on the falling edge, enables on the rising edge; inputs must be stable between |
| S2 | RAM contents arbitrary at start (`-DFORMAL_NO_MEMINIT`) | RTL tweak, see below |
| C1 | data integrity at one adversarial address T (`anyconst`): after T is written, a buffered read of T's row/bank returns the last byte written | one tracked address instead of a full memory model; covers read-after-write, bank and row isolation, lane select |
| C2 | REG_EN_DBG = 0x00 / one-hot(ADDR[2:0]) / 0xFF for EN=0 / write / read | RTL comments |
| out of scope | DO_BUF value when WE=1 (high-Z), timing under reset (none exists), full memory-content equivalence | stated, not checked |

RTL tweak (the only RTL change made for this harness): `RAMB16_S8.v` wraps its zero-initialisation loop in
`ifndef FORMAL_NO_MEMINIT`. Default build and simulation unchanged (testbench rerun after the edit: 0 errors).
Reason: with the zero-initialised model the proof stalled at step 8 on Yices for > 10 min; with arbitrary initial contents
it reached step 18 in under 3 minutes and Bitwuzla finished in 13 s. Arbitrary contents is also the more general claim.

## 4. Iteration log
1. Old harness (`formal/`, earlier session) only checked the debug port REG_EN_DBG; never data. Started fresh in `formal_spec/`.
2. Edge-triggered checks with clk2fflogic failed (C2 false failure): assertions saw post-edge register values, and my
   registered stimulus arrived one step late, i.e. together with the rising edge.
3. Rewrote with no edge-triggered blocks: explicit edge wires, registered previous-step inputs, combinational asserts;
   loaded new inputs while clk is high so they appear at the falling edge. C2-only: Yices PASS in 8 s.
4. C1 with zero-initialised RAM: Yices stalled at step 8 (> 10 min); Bitwuzla and Z3 also stalled (> 1 min at last look).
5. Added `FORMAL_NO_MEMINIT` and `t_known`: Yices reached step 18 in 2:37 then stalled (> 17 min); Bitwuzla PASS 13 s.
6. Sanity controls on Bitwuzla (not part of the mutation study): C1 expectation XOR 0x01 fails immediately; swapping two
   mux lanes (`3'b001: mux_in[15:8]` -> `[23:16]`) fails C1. So the passing harness does check the read data.

## 5. Solver observation (k=20, same frozen harness)
Bitwuzla 12.7 s (PASS). Yices: not finished after > 17 min. The selector picks Yices (rule 2: D_M 0.68 > 0.35).
Earlier harness by the previous session (REG_EN_DBG checks only, zero-initialised RAM, depth 80 half-cycles, 120 s cap;
numbers from formal_experiments_spi_to_cachecontroller.md, not re-measured here): Yices 18.3 s / 10.7 s, Bitwuzla 35.9 s / 16.9 s,
Z3 timeout, CVC5 timeout / 108 s. Same RTL, different property: the winner flips from Yices to Bitwuzla.

## 6. Structural metrics (real pipeline, scratch copy; top = memory_bank)
D_A 0.155, D_M 0.680, W 8 (W_norm 0.125), D_R 131136 bits (D_R_norm 0.125), I_C 0.392, CHI_NORM 0.337, logic cells 97.
Selector: Yices through rule 2 (D_M > 0.35).

## 7. Why this harness is expensive, and what was measured
User-run, `cache_spec_bmc_k20.sby` with depth overridden to 30 (still running when reported):
Bitwuzla finished in 2063 s (process time 2006 s); Yices still at step 20 after about 51 min; Z3 at step 26; CVC5 at step 10.
(Bitwuzla k=20: 12.7 s.) NOTE: the file `cache_spec_bmc_k20.sby` on disk now reads depth 30 / cvc5, i.e. the user's sweep
edited it in place. The frozen configuration is preserved as `cache_spec_bmc_k20_frozen_bitwuzla.sby` (Bitwuzla, k=20, PASS 15 s).

Experiment (Bitwuzla, k=24, same RTL, C2 off in both, files in `extended/work/cc_shape/`):
| C1 variant | Time |
|---|---|
| short: only check the byte written at the most recent falling edge (no history) | 6 s |
| full (frozen C1): read-back must survive every other write in the trace | 132 s |
Cumulative time in the full run at steps 16/17/19/21/23: 4, 9, 21, 55, 130 s, i.e. cost multiplies by about 2.3 per clock cycle
(two steps). Extrapolating from 132 s at k=24 by three more cycles gives about 1600 s at k=30; measured 2063 s.
The short variant stays flat (3-4 s cumulative at steps 20-23). Optional light workload: `cache_spec_short_bmc_k20.sby`
(Bitwuzla k=20, C2 off): PASS 2 s.

Reading: the cost comes from the length of history the property depends on. To show T still holds its byte, the solver must
rule out every earlier and later write hitting the same bank and row; each extra clock cycle adds one more write that may or
may not hit (read-over-write case split). A property that depends only on the latest access has no such history.

Comparison with the older designs' harnesses (assert lines read from examples/): SDRAM checks ack-only-with-request, a
read-wait counter bound, and one data value on a bus assumed constant; I2C checks watchdog counters and idle outputs; UART full
checks a loopback byte; the sync FIFO checks count/flag invariants plus one watched data value. In the paper the FIFO is
the design with the highest time per step (Bitwuzla 2.73 s) and the smallest depth (k=15). The previous session's harness on this
same RTL checked only the bank-enable debug port.
