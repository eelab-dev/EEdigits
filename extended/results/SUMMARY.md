# Solver selection, extended study: SPI and divider (status)

All timings: one run, k=80, 120 s cap, Yices / Bitwuzla / CVC5 / Z3 (eedigits image).
Only passing harnesses are timed. A timeout is reported as a lower bound.

## Harness status
| Design | Harness | Golden pass | Non-vacuity cover | Status |
|---|---|---|---|---|
| SPI | `spi_spec_bmc_k80.sby` (from specification) | PASS, Yices, 16 min | all 4 triggers reached (steps 3, 20, 23, 23) | **valid** |
| SPI | `v2_all` (earlier, own design) | PASS | yes | superseded, not from spec |
| SPI | original `simple_spi_top_prove` | PASS | no (inputs constant) | **invalid** for timing |
| Divider | `div_rtl_bmc_k80.sby` (RTL-derived, arithmetic check removed) | PASS, 14 s | completed division at step 12 | **valid** (weak workload) |
| Divider | original `divider_dshift_prove` | PASS | no (inputs constant) | **invalid** for timing |

## Timings (s, k=80, one run)
| Design / harness | Yices | Bitwuzla | CVC5 | Z3 | Fastest finisher | Selector pick | Hit? |
|---|---|---|---|---|---|---|---|
| SPI / spec harness | T/O (>120; golden run 960) | **15.5** | T/O | T/O | Bitwuzla | Yices (default) | **miss** |
| Divider / RTL harness | **12.7** | 29.5 | T/O | T/O | Yices | Yices (default) | hit |

## Findings
1. **SPI:** on the spec-derived harness, Bitwuzla is the only solver finishing within the cap and the fastest overall; the selector's default pick (Yices) is a miss. The same pattern held on the earlier free-input harness (`v2_all`), so the miss is not tied to one harness.
2. **Divider:** Yices is fastest; the selector's default pick is a hit. Both finishers are on the weaker, handshake-level workload.
3. **Divider DUT:** the arithmetic check `n = q·d + r` fails in simulation (e.g. 100/7 gives q = -525298). Trace (`extended/sim/tb_trace.v`) shows the normalisation loop is correct; the fault is in the quotient/remainder update (states 3-5). No divider spec exists, so the arithmetic check was removed and this is reported, not fixed.
4. **SPI DUT:** no defect found. Mode-0 MOSI/MISO timing and register reset values match the specification in simulation (`extended/sim/tb_spi_mode0.v`).
5. **Harness checks that caught problems:** the first spec-harness run had a spurious write at step 0 (uninitialised `ack_o`); the cover run exposed it, the gating was fixed, and the golden proof was rerun on the corrected file.

## Caveats
- The SPI spec harness is the slowest proof in this set (Yices 16 min vs 2-3 min for the earlier harness); the solver ranking may change with a longer cap.
- Single run per cell. Sub-second differences are not meaningful.
- Clock rate and mode are fixed (fastest divisor, CPOL=CPHA=0) as workload choices, documented in the harness header.

## Divider update (second pass)
The earlier divider harness (`div_rtl_bmc_k80.sby`, arithmetic check removed) is **superseded** by
`examples/signed_integer_divider/formal/divider_spec_harness.sv` (config NOPOW2=1).
Reference: the author's testbench scoreboard (OpenCores / freecores mirror). Golden: Yices k=20 PASS 13 s,
6/6 covers reachable. Not yet timed at higher depth (user will sweep). Full decision log:
`examples/signed_integer_divider/formal/HARNESS_NOTES.md`.
The timings in the divider row above (12.7 / 29.5 / T/O / T/O at k=80) belong to the superseded harness.

## Divider solver difficulty (user-run, divider_spec_harness, NOPOW2=1)
k=30, one run: Bitwuzla 558 s, Yices 2741 s, CVC5 timeout (>3600 s), Z3 timeout (>3600 s). k=80 too slow for all.
At k=20 (this machine): Yices 12.4 s, Bitwuzla 13.1 s; with R1/R2 removed 3.4 / 4.8 s; R1 rewritten as sign cases 12.9 / 13.1 s (no effect).
Reasons and evidence: examples/signed_integer_divider/formal/HARNESS_NOTES.md section 6.
Selector pick for the divider was Yices (default rule); at k=30 Bitwuzla was fastest.

