# MGR campaign: configurable CRC core (cfg_crc), extended study

Harness: frozen initial harness `crc_spec_harness.sv` (sha256 155bd4a2...c0d5), CRC-7 configuration, Yices, k=20 (baseline PASS 1 s).
Mutated file: `cfg_crc.v` (33 lines; the only RTL file). Generator: `mgr/tools/mutant_generator.py`, deterministic; it found 16 sites (asked for 20).
Audit: `mgr/tools/audit_runner.py`, 60 s per mutant (60x baseline).

## Round 1 (initial harness, no refinement)
| Class | Count | Mutants |
|---|---|---|
| KILLED | 13 | M002-M004, M006-M009, M011-M016 |
| INVALID (tool) | 1 | M001: `if (rst)` -> `if (!(rst))`; Yosys rejects the async reset ("yields non-constant value") |
| TIMEOUT (tool) | 1 | M005: loop step `i = i + 1` -> `i = i + 0` |
| SURVIVED | 1 | M010: output port `[datw-2:0]` -> `[datw-1:0]` |

Tool-reported: raw kill rate 13/16 = 81.3%, effective kill rate 13/15 = **86.7%**.

## Triage
- M005 -> INVALID. The log shows the run stuck in the Yosys front-end (`base` stage); the solver never started. The mutated loop never terminates,
  so the RTL cannot be elaborated. Rule used: a timeout before the engine starts is an elaboration failure, i.e. INVALID.
- M010 -> equivalent. Yosys resizes the port to the harness's 7-bit connection ("Resizing cell port ... dat_o from 7 bits to 8 bits"); the extra
  bit is cleared by reset and never assigned afterwards, so it is constant 0 and outside the specified CRC width. No behaviour on the specified
  output changes; only a structural port-width check could kill it.

After triage: effective kill rate 13/14 = **92.9%** (same formula as the conference paper: equivalents stay in the denominator).
Breakdown of the remaining survivor: 1 equivalent, 0 harness gaps, 0 masked by assumptions.

## Decision
Effective kill rate >= 85% and no survivor reveals a harness gap, so no refinement round is needed for this design. Adding a check to kill M010
would mean asserting on an implementation port width rather than on specified behaviour, so it was not done.

## Notes
- Only 16 mutants exist for this file; the generator found no more sites. A larger sample would need hand-written mutants or other operators.
- Tool fix made during this campaign: `audit_runner.py` did not enforce its timeout (sby's solver grandchildren kept the output pipes open, so
  Python waited forever). It now runs sby in its own process group and kills the whole group on timeout. Original kept as
  `mgr/tools/audit_runner.py.bak_pre_killpg`. Verdicts are otherwise unchanged.
- Phase 3 (user): re-time the four solvers on this harness. Since no refinement was needed, the refined harness equals the initial one; the
  existing CRC timings already apply.
