# MGR on the six new designs (extended study): summary

Effective kill rate = KILLED / (TOTAL - INVALID), as in the conference paper: equivalent mutants and timeouts stay in the denominator. T = 85%.
INVALID includes mutants that never finish elaboration (infinite generate/for loop: timeout before the engine starts).
Per-design details: `mgr/campaigns/<design>_ext/REPORT.md`.

## A. Rounds and kill rates

| Design | Audit solver, k | Pool (generated -> after filter) | Round | Harness | Mutants | K | S | T | I | Effective kill rate |
|---|---|---|---|---|---|---|---|---|---|---|
| CRC | Yices, 20 (*) | 16 -> 16 | 1 | initial (frozen) | 16 | 13 | 1 | 0 | 2 | **92.9%** |
| DarkRISCV | Yices, 20 | r1: 80 -> 42; s1: 191 -> 134 (no equality flips) | 1 | initial (frozen) | 20 (first 20: all equality flips) | 14 | 6 | 0 | 0 | 70.0% |
| | | | 1b | initial (frozen) | 6 (replacements for proven equivalents) | 6 | 0 | 0 | 0 | 100% (20/20 non-equivalent) |
| | | | s1 | initial (frozen) | 20 (stratified) | 9 | 11 | 0 | 0 | 45.0% |
| Divider | Bitwuzla, 20 | 96 -> 83 | 1 | initial (frozen) | 20 | 9 | 11 | 0 | 0 | 45.0% |
| | | | 2 | refinement v2 | same 20 | 17 | 3 | 0 | 0 | **85.0%** |
| Cachecontroller | Bitwuzla, 20 | 11 -> 11 (generator limit) | 1 | initial (frozen) | 11 | 5 | 5 | 0 | 1 | 50.0% |
| SPI | Bitwuzla, 80 | 96 -> 79 | 1 | initial (frozen) | 20 | 12 | 6 | 0 | 2 | 66.7% |
| | | | 2 | refinement v2 | same 20 | 15 | 3 | 0 | 2 | 83.3% |
| | | | 3 | refinement v3 | same 20 | 16 | 2 | 0 | 2 | **88.9%** |
| AES-128 | Yices, 45 | 95 -> 93 | 1 | initial (frozen) | 20 | 8 | 6 | 1 | 5 | 53.3% |

(*) CRC deviates from the plan ("fastest measured solver per design"): it was audited with Yices at k=20, while Bitwuzla was fastest in solver
selection (at k=80). The solver does not change BMC verdicts; the depth (k=20 here vs 80 in selection) is the relevant difference.
The DarkRISCV DUT runs with the SLTIU fix enabled. Its first pool was dominated by equality flips (generator ranking), hence the second, stratified pool.

## B. What the final survivors are (last round per design)

| Design | Final rate | Survivors + timeouts | Proven equivalent | Argued equivalent | Masked by assumption | Outside spec | Harness gap | Excl. equivalents (diagnostic) |
|---|---|---|---|---|---|---|---|---|
| CRC | 92.9% | 1 | 0 | 1 (port widened, extra bit constant 0) | 0 | 0 | 0 | 13/13 |
| DarkRISCV (r1 + r1b + s1, 46 audited) | 70% / 45% | 17 | 14 (equiv_*) | 2 (reset-masked) | 0 | 1 (debug port) | 0 | 29/29 |
| Divider (r2) | 85.0% | 3 | 1 (equiv_*) | 2 (state re-encoding; diff. sim. 0/20000) | 0 | 0 | 0 | 17/17 |
| Cachecontroller | 50.0% | 5 | 5 (structurally identical netlists) | 0 | 0 | 0 | 0 | 5/5 |
| SPI (r3) | 88.9% | 2 | 1 (equiv_*) | 0 | 1 (W4: one byte in flight) | 0 | 0 | 16/17 |
| AES-128 | 53.3% | 7 (6 S + 1 T) | 3 (structurally identical, incl. the timeout) | 4 (reset-masked valid flags; diff. sim. 0/60000 cycles) | 0 | 0 | 0 | 8/8 |

## C. Refinements (all spec- or reference-derived; each re-run on the unmodified RTL: PASS + covers reached)

| Design | Gaps found in round 1 | Refinement | Golden cost (audit solver, assistant's machine) |
|---|---|---|---|
| Divider | quotient value never checked; no progress check | v2: Q2 sign, Q3 zero iff abs(n) < abs(d), Q4 abs(q)=1 band (scoped to abs(d) >= 2^22, known quotient defect below); P1 answer within 16 cycles for abs(d) >= 2^30 | 12 s -> 44 s (Bitwuzla, k=20) |
| SPI | no progress check; SPSR reset value checked on bits 3:0 only | v2: A8 progress bound, full SPSR reset value; v3: W3 relaxed to SPR in {00,01}, A8 bound per rate | 17 s -> 21 s (v2) -> 30 s (v3) (Bitwuzla, k=80) |
| CRC, DarkRISCV, Cachecontroller, AES | none | none (frozen harness unchanged) | - |

## D. Readings (unbiased)
1. The two designs where round 1 exposed real harness gaps (divider, SPI) are the two where refinement raised the rate to >= 85%. In both,
   the gaps were the same kind: a missing progress (liveness-within-bound) check, so mutants that stall the design passed vacuously, and an
   output or register value that the harness never checked.
2. On four designs no survivor was a harness gap, yet the conference-formula rate ranges from 45% to 93%. The low values (cachecontroller 50%,
   AES 53%, DarkRISCV s1 45%) are caused by equivalent mutants (port widening, dead or reset-masked logic) and by mutants that cannot be
   elaborated, not by weak harnesses. The rate, as defined, measures the generator as much as the harness.
3. Equivalence had to be shown three different ways: Yosys equiv_* (module-level), structural netlist identity (port-width changes, large
   memories), and differential simulation (state re-encoding, reset-masked flags visible only at the top level). The last is evidence, not proof.
4. Refinement costs solver time: divider 3.7x, SPI 1.8x on the audit solver. These refined harnesses are new workloads for solver selection (Phase 3).
5. The generator is a limiting factor: small pools (CRC 16, cachecontroller 11), no mutations of case items / bit-slices, many
   equivalent or non-elaborating mutants (infinite loops), and none in known blind spots (DarkRISCV link values, negative operands; AES
   launch timing beyond a single launch).
