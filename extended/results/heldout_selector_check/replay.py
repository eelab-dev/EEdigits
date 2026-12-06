"""Recompute the six extended-study RTL profiles and apply the repository selector.

Run from anywhere: the designs are read from examples/ and the selector from
manage_formal.py and extract_complexity_metrics.py in the repository root.
CSV goes to stdout.
"""

import csv
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))

from extract_complexity_metrics import analyze_complexity
from manage_formal import select_solver


aes = "Top_PipelinedCipher AddRoundKey KeyExpantion MixColumns Round RoundKeyGen SBox ShiftRows SubBytes"
cache = "memory_bank RAMB16_S8 bufif0_8bit eight_to_one_mux_8bit one_to_eight_demux_8bit three_to_eight_decoder"
profiles = [
    ("spi_core", "simple_spi_top", "fifo4 simple_spi_top", "", ""),
    ("signed_integer_divider", "divider_dshift", "CLA_fixed shifter divider_dshift", "", ""),
    ("cachecontroller", "memory_bank", cache, "", ""),
    ("cachecontroller", "memory_bank", cache, "-DFORMAL_NO_MEMINIT", ""),
    ("configurable_crc_core", "cfg_crc", "cfg_crc", "", ""),
    ("configurable_crc_core", "cfg_crc", "cfg_crc", "", "chparam -set datw 8 -set coff 137 cfg_crc"),
    ("aes-128_pipelined_encryption", "Top_PipelinedCipher", aes, "", ""),
    ("darkriscv/rtl", "darkriscv", "darkriscv", "-DFORMAL", ""),
    ("darkriscv/rtl", "darkriscv", "darkriscv", "-DFORMAL -DDARKRISCV_SLTIU_FIX", ""),
]


def main():
    table = csv.writer(sys.stdout, lineterminator="\n")
    keys = ["Logic_Cells", "D_A", "D_M", "W_norm", "D_R_norm", "I_C"]
    table.writerow(["design", "top", "read_flags", "parameter_override", *keys, "engine", "decision"])
    with tempfile.TemporaryDirectory() as scratch:
        stats = Path(scratch) / "stats.json"
        script = Path(scratch) / "profile.ys"
        for design, top, modules, flags, params in profiles:
            sources = " ".join(name + ".v" for name in modules.split())
            script.write_text(f"read_verilog -sv {flags} {sources}\n{params}\n"
                              f"hierarchy -check -top {top}\nproc\nopt\n"
                              f"tee -q -o {stats} stat -json -top {top}\n")
            subprocess.run(["yosys", "-Q", "-q", "-s", str(script)],
                           cwd=ROOT / "examples" / design, stdout=sys.stderr, check=True)
            metrics = analyze_complexity(stats)
            # The current selector takes a depth argument but bases its decision on RTL alone.
            engine, reason = select_solver(metrics, 80)
            table.writerow([design, top, flags, params, *(metrics[k] for k in keys), engine, reason])


if __name__ == "__main__":
    main()
