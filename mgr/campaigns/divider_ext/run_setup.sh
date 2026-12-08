#!/usr/bin/env bash
# Phase 0/1 setup for the divider campaign. Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/divider_ext
cp -r $C/baseline /tmp/bl_div && cd /tmp/bl_div && sby -f div_spec_prove.sby 2>&1 | grep -E 'DONE|Elapsed clock' | sed 's/.*\] //'
cd "$ROOT"
python3 mgr/tools/mutant_generator.py --rtl $C/baseline/divider_dshift.v --out $C/mutants/pool --design divider --max-mutants 200 2>&1 | tail -1
python3 mgr/tools/filter_inactive_mutants.py --manifest $C/mutants/pool/manifest.json --out $C/mutants/pool_filtered/manifest.json --keep 200 --include-dir $C/baseline | head -1
python3 mgr/tools/stratify_mutants.py $C/mutants/pool_filtered/manifest.json $C/mutants/r1/manifest.json 20
