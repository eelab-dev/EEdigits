#!/usr/bin/env bash
# Round 4 (v4): main-campaign SPI mutants (20) and addendum SPI mutants (18) against refinement v4 on the fixed RTL (SPI_RATE_FIX).
# Bitwuzla, k=80; timeout 900 s per mutant (golden 407 s). Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/spi_ext; B=$C/baseline; V=$C/refinement_v4
python3 $V/prep_mutants.py
for s in main_simple_spi_top main_fifo4 add_simple_spi_top; do
  python3 mgr/tools/audit_runner.py --manifest $V/mutants/$s/manifest.json --rtl-files $B/timescale.v $B/fifo4.v $V/simple_spi_top.v \
    --harness-files $V/spi_spec_harness.sv --sby $V/spi_spec_prove_flat.sby --workdir $C/runs/r4_$s --timeout 900 > $C/runs_r4_$s.log 2>&1
  python3 -c "import json;s=json.load(open('$C/runs/r4_$s/summary.json'));print('$s', s['counts'], s.get('survived_mutants'))"
done
echo DONE
