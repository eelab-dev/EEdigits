# MGR campaign: AES-128 pipelined cipher (Top_PipelinedCipher), extended study

Harness: frozen `aes_spec_harness.sv` (sha256 cbe13a2e...), default configuration (one launch at step 1, FIPS-197 vector V_B), Yices
(fastest measured on this harness), k=45; baseline PASS 16 s (flat layout, `baseline/`). Audit timeout 300 s per mutant.
Mutated files (plan): Top_PipelinedCipher, Round, ShiftRows, MixColumns, RoundKeyGen, KeyExpantion. Not mutated: SBox (table entries),
SubBytes, AddRoundKey. Pool: 95 generated (11 + 3 + 11 + 46 + 15 + 9), 2 comment-only dropped, 93 left. Round set: 20 by round-robin over
classes, alternating files within a class (`stratify_multi.py`): Top 4, Round 1, ShiftRows 4, MixColumns 6, RoundKeyGen 3, KeyExpantion 2.

## Round 1 (frozen harness)
| Result | Count | Mutants |
|---|---|---|
| KILLED | 8 | ShiftRows M002; MixColumns M003, M004, M028, M029; RoundKeyGen M009, M010; KeyExpantion M002 |
| SURVIVED | 6 | Top M004, M011; ShiftRows M003, M011; MixColumns M046; RoundKeyGen M013 |
| TIMEOUT | 1 | Round M001 (solver stalled at step 33; see below) |
| INVALID | 5 | Top M003 (multiple drivers on valid_round_data); Top M001, ShiftRows M001, MixColumns M002, KeyExpantion M001 (generate-loop step `i+1` -> `i+0`: elaboration never ends; front-end timeout or the 60 s elaboration pre-check) |
Effective kill rate 8/15 = **53.3%** (conference formula; equivalents and the timeout stay in the denominator).

Incident: KeyExpantion M001 (infinite generate loop) exhausted the Docker VM memory (container limit 8 GB = VM size) and Docker Desktop stopped
responding. After the restart, KeyExpantion was run with a 6 GB container limit and an elaboration-only pre-check (60 s, ulimit 4 GB).

## Triage: all non-killed, non-invalid mutants are equivalent
Port widened by one bit (Top M004 cipher_key, ShiftRows M003 data_in, Round M001 data_in): structurally identical. Baseline and mutant flattened
in the same wrapper with the original widths (`wrap_aes.v`), optimised, internal wires purged, autonamed, compared (`netlist_equiv.sh`, output
`netlist_equiv_r1.txt`): identical netlists (56344 lines). Control ShiftRows M002 (killed) differs (2794 lines not shared).
Note: Round M001 is structurally identical after optimisation, yet Yices timed out on it; the TIMEOUT reflects the shape of the unoptimised
formula, not a behavioural difference.

Reset value of a valid flag 0 -> 1 (Top M011 valid_shift2key_delayed, ShiftRows M011 valid_out, MixColumns M046 valid_out, RoundKeyGen M013
valid_FirstStage): argued equivalent at the cipher ports. Data registers load only when their valid is high and every AddRoundKey stage requires
data valid AND key valid. A spurious valid created by reset at stage s is, t cycles after reset release, at stage s+t; a matching valid on the
other path at that stage would need a launch t-(s+t) < 0 cycles after release, which does not exist. So the spurious pulse dies at the next
AddRoundKey and never reaches valid_out or cipher_text. The mutated module itself is not equivalent (its own output differs right after reset),
so module-level equiv_* cannot prove it. Differential simulation of the whole cipher (`extended/sim/tb_aes_diff.v`, `run_diffsim.sh`,
output `diffsim_r1.txt`): 3 seeds x 20000 cycles, random launches including one-sided valids, random keys and plaintexts, random async reset
pulses: 0 differing cycles for all four (and 0 for the three port-widened mutants). Controls ShiftRows M002 and MixColumns M028: 54094 differing
cycles each.

## Decision
No survivor reveals a harness gap: no refinement; frozen harness unchanged; nothing new to re-time in Phase 3.
Excluding the equivalent mutants (3 structurally identical incl. the timeout, 4 argued): 8/8 = 100% (diagnostic only).
Caveat for the paper: the harness checks one known-answer vector with a single launch. Any data-path mutant that reaches that vector's
computation is killed (AES diffusion), so a strong-looking result here says little about launch-timing behaviour beyond a single launch.
