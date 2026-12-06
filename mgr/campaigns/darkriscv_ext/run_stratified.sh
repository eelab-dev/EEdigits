#!/usr/bin/env bash
# Stratified round for DarkRISCV: second pool without equality flips, filter, round-robin 20, audit.
# Run from the repository root.
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
set -u
C=mgr/campaigns/darkriscv_ext
python3 mgr/tools/mutant_generator.py --rtl $C/baseline/darkriscv.v --out $C/mutants/pool2 --design darkriscv_s \
    --max-mutants 200 --exclude-classes equality_flip 2>&1 | tail -1
python3 mgr/tools/filter_inactive_mutants.py --manifest $C/mutants/pool2/manifest.json --out $C/mutants/pool2_filtered/manifest.json \
    --keep 200 --define FORMAL --define DARKRISCV_SLTIU_FIX --include-dir $C/baseline | head -1
python3 $C/stratify.py $C/mutants/pool2_filtered/manifest.json $C/mutants/r2s/manifest.json 20
python3 mgr/tools/audit_runner.py --manifest $C/mutants/r2s/manifest.json \
    --rtl-files $C/baseline/darkriscv.v $C/baseline/config.vh \
    --harness-files $C/baseline/dark_spec_harness.sv --sby $C/baseline/dark_spec_prove.sby \
    --workdir $C/runs/s1 --timeout 60 > $C/runs_s1.log 2>&1
python3 - <<'PY'
import json, csv
C = 'mgr/campaigns/darkriscv_ext'
s = json.load(open(C + '/runs/s1/summary.json'))
print({k: s[k] for k in ('total_mutants', 'counts', 'effective_kill_rate', 'survived_mutants')})
for r in csv.DictReader(open(C + '/runs/s1/summary.csv')):
    print(r['mutant_id'], r['result'], r['mutation_class'], 'L' + r['line_no'], '|',
          r['original_snippet'].strip()[:58], '=>', r['mutated_snippet'].strip()[:58])
PY
