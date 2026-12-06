# divider_dshift: initial formal harness, how it was written without a specification

Frozen file: `divider_spec_harness.sv` (sha256 `102af2ce...c133`), configuration
`chparam NOPOW2=1` (see `div_spec_bmc_k20.sby`, `div_spec_cover_k20.sby`).
Golden run: Yices, k=20, one run, PASS in 13 s. Covers: 6/6 reachable (steps 12-15).

## 1. What reference we had
- No specification in the repo.
- Public origin found: OpenCores "signed integer divider" (LGPL, alpha, "shifter moves up to
  9 bits per cycle"), mirrored at github.com/freecores/signed_integer_divider
  (files: CLA_fixed.v, divider_dshift.v, divider_tb.v, shifter.v, shifter_tb.v). No README/doc.
  The opencores.org and allaboutcircuits pages could not be fetched (connection refused / 403).
- The author's testbench `divider_tb.v` is the only partial spec. Its scoreboard defines:
  divide magnitudes; quotient negated if operand signs differ; remainder takes the dividend's
  sign (= truncate-toward-zero, same as Verilog signed `/` and `%`). It also defines the
  protocol: start raised with operands, held until ready, results checked at ready, start
  dropped before new operands.
- Check that our local RTL is the author's design: the author's scoreboard against our RTL gave
  6603/6603 correct quotient and remainder on random 32-bit operands
  (`extended/sim/divider_tb_author.v`). The local `divider_dshift.v` was not byte-diffed against
  the GitHub copy.

## 2. What we found about the DUT (all by simulation, `extended/sim/`)
- The author's random test passes because random 32-bit divisors are almost always 31-32 bits.
- `tb_map.v` (dividend bits x divisor bits, 10 random trials per cell): the quotient is wrong when
  the divisor has <= 22 bits and the dividend <= 21 bits, plus isolated misses elsewhere; the
  remainder is right almost everywhere.
- `tb_pow2.v` / `tb_corner.v`: exact divisions by powers of two fail, e.g. -2^30 / 2^30 returns
  q=0, r=-2^30 (expected q=-1, r=0); n/-2^22 with small negative n returns q=-1 (expected 0).
- `tb_trace.v`: the normalisation loop (states 6) is correct; the fault is in the quotient /
  remainder update (states 3-5). Not repaired (no design intent available).

## 3. Decisions (each is an explicit workload/assumption choice)
| ID | Choice | Why |
|---|---|---|
| E0 | reset low for steps 0-1 | same convention as the SPI harness |
| E1, E1b | request held until ready; start dropped the step after ready | author's testbench driver. Without E1b the first formal run produced a false failure (operands changed while o_ready was still high) |
| E2 | divisor != 0, no INT_MIN / -1 | the author's testbench never exercises them; spec silent |
| E4 (`NOPOW2=1`) | divisor is not a power of two | formal finds -2^30/2^30 immediately; simulation confirms a family of power-of-two failures |
| R1 | abs(r) < abs(d) | author's scoreboard (necessary condition of division) |
| R2 | r == 0 or sign(r) == sign(n) | author's scoreboard |
| Z1-Z3 | reset clears outputs; o_ready only with start; not ready right after reset | RTL-derived (async-reset branch, `o_ready = ready ? i_start : 0`, `ready` reset value). Need designer review |

## 4. Iteration log (so the path to the frozen harness is auditable)
1. Spec = Verilog `/` and `%` as reference, divisor >= 2^22: FAIL (-2^30/2^30).
2. + divisor not a power of two: FAIL, but a false failure (protocol, see E1b).
3. + E1b: yices, z3, bitwuzla all stuck > 10 min at step 15-16 (a 32-bit reference divider in
   the formula is an equivalence-checking problem).
4. Reference rewritten without `/`, `%`: n == q*d + r (narrow multiply), |r| < |d|, sign rule.
   Split into single-assertion runs (k=20, yices): Q0 (quotient width), R1, R2 pass in 3-12 s;
   Q1 (n == q*d + r) hangs at step 16 for yices, z3, bitwuzla, cvc5 (full range, > 5 min), and also
   for reduced forms (|d| >= 2^28 with a 5-bit quotient; 12/16/24-bit congruence).
5. Q1 removed from the frozen harness (kept opt-in: `FV_Q1`, `FV_Q1LOW`). Assumption sets
   re-tested with R1, R2, Z only: no restriction FAIL; |d| >= 2^22 only FAIL; |d| >= 2^22 and
   not pow2 PASS; not pow2 only PASS. Weakest passing set chosen: **not pow2 only**.

## 5. What this harness does and does not check
- Checks: remainder magnitude and sign for all non-power-of-two divisors, including small
  operands; reset and handshake sanity. Covers show completed divisions with every sign mix
  and non-zero quotient/remainder.
- Does NOT check: the quotient value (Q1 intractable at k=20), power-of-two divisors (DUT fails
  them), divide-by-zero, INT_MIN / -1. The quotient is the part mutation-guided refinement
  should expose as under-specified.
- Known DUT defect not fixed: wrong quotient for several small-operand and power-of-two cases.

## 6. Why the solvers struggle on this design (measured, not assumed)
Solver times on `div_spec_bmc_k20.sby` with the depth overridden, as reported by the user
(one run each): k=30: Bitwuzla 558 s, Yices 2741 s, CVC5 and Z3 timeout (> 3600 s); k=80: very slow on all.

Evidence gathered here (all at k=20 unless stated):
1. **Latency depends on the data** (`extended/sim/tb_latency.v`, 1500 random cases per class):
   a 32-bit divisor finishes in 9-22 cycles; any-length divisors take 9-76 cycles (107 seen for
   2147483647/1). Only the fastest divisions complete inside a small bound; every extra step
   admits new families of operands with different iteration counts and shift amounts.
2. **Yices per-step time (k=20 golden run):** about 1 s per step up to step 15, then 1, 2, 3, 4, 6 s
   for steps 16-19, roughly 1.5x per step. Extrapolating to k=30 gives thousands of seconds, the
   same order as the 2741 s reported.
3. **The arithmetic is gates, not arithmetic cells** (`design_stats.json`): of 821 cells only 2 are
   `$add`; the rest are 350 `$and`, 168 `$or`, 134 `$xor`, 56 `$mux` (two 32-bit carry-lookahead
   adders in `CLA_fixed.v` plus the shifter in `shifter.v`). Solvers receive bit-level carry and
   XOR chains, repeated once per step. The structural metric D_A (0.042) therefore reads this as
   a non-arithmetic design.
4. **The cost is in the arithmetic assertions** (k=20, one run): with R1 and R2 removed (reset and
   handshake checks only) Yices 3.4 s, Bitwuzla 4.8 s; with R1 and R2, Yices 12.4 s, Bitwuzla 13.1 s.
   Earlier single-assertion runs showed R1 dominating (R1 12 s, R2 4 s, Q0 3 s on Yices).
5. **Property shape did not help here:** R1 rewritten as four sign cases with signed compares
   and one add, no absolute values (`divider_spec_harness_alt.sv`, `div_alt_bmc_k20.sby`):
   Yices 12.9 s, Bitwuzla 13.1 s (baseline 12.4 s and 13.1 s). The assertion states a relation between
   the final remainder and the divisor, so the solver must follow the whole data-dependent loop; the
   way the comparison is written does not change that.
6. The full identity n = q*d + r (Q1) is the extreme case: intractable at k=20 for all four solvers.

Files for these experiments: `divider_spec_harness_alt.sv`, `div_alt_bmc_k20.sby`,
`divider_spec_harness_zonly.sv`, `div_zonly_bmc_k20.sby`, `extended/sim/tb_latency.v`,
`extended/results/div_shape.csv`.

Untested idea for the user's sweeps: `div_spec_bmc_k20_d22.sby` restricts |divisor| >= 2^22. In
simulation such divisions finish in at most 28 cycles (1500 cases), so the set of behaviours is
smaller at large k. It passed at k=20 (12 s). Whether it keeps deep runs cheap is not measured.

## 7. Result of the narrowed workload (`div_spec_bmc_k20_d22.sby`, user-run, k=30, one run each)
Yices 189 s, Bitwuzla 99 s, Z3 2141 s, CVC5 timeout (>3600 s). Against the original harness at k=30
(Bitwuzla 558 s, Yices 2741 s, Z3 and CVC5 timeout): Yices 14.5x faster, Bitwuzla 5.6x faster, Z3 now
completes, CVC5 still does not. The solver ranking is unchanged. The price is coverage: divisors
with |d| < 2^22 are excluded from the proof.

## 8. Saturation check (user-run): d22 harness, Bitwuzla, k=40: 146 s (k=30: 99 s)
Runtime grew by about 1.5x over ten more steps, instead of the steep growth seen on the original harness.
Consistent with the narrowed workload running out of new behaviour once the longest division (28 cycles in
simulation) has been covered. Two points on one solver, one run each: not proof of a plateau.
