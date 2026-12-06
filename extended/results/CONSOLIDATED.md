# Solver selection, extended study: consolidated results

Scope: six new designs (SPI, signed integer divider, cachecontroller `memory_bank`, configurable CRC, AES-128 pipelined, DarkRISCV core), each with an
initial harness written from the specification where one exists and from the best available reference otherwise. All times are wall-clock seconds for one SymbiYosys run
(Yosys front-end included, about 3-5 s floor), one run per cell. "T/O" = timeout at the stated cap; ">" = not finished when reported. Depth k differs by design and is
NOT comparable across designs (it is set by what the harness needs: e.g. AES needs k > 42, DarkRISCV micro-test fits in 20-23, CRC/divider/SPI by what was affordable).
Who ran what: SPI rows and some single-run checks by the assistant (120 s cap); most others by the user on their machine (up to 3600 s cap). A few cells mix machines (marked).

## A. Timings per design and workload

| # | Design | Workload (harness variant) | k | Yices | Bitwuzla | Z3 | CVC5 | Fastest | Notes |
|---|---|---|---|---|---|---|---|---|---|
| 1 | SPI | spec harness (specification) | 80 | T/O (>120; one run 960) | **15.5** | T/O | T/O | Bitwuzla | 120 s cap; assistant run |
| 2 | Divider | spec harness, divisor not a power of two | 30 | 2741 | **558** | >3600 | >3600 | Bitwuzla | tie at k=20 (12.4 vs 13.1) |
| 3 | Divider | same + \|divisor\| >= 2^22 | 30 | 189 | **99** | 2141 | >3600 | Bitwuzla | narrower workload |
| 4 | Cachecontroller | full data-integrity check (history) | 30 | T/O (3600) | **2063** | T/O (3600) | T/O (3600) | Bitwuzla (only finisher) | Three one-hour completion runs. |
| 5 | Cachecontroller | history-free check (light) | 20 | 40 | **5** | 196 | T/O (3600) | Bitwuzla | |
| 6 | CRC | E4 window 16 bits | 80 | 370 | **14** | >3600 | >3600 | Bitwuzla | |
| 7 | CRC | E4 window 8 bits (light) | 80 | 63 | **6** | 2900 | T/O (3600) | Bitwuzla | Final Z3 log recovered (2849 s process). |
| 8 | AES | single launch, one vector | 45 | **19** | 511 | 47 | T/O (3600) | Yices | Z3 clock 47 / process 27 |
| 9 | AES | free launch timing | 45 | 2123 | 5544 | **145** | T/O (3600) | Z3 | Bitwuzla process 4299 |
| 10 | DarkRISCV | default micro-test (reset operands) | 80 | 6 | 6 | 6 | 76 | tie (Yices = Bitwuzla = Z3) | at the front-end floor |
| 11 | DarkRISCV | symbolic operands | 80 | 11 | **6** | 12 | 64 | Bitwuzla | |

All 44 cells have a recorded runtime or lower bound. The seven [completion runs](solver-cells-yt9p6nyd/results.csv) used the same [host, tool versions and 3,600-second cap](solver-cells-yt9p6nyd/environment.txt). Historical rows include shorter and longer limits. A timeout records no verdict by the cap. It does not give the time the solver would eventually require.

Superseded rows (not used): SPI `v2_all` (own design, Bitwuzla 22.8, others T/O); divider RTL-only harness (Yices 12.7, Bitwuzla 29.5, others T/O); original constant-input harnesses of SPI and divider (invalid).

## B. Selector pick vs observed winner

The selector (rule set in `manage_formal.py`, structural metrics from `stat -json`) picked **Yices for every design**.

