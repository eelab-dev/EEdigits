"""Run the paired controls, covers and fixed mutation samples in a Linux SBY image."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


HERE = Path(__file__).resolve().parent
CASES = {
    "i2c": ("i2c/refinement_v2", "i2c_master_top_formal.v", "repair_i2c", "yices", 64,
            ["i2c_master_defines.v", "i2c_master_bit_ctrl_formal.v", "i2c_master_byte_ctrl_formal.v"]),
    "fifo": ("generic_fifo_lfsr/refinement_v3", "generic_fifo_lfsr.v", "generic_fifo_lfsr_prove_formal",
             "bitwuzla", 12, ["timescale.v", "generic_dpram_formal.v"]),
}


def harness(campaigns, design, phase, full_transfer):
    if design == "i2c":
        if not full_transfer:
            # The short pilot preceded the full-byte follow-up. Preserve its exact input.
            return (HERE / phase / "i2c_harness.sv").read_text()
        return (HERE / "i2c_harness.sv").read_text()
    src = campaigns / "generic_fifo_lfsr/refinement_v1/generic_fifo_lfsr_prove_formal.sv"
    original = src.read_text()
    if phase == "baseline":
        return original
    # M022 and M024 alter the synchronous reset branch. In the original
    # harness that reset is always inactive after the initial asynchronous reset.
    old = "      assume(nReset);\n      assume(!rst);"
    if original.count(old) != 1:
        raise ValueError("FIFO reset assumptions differ from the archived baseline")
    revised = original.replace(old, "      assume(nReset); // Synchronous reset may recur.")
    anchor = "      cover(watched_seen);"
    if revised.count(anchor) != 1:
        raise ValueError("FIFO cover anchor differs from the archived baseline")
    return revised.replace(anchor,
        "      cover($past(nReset && rst && (shadow_count != 0)) && empty);\n" + anchor)


def audit(campaigns, out, design, phase, table, full_transfer, small_fifo):
    rel, dut, top, solver, depth, support = CASES[design]
    campaign = campaigns / rel
    manifest = json.loads((campaign / "mutants/manifest.json").read_text())
    original = (campaign / dut).read_text()
    dut_lines = original.splitlines()
    selected = {"original": original}
    for row in manifest["mutants"]:
        name = row["mutant_id"]
        edited = (campaign / "runs" / name / dut).read_text()
        expected = dut_lines.copy()
        idx = row["line_no"] - 1
        if expected[idx] != row["original_snippet"]:
            raise ValueError(f"{design} {name}: archived edit does not match original")
        expected[idx] = row["mutated_snippet"]
        if edited.splitlines() != expected:
            raise ValueError(f"{design} {name}: unexpected edits in archived RTL")
        if design != "i2c" or name != "M010":  # This manifest entry changes only a comment.
            selected[name] = edited
        elif dut_lines[idx].split("//")[0] != expected[idx].split("//")[0]:
            raise ValueError("Expected a comment-only control")

    sources = support + [dut, "harness.sv"]
    checker = harness(campaigns, design, phase, full_transfer)
    if small_fifo:
        if design != "fifo" or checker.count("FifoAw = 16;") != 1:
            raise ValueError("Expected the 16-address-bit FIFO harness")
        checker = checker.replace("FifoAw = 16;", "FifoAw = 2;")
        checker = checker.replace("cover(watched_seen);", "cover(full);\n      cover(watched_seen);")
        selected = {name: selected[name] for name in ("original", "M018")}
    (out / f"{design}_harness.sv").write_text(checker)
    defines = "-DREVISED " if phase == "revised" and design == "i2c" else ""
    if full_transfer:
        if design != "i2c":
            raise ValueError("The full-transfer workload applies only to I2C")
        depth = 320
        defines += "-DFULL_TRANSFER "
    jobs = [("original", "bmc"), ("original", "cover")]
    jobs.extend((name, "bmc") for name in selected if name != "original")
    for name, mode in jobs:
        tag = f"{design}_{name}_{mode}"
        with tempfile.TemporaryDirectory() as temp:
            work = Path(temp)
            for filename in support:
                shutil.copyfile(campaign / filename, work / filename)
            (work / dut).write_text(selected[name])
            (work / "harness.sv").write_text(checker)
            # Searching successive steps for a late cover costs more than
            # checking these safety properties. Both BMC arms keep the same cap.
            cover_only = full_transfer and mode == "cover"
            engine = f"smtbmc {solver}"
            cap = 600 if cover_only else 180
            config = (f"[options]\nmode {mode}\ndepth {depth}\ntimeout {cap}\n\n"
                      f"[engines]\n{engine}\n\n[script]\n"
                      f"read -formal {defines}{' '.join(sources)}\nprep -top {top}\n\n"
                      f"[files]\n" + "\n".join(sources) + "\n")
            (work / "run.sby").write_text(config)
            (out / f"{design}_{mode}.sby").write_text(config)
            log = out / f"{tag}.log"
            with log.open("w") as dest:
                subprocess.run(["sby", "run.sby"], cwd=work, stdout=dest, stderr=subprocess.STDOUT)
            contents = log.read_text()
            match = re.search(r"DONE \((PASS|FAIL|TIMEOUT),", contents)
            verdict = match[1] if match else "ERROR"
            failures = re.findall(r"failed assertion (\S+) at (\S+)(?: step (\d+))?", contents)
            checked = re.findall(r"Checking assertions in step (\d+)", contents)
            fail_step = (failures[0][2] or checked[-1]) if failures else ""
            for vcd in (work / "run/engine_0").glob("*.vcd"):
                shutil.copyfile(vcd, out / f"{tag}_{vcd.name}")
            table.writerow([design, phase, name, mode, solver, depth, verdict,
                            fail_step, failures[0][1] if failures else "",
                            hashlib.sha256((work / dut).read_bytes()).hexdigest(),
                            hashlib.sha256(checker.encode()).hexdigest()])
            print(tag, verdict, failures[:1], flush=True)
            if verdict == "ERROR" or (name == "original" and verdict != "PASS"):
                raise RuntimeError(f"Inspect {log}; no further mutants for this invocation")


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("campaigns", type=Path)
    args.add_argument("out", type=Path)
    args.add_argument("phase", choices=["baseline", "revised", "paired"])
    args.add_argument("designs", nargs="+", choices=CASES)
    args.add_argument("--full-transfer", action="store_true")
    args.add_argument("--small-fifo", action="store_true", help="Diagnostic on M018 at four entries")
    opts = args.parse_args()
    opts.out.mkdir(parents=True, exist_ok=False)
    for phase in (["baseline", "revised"] if opts.phase == "paired" else [opts.phase]):
        output = opts.out / phase if opts.phase == "paired" else opts.out
        if opts.phase == "paired":
            output.mkdir()
        with (output / "results.csv").open("w", newline="", buffering=1) as handle:
            writer = csv.writer(handle)
            writer.writerow(["design", "phase", "rtl", "mode", "solver", "depth", "verdict", "step",
                             "assertion", "rtl_sha256", "harness_sha256"])
            for design in opts.designs:
                audit(opts.campaigns, output, design, phase, writer, opts.full_transfer, opts.small_fifo)
