#!/usr/bin/env python3
"""Print selected signals of a yosys-smtbmc VCD as a per-step table."""
import sys, re
f, sigs = sys.argv[1], sys.argv[2:]
ids, names, vals, t = {}, {}, {}, 0
rows = {}
scope = []
for ln in open(f):
    ln = ln.strip()
    if ln.startswith("$scope"): scope.append(ln.split()[2])
    elif ln.startswith("$upscope"): scope.pop()
    elif ln.startswith("$var"):
        p = ln.split(); full = ".".join(scope + [p[4]])
        ids.setdefault(p[3], []).append(full)
    elif ln.startswith("#"):
        rows[t] = dict(vals); t = int(ln[1:])
    elif ln and ln[0] in "01xz" and not ln.startswith("$"):
        for n in ids.get(ln[1:], []): vals[n] = ln[0]
    elif ln.startswith("b"):
        v, i = ln[1:].split()
        for n in ids.get(i, []): vals[n] = v
rows[t] = dict(vals)
def get(r, s):
    c = [k for k in r if k.endswith("." + s) or k == s]
    c.sort(key=len)
    return r[c[0]] if c else "?"
print("t   " + " ".join(f"{s[:9]:>9}" for s in sigs))
for k in sorted(rows):
    r = rows[k]
    print(f"{k:<4}" + " ".join(f"{(hex(int(get(r,s),2)) if set(get(r,s))<=set('01') and get(r,s) else get(r,s)):>9}" for s in sigs))