## Divider workload sensitivity at k=30 (user-run, one run each, wall clock)
| Harness | Yices | Bitwuzla | Z3 | CVC5 |
|---|---|---|---|---|
| `div_spec_bmc_k20.sby` (divisor not a power of two) | 2741 s | **558 s** | >3600 s | >3600 s |
| `div_spec_bmc_k20_d22.sby` (+ |divisor| >= 2^22) | 189 s | **99 s** | 2141 s | >3600 s |
Same RTL, same assertions; one extra input assumption. Speed-up: Yices 14.5x, Bitwuzla 5.6x, Z3 now finishes.
Ranking unchanged (Bitwuzla < Yices < Z3 < CVC5); Yices/Bitwuzla ratio 4.9x -> 1.9x.
Selector pick (default rule): Yices, in both cases not the fastest.
Cost of the assumption: divisors below 2^22 are no longer covered.

## Saturation check, d22 harness, Bitwuzla only (user-run, one run)
k=30: 99 s -> k=40: 146 s (x1.5 over 10 steps, about +4 percent per step, about +4.7 s per step).
Original harness for comparison (Bitwuzla k=30: 558 s; Yices k=20 -> k=30: 12 s -> 2741 s, x200 over 10 steps).
Consistent with the divisor >= 2^22 workload running out of new behaviour (divisions of at most 28 cycles).

## Cachecontroller (memory_bank) - initial harness (second design pass)
Harness: examples/cachecontroller/formal_spec/cache_spec_harness.sv (no usable spec; reconstructed intent, see HARNESS_NOTES.md).
Golden, k=20 (half-cycles), one run: Bitwuzla PASS 12.7 s; Yices not finished after > 17 min (step 18 of 20). 6/6 covers reachable.
Selector pick: Yices (rule 2, D_M 0.68). Observed fastest: Bitwuzla.
Earlier REG_EN_DBG-only harness (previous session, depth 80, 120 s cap): Yices faster than Bitwuzla. Same RTL, different property, winner flips.
One RTL tweak: RAMB16_S8.v zero-init loop guarded by FORMAL_NO_MEMINIT (default build unchanged).

## Cachecontroller k=30 and property-shape evidence
User-run k=30 (cache_spec harness): Bitwuzla 2063 s; Yices at step 20 after about 51 min; Z3 at step 26; CVC5 at step 10 (unfinished when reported).
Bitwuzla k=20: 12.7 s -> k=30: 2063 s (about x160 over 5 clock cycles, about x2.3 per cycle).
Shape experiment (Bitwuzla, k=24, same RTL): history-free C1 6 s vs full C1 132 s; full-C1 cost multiplies by about 2.3 per clock cycle.
Divider analogue: R1 rewrite changed nothing (12.4 vs 12.9 s) but removing R1/R2 cut k=20 from about 13 s to 3-5 s.
Common cause so far: properties that follow data through storage or an iterative datapath over many cycles.