| Design | Rule that fired | D_A | D_M | W_norm | D_R_norm | I_C | CHI_NORM | Cells | Pick matches fastest? |
|---|---|---|---|---|---|---|---|---|---|
| SPI | default | 0.199 | 0.255 | 0.031 | 0.0001 | 0.177 | 0.140 | 161 | no (1) |
| Divider | default | 0.042 | 0.087 | 0.125 | 0 | 0.378 | 0.106 | 818 | no (2, 3); tie at k=20 |
| Cachecontroller | rule 2 (D_M > 0.35) | 0.155 | 0.680 | 0.125 | 0.125 | 0.392 | 0.337 | 97 | no (4, 5) |
| CRC (default / CRC-7) | rule 2 | 0.00 | 0.714 / 0.778 | 0.016 / 0.031 | 0 | 0.435 / 0.414 | 0.278 / 0.305 | 14 / 18 | no (6, 7) |
| AES | rule 5 (memory-heavy; 200 constant S-box ROMs) | 0.00 | 0.087 | 0.25 | 0.39 | 0.486 | 0.174 | 1664 | yes in (8); no in (9) |
| DarkRISCV | rule 2 | 0.253 | 0.422 | 0.328 | 0.001 | 0.047 | 0.319 | 154 | tie in (10); no in (11), 1.8x slower |

On the eleven held-out workloads in Table A, the pick is fastest or tied for fastest in **2 of 11** (rows 8 and 10). On row 11 Yices took 11 seconds and Bitwuzla took 6.
Bitwuzla is fastest in 8 rows, Yices in 1 (plus the tie), Z3 in 1, CVC5 in none.
By rule: rule 2 fired on 3 designs (cachecontroller, CRC, DarkRISCV) and matched in 0 clear cases (one tie); the default fired on 2 designs and matched in 0 (one tie at k=20); rule 5 fired on 1 design and
matched in 1 of its 2 workloads.
Context: on the 9 benchmark rows of the conference paper the rules were fitted (they match there by construction), so these six designs are the first held-out data.

## C. Workload sensitivity on the same RTL

| Design | Change | Effect on time | Effect on winner |
|---|---|---|---|
| Divider | add \|divisor\| >= 2^22 | Yices 14.5x faster, Bitwuzla 5.6x, Z3 now finishes | unchanged (Bitwuzla); Yices/Bitwuzla 4.9x -> 1.9x |
| Cachecontroller | full history check -> history-free | Bitwuzla about 20x faster at k=24 (132 s -> 6 s, assistant); Yices from not finishing to 40 s | unchanged (Bitwuzla) |
| CRC | E4 window 16 -> 8 bits | Yices 5.9x faster, Bitwuzla 2.3x | unchanged (Bitwuzla); ratio 26x -> 10.5x |
| AES | single launch -> free launch timing | Yices 110x slower, Bitwuzla 11x, Z3 3x | **changes: Yices -> Z3** |

Absolute penalty of using the slower of Yices and Bitwuzla (seconds) grows with workload hardness in every pair: divider about 90 s -> about 2200 s, CRC about 57 s -> about 356 s, AES about 490 s -> about 3400 s,
cachecontroller 35 s -> more than 1000 s. The relative ratio does not follow a single trend (it grew for divider, CRC, cachecontroller with harder workloads and shrank for AES).
Within a design, per-step cost differs by property: the cost sits in the property that relates outputs to history through arrays, carry chains or parity networks (cachecontroller C1, divider R1/R2, CRC E4);
local step-by-step checks (CRC E1, cachecontroller C2) are cheap on every solver.

## D. Key takeaways (what the data supports, and what it does not)

Supported by the measurements:
1. On these six designs the selector's single pick (Yices) finished first once and tied for first once in 11 workloads. Bitwuzla had eight outright wins and shared the tie. Z3 had one outright win and shared the tie.
2. Solver ranking depends on the verification workload, not only on the RTL: the AES winner changes between two harnesses on the same RTL (Yices, then Z3), and on every other design the margins change by 2x to 100x with property or assumption changes.
3. The price of a wrong backend choice is largest where proofs are hardest (absolute seconds grow with workload hardness in all four pairs); on cheap workloads the choice is nearly irrelevant (DarkRISCV default: 6/6/6 s).
4. A property's cost is driven mainly by what it asks the solver to relate across cycles (history through arrays, carry chains or parity networks), not by design size: a 14-18 cell CRC and a 154-cell core span 1 s to more than 1 hour depending on the property.
5. Several structural metrics misread these designs: D_R counts constant lookup ROMs as memory (AES, rule 5); I_C is inflated by sub-module ports in hierarchical designs (divider 0.378 vs 0.063 at top level, AES 0.486 vs 0.116); D_A reads about 0 for
   arithmetic written as gates (divider, CRC, AES); fractions on 14-18 cell designs are noisy. The composite score (paper's chi, code's CHI_NORM) did not separate winners from losers (best single threshold 8-9 of 11 on the earlier table).
