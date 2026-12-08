# MGR campaign: SPI (simple_spi_top + fifo4), extended study

Initial harness: frozen spec harness `spi_spec_harness.sv` (sha256 21435ee0...), Bitwuzla, k=80; baseline PASS 17 s (flat layout, `baseline/`).
Mutated files: simple_spi_top.v and fifo4.v. Pool: 83 + 13 generated; 14 + 3 dropped as delay-only (`#1` -> `#0`; ignored by synthesis
and formal; new filter rule in `mgr/tools/filter_inactive_mutants.py`, no effect on earlier campaigns: their RTL has no delays); 0 comment-only,
0 inactive; 69 + 10 left. Round set: 20 by round-robin over classes, alternating files within a class (`stratify_multi.py`): 15 + 5.
Timeout 240 s per mutant.

## Round 1 (frozen harness)
KILLED 12, SURVIVED 6, INVALID 2 -> effective kill rate 12/18 = **66.7%**.
INVALID: M001 (async-reset condition inverted: Yosys "async reset yields non-constant value"), M032 (two drivers on rfempty).
| Survivor | Change | Diagnosis |
|---|---|---|
| M055 | divider condition `spe & (...)` -> `spe | (...)` | clkcnt wraps to 0xFFF, SCK stalls, the transfer never completes: harness gap (no progress check) |
| fifo M011 | `empty = (wp==rp) & !gb` -> `... | !gb` | write FIFO always looks empty, no transfer starts: same gap |
| M023 | SPIF set to 1 while SPE=0 | SPSR reads SPIF=1 after reset; A2 checked SPSR[3:0] only: harness gap (datasheet 3.3: reset value 0x05, full byte) |
| M054 | `|clkcnt` -> `&clkcnt` | masked by W3 (fastest rate: clkcnt always 0) |
| M038 | `dwom = spcr[5]` -> `spcr[4]` | dwom is never used: PROVEN equivalent (equiv_check_mutant.sh, EXTRA=fifo4.v, PURGE=1) |
| fifo M002 | `full = (wp==rp) & gb` -> `(wp!=rp) & gb` | masked by W4 (one byte in flight, gb never set); FIFO-full flags declared out of scope |

## Refinement v2 (`refinement_v2/`, sha256 49aafcde...)
- A2: SPSR reset value checked on the full byte (0x05), was bits 3:0.  [datasheet 3.3]
- A8: progress. An accepted SPDR write reaches its 8th SCK rise within 20 cycles (divide-by-2: 8 SCK periods = 16 cycles + 4 start-up). [3.5.2, 4.2.1]
Golden PASS 21 s (Bitwuzla k=80). Covers: all original triggers + A2 SPSR trigger reached; latency probes show completion exactly 16 cycles after acceptance.
Round 2: KILLED 15, SURVIVED 3 (M038, M054, fifo M002), INVALID 2 -> **83.3%** (M055, fifo M011, M023 now killed).

## Refinement v3 (`refinement_v3/`, sha256 b3d22124...)
- W3 relaxed: SPR in {00, 01} (divide by 2 or 4), the same SPR for every SPCR write (`anyconst`); was SPR = 00 only.
- A8 bound rate-dependent: 20 cycles (divide by 2), 36 cycles (divide by 4).
Golden PASS 30 s. Covers: divide-by-4 transfer completes at step 35 (latency <= 31 cycles; 32, 33, >= 34 unreachable); divide-by-2 unchanged.
Round 3: KILLED 16, SURVIVED 2 (M038, fifo M002), INVALID 2 -> **88.9%** (meets T = 85%). M054 killed (at divide by 4 clkcnt=1 never decrements, SCK stalls).

| Round | Harness | Killed | Survived | Invalid | Effective kill rate |
|---|---|---|---|---|---|
| 1 | initial (frozen) | 12 | 6 | 2 | 66.7% |
| 2 | v2 (full SPSR reset, progress A8) | 15 | 3 | 2 | 83.3% |
| 3 | v3 (v2 + SPR in {00,01}) | 16 | 2 | 2 | 88.9% |

Remaining survivors: M038 proven equivalent; fifo M002 masked by W4 (FIFO-full needs 4 bytes queued; multi-byte occupancy is out of scope).
Stopped after round 3.

## Phase 3 (user)
Re-time the four solvers on `refinement_v3/spi_spec_prove.sby` (runs in place; Bitwuzla, k=80 as shipped). v2 is an intermediate step.
Cost on the assistant's machine, Bitwuzla k=80: frozen 17 s, v2 21 s, v3 30 s. Note v3 also widens the workload (two clock rates).

## Refinement v4 (addendum follow-up; `refinement_v4/`, RTL with SPI_RATE_FIX)
Finding: three of the twelve clock rates of the original RTL are wrong (ESPR/SPR 0010, 0100, 0101 divide by 8, 64, 16; data sheet 3.5.2: 16, 8, 64;
`extended/sim/tb_spi_rates.v`). Fixed behind `ifdef SPI_RATE_FIX` in examples/spi_core/simple_spi_top.v (default build unchanged; with the macro 12/12
rates match; mode-0 regression unchanged). v4 harness: any legal rate (mode 0), W7 no SPCR/SPER write while a byte is in flight (until it is in the
RX buffer), W5 rate-aware, A8 per-rate bound, A9 SPIF clear-on-write-1 (3.3.1), A10 SCK half period per rate (3.5.2).
Golden PASS on the fixed RTL (Bitwuzla k=80, 407 s), all 17 covers reached; on the unfixed RTL it fails at once (A10).
Three harness timing mistakes were corrected while building v4 (SPIF read latency, RX visibility at slow rates, rate change in the last half period).
Round 4 (same 20 main mutants, fix inserted): 16 K, 2 S (M038 proven equivalent, fifo M002 masked by W4), 2 I -> 88.9% (unchanged).
Addendum mutants (18) against v4: 11 K, 4 S (X005 masked by W4; X013-X015 slow-rate table swaps), 2 T (X016, X017 slow-rate swaps), 1 I -> 64.7%
(v3: 35.3%). The slow-rate swaps (divide-by-128 and slower) cannot show within 80 steps.
Phase 3 (user): `refinement_v4/spi_spec_prove.sby` (in extended/phase3_retime.sh as `spi4`).
