#!/usr/bin/env bash
# Phase 3: re-time the four solvers on the refined MGR harnesses (divider v2, SPI v3, SPI v4 on the SPI_RATE_FIX RTL).
# For each solver it writes a copy of the .sby with only the engine line changed (the original .sby files are not edited),
# runs it in its own output folder (<name>_<solver>/), one run at a time, and prints the times at the end.
#
# Works from any directory. Inside the eedigits container (sby on PATH) it runs sby directly; on the Windows host (Git Bash) it uses Docker.
#   bash extended/phase3_retime.sh                 # both designs, all four solvers, 3600 s cap per run
#   bash extended/phase3_retime.sh divider         # one design only (divider | spi | spi4)
#   CAP=1800 bash extended/phase3_retime.sh spi    # different cap (seconds)
#   SOLVERS="yices z3" bash extended/phase3_retime.sh divider
set -u
CAP=${CAP:-3600}
SOLVERS=${SOLVERS:-"yices bitwuzla z3 cvc5"}
WHICH=${1:-all}
IMG=danchitnis/eedigits:amd64
cd "$(dirname "$0")/.." || exit 1            # repository root, wherever the script is called from
ROOT_HOST="$(pwd -W 2>/dev/null || pwd)"
if command -v sby >/dev/null 2>&1; then MODE=local; else MODE=docker; fi
echo "repository root: $(pwd)   mode: $MODE"

declare -A DIR SBY
DIR[divider]=mgr/campaigns/divider_ext/refinement_v2;  SBY[divider]=div_refined_bmc_k20
DIR[spi]=mgr/campaigns/spi_ext/refinement_v3;          SBY[spi]=spi_spec_prove
DIR[spi4]=mgr/campaigns/spi_ext/refinement_v4;         SBY[spi4]=spi_spec_prove

for d in divider spi spi4; do
  [ "$WHICH" = all ] || [ "$WHICH" = "$d" ] || continue
  for s in $SOLVERS; do
    name=${SBY[$d]}_$s
    sed "s/^smtbmc .*/smtbmc $s/" ${DIR[$d]}/${SBY[$d]}.sby > ${DIR[$d]}/$name.sby
    echo "[$(date +%H:%M:%S)] $d / $s (cap ${CAP} s) ..."
    rm -f ${DIR[$d]}/$name.timeout
    if [ $MODE = local ]; then
      ( cd ${DIR[$d]} && timeout $CAP sby -f $name.sby > /dev/null 2>&1 ); rc=$?
    else
      MSYS_NO_PATHCONV=1 docker run --rm --memory 6g -v "$ROOT_HOST:/w" -w /w/${DIR[$d]} $IMG \
        timeout $CAP sby -f $name.sby > /dev/null 2>&1; rc=$?
    fi
    [ $rc -eq 124 ] && echo "TIMEOUT at ${CAP} s" > ${DIR[$d]}/$name.timeout
  done
done

echo
echo "design   solver    result   clock_s  process_s"
for d in divider spi spi4; do
  [ "$WHICH" = all ] || [ "$WHICH" = "$d" ] || continue
  for s in $SOLVERS; do
    log=${DIR[$d]}/${SBY[$d]}_$s/logfile.txt
    if [ -f ${DIR[$d]}/${SBY[$d]}_$s.timeout ] && ! grep -q "DONE" $log 2>/dev/null; then
      printf "%-8s %-9s %-8s %-8s %s\n" $d $s "T/O" ">$CAP" "-"; continue
    fi
    res=$(grep -o "DONE ([A-Z]*" $log 2>/dev/null | tail -1 | cut -d'(' -f2)
    clk=$(grep "Elapsed clock time" $log 2>/dev/null | tail -1 | sed 's/.*(\([0-9]*\)).*/\1/')
    prc=$(grep "Elapsed process time" $log 2>/dev/null | tail -1 | sed 's/.*(\([0-9]*\)).*/\1/')
    printf "%-8s %-9s %-8s %-8s %s\n" $d $s "${res:-?}" "${clk:-?}" "${prc:-?}"
  done
done
