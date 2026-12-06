# MGR campaign: DarkRISCV core, extended study

Harness: frozen default harness `dark_spec_harness.sv` (sha256 a5d5d12f...b6c7), Yices, k=20, with `-D FORMAL -D DARKRISCV_SLTIU_FIX`
(baseline PASS 2 s in the flat layout). Mutated file: `darkriscv.v`. Audit timeout 60 s per mutant.

## Mutant pool and filtering
Generator asked for 80 mutants (`mutants/pool/`). Filter `mgr/tools/filter_inactive_mutants.py` (same defines, comments stripped):
- 17 comment-only: the generator mutates text inside trailing comments (e.g. `// OPCODE==7'b0110111` -> `!=`); it only skips whole-line comments.
- 21 in preprocessor-inactive code (threading, MAC, RV32I, 2-stage, non-FLEXBUZZ branches).
- 42 remain: 40 equality flips, 2 arithmetic-step flips in simulation-only performance counters.
The generator's ranking puts equality flips first, so the first 80 contain almost no other operator class.

## Round 1 (first 20 mutants, M001-M020, all equality flips in the decoder)
KILLED 14, SURVIVED 6 -> effective kill rate 14/20 = **70%** (conference formula).
Survivors M010, M016-M020 were each PROVEN equivalent to the baseline with `mgr/tools/equiv_check_mutant.sh`
(Yosys equiv_make / equiv_simple -seq 5 / equiv_induct -seq 5 / equiv_status -assert); control: killed mutant M001 is "not proven".
- M010: MAC decode inverted; the MAC unit is not enabled (`__MAC16X16__` off), so XMAC drives nothing.
- M016-M020: mutate XUIMM (zero-extended immediate); with the SLTIU fix its only user takes SIMM, so XUIMM is dead logic.
No survivor reveals a harness gap.

## Round 1b (replacements for the six proven equivalents: M035, M036, M049-M052)
KILLED 6 of 6. On the 20 mutants that can change behaviour: **20/20 = 100%**.

## Stratified round s1 (second pool without equality flips; 20 mutants, round-robin over classes)
Pool 2: 191 generated, 6 comment-only and 51 inactive dropped, 134 left (6 arithmetic-step, 23 index-shift, 80 constant, 25 boolean).
Result: KILLED 9, SURVIVED 11 -> effective kill rate 9/20 = **45%** (conference formula).
Survivor triage:
- PROVEN equivalent (8): M002-M006 (simulation-only performance counters `clocks/store/load/halt/flush`, which only feed `$display`);
  M155 (dead XUIMM path); M156, M157 (`&&` -> `& |` on 1-bit operands, same value).
- Not proven, argued equivalent (2): M037 (XIDATA reset value 0 -> 1), M038 (XLUI reset value 0 -> 1). Both only change state while XRES is
  high, where FLUSH masks every decoded opcode, and both registers reload from IDATA before FLUSH reaches 0. The Yosys equiv check cannot prove
  this (its induction starts from arbitrary, also unreachable, states; `-seq 20` did not help). A proof would need a power-on-initialised miter.
- Outside the specification (1): M034 narrows the DEBUG port (oscilloscope debug output; not part of the ISA, not observed by the harness).
Harness gaps found: none. Excluding proven equivalents: 9/12 = 75%; additionally excluding the two argued equivalents and the debug port: 9/9.

## Summary over all audited DarkRISCV mutants (r1, r1b, s1)
46 audited: 29 KILLED, 14 PROVEN equivalent, 2 argued equivalent (reset-masked), 1 debug-port-only. No survivor reveals a harness gap, so no
refinement round could be motivated by the generated mutants.
Tool observations: from 271 generated mutants, 23 changed only comments and 72 were in inactive preprocessor code; of the remaining audited ones,
14 of 46 were provably equivalent. The conference kill-rate formula keeps equivalents in the denominator, so on this core it mostly measures
generator artefacts (70% and 45% raw, against 100% on mutants that can change behaviour).

## Known harness blind spots not probed by any generated mutant
The default harness does not check JAL/JALR link values (the following store is squashed) and never sees negative register operands (only the
symbolic-operand variant does). None of the generator's operators produced a mutant there, so MGR with this generator cannot expose them.
