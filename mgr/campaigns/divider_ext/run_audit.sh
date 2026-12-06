#!/usr/bin/env bash
# usage (from any directory): run_audit.sh <round-manifest-dir> <runs-dir>
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/divider_ext
python3 mgr/tools/audit_runner.py --manifest $C/mutants/$1/manifest.json \
    --rtl-files $C/baseline/timescale.v $C/baseline/CLA_fixed.v $C/baseline/shifter.v $C/baseline/divider_dshift.v \
    --harness-files $C/baseline/divider_spec_harness.sv --sby $C/baseline/div_spec_prove.sby \
    --workdir $C/runs/$2 --timeout 150
python3 - "$C" "$2" <<'PY'
import json, csv, sys
C, r = sys.argv[1], sys.argv[2]
s = json.load(open(f'{C}/runs/{r}/summary.json'))
print({k: s[k] for k in ('total_mutants', 'counts', 'effective_kill_rate', 'survived_mutants')})
for row in csv.DictReader(open(f'{C}/runs/{r}/summary.csv')):
    print(row['mutant_id'], row['result'], row['mutation_class'], 'L' + row['line_no'], '|',
          row['original_snippet'].strip()[:55], '=>', row['mutated_snippet'].strip()[:55])
PY
echo AUDIT_DONE
