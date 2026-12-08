# Round-robin selection across mutation classes (alternating files within a class) over several per-file manifests; writes one manifest per file
# (audit_runner.py takes one source file per manifest). usage: stratify_multi.py n out_dir manifest1 [manifest2 ...]
import collections, json, os, sys
n, out = int(sys.argv[1]), sys.argv[2]
mans = [json.load(open(p)) for p in sys.argv[3:]]
per = collections.OrderedDict()   # class -> file -> mutants (manifest order)
for i, m in enumerate(mans):
    for x in m['mutants']:
        per.setdefault(x['mutation_class'], collections.OrderedDict()).setdefault(i, []).append((i, x))
by = collections.OrderedDict()    # within a class, alternate files so every file gets a share
for c, files in per.items():
    lists = list(files.values()); by[c] = []
    while any(lists):
        for l in lists:
            if l: by[c].append(l.pop(0))
print('classes available:', {c: len(v) for c, v in by.items()})
sel = []
while len(sel) < n and any(by.values()):
    for c in list(by):
        if by[c] and len(sel) < n:
            sel.append(by[c].pop(0))
for i, m in enumerate(mans):
    o = dict(m); o['mutants'] = [x for j, x in sel if j == i]; o['total_mutants'] = len(o['mutants'])
    o['note'] = 'stratified round-robin over mutation classes, pooled across files'
    d = os.path.join(out, os.path.splitext(os.path.basename(m['source_file']))[0]); os.makedirs(d, exist_ok=True)
    json.dump(o, open(os.path.join(d, 'manifest.json'), 'w'), indent=2)
    print(os.path.basename(m['source_file']), [(x['mutant_id'], x['mutation_class']) for x in o['mutants']])