## Configurable CRC core - initial harness (third design pass)
Harness: examples/configurable_crc_core/formal_spec/crc_spec_harness.sv (CRC-7 config; references: author's generated crc_7 and the polynomial-division definition).
Golden, k=20, Yices, one run: PASS about 1 s. 4/4 covers reachable. Sanity controls fail as expected.
Selector pick: Yices (rule 2, D_M 0.71 default / 0.78 for CRC-7). Not yet compared with other solvers (user sweeps).
Observation: a 16-cycle history property (E4) is cheap here: the datapath is a 7-bit XOR/shift register, no arrays or carry chains.

## CRC core at k=80 (user-run) and split diagnosis
User-run k=80, one run each: Yices 370 s, Bitwuzla 14 s, Z3 and CVC5 timeout (>3600 s). At k=20 Yices needed about 1.6 s.
Yices split (mine): E1 (differential vs generated reference) 1 s, E2+E3 1-2 s, E4 (division definition, 16-bit window) 46 s at k=40 and 270 s at k=80.
E4 window scaling (k=40): 8 bits 6 s, 12 bits 17 s, 16 bits 50 s.
Selector pick: Yices (rule 2). Observed fastest: Bitwuzla (26x faster than Yices).
Tally over the four new designs (SPI spec harness, divider k=30, cachecontroller, CRC k=80): Bitwuzla fastest in all four, selector never picked Bitwuzla for them.
Rule 2 (D_M > 0.35 -> Yices) fired on cachecontroller and CRC and was not the fastest either time (in the conference suite it matched on I2C, SDRAM, uP8).
Caveat: one harness and one run per design, harnesses written by us.

## CRC core at k=80 (user-run) and split diagnosis
User-run k=80, one run each: Yices 370 s, Bitwuzla 14 s, Z3 and CVC5 timeout (>3600 s). At k=20 Yices needed about 1.6 s.
Yices split (mine, parallel runs): E1 (differential vs generated reference) 1 s, E2+E3 1-2 s, E4 (division definition, 16-bit window) 46 s at k=40 and 270 s at k=80.
E4 window scaling (k=40): 8 bits 6 s, 12 bits 17 s, 16 bits 50 s.
Selector pick: Yices (rule 2). Observed fastest: Bitwuzla (about 26x faster than Yices).
Tally over the four new designs (SPI spec harness, divider k=30, cachecontroller, CRC k=80): Bitwuzla fastest in all four; the selector never picked Bitwuzla for them.
Rule 2 (D_M > 0.35 -> Yices) fired on cachecontroller and CRC and was not the fastest either time (in the conference suite it matched on I2C, SDRAM, uP8).
Caveat: one harness and one run per design, harnesses written by us.

## CRC light workload (NMSG=8) at k=80 (user-run, one run each)
Yices 63 s, Bitwuzla 6 s, Z3 still at step 40 of 80 when reported (earlier NMSG=16 run: timeout > 3600 s).
NMSG=16 -> NMSG=8: Yices 370 s -> 63 s (5.9x faster), Bitwuzla 14 s -> 6 s (2.3x faster). Yices/Bitwuzla ratio 26x -> 10.5x. Ranking unchanged.
Pattern across three designs: lighter workload narrows the Yices/Bitwuzla gap.
| design | heavy workload Yices/Bitwuzla | light workload Yices/Bitwuzla |
|---|---|---|
| divider (k=30) | 2741/558 s = 4.9x | 189/99 s = 1.9x (|d| >= 2^22) |
| cachecontroller (k=20, user light-run) | Yices not finished after > 17 min vs Bitwuzla 12.7 s (> 80x, my machine) | 40/5 s = 8x (history-free C1) |
| CRC (k=80) | 370/14 s = 26x | 63/6 s = 10.5x (NMSG=8) |
Caveat: single runs, different machines for some cells, harness variants written by us.

## AES-128 pipelined cipher - initial harness (fourth design pass)
Harness: examples/aes-128_pipelined_encryption/formal_spec/aes_spec_harness.sv (spec: PDF + FIPS-197; latency 41 stages so k=45, not 20).
Frozen default (one launch at step 1, FIPS-197 App. B vector): Bitwuzla k=45 PASS 494 s; cover reaches valid_out at step 42; sanity controls fail.
Selector pick: Yices (rule 5, memory-heavy: D_R_norm 0.39, caused by 200 constant S-box ROMs). Other solvers: user sweeps pending.
Heavier variants (free launch timing, two vectors) did not progress past step 19-29 within minutes on Bitwuzla/Yices (parallel runs).

## AES frozen harness at k=45 (user-run, aes_spec_bmc_k45_frozen_bitwuzla.sby, one run each)
Yices 19 s, Z3 47 s (clock; process 27 s), Bitwuzla 511 s (clock; process 515 s; mine: 494 s), CVC5 still running when reported.
Selector pick: Yices (rule 5). Observed fastest: Yices: first of the five new designs where the pick was the fastest solver.
Tally over the five new designs: Bitwuzla fastest on SPI, divider, cachecontroller, CRC; Yices fastest on AES. Selector picked Yices for all five.
Note: the earlier session (formal_experiments_spi_to_cachecontroller.md) also found, for its AES harness at depth 32: Z3 fastest, Yices second, Bitwuzla and CVC5 timeout.
Hypothesis (untested): in the AES harness the data is a fixed known-answer vector, so most of the formula folds to constants; Yices/Z3 fold constants well here,
while in the SPI/divider/cache/CRC harnesses the data is symbolic and relations over history must be proven.

## AES free-launch variant at k=45 (user-run, aes_spec_freelaunch_bmc_k45.sby, one run each)
Yices 2123 s clock / 2078 s process; Bitwuzla 5544 s clock / 4299 s process.
Against the frozen single-launch harness: Yices 19 s -> 2123 s (about 110x), Bitwuzla 511 s -> 5544 s (about 11x). Ranking unchanged (Yices fastest).
Bitwuzla/Yices ratio 27x -> 2.6x (clock) or 2.1x (process): in relative terms the winner's lead SHRANK with the heavier workload here, unlike the other designs.
Absolute penalty of the wrong pick (Bitwuzla minus Yices): about 490 s (single launch) -> about 3400 s (free launch, clock). Across all designs, the absolute penalty grew with heavier workloads.
Timing metric: clock vs process differ under load (Bitwuzla 5544 vs 4299); see note in HARNESS_NOTES.md section 10.
Note: free-launch still uses constant data values; only the valid timing is free. The 'constant data favours Yices' hypothesis is neither confirmed nor refuted.

## Note on timing columns in the CSVs (extended/results/*.csv)
solver_bench.py: `t_total_s` is the wall-clock of the whole sby run and was always correct. The older column `sby_elapsed_s` parsed the time-of-day stamp of the log line
instead of the elapsed time, so those values are WRONG; ignore them. Fixed: new columns `sby_clock_s` and `sby_process_s` are parsed correctly (checked on a 3 s run).

## AES free-launch, Z3 added (user-run, k=45, one run)
Z3 145 s. Free-launch ranking: Z3 145 s < Yices 2123 s < Bitwuzla 5544 s (clock; Bitwuzla process 4299 s). Single-launch ranking: Yices 19 s < Z3 47 s < Bitwuzla 511 s.
The winner on AES flips with the workload (Yices -> Z3). Z3 slowed only about 3x (47 -> 145 s), Yices about 110x, Bitwuzla about 11x.
The previous session's AES harness (free valid pattern, depth 32) also had Z3 fastest.
Winners so far (design / workload): SPI spec harness Bitwuzla; divider (k=30) Bitwuzla; cachecontroller (full and light) Bitwuzla; CRC (k=80, both windows) Bitwuzla;
AES single launch Yices; AES free launch Z3. CVC5 never fastest. The selector picked Yices for every one of them: right once of six.
Z3's clock/process split for this run was not reported.

## DarkRISCV core - initial harness (fifth design pass)
Harness: examples/darkriscv/formal_spec/dark_spec_harness.sv (RISC-V RV32I/RV32E as spec). Default (one instruction, reset operands) k=20 Yices PASS 4 s; symbolic-operand variant k=23 Yices PASS 7 s; 12/12 covers each.
RTL finding: SLTIU zero-extended the immediate (spec: sign-extend, then compare unsigned); found by the harness in 3 s; macro-guarded fix DARKRISCV_SLTIU_FIX; default build unchanged.
Selector pick: Yices (rule 2, D_M 0.42). Other solvers: user sweeps pending. Both variants are cheap on Yices; the depth cannot usefully grow (k=20/23 already fit the micro-test).

## DarkRISCV at k=80 (user-run, frozen copies, one run each)
Default micro-test (dark_spec_bmc_k20_frozen_yices.sby): Yices 6 s, Bitwuzla 6 s, Z3 6 s, CVC5 76 s (three-way tie at the front-end floor).
Symbolic operands (dark_spec_symops_bmc_k23_frozen_yices.sby): Yices 11 s, Bitwuzla 6 s, Z3 12 s, CVC5 64 s.
Selector pick Yices (rule 2): tie in the default variant, 1.8x slower than Bitwuzla in the symbolic-operand variant. Consolidated table: extended/results/CONSOLIDATED.md.
