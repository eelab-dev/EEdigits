# Pick the next active mutants that are not proven equivalent (to replace proven-equivalent survivors of r1).
import json, os, subprocess, sys
C = sys.argv[1]; need = int(sys.argv[2])
pool = json.load(open(C + '/mutants/pool/manifest.json'))
filt = json.load(open(C + '/mutants/r1/manifest.json'))['filter']
skip = set(filt['dropped_inactive']) | set(filt['selected'])
repl, equiv, slow = [], [], []
for m in pool['mutants']:
    if m['mutant_id'] in skip:
        continue
    try:
        r = subprocess.run(['timeout', '60', 'bash', 'mgr/tools/equiv_check_mutant.sh', C + '/baseline/darkriscv.v', m['mutant_file'],
                            'darkriscv', C + '/baseline', 'FORMAL', 'DARKRISCV_SLTIU_FIX'], capture_output=True, text=True).stdout.strip()
    except Exception as e:
        r = 'ERR ' + str(e)
    tag = 'EQUIV' if r.startswith('EQUIVALENT') else ('NOT-PROVEN' if r else 'TIMEOUT(60s)->treated as not proven')
    print(m['mutant_id'], tag, flush=True)
    if r.startswith('EQUIVALENT'):
        equiv.append(m['mutant_id'])
    else:
        repl.append(m)
    if len(repl) == need:
        break
os.makedirs(C + '/mutants/r1b', exist_ok=True)
out = dict(pool); out['mutants'] = repl; out['total_mutants'] = len(repl)
out['note'] = 'replacements for proven-equivalent survivors of r1: next active mutants not proven equivalent (60 s cap per check)'
out['skipped_equivalent'] = equiv
json.dump(out, open(C + '/mutants/r1b/manifest.json', 'w'), indent=2)
print('replacements:', [m['mutant_id'] for m in repl], '| proven equivalent and skipped:', equiv, flush=True)