6. CVC5 recorded no win on these eleven workloads.

Not supported (do not claim):
- General claims about either the rules or a particular solver require more independent designs. This sample comprises eleven initial workloads on six designs. The authors prepared the harnesses with access to the RTL. Most cells have one observation.
- Any specific cause for the winner pattern. The explanations offered during the work (constant folding favouring Yices on AES; Z3 handling muxes over constants; parity networks hurting SAT-based solvers on CRC; array aliasing on the cache) are hypotheses that were not tested.
- Cross-design comparisons of time per step, because depths differ and several runs use different caps and machines.

Possible follow-up experiments:
- Test the property-class idea: run the older conference designs with a deeper data-following property, or the new designs with control-only properties, and see whether the winner moves.
- Freeze the selector rules before any further test, keep these six designs as the held-out set, and label any later rule change as post-hoc.

## E. Files and provenance
Per-design harness, notes, evidence and controls: `examples/<design>/formal_spec/HARNESS_NOTES.md` (divider: `formal/HARNESS_NOTES.md`). Running log of results and corrections: `extended/results/SUMMARY.md`.
Benchmark script: `extended/solver_bench.py` (columns `t_total_s`, `sby_clock_s`, `sby_process_s`; the older `sby_elapsed_s` is wrong, ignore it). Simulation evidence: `extended/sim/`.
RTL changes made for formal use (all macro-guarded, default builds unchanged): cachecontroller `RAMB16_S8.v` (`FORMAL_NO_MEMINIT`); DarkRISCV `darkriscv.v` (`DARKRISCV_SLTIU_FIX`, a genuine spec deviation).

The [CRC log](../../examples/configurable_crc_core/formal_spec/crc_spec_nmsg8_bmc_k20/logfile.txt) reports Z3 PASS after step 79. Its [saved configuration](../../examples/configurable_crc_core/formal_spec/crc_spec_nmsg8_bmc_k20/config.sby) specifies depth 80 and NMSG=8. The three staged source files match the experiment inputs after normalizing line endings.

## F. Refined harnesses on the author's machine

The author supplied the following terminal results for sequential runs of `extended/phase3_retime.sh`. Each entry gives SBY elapsed clock time and process time in seconds, in that order. TO means no verdict within the common 3,600-second cap. These three workloads are separate from the eleven initial workloads in Table A.

| Workload | Bound | Yices | Bitwuzla | Z3 | CVC5 |
|---|---:|---:|---:|---:|---:|
| Divider v2 | 20 | 2813 / 2706 | 46 / 45 | 732 / 731 | TO |
| SPI v3 | 80 | 1399 / 1398 | 24 / 24 | TO | TO |
| SPI v4, corrected rate logic | 80 | TO | 398 / 398 | TO | TO |

The local SBY logs and timeout markers agree on all twelve verdicts. The author transcript supplies the times above. A [local SPI v3 Yices log](../../mgr/campaigns/spi_ext/refinement_v3/spi_spec_prove_yices/logfile.txt) records 1374 / 1373 seconds. A [local SPI v3 Bitwuzla log](../../mgr/campaigns/spi_ext/refinement_v3/spi_spec_prove_bitwuzla/logfile.txt) records 24 / 23 seconds. Keep these observations distinct from the transcript. SPI v4 enables `SPI_RATE_FIX` and admits additional clock settings. Its timing includes both changes.
