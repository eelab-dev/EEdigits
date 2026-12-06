# Mutation feedback and solver selection

## What prompted each main-campaign refinement?

The SBCCI paper reports the best effective kill rate for each of seven designs. Six reached 90–100%. The [VGA round 1 repeat](../../mgr/campaigns/vga_lcd/runs/rerun_20261126_r1/summary.json) and [round 2 repeat](../../mgr/campaigns/vga_lcd/runs/rerun_20261126_r2/summary.json) each detected 18/20 with the same survivors, M019 and M020. The final 90% agrees with the paper. Its plotted first-round score of 70% does not reproduce. The six new designs allow a separate question. When a mutant survived the initial harness, what did the authors change, and did that change expose the fault?

The published table also labels the best scores for UART RX, full UART, uP8 and SHA3 as R1. The local directories named `runs/r1` record 0/20, 10/20, 13/19 and 5/20 respectively. Later local rounds reproduce the published best scores (18/20, 18/20, 19/19 and 19/19). The manuscript quotes best scores for these designs. A claim about how quickly they reached those scores requires mapping the published round labels to the archived harnesses.

## Scope of the design-level comparison

The conference solver table covers eight designs in nine configurations, including both uP8 workloads. Its main MGR table covers seven designs. Six appear in both tables (full UART, uP8, SHA3, SDRAM, VGA and FFT). The six additional designs all received both evaluations. Before repairing I²C and FIFO this gave 14 solver designs and 13 MGR targets with 12 in common. The [new paired audits](i2c_fifo_repair/README.md) bring the MGR count to 15 targets, 14 of which also have solver results. FFT mutation testing covers the normalization unit. The standalone UART receiver and the full UART are related targets. The three refined-harness timing rows add workloads on existing designs.

### Original-design checks for two supplementary MGR campaigns

The I2C and synchronous FIFO designs already have conference solver results. The following controls explain why the journal uses fresh paired audits for these targets. The originally archived scores remain part of the historical record.

| Archive | Initial control and mutant evidence | Original RTL under the final archived harness |
|---|---|---|
| I2C master | The [original design passes](../../examples/i2c/formal/i2c_master_top_prove/logfile.txt) at depth 80 on the archived first-round RTL and harness. The two rounds contain the same ten edit descriptions. M010 changes only a comment. Its [round-2 run](../../mgr/campaigns/i2c/refinement_v2/runs/M010/i2c_master_top_prove_v2/logfile.txt) fails at step 2. | Replaying the untouched v2 configuration on original RTL with Yices at depth 120 fails at line 140, step 2. Nine of the ten mutant logs also report line 140. The 10/10 reported in the supplementary conference figure cannot measure the gain from refinement. |
| Synchronous FIFO | The FIFO RTL, RAM model, timescale, 16-bit address parameter and 8-bit data parameter match the solver benchmark. Its [original first-round harness passes](../../examples/generic_fifo_lfsr/repro_todo2_aw16_d15/active/generic_fifo_lfsr_prove_yices_d15_aw16/logfile.txt) at depth 15. The three [campaign rounds](../../mgr/campaigns/generic_fifo_lfsr) use samples with 3, 8 and 10 valid mutants. | Replaying the original design with the archived v3 configuration (Z3, depth 40) fails at line 132, step 3, also seen in [M003](../../mgr/campaigns/generic_fifo_lfsr/refinement_v3/runs/M003/generic_fifo_lfsr_prove_v3/logfile.txt). Both the sample and bound changed between the first and last rounds. |

The controls used local image `danchitnis/eedigits@sha256:67f56dd0a0fd9058515302860b8bad5181218854ee085f846342299fb9cdb779`, read-only source directories and separate scratch output. The relevant commands below run inside that image from the repository root. Yosys warns about implicitly declared hierarchical signal references in both revised harnesses. Inspect their elaboration when repairing the checks. A repaired comparison should pass on the original RTL before both harnesses are audited at a common bound on the same executable edits.

