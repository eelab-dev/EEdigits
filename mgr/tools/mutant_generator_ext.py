#!/usr/bin/env python3
"""Addendum mutant generator: mutation classes that mutant_generator.py does not produce.

Classes
  case_body_swap     two adjacent single-line case items exchange their bodies   (e.g. mux lanes: 3'b000: a;  3'b001: b;  ->  a <-> b)
  part_select_shift  a constant part-select [hi:lo] moves by one bit            ([15:8] -> [14:7]; [7:0] -> [8:1])
  bit_select_shift   a constant bit-select [k] moves by one bit                  ([5] -> [4]; [0] -> [1])
  concat_swap        the first two elements of a concatenation are exchanged    ({a, b, c} -> {b, a, c})

Rules
  - Only the code part of a line is mutated (text after // is kept unchanged).
  - Declarations (input/output/inout/wire/reg/logic/parameter/localparam/integer/genvar) are not mutated, so port and signal widths
    never change (width changes produced mostly equivalent mutants in the main campaigns).
  - A mutant whose full text can also be produced by mutant_generator.py is discarded, so the addendum holds only new faults.
  - Deterministic: candidates are emitted in file order. Mutant IDs start with X (X001, ...) to stay distinct from the main campaigns (M...).
  - The manifest has the same format as mutant_generator.py, so filter_inactive_mutants.py, stratify scripts and audit_runner.py work unchanged.

Usage: python3 mutant_generator_ext.py --rtl file.v --out dir --design name [--max-mutants N]
"""
import argparse, json, re, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from repo_paths import to_repo
import mutant_generator as base  # read-only reuse: helpers and the main generator's candidate list

DECL = re.compile(r"^\s*(input|output|inout|wire|reg|logic|parameter|localparam|integer|genvar)\b")
CASE_OPEN = re.compile(r"\b(case|casez|casex)\s*\(")
CASE_CLOSE = re.compile(r"\bendcase\b")
ITEM = re.compile(r"^(\s*)([^:?;]+?)(\s*:\s*)(.+;)\s*$")       # label : body ;   (single line)


def split_code(line):
    i = line.find("//")
    return (line, "") if i < 0 else (line[:i], line[i:])


def eol(line):
    return line[len(line.rstrip("\r\n")):] or "\n"


def gen_case_body_swaps(lines):
    out, depth, block = [], 0, []          # block: case items of the innermost open case, as (idx, indent, label, sep, body)
    stack = []
    for idx, raw in enumerate(lines):
        code, _ = split_code(raw.rstrip("\r\n"))
        if CASE_OPEN.search(code):
            stack.append(block); block = []
            continue
        if CASE_CLOSE.search(code):
            items = block
            for a, b in zip(items, items[1:]):
                if b[0] == a[0] + 1 and a[1] == b[1] and a[4].strip() != b[4].strip():
                    out.append(("case_body_swap", a[0], b[0], a[4], b[4]))
            block = stack.pop() if stack else []
            continue
        if stack or block is not None:
            m = ITEM.match(code)
            if m and stack is not None and len(stack) > 0 and m.group(2).strip() != "default" \
                    and not m.group(4).strip().startswith("begin") and "?" not in m.group(2):
                block.append((idx, m.group(1), m.group(2), m.group(3), m.group(4)))
    res = []
    for cls, ia, ib, body_a, body_b in out:
        new = list(lines)
        ca, cma = split_code(lines[ia].rstrip("\r\n")); cb, cmb = split_code(lines[ib].rstrip("\r\n"))
        ma, mb = ITEM.match(ca), ITEM.match(cb)
        new[ia] = ma.group(1) + ma.group(2) + ma.group(3) + mb.group(4) + cma + eol(lines[ia])
        new[ib] = mb.group(1) + mb.group(2) + mb.group(3) + ma.group(4) + cmb + eol(lines[ib])
        res.append((cls, ia, new, lines[ia].strip() + " || " + lines[ib].strip(),
                    new[ia].strip() + " || " + new[ib].strip()))
    return res


