# Top_PipelinedCipher (OpenCores AES-128 pipelined cipher): initial formal harness from the spec

FROZEN: `aes_spec_harness.sv` (sha256 `cbe13a2e...9584`) default configuration (one launch at step 1, vector V_B), `aes_spec_bmc_k45.sby` (Bitwuzla, k=45), pristine
copy `aes_spec_bmc_k45_frozen_bitwuzla.sby`, `aes_spec_cover_k45.sby`. Golden run: Bitwuzla, k=45, one run, PASS in 494 s (8:14). Cover:
valid_out reached at step 42 (launch at step 1 + 41 stages). Sanity controls fail as expected (section 7).

## 1. Reference
- `AES_Pipelined_Cipher.pdf` (14 pages): module description, interface, architecture (per-round stages, key expansion pipeline, a
  delay register in the final round), verification summary (284 AESVS vectors), synthesis results, "Latency = 41 clock cycles",
  "Throughput = 128 bit / 5 ns". `release_notes.txt`: one clock domain, asynchronous reset, standard doc FIPS 197.
- The functional reference is FIPS-197. Two known-answer vectors: App. B (key 2b7e1516..., pt 3243f6a8..., ct 3925841d...) and
  App. C.1 (key 000102...0f, pt 00112233...ff, ct 69c4e0d8...).

## 2. Checks on the RTL (no RTL change needed)
- iverilog, Yosys elaborate; Verible: only style findings.
- `extended/sim/tb_aes.v`: both FIPS-197 vectors match; three back-to-back blocks on consecutive cycles come out in order and correct;
  latency = 41 register stages (valid_out visible 40 edges after the sampling edge).
- Protocol facts from the RTL: both data_valid_in and cipherkey_valid_in must be high together (first AddRoundKey ANDs them), so each
  block carries its own key; the key schedule runs as a separate 4-stage-per-key pipeline beside the data.

## 3. Structural metrics (real pipeline, scratch copy)
D_A 0.00, D_M 0.087, W 16 (W_norm 0.25), D_R 409600 bits (D_R_norm 0.39), I_C 0.486, CHI_NORM 0.174, 1664 logic cells.
Selector: Yices through rule 5 ("memory-heavy", D_R_norm > 0.30). The "memory" is 200 constant S-box lookup tables ($meminit/$memrd
ROMs: 160 in the data path, 40 in the key schedule), not RAM. I_C is hierarchy-inflated: top level alone is 0.116.

## 4. Depth
The latency is 41 stages, so no output exists before step 42 and any property about the output needs k > 42. k=20 can show nothing
here. Chosen depth: 45 (steps 0..44).

## 5. Harness `aes_spec_harness.sv`
- V1: valid_out(t) == launch(t-41), launch = data_valid_in & cipherkey_valid_in (also: nothing before step 42).
- V2: whenever valid_out, cipher_text equals the FIPS-197 ciphertext of the block launched 41 cycles earlier.
- Assumptions: reset low at step 0 only, no launch in reset; buses driven from constants by a free select bit `sel`.
- Variants (macros): default = one launch at step 1 and one vector; `FV_FREE_LAUNCH` = valids free every cycle;
  `FV_TWO_VEC` = each launch carries V_B or V_C freely (several different blocks in flight).

## 6. Observations while building it (k=45)
- Two-vector, free-launch: cover and proofs did not progress past step 19 (Bitwuzla) / step 28 (Yices) for more than 5 minutes.
- One vector, free launch timing: Bitwuzla stuck at step 21 after about 70 s; Yices stuck at step 29 after about 2 min 50 s.
  Reading: with free launch times every pipeline register is a mux over "did a launch reach this stage", so the solver can no longer
  evaluate the 10 rounds as constants. (These runs were made while three jobs ran in parallel; Docker Desktop later stopped
  responding and was restarted by the user. Later runs were one or two jobs at a time with an 8 GB cap.)
- One vector, single launch at step 1 (frozen default): Bitwuzla PASS 494 s. Cumulative time at steps 10/20/30/40/44: 15/59/170/374/488 s.
  Time added per step grows about linearly (about 2 s near step 10, 8 s near step 20, 15 s near step 30, 25 s near step 40); there is no
  jump when the first output appears at step 42. Each extra step adds another copy of the whole pipeline to the unrolled formula.
- The first cover attempt had a cover that needs two launches (two blocks out on consecutive cycles); it is unreachable when only one
  launch exists, so it was moved under FV_FREE_LAUNCH. Not a design fault.

## 7. Sanity controls (Bitwuzla, k=45, not a mutation study)
- Expected ciphertext of V_B changed in its last bit: V2 fails at step 42.
- Two bytes swapped in the first column of ShiftRows (`{State[0],State[10],State[5],State[15]}`): V2 fails at step 42.
(The first control printed an engine hiccup after reporting the failed assertion; counted as failed.) So the passing harness does check
the ciphertext through all ten rounds and the key schedule.

## 8. Not covered by the frozen configuration
Interleaved or back-to-back launches, one-sided valids, free data and key values, a second vector, reset in flight. The heavier optional
variants `aes_spec_freelaunch_bmc_k45.sby` and `aes_spec_twovec_bmc_k45.sby` cover them and were too heavy to finish in the first attempts.

## 9. Solver results on the frozen harness (user-run, k=45, one run each)
Yices 19 s, Z3 47 s, Bitwuzla 511 s, CVC5 unfinished when reported. Bitwuzla is about 27x slower than Yices here (the opposite of the SPI, divider,
cachecontroller and CRC results). The selector's pick (Yices) is the fastest. Reading is a hypothesis only: with one fixed known-answer vector the
unrolled pipeline is almost entirely constant-foldable; the free-launch and two-vector variants (data no longer constant) have not been timed on Yices/Z3.

## 10. Free-launch variant (user-run, k=45, one run each)
Yices 2123 s clock / 2078 s process; Bitwuzla 5544 s clock / 4299 s process. Yices still fastest. Yices became about 110x slower than on the single-launch
harness (19 s), Bitwuzla about 11x slower (511 s). The data values are still constants in this variant; only the valid timing is free, so it does not test
a symbolic-data workload.
Timing metric: Elapsed clock time is real elapsed time (affected by other processes and Docker overhead); Elapsed process time is CPU time used by the run.
They agree on an idle machine (Yices 2123 vs 2078) and diverge under load (Bitwuzla 5544 vs 4299, earlier Z3 47 vs 27).

## 11. Z3 on the free-launch variant (user-run, k=45)
Z3 145 s, against Yices 2123 s and Bitwuzla 5544 s: Z3 is fastest on the free-launch variant, Yices on the single-launch one. Z3 was about 3x slower than on
the single-launch harness (47 s), Yices about 110x, Bitwuzla about 11x. The previous session's AES harness (free valid pattern) also found Z3 fastest.
Possible reason (untested): free launch timing turns the pipeline registers into muxes over the valid bits; Z3's word-level handling of if-then-else over
constants may cope better than the other solvers there.