```bash
(cd mgr/campaigns/i2c/refinement_v2 && sby -d "$(mktemp -d)/golden" i2c_master_top_prove_v2.sby)
(cd mgr/campaigns/generic_fifo_lfsr/refinement_v3 && sby -d "$(mktemp -d)/golden" generic_fifo_lfsr_prove_v3.sby)
```

## Refinement on the six additional designs

Two of the six new designs received a revised harness in the main campaigns. The divider went from 9/20 to 17/20. SPI went from 12/18 to 15/18 and then 16/18. The denominator counts valid mutants and includes solver timeouts. The RTL edits were matched by mutant identifier, file, and changed expression across the compared rounds. Each new detection below has a corresponding failing assertion in the saved solver log.

| Design | Previously surviving mutants | What the feedback revealed | What detected the fault |
|---|---|---|---|
| Divider | M017, M018, M032, M033 | The quotient could be wrong while the existing remainder checks passed. | Q3 checks that the quotient is zero exactly when the dividend magnitude is smaller than the divisor magnitude, within the documented operand range. |
| Divider | M002, M003, M004, M027 | The existing output checks could pass when the divider stalled. | P1 sets a 16-cycle deadline for requests with divisor magnitude at least 2³⁰. |
| SPI | Top M023 | The reset check ignored the interrupt flag in bit 7. | A2 compares the entire status byte with the specified value. |
| SPI | Top M055, FIFO M011 | A transfer could stall without violating a data assertion. | A8 sets a deadline for the eighth serial-clock rising edge. |
| SPI | Top M054 | Restricting the harness to the fastest clock setting hid a counter fault. | Round 3 admits a second clock rate and checks the completion deadline for that rate. |

Both divider rounds used Bitwuzla at depth 20. The cap rose from 150 to 300 seconds per mutant, and all 20 mutants received a verdict in each round. The quotient assertions apply to divisor magnitudes of at least 2²² because the original RTL has a known quotient defect for some smaller operands. The 16-cycle deadline for the narrower range was derived from the implementation and checked in simulation.

CRC cleared the 85% stopping threshold with its initial harness (13/14). For the cache, AES and DarkRISCV, the authors investigated the below-threshold scores. For example, the cache assertions detected 5 of 10 valid mutants. The five survivors each widened a port. Connecting the original-width interface and simplifying the circuitry gave the same logic as the original design in all five cases. AES and DarkRISCV include survivors for which the authors give a behavioral argument supported by simulation, and DarkRISCV includes an out-of-scope debug output. The authors retained the original harnesses for these four designs. The SPI and divider gains measure detection on the same mutants that guided refinement. The separate study of additional mutation classes and the SPI round on corrected RTL are outside these comparisons.

[Divider campaign](../../mgr/campaigns/divider_ext/REPORT.md) · [SPI campaign](../../mgr/campaigns/spi_ext/REPORT.md) · [All six campaigns](../../mgr/campaigns/MGR_EXTENDED_SUMMARY.md)

## Isolating the SPI assertion edit

The repeat starts from the frozen round-1 SPI harness. It replaces only `(dat_o & 8'h0F) == 8'h05` with `dat_o == 8'h05` at the status-register reset check. The RTL input is either the original SPI core or the original campaign's M023. The four Bitwuzla runs use the same legal-input assumptions and a depth of 80. Reading the newly generated waveform at step 2 gives register address 1, status byte `0x85`, and `spif = 1`. The specification specifies reset value `0x05` in Section 3.3.

| Bitwuzla, depth 80 | Four-bit check | Full-byte check |
|---|---|---|
| Original RTL | PASS | PASS |
| M023 | PASS | FAIL at step 2 |

With the original RTL and the original harness, Bitwuzla passed in 18.44 s. Yices reached the common 120 s limit without a verdict. These are single wall-clock observations. The M023 case was selected because the earlier campaign identified it as a survivor.

