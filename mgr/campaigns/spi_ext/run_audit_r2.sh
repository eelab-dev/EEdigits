#!/usr/bin/env bash
# Round 2: same 20 mutants against refinement v2 (full SPSR reset value, A8 progress) (Bitwuzla, k=80). Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/spi_ext
B=$C/baseline; R=$C/refinement_v2
for f in simple_spi_top fifo4; do
  python3 mgr/tools/audit_runner.py --manifest $C/mutants/r1/$f/manifest.json \
    --rtl-files $B/timescale.v $B/fifo4.v $B/simple_spi_top.v \
    --harness-files $R/spi_spec_harness.sv --sby $R/spi_spec_prove_flat.sby --workdir $C/runs/r2_$f --timeout 240 > $C/runs_r2_$f.log 2>&1
  python3 - "$C/runs/r2_$f" <<'PY'
import csv, sys
for r in csv.DictReader(open(sys.argv[1] + '/summary.csv')):
    print(sys.argv[1].split("r2_")[1], r['mutant_id'], r['result'], r['mutation_class'], 'L' + r['line_no'], '|',
          r['original_snippet'].strip()[:50], '=>', r['mutated_snippet'].strip()[:50])
PY
done
echo DONE
