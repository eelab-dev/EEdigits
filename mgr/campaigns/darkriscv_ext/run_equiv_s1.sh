#!/usr/bin/env bash
# Equivalence proofs for the survivors of the stratified round (s1). Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/darkriscv_ext
for m in M002 M003 M004 M005 M006 M034 M155 M156 M157 M037 M038; do
  r=$(timeout 90 bash mgr/tools/equiv_check_mutant.sh $C/baseline/darkriscv.v $C/mutants/pool2/mutants/darkriscv__$m.v \
        darkriscv $C/baseline FORMAL DARKRISCV_SLTIU_FIX)
  [ -z "$r" ] && r="NOT PROVEN (90 s cap)"
  echo "$m: $r"
done
echo DONE
