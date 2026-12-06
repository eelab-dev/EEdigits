# MGR campaign: cachecontroller (memory_bank), extended study

Harness: frozen `cache_spec_harness.sv` (sha256 318482a7...), Bitwuzla, k=20, `-DFORMAL_NO_MEMINIT`; baseline PASS 14 s (flat layout, `baseline/`).
Mutated files: memory_bank.v (control), RAMB16_S8.v (storage), eight_to_one_mux_8bit.v (read lane select), one_to_eight_demux_8bit.v (write routing).

## Mutant pool
The generator produced only 11 mutants over the four files (target was 20):
| File | Generated | Comment-only / inactive dropped | Audited |
|---|---|---|---|
| memory_bank.v | 8 (2 predicate inversion, 1 index shift, 5 port-width constant) | 0 / 0 | 8 |
| RAMB16_S8.v | 4 | 0 / 2 (inside the `ifndef FORMAL_NO_MEMINIT` init loop) | 2 |
| eight_to_one_mux_8bit.v | 0 (case items and part-selects are not mutated by the generator) | - | 0 |
| one_to_eight_demux_8bit.v | 1 (index shift) | 0 / 0 | 1 |
All 11 were audited (no stratification needed). Timeout 180 s per mutant.

## Round 1 (frozen harness)
| Mutant | Change | Result |
|---|---|---|
| mb M001 | `if (EN)` -> `if (!(EN))` (bank enable logic) | KILLED |
| mb M002 | `if (WE)` -> `if (!(WE))` (write vs burst read) | KILLED |
| mb M003 | bank0 enabled by `REG_EN[1]` | KILLED |
| mb M004-M008 | SELECT / ADDR / DI / DO_BUF / REG_EN_DBG port widened by one bit | SURVIVED (structurally identical, hence equivalent; see below) |
| RAM M001 | `if (EN)` inverted in RAMB16_S8 | KILLED |
| RAM M002 | `if (WE)` inverted in RAMB16_S8 | KILLED |
| demux M001 | DEC0 drives `d[1]` instead of `d[0]` | INVALID (multiple conflicting drivers for `d[1]`; smt2 export error) |

KILLED 5, SURVIVED 5, INVALID 1 -> effective kill rate 5/10 = **50%** (conference formula, equivalents stay in the denominator).
Diagnostic only, excluding the equivalent mutants: 5/5 = 100% (a sample of five; it shows the harness catches what the generator produces, not that the harness is strong).

## Survivors: structurally identical to the baseline, hence equivalent
M004-M008 widen a top-level port by one bit. With the harness (and any user) connected at the original widths, the extra input bit is 0
and unused (sub-modules take the original width), the extra output bit is undriven (DO_BUF) or a zero extension (REG_EN_DBG) and never read.
Check (`netlist_equiv.sh`, output in `netlist_equiv_r1.txt`): baseline and mutant are each flattened inside the same wrapper with the original
port widths (`wrap_mb.v`), optimised, internal wires purged, remaining wires named structurally (`autoname`), counters stripped, netlists compared.
M004, M005, M006: identical netlists. M007, M008: identical up to the order of three identical continuous assigns (order of continuous assigns has no semantic effect).
Why this shows equivalence: flatten/opt are semantics-preserving (same trust as the formal flow), and identical netlists behave identically for every input and initial state.
Limits: (1) equivalence holds at the original port widths, i.e. as the interface is used; (2) this is a structural identity check, not a solver proof: a differing netlist would have been inconclusive.
Control: the killed mutant M003 differs (36 lines). The equiv_* flow used for the other designs cannot be applied directly (port widths differ,
and 8 x 2048-byte memories are too large for memory_map).

## Decision
No survivor indicates a harness gap, so no refinement. The frozen harness is unchanged: nothing new to re-time in Phase 3.
Limitation to state in the paper: the generator gives a very small pool here (11, of which 5 are port-width equivalents and 1 invalid), and it
cannot mutate the read mux at all. The data check C1 was already shown to catch a mux lane swap in the harness sanity controls
(examples/cachecontroller/formal_spec/HARNESS_NOTES.md, section 4.6), but that was a hand-made control, not part of this campaign.
