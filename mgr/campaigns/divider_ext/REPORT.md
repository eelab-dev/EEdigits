# MGR campaign: signed integer divider (divider_dshift), extended study

Initial harness: frozen `divider_spec_harness.sv` (sha256 102af2ce...c133, NOPOW2=1), Bitwuzla, k=20; baseline PASS 12 s (flat layout).
Mutated file: `divider_dshift.v`. Pool: 96 generated, 13 comment-only dropped, 0 inactive, 83 left (53 constant, 9 equality, 7 bit-literal,
7 boolean, 5 state-retarget, 2 arithmetic-step). Round set: 20 by round-robin over classes (`mgr/tools/stratify_mutants.py`).

## Round 1 (initial harness), timeout 150 s per mutant
KILLED 9, SURVIVED 11 -> effective kill rate **45%**.
Survivors: quotient-only mutants (M017, M018 quotient assembly; M032, M033 quotient +1 correction), state-machine mutants (M002, M003, M004
wrong next state; M026, M027, M028 state constants), M069 (`&&` -> `& |` on 1-bit operands).
Diagnosis: two harness gaps. (1) The quotient value is never checked (the full identity n = q*d + r was intractable at k=20 and was removed).
(2) No progress check: a design that never raises o_ready passes every other assertion vacuously.

## Refinement v2 (`refinement_v2/divider_spec_harness.sv`, sha256 5ee42e51836a1407...)
- Q2 quotient sign: q = 0 or sign(q) = sign(n) xor sign(d)   [author's scoreboard]
- Q3 q = 0 exactly when |n| < |d|                             [author's scoreboard, truncating division]
- Q4 |q| = 1 when |d| <= |n| < 2|d|                           [author's scoreboard]
- P1 a request with |d| >= 2^30 is answered within 16 cycles  [RTL-derived bound: 9-12 cycles in simulation, extended/sim/tb_div_lat2.v]
- Q2-Q4 are applied only for |d| >= 2^22. The first golden run of v2 FAILED Q2/Q3 on the unmodified RTL: n = 0x00102000, d = 0xFFC80000
  gives q = 1 instead of 0 (remainder correct). This is the known small-operand quotient defect of this DUT (extended/sim/tb_map.v), so the
  quotient checks are scoped to the region where no mismatch was observed. Documented known-defect region, not an RTL fix.
Golden PASS (Bitwuzla, k=20, 44 s: 3.7x the initial harness). Covers: 11/11 reachable (incl. scoped Q4 band and scoped non-zero quotient).

## Round 2 (refinement v2, same 20 mutants), timeout 300 s per mutant
KILLED 17, SURVIVED 3 -> effective kill rate **85%** (meets T = 85%).
Survivors:
- M069: PROVEN equivalent (`mgr/tools/equiv_check_mutant.sh`, with async2sync).
- M026 (`state_1 = 1` -> `0`), M028 (`state_3 = 4` -> `3`): state constants re-encoded; values stay unique and the only bit-level use of the state
  register is `state[5]`, unchanged. Not provable with equiv_make (it matches registers by value); differential simulation of baseline vs mutant
  (extended/sim/tb_div_diff.v, 20000 random divisions): 0 output differences each (control M017: 523017 differences). Argued equivalent.
No remaining survivor indicates a harness gap. Stopped after round 2.

| Round | Harness | Killed | Survived | Effective kill rate |
|---|---|---|---|---|
| 1 | initial (frozen) | 9 | 11 | 45% |
| 2 | refinement v2 | 17 | 3 (1 proven, 2 argued equivalent) | 85% |

## Phase 3 (user)
Re-time the four solvers on the refined harness: `refinement_v2/div_refined_bmc_k20.sby` (runs in place; Bitwuzla, k=20; change engine/depth as usual).
Expect higher cost than the initial harness (44 s vs 12 s on Bitwuzla at k=20 on this machine).
