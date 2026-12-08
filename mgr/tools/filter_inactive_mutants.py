#!/usr/bin/env python3
"""Drop mutants that cannot change the elaborated design: comment-only, simulation-delay-only (`#1` -> `#0`),
or in preprocessor-inactive code.

Each mutant file and the baseline are run through `iverilog -E` with the same defines and include path.
If the preprocessed text is identical, the mutation is in an inactive `ifdef` branch (or is otherwise removed by
the preprocessor) and the mutant is discarded as equivalent.  The first --keep active mutants, in manifest order,
are written to a new manifest that audit_runner.py can use unchanged.  Run inside the eedigits container.

Usage:
  python3 filter_inactive_mutants.py --manifest pool/manifest.json --out r1/manifest.json --keep 20 \
      --define FORMAL --define DARKRISCV_SLTIU_FIX --include-dir baseline
"""
import argparse, json, re, subprocess, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from repo_paths import from_repo


def preprocess(path, defines, incdirs):
    cmd = ["iverilog", "-E", "-o", "/dev/stdout"] + [f"-D{d}" for d in defines] + [f"-I{i}" for i in incdirs] + [str(path)]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        return None, r.stderr
    # drop line markers and blank lines so that only real code is compared
    lines = [l.rstrip() for l in r.stdout.splitlines() if l.strip() and not l.startswith("`line")]
    return "\n".join(lines), ""


def strip_delays(text):
    # `#1`, `#0.5` etc. are simulation delays, ignored by synthesis and formal; `#(` parameter overrides are untouched
    return re.sub(r"#\s*\d+(\.\d+)?", "#", text)


def strip_comments(text):
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return "\n".join(re.sub(r"//.*", "", l).rstrip() for l in text.splitlines() if re.sub(r"//.*", "", l).strip())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--keep", type=int, default=20)
    ap.add_argument("--define", action="append", default=[])
    ap.add_argument("--include-dir", action="append", default=[])
    a = ap.parse_args()

    m = json.load(open(a.manifest))
    base, err = preprocess(from_repo(m["source_file"]), a.define, a.include_dir)
    if base is None:
        sys.exit(f"baseline does not preprocess: {err}")
    base_src = strip_comments(open(from_repo(m["source_file"])).read())
    base_src_nd = strip_delays(base_src)
    base = strip_comments(base)
    kept, dropped, failed, comment_only, delay_only = [], [], [], [], []
    for mu in m["mutants"]:
        mu_src = strip_comments(open(from_repo(mu["mutant_file"])).read())
        if mu_src == base_src:
            comment_only.append(mu["mutant_id"])      # mutation only touched a comment
            continue
        if strip_delays(mu_src) == base_src_nd:
            delay_only.append(mu["mutant_id"])        # mutation only changed a simulation delay
            continue
        txt, err = preprocess(from_repo(mu["mutant_file"]), a.define, a.include_dir)
        if txt is not None:
            txt = strip_comments(txt)
        if txt is None:
            failed.append(mu["mutant_id"])          # keep: the audit will classify it (likely INVALID)
            kept.append(mu)
        elif txt == base:
            dropped.append(mu["mutant_id"])
        else:
            kept.append(mu)
    selected = kept[: a.keep]
    out = dict(m)
    out["mutants"] = selected
    out["total_mutants"] = len(selected)
    out["filter"] = {"defines": a.define, "include_dirs": a.include_dir, "pool_size": len(m["mutants"]),
                     "dropped_inactive": dropped, "dropped_comment_only": comment_only, "dropped_delay_only": delay_only, "preprocess_failed": failed,
                     "selected": [x["mutant_id"] for x in selected]}
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    json.dump(out, open(a.out, "w"), indent=2)
    print(f"pool {len(m['mutants'])}: dropped {len(comment_only)} comment-only, {len(delay_only)} delay-only, {len(dropped)} inactive; kept {len(kept)}; selected {len(selected)}")
    print("comment-only:", " ".join(comment_only))
    print("delay-only:", " ".join(delay_only))
    print("inactive:", " ".join(dropped))


if __name__ == "__main__":
    main()
