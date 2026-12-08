#!/usr/bin/env bash
# Round 1: audit every generated mutant (11; pool smaller than 20) against the frozen harness. Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/cache_ext
B=$C/baseline
for f in memory_bank RAMB16_S8 one_to_eight_demux_8bit; do
  python3 mgr/tools/audit_runner.py --manifest $C/mutants/filt_$f/manifest.json \
    --rtl-files $B/memory_bank.v $B/RAMB16_S8.v $B/bufif0_8bit.v $B/eight_to_one_mux_8bit.v $B/one_to_eight_demux_8bit.v $B/three_to_eight_decoder.v \
    --harness-files $B/cache_spec_harness.sv --sby $B/cache_spec_prove.sby --workdir $C/runs/r1_$f --timeout 180 > $C/runs_r1_$f.log 2>&1
  python3 - "$C/runs/r1_$f" <<'PY'
import csv, sys
for r in csv.DictReader(open(sys.argv[1] + '/summary.csv')):
    print(sys.argv[1].split('r1_')[1], r['mutant_id'], r['result'])
PY
done
echo DONE
