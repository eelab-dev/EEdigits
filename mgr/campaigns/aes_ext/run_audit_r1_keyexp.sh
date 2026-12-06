#!/usr/bin/env bash
# Round 1, last file (KeyExpantion). Guarded: elaboration-only pre-check (60 s, 4 GB virtual memory) before the solver.
# A mutant that cannot be elaborated within the cap is INVALID (same rule as before: no engine start = elaboration failure).
# Run from the repository root (in a container started with --memory 6g so a runaway cannot take the Docker VM down).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/aes_ext; B=$C/baseline; f=KeyExpantion
OTHERS="$B/Top_PipelinedCipher.v $B/AddRoundKey.v $B/MixColumns.v $B/Round.v $B/RoundKeyGen.v $B/SBox.v $B/ShiftRows.v $B/SubBytes.v"
python3 - <<'PY' > /tmp/keyexp_ids.txt
import json; m = json.load(open('mgr/campaigns/aes_ext/mutants/r1/KeyExpantion/manifest.json'))
for x in m['mutants']: print(x['mutant_id'], x['mutant_file'])
PY
ok=""
while read id mf; do
  ( ulimit -v 4000000; timeout 60 yosys -q -p "read_verilog $OTHERS $mf; hierarchy -top Top_PipelinedCipher; proc" >/tmp/elab_$id.log 2>&1 )
  rc=$?
  if [ $rc -eq 0 ]; then echo "$id: elaborates"; ok="$ok $id"; else echo "$id: INVALID (elaboration pre-check rc=$rc: $( [ $rc -eq 124 ] && echo 'timeout 60 s' || tail -1 /tmp/elab_$id.log | cut -c1-80))"; fi
done < /tmp/keyexp_ids.txt
python3 - $ok <<'PY'
import json, sys
p = 'mgr/campaigns/aes_ext/mutants/r1/KeyExpantion/manifest.json'
m = json.load(open(p)); keep = set(sys.argv[1:])
m['mutants'] = [x for x in m['mutants'] if x['mutant_id'] in keep]; m['total_mutants'] = len(m['mutants'])
json.dump(m, open('/tmp/keyexp_ok.json', 'w'), indent=2)
PY
python3 mgr/tools/audit_runner.py --manifest /tmp/keyexp_ok.json --rtl-files $B/Top_PipelinedCipher.v $B/AddRoundKey.v $B/KeyExpantion.v $B/MixColumns.v $B/Round.v $B/RoundKeyGen.v $B/SBox.v $B/ShiftRows.v $B/SubBytes.v \
  --harness-files $B/aes_spec_harness.sv --sby $B/aes_spec_prove.sby --workdir $C/runs/r1_$f --timeout 300 > $C/runs_r1_$f.log 2>&1
python3 - <<'PY'
import csv
for r in csv.DictReader(open('mgr/campaigns/aes_ext/runs/r1_KeyExpantion/summary.csv')): print(r['mutant_id'], r['result'])
PY
