"""Repeat the SPI M023 assertion check in the eedigits Linux toolchain.

Usage: python3 replay.py <spi_ext campaign directory> <new output directory>
The campaign is read-only. Each proof runs sequentially in a temporary directory.
"""

import csv
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time


def replace_once(text, before, after):
    if text.count(before) != 1:
        raise ValueError(f"Expected one occurrence of {before!r}")
    return text.replace(before, after)


def main():
    campaign = Path(sys.argv[1]).resolve()
    output = Path(sys.argv[2]).resolve()
    baseline = campaign / "baseline"
    mutant = campaign / "runs/r1_simple_spi_top/M023/simple_spi_top.v"
    harness = (baseline / "spi_spec_harness.sv").read_text()
    full_byte = replace_once(harness, "(dat_o & 8'h0F) == 8'h05", "dat_o == 8'h05")
    config = (baseline / "spi_spec_prove.sby").read_text()
    if not re.search(r"^depth 80$", config, re.MULTILINE):
        raise ValueError("Expected the conference-extension SPI bound of 80 steps")

    output.mkdir(parents=True, exist_ok=False)
    tools = [("sby", "--version"), ("yosys", "-V"), ("bitwuzla", "--version"), ("yices-smt2", "--version")]
    with (output / "versions.txt").open("w") as versions:
        versions.write(f"Image: {os.environ.get('REPLAY_IMAGE', 'unspecified')}\n")
        for command in tools:
            info = subprocess.check_output(command, text=True, stderr=subprocess.STDOUT)
            versions.write(f"{command[0]}: {info.strip()}\n")

    fields = ["rtl", "reset_check", "solver", "depth", "cap_s", "result", "wall_s", "failure_step",
              "rtl_sha256", "harness_sha256"]
    with (output / "results.csv").open("w", newline="") as results:
        table = csv.DictWriter(results, fieldnames=fields)
        table.writeheader()
        cases = [
            ("original", "low_four", "bitwuzla"),
            ("original", "low_four", "yices"),
            ("M023", "low_four", "bitwuzla"),
            ("original", "full_byte", "bitwuzla"),
            ("M023", "full_byte", "bitwuzla"),
        ]
        for rtl, check, solver in cases:
            name = f"{rtl}_{check}_{solver}"
            with tempfile.TemporaryDirectory() as scratch:
                work = Path(scratch)
                for filename in ("timescale.v", "fifo4.v", "simple_spi_top.v"):
                    shutil.copyfile(baseline / filename, work / filename)
                if rtl == "M023":
                    shutil.copyfile(mutant, work / "simple_spi_top.v")
                (work / "spi_spec_harness.sv").write_text(harness if check == "low_four" else full_byte)
                (work / "run.sby").write_text(replace_once(config, "smtbmc bitwuzla", f"smtbmc {solver}"))
                start = time.monotonic()
                with (output / f"{name}.log").open("w") as log:
                    run = subprocess.run(["timeout", "--kill-after=5s", "120s", "sby", "run.sby"],
                                         cwd=work, stdout=log, stderr=subprocess.STDOUT)
                elapsed = time.monotonic() - start
                log_text = (output / f"{name}.log").read_text()
                verdict = re.search(r"DONE \((PASS|FAIL),", log_text)
                result = "TIMEOUT" if run.returncode == 124 else (verdict[1] if verdict else "ERROR")
                steps = re.findall(r"Checking assertions in step (\d+)", log_text)
                table.writerow(dict(rtl=rtl, reset_check=check, solver=solver, depth=80, cap_s=120,
                                    result=result, wall_s=f"{elapsed:.2f}",
                                    failure_step=steps[-1] if steps and result == "FAIL" else "",
                                    rtl_sha256=hashlib.sha256((work / "simple_spi_top.v").read_bytes()).hexdigest(),
                                    harness_sha256=hashlib.sha256((work / "spi_spec_harness.sv").read_bytes()).hexdigest()))
                results.flush()
                print(f"{name}: {result} ({elapsed:.2f} s)", flush=True)
                if result == "FAIL":
                    trace = work / "run/engine_0/trace.vcd"
                    shutil.copyfile(trace, output / f"{name}.vcd")
                if result == "ERROR":
                    raise RuntimeError(f"Proof invocation failed. See {name}.log")


if __name__ == "__main__":
    main()
