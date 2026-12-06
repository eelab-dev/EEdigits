"""Complete the missing solver timings inside the project's Linux SBY container."""

import argparse
import csv
from pathlib import Path
import platform
import re
import subprocess
import tempfile
import time

from solver_bench import build_sby


ROOT = Path(__file__).resolve().parents[1]
CACHE = "examples/cachecontroller/formal_spec"
AES = "examples/aes-128_pipelined_encryption/formal_spec"
WORKLOADS = {
    "aes-fixed": (f"{AES}/aes_spec_bmc_k45_frozen_bitwuzla.sby", 45, ("cvc5",)),
    "aes-free": (f"{AES}/aes_spec_freelaunch_bmc_k45.sby", 45, ("cvc5",)),
    "cache-full": (f"{CACHE}/cache_spec_bmc_k20_frozen_bitwuzla.sby", 30, ("yices", "z3", "cvc5")),
    "cache-light": (f"{CACHE}/cache_spec_short_bmc_k20.sby", 20, ("cvc5",)),
    "crc8": ("examples/configurable_crc_core/formal_spec/crc_spec_nmsg8_bmc_k20.sby", 80, ("cvc5",)),
}
# Optional cells from the earlier refined-versus-initial divider table.
DIVIDER = ("mgr/campaigns/divider_ext/baseline/div_spec_prove.sby", 20, ("z3", "cvc5"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("groups", nargs="*", metavar="WORKLOAD",
                        help=", ".join([*WORKLOADS, "divider-baseline"]) + " (default: all seven initial-table gaps)")
    parser.add_argument("--cap", type=int, default=3600, help="wall-clock limit per cell in seconds")
    parser.add_argument("--setup", action="store_true", help="ask SBY to stage the inputs without timing a solver")
    parser.add_argument("--output-parent", type=Path, default=ROOT / "extended/results")
    args = parser.parse_args()
    groups = args.groups or list(WORKLOADS)
    available = {**WORKLOADS, "divider-baseline": DIVIDER}
    if args.cap < 1 or len(set(groups)) != len(groups) or any(g not in available for g in groups):
        parser.error("use a positive cap and distinct workload names from --help")

    folder = Path(tempfile.mkdtemp(prefix="solver-setup-" if args.setup else "solver-cells-",
                                   dir=args.output_parent.resolve()))
    print(f"Run directory: {folder}", flush=True)
    with (folder / "environment.txt").open("w") as info:
        cpuinfo = Path("/proc/cpuinfo").read_text().splitlines()
        cpu = next((line for line in cpuinfo if line.startswith("model name")), platform.machine())
        print(platform.platform(), platform.node(), cpu, f"cap_s={args.cap}", sep="\n", file=info, flush=True)
        for cmd in (["sby", "--version"], ["yosys", "-V"], ["z3", "--version"],
                    ["yices-smt2", "--version"], ["cvc5", "--version"]):
            subprocess.run(cmd, stdout=info, stderr=subprocess.STDOUT, check=True)

    with (folder / "results.csv").open("w", newline="") as output:
        table = csv.writer(output)
        table.writerow(("workload", "solver", "depth", "cap_s", "result", "wall_s", "sby_clock_s", "sby_process_s"))
        for group in groups:
            source, depth, solvers = available[group]
            for solver in solvers:
                case = folder / f"{group}-{solver}"
                case.mkdir()
                config = build_sby(str(ROOT / source), solver, depth, str(case), [])
                cmd = ["timeout", "--kill-after=5s", f"{args.cap}s", "sby"]
                if args.setup:
                    cmd.append("--setup")
                cmd.extend(["-d", "work", config])
                print(f"{group} / {solver}, depth {depth}", flush=True)
                start = time.monotonic()
                log = case / "console.log"
                with log.open("w") as stream:
                    run = subprocess.run(cmd, cwd=case, stdout=stream, stderr=subprocess.STDOUT)
                elapsed = time.monotonic() - start
                log_text = log.read_text(errors="replace")
                verdict = re.search(r"DONE \((PASS|FAIL),", log_text)
                if run.returncode == 124:
                    result = "TIMEOUT"
                elif args.setup and run.returncode == 0:
                    result = "SETUP"
                elif verdict and (verdict[1], run.returncode) in {("PASS", 0), ("FAIL", 2)}:
                    result = verdict[1]
                else:
                    result = "ERROR"
                times = [re.search(r"Elapsed " + kind + r" time[^\n]*\((\d+)\)\s*$", log_text, re.M)
                         for kind in ("clock", "process")]
                table.writerow((group, solver, depth, args.cap, result, f"{elapsed:.2f}",
                                *(m[1] if m else "" for m in times)))
                output.flush()
                print(f"{result} ({elapsed:.2f} s)", flush=True)
                if result == "ERROR" or (args.setup and result != "SETUP"):
                    raise SystemExit(f"Check {log}")


if __name__ == "__main__":
    main()
