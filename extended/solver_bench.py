#!/usr/bin/env python3
"""Solver-timing runner for the extended (journal) solver-selection study.

Runs one SymbiYosys BMC configuration under each SMT backend at one or more
depths, repeating each run, and appends rows to a CSV.  Intended to run inside
the danchitnis/eedigits container (sby, yosys, yices, z3, bitwuzla, cvc5).

For every (solver, depth, rep) a temporary .sby is generated in a scratch
directory with the engine line and depth rewritten and every [files] entry
made absolute, so the source tree is never written to.

Reported times
  t_total  wall-clock of the whole `sby` invocation (front-end + solver);
           this is the T_total used by ASL = T_total / k in the paper.
  t_solve  wall-clock of the smtbmc engine only, parsed from the sby log
           (second resolution, so only trustworthy for longer runs).
Status is one of PASS, FAIL, TIMEOUT, ERROR.
"""
import argparse, csv, os, re, shutil, subprocess, sys, tempfile, time

SOLVERS = ["yices", "bitwuzla", "cvc5", "z3"]


def build_sby(src, solver, depth, dst_dir, extra_opts):
    sec, out = None, []
    src_dir = os.path.dirname(os.path.abspath(src))
    for line in open(src):
        s = line.strip()
        m = re.match(r"\[(\w+)", s)
        if m:
            sec = m.group(1)
            out.append(line.rstrip("\n"))
            continue
        if sec == "options" and s.startswith("depth"):
            out.append(f"depth {depth}")
        elif sec == "engines" and s:
            out.append(f"smtbmc {solver}")
        elif sec == "files" and s:
            # "name" or "name path"; copy semantic is dst-name <- src path
            parts = s.split()
            path = parts[-1]
            name = parts[0] if len(parts) > 1 else os.path.basename(path)
            ap = os.path.normpath(os.path.join(src_dir, path))
            out.append(f"{name} {ap}")
        else:
            out.append(line.rstrip("\n"))
        if sec == "options" and s.startswith("mode"):
            for o in extra_opts:
                out.append(o)
    p = os.path.join(dst_dir, "run.sby")
    open(p, "w").write("\n".join(out) + "\n")
    return p


def run_one(src, solver, depth, timeout, extra_opts, keep=None):
    tmp = tempfile.mkdtemp(prefix="sb_")
    try:
        sby = build_sby(src, solver, depth, tmp, extra_opts)
        t0 = time.time()
        try:
            r = subprocess.run(["sby", "-f", "-d", os.path.join(tmp, "w"), sby],
                               capture_output=True, text=True, timeout=timeout,
                               cwd=tmp)
            t = time.time() - t0
            log = r.stdout + r.stderr
            if "DONE (PASS" in log:
                st = "PASS"
            elif "DONE (FAIL" in log:
                st = "FAIL"
            else:
                st = "ERROR"
        except subprocess.TimeoutExpired:
            t, st, log = time.time() - t0, "TIMEOUT", ""
            subprocess.run(["pkill", "-f", solver], capture_output=True)
        ts = ""
        m = re.search(r"engine_0: finished", log)
        sec = [re.search(r"\]:\s*(\d+):(\d+):(\d+)", l) for l in log.splitlines()
               if "Elapsed clock time" in l]
        if sec and sec[0]:
            h, mi, s = map(int, sec[0].groups())
            ts = h * 3600 + mi * 60 + s
        tp = ""
        pro = [re.search(r"\]:\s*(\d+):(\d+):(\d+)", l) for l in log.splitlines() if "Elapsed process time" in l]
        if pro and pro[0]:
            h, mi, s = map(int, pro[0].groups())
            tp = h * 3600 + mi * 60 + s
        if keep:
            shutil.copy(os.path.join(tmp, "w", "logfile.txt"), keep) \
                if os.path.exists(os.path.join(tmp, "w", "logfile.txt")) else None
        return st, t, (ts, tp), log
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("sby")
    ap.add_argument("--design", required=True)
    ap.add_argument("--workload", required=True, help="harness/bound label")
    ap.add_argument("--depths", type=int, nargs="+", required=True)
    ap.add_argument("--solvers", nargs="+", default=SOLVERS)
    ap.add_argument("--reps", type=int, default=3)
    ap.add_argument("--timeout", type=int, default=120)
    ap.add_argument("--out", required=True)
    ap.add_argument("--opt", action="append", default=[],
                    help="extra line added to [options], e.g. 'multiclock on'")
    a = ap.parse_args()
    new = not os.path.exists(a.out)
    with open(a.out, "a", newline="") as f:
        w = csv.writer(f)
        if new:
            w.writerow(["design", "workload", "solver", "depth", "rep", "status",
                        "t_total_s", "asl_s_per_step", "sby_clock_s", "sby_process_s"])
        for d in a.depths:
            for s in a.solvers:
                for r in range(a.reps):
                    st, t, ts, _ = run_one(a.sby, s, d, a.timeout, a.opt)
                    w.writerow([a.design, a.workload, s, d, r, st, f"{t:.3f}",
                                f"{t/d:.4f}", ts[0], ts[1]])
                    f.flush()
                    print(f"{a.design}/{a.workload} {s:9s} k={d:<4d} #{r} "
                          f"{st:7s} {t:7.2f}s  ASL={t/d:.4f}", flush=True)
                    if st == "TIMEOUT":
                        break  # no point repeating a timeout


if __name__ == "__main__":
    main()
