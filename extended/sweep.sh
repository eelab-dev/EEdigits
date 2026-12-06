#!/usr/bin/env bash
# Depth/repetition sweep wrapper for solver timing.
# Runs extended/solver_bench.py from the repository root, directly if sby is on the PATH
# (for example inside the eedigits container), otherwise through Docker.
# usage: bash extended/sweep.sh <design> <workload> <sby (path from the repository root)> "<depths>" <reps> <timeout_s> <out_csv>
# example:
#   bash extended/sweep.sh spi_core spec_harness examples/spi_core/formal/spi_spec_bmc_k80.sby "20 40 60 80" 3 120 extended/results/spi_sweep.csv
set -euo pipefail
design=$1; workload=$2; sby=$3; depths=$4; reps=$5; timeout=$6; out=$7
cd "$(dirname "$0")/.."
cmd="python3 extended/solver_bench.py '$sby' --design $design --workload $workload --depths $depths --reps $reps --timeout $timeout --out $out"
if command -v sby >/dev/null 2>&1; then
  bash -c "$cmd"
else
  MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W 2>/dev/null || pwd):/w" -w /w danchitnis/eedigits:amd64 bash -c "$cmd"
fi
