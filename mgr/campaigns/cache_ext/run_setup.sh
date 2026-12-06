#!/usr/bin/env bash
# Phase 0/1 setup for the cachecontroller campaign. Run from the repository root (any directory works).
# Mutated files: memory_bank.v (control), eight_to_one_mux_8bit.v (read lane select), RAMB16_S8.v (storage), one_to_eight_demux_8bit.v (write routing).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/cache_ext
rm -rf /tmp/bl_cache; cp -r $C/baseline /tmp/bl_cache && cd /tmp/bl_cache && sby -f cache_spec_prove.sby 2>&1 | grep -E 'DONE|Elapsed clock' | sed 's/.*\] //'
cd "$ROOT"
for f in memory_bank eight_to_one_mux_8bit RAMB16_S8 one_to_eight_demux_8bit; do
  python3 mgr/tools/mutant_generator.py --rtl $C/baseline/$f.v --out $C/mutants/pool_$f --design cache_$f --max-mutants 200 2>&1 | tail -1
  python3 mgr/tools/filter_inactive_mutants.py --manifest $C/mutants/pool_$f/manifest.json --out $C/mutants/filt_$f/manifest.json \
      --keep 200 --define FORMAL_NO_MEMINIT --include-dir $C/baseline | head -1
  python3 -c "import json,collections;m=json.load(open('$C/mutants/filt_$f/manifest.json'));print('  classes:',dict(collections.Counter(x['mutation_class'] for x in m['mutants'])))"
done
