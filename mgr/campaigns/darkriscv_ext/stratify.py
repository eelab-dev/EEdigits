# Round-robin selection across mutation classes (manifest order within a class).
import collections, json, os, sys

src, out, n = sys.argv[1], sys.argv[2], int(sys.argv[3])
f = json.load(open(src))
by = collections.OrderedDict()
for m in f['mutants']:
    by.setdefault(m['mutation_class'], []).append(m)
available = {c: len(v) for c, v in by.items()}
sel = []
while len(sel) < n and any(by.values()):
    for c in list(by):
        if by[c] and len(sel) < n:
            sel.append(by[c].pop(0))
o = dict(f)
o['mutants'] = sel
o['total_mutants'] = len(sel)
o['note'] = 'stratified round-robin over mutation classes (equality flips excluded at generation)'
os.makedirs(os.path.dirname(out), exist_ok=True)
json.dump(o, open(out, 'w'), indent=2)
print('classes available:', available)
print('selected:', [(s['mutant_id'], s['mutation_class']) for s in sel])