def gen_line_mutations(line):
    code, comment = split_code(line.rstrip("\r\n"))
    if not code.strip() or DECL.match(code):
        return []
    res = []
    # part-select shift: name[hi:lo] with integer literals
    for m in re.finditer(r"(\b[A-Za-z_]\w*)\[(\d+):(\d+)\]", code):
        hi, lo = int(m.group(2)), int(m.group(3))
        if hi < lo:
            continue
        d = -1 if lo > 0 else 1
        rep = f"{m.group(1)}[{hi + d}:{lo + d}]"
        res.append(("part_select_shift", code[:m.start()] + rep + code[m.end():]))
    # bit-select shift: name[k] with an integer literal (not a part-select)
    for m in re.finditer(r"(\b[A-Za-z_]\w*)\[(\d+)\](?!\s*:)", code):
        k = int(m.group(2))
        rep = f"{m.group(1)}[{k - 1 if k > 0 else k + 1}]"
        res.append(("bit_select_shift", code[:m.start()] + rep + code[m.end():]))
    # concatenation swap: innermost {...} without replication or parentheses, swap the first two elements
    for m in re.finditer(r"(?<![\d'])\{([^{}()]*)\}", code):
        parts = [p.strip() for p in m.group(1).split(",")]
        if len(parts) >= 2 and parts[0] != parts[1] and all(parts):
            sw = [parts[1], parts[0]] + parts[2:]
            res.append(("concat_swap", code[:m.start()] + "{" + ", ".join(sw) + "}" + code[m.end():]))
    out, seen = [], set()
    for cls, new_code in res:
        if new_code != code and new_code not in seen:
            seen.add(new_code)
            out.append((cls, new_code + comment + eol(line)))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rtl", required=True); ap.add_argument("--out", required=True); ap.add_argument("--design", required=True)
    ap.add_argument("--max-mutants", type=int, default=200)
    a = ap.parse_args()
    rtl = Path(a.rtl).resolve(); out = Path(a.out).resolve()
    lines = rtl.read_text(encoding="utf-8").splitlines(keepends=True)
    orig = "".join(lines)

    # texts the main generator can produce (any class), to keep only new faults
    states, ctx = base.discover_state_symbols(lines), base.compute_line_contexts(lines)
    main_texts = set()
    for i, l in enumerate(lines, start=1):
        for c in base.generate_mutations_for_line(l, i, states, ctx[i]):
            main_texts.add(base.build_mutant_text(lines, c.line_no, c.mutated_snippet))

    cands = []   # (line_idx, class, full_text, original_snippet, mutated_snippet)
    for cls, ia, new, o, mu in gen_case_body_swaps(lines):
        cands.append((ia, cls, "".join(new), o, mu))
    for i, l in enumerate(lines):
        if base.is_comment_or_blank(l):
            continue
        for cls, nl in gen_line_mutations(l):
            new = list(lines); new[i] = nl
            cands.append((i, cls, "".join(new), l.strip(), nl.strip()))
    cands.sort(key=lambda c: (c[0], c[1], c[4]))

    recs, seen, dup_main = [], set(), 0
    for i, cls, text, o, mu in cands:
        if text == orig or text in seen:
            continue
        if text in main_texts:
            dup_main += 1
            continue
        seen.add(text)
        mid = f"X{len(recs) + 1:03d}"
        mf = out / "mutants" / f"{rtl.stem}__{mid}.v"
        mf.parent.mkdir(parents=True, exist_ok=True)
        mf.write_text(text, encoding="utf-8", newline="")
        recs.append(dict(mutant_id=mid, design=a.design, source_file=to_repo(rtl), mutant_file=to_repo(mf), line_no=i + 1,
                         mutation_class=cls, original_snippet=o, mutated_snippet=mu, status="generated"))
        if len(recs) >= a.max_mutants:
            break
    out.mkdir(parents=True, exist_ok=True)
    (out / "manifest.json").write_text(json.dumps(dict(design=a.design, source_file=to_repo(rtl), total_mutants=len(recs),
                                                      generator="mutant_generator_ext.py", mutants=recs), indent=2), encoding="utf-8")
    by = {}
    for r in recs:
        by[r["mutation_class"]] = by.get(r["mutation_class"], 0) + 1
    print(f"[OK] {rtl.name}: {len(recs)} new mutants {by}; {dup_main} dropped as duplicates of the main generator")


if __name__ == "__main__":
    main()
