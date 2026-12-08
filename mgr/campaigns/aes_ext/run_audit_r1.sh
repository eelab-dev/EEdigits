#!/usr/bin/env bash
# Round 1: audit the 20 stratified mutants against the frozen harness (Yices, k=45). Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/aes_ext
B=$C/baseline
RTL="$B/Top_PipelinedCipher.v $B/AddRoundKey.v $B/KeyExpantion.v $B/MixColumns.v $B/Round.v $B/RoundKeyGen.v $B/SBox.v $B/ShiftRows.v $B/SubBytes.v"
for f in Top_PipelinedCipher Round ShiftRows MixColumns RoundKeyGen KeyExpantion; do
  python3 mgr/tools/audit_runner.py --manifest $C/mutants/r1/$f/manifest.json --rtl-files $RTL \
    --harness-files $B/aes_spec_harness.sv --sby $B/aes_spec_prove.sby --workdir $C/runs/r1_$f --timeout 300 > $C/runs_r1_$f.log 2>&1
  python3 - "$C/runs/r1_$f" <<'PY'
import csv, sys
for r in csv.DictReader(open(sys.argv[1] + '/summary.csv')):
    print(sys.argv[1].split('r1_')[1], r['mutant_id'], r['result'])
PY
done
echo DONE
