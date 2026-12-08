#!/usr/bin/env bash
# Round 1: audit the 20 stratified mutants against the frozen spec harness (Bitwuzla, k=80). Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/spi_ext
B=$C/baseline
for f in simple_spi_top fifo4; do
  python3 mgr/tools/audit_runner.py --manifest $C/mutants/r1/$f/manifest.json \
    --rtl-files $B/timescale.v $B/fifo4.v $B/simple_spi_top.v \
    --harness-files $B/spi_spec_harness.sv --sby $B/spi_spec_prove.sby --workdir $C/runs/r1_$f --timeout 240 > $C/runs_r1_$f.log 2>&1
  python3 - "$C/runs/r1_$f" <<'PY'
import csv, sys
for r in csv.DictReader(open(sys.argv[1] + '/summary.csv')):
    print(sys.argv[1].split('r1_')[1], r['mutant_id'], r['result'], r['mutation_class'], 'L' + r['line_no'], '|',
          r['original_snippet'].strip()[:50], '=>', r['mutated_snippet'].strip()[:50])
PY
done
echo DONE
