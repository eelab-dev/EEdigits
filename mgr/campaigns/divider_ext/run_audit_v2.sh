#!/usr/bin/env bash
# Cover check of refinement v2, then re-audit of the round-1 mutants with it (from any directory).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/divider_ext
rm -rf /tmp/g3; mkdir /tmp/g3; cp $C/baseline/*.v $C/refinement_v2/divider_spec_harness.sv $C/refinement_v2/div_spec_cover.sby /tmp/g3/
cd /tmp/g3; timeout 200 sby -f div_spec_cover.sby 2>&1 | grep -cE 'Reached cover' | sed 's/^/covers reached: /'; timeout 1 true; sby_status=$(grep -E 'DONE' div_spec_cover/status 2>/dev/null); cd "$ROOT"
python3 mgr/tools/audit_runner.py --manifest $C/mutants/r1/manifest.json \
    --rtl-files $C/baseline/timescale.v $C/baseline/CLA_fixed.v $C/baseline/shifter.v $C/baseline/divider_dshift.v \
    --harness-files $C/refinement_v2/divider_spec_harness.sv --sby $C/refinement_v2/div_spec_prove.sby \
    --workdir $C/runs/r2 --timeout 300 > $C/audit_r2_tool.log 2>&1
python3 - <<'PY'
import json, csv
C = 'mgr/campaigns/divider_ext'
s = json.load(open(C + '/runs/r2/summary.json'))
print({k: s[k] for k in ('total_mutants', 'counts', 'effective_kill_rate', 'survived_mutants')})
for row in csv.DictReader(open(C + '/runs/r2/summary.csv')):
    print(row['mutant_id'], row['result'], row['mutation_class'], 'L' + row['line_no'])
PY
echo AUDIT_DONE
