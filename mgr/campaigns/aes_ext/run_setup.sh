#!/usr/bin/env bash
# Phase 0/1 setup for the AES campaign. Run from the repository root (any directory works).
# Mutated files (plan): Top_PipelinedCipher, Round, ShiftRows, MixColumns, RoundKeyGen, KeyExpantion. Not mutated: SBox (table entries),
# SubBytes, AddRoundKey (pure wiring/xor wrappers).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/aes_ext
rm -rf /tmp/bl_aes; cp -r $C/baseline /tmp/bl_aes && cd /tmp/bl_aes && sby -f aes_spec_prove.sby 2>&1 | grep -E 'DONE|Elapsed clock' | sed 's/.*\] //'
cd "$ROOT"
M=""
for f in Top_PipelinedCipher Round ShiftRows MixColumns RoundKeyGen KeyExpantion; do
  python3 mgr/tools/mutant_generator.py --rtl $C/baseline/$f.v --out $C/mutants/pool_$f --design aes_$f --max-mutants 200 2>&1 | tail -1
  python3 mgr/tools/filter_inactive_mutants.py --manifest $C/mutants/pool_$f/manifest.json --out $C/mutants/filt_$f/manifest.json \
      --keep 200 --include-dir $C/baseline | head -1
  M="$M $C/mutants/filt_$f/manifest.json"
done
rm -rf $C/mutants/r1
python3 $C/stratify_multi.py 20 $C/mutants/r1 $M