[Reproduction script](spi_m023_control/replay.py) · [Verdicts, times and input hashes](spi_m023_control/observations/results.csv) · [Tool versions and image](spi_m023_control/observations/versions.txt) · [New counterexample](spi_m023_control/observations/M023_full_byte_bitwuzla.vcd)

## Checking the structural selector

Applying the repository selector to the archived conference RTL statistics reproduces the choices in Table III across nine configurations of eight designs. The comparison uses the published timing table, including the UART tie. Those configurations were used to develop the rules.

For the six new designs, RTL elaboration and structural profiling were repeated in Yosys. The resulting metrics were passed directly to the existing `select_solver` function. All six designs select Yices. The DarkRISCV profile reported in the draft (154 logic cells) matches the build without the SLTIU correction. The build used for the proofs has 148 logic cells and still selects Yices. Enabling the cache's formal memory-initialization setting changes the port-to-wire bit ratio from 0.392 to 0.421 and also preserves the choice.

Across the eleven extended workloads, Yices finished first on fixed-launch AES and tied with Bitwuzla and Z3 on default DarkRISCV. Bitwuzla finished first on eight workloads and Z3 on free-launch AES. All seven [completion runs](solver-cells-yt9p6nyd/results.csv) reached the 3,600-second cap. Table A now records all 44 solver/workload cells, including timeouts and previously reported lower bounds. Machine, time limit and number of repeats still differ across the original studies. Each design with two harness variants received the same RTL-based recommendation for both.

[RTL profiling replay](heldout_selector_check/replay.py) · [Recomputed profiles and decisions](heldout_selector_check/results.csv) · [Original timing records](CONSOLIDATED.md)

## Changing the launch assumption on the same AES design

The controlled comparison used the same AES-128 RTL, known-answer vector, latency and ciphertext assertions, and depth of 45 steps throughout. The fixed-launch harness asserts both input-valid signals once, at step 1. The free-launch harness lets those signals vary independently after reset, so it also admits idle cycles, one-sided valid signals and consecutive launches. All runs used one host, one tool image and a 300-second wall-clock limit. The recorded configurations differ only in the solver and the launch assumption.

| AES workload | Yices 2.7.0 | Z3 4.17.0 |
|---|---|---|
| Fixed launch, three runs per solver | PASS in 18, 17 and 17 s (median 17 s) | PASS in 21, 19 and 19 s (median 19 s) |
| Free launch, one run per solver | Reached 300 s without a verdict | PASS in 79 s |

For fixed launch, the solver orders were Yices then Z3, Z3 then Yices, and Yices then Z3. Yices finished first in each pair by two or three seconds. With free launch, only Z3 completed within the budget. The original timing table also places Z3 ahead of Yices on free launch (145 s and 2,123 s, respectively). Those measurements belong to the earlier campaign. The new check compares two solvers on one known-answer vector and retains the recorded timeout as a limit on what we observed. It establishes that changing an environment assumption can change which solver finishes first even when the selector sees identical RTL.

[Replay script](aes_launch_check/replay.sh) · [Initial comparisons](aes_launch_check/observations/results.csv) · [Fixed-launch repeats](aes_launch_check/observations_fixed_repeat/results.csv) · [Tool versions](aes_launch_check/observations/versions.txt) · [Input hashes](aes_launch_check/observations/inputs.sha256)

## Material for the SPI narrative

The author confirmed that Claude Sonnet 5.5 produced the [first response](spi_m023_control/cns/response.txt) to the supplied prompt in a fresh chat. The [assessment](spi_m023_control/cns/assessment.md) records the model-version change from the protocol and checks its claims against the waveform. The reply distinguishes the flag change at step 1 from the registered read at step 2, identifies bit 7, and explains the disabled-branch constant flip. Its nearest listed class, `overflow_flag_error`, is inexact. The prompt permitted a plain-language account and supplied the failure step. This case is reported individually.
