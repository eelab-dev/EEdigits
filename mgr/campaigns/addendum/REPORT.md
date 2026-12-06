# Addendum: generator extension (new mutation classes), all six designs

Separate from the main campaigns: no main-campaign mutant, harness or result was changed. New tool `mgr/tools/mutant_generator_ext.py`
(classes case_body_swap, part_select_shift, bit_select_shift, concat_swap; declarations not mutated; mutants that the main generator can also
produce are discarded; IDs X001...). Same files, filter (`filter_inactive_mutants.py`) and selection (20 by round-robin over classes,
alternating files) as the main campaigns. Each design audited against the harness it ended with in the main study (divider refinement v2,
SPI refinement v3, frozen otherwise), with the same solver and depth. Scripts: `setup_pools.sh`, `run_audits.sh`; output `run_audits.out`.

## Results
| Design | Harness | Solver, k | New pool (generated -> kept) | Audited | K | S | T | I | Effective kill rate |
|---|---|---|---|---|---|---|---|---|---|
| CRC | frozen | Yices, 20 | 0 -> 0 | 0 | - | - | - | - | n/a (no site for the new classes) |
| DarkRISCV | frozen | Yices, 20 | 108 -> 71 | 20 | 12 | 8 | 0 | 0 | 60.0% |
| Divider | refinement v2 | Bitwuzla, 20 | 18 -> 15 | 15 | 15 | 0 | 0 | 0 | 100% |
| Cachecontroller | frozen | Bitwuzla, 20 | 120 -> 120 | 20 | 18 | 0 | 0 | 2 | 100% |
| SPI | refinement v3 | Bitwuzla, 80 | 18 -> 18 | 18 | 6 | 11 | 0 | 1 | 35.3% |
| SPI | refinement v4 (fixed RTL) | Bitwuzla, 80 | same 18 | 18 | 11 | 4 | 2 | 1 | 64.7% |
| AES-128 | frozen | Yices, 45 | 101 -> 101 | 20 | 19 | 0 | 0 | 1 | 100% |
INVALID: multiple drivers created by a shifted index on the left-hand side of a port list or assign (cache X001, X002; SPI X006; AES X001).

## Survivor triage
DarkRISCV (8), all PROVEN equivalent (`run_equiv_darkriscv.sh`, output `equiv_darkriscv.txt`; equiv_check_mutant.sh with
FORMAL, DARKRISCV_SLTIU_FIX; control: killed X001 not proven):
- X003, X004, X011, X012: part-select shift inside the constants ALL1 (= -1) / ALL0 (= 0): every slice of the same width has the same value.
- X010 (b-type), X019 (j-type): concat swap of IDATA[31] with the sign-extension block, which consists only of copies of IDATA[31]: same value.
- X032, X038: inside XUIMM, which was already proven dead in the main campaign (M016-M020 proven equivalent).
SPI (11):
- X009-X017 (9): case_body_swap in the clock-divider table for ESPR/SPR values other than 0000/0001. Masked by assumption W3 (v3 allows SPR in
  {00, 01} with ESPR = 00 only): 10 of the 12 legal rates are never exercised.
- X005: WCOL clear uses dat_i[5] instead of dat_i[6]. Masked by W4 (WCOL needs a write to a full FIFO; one byte in flight).
- X004: SPIF clear uses dat_i[6] instead of dat_i[7]. HARNESS GAP: specification 3.3.1 "To clear the interrupt write the status register with the
  SPIF bit set" is not checked. SPSR writes are allowed by the workload, so this is checkable without changing the assumptions.

## Side finding (CONFIRMED by simulation, extended/sim/tb_spi_rates.v; fixed behind SPI_RATE_FIX, see spi_ext/REPORT.md v4): SPI clock-divider table vs specification
With clkcnt reloaded to N, SCK toggles every N+1 cycles, so the divide ratio is 2(N+1). RTL table: 0000:0 0001:1 0010:3 0011:f 0100:1f
0101:7 ... gives divide 2, 4, 8, 32, 64, 16, 128, ... The specification (3.5.2) says 2, 4, 16, 32, 8, 64, 128, ... So ESPR/SPR = 0010, 0100 and 0101
appear permuted (8/64/16 instead of 16/8/64); the RTL comments carry the specification values. Hidden in the main study because W3 restricts the
workload to the two fastest rates. Not yet confirmed by simulation (Docker kept free for the user's Phase 3 runs).

## Reading
- The new classes reached code the main generator could not (cachecontroller read mux: 4/4 lane swaps killed; AES/divider wiring: all killed),
  and found one new harness gap (SPI SPIF clear) plus a workload blind spot (SPI clock rates) that hides a likely DUT/specification mismatch.
- As in the main study, most non-killed mutants on DarkRISCV are equivalent (constants, dead logic).
