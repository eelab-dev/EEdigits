#!/usr/bin/env bash
# Equivalence proofs for the 8 DarkRISCV addendum survivors (control: killed X001). Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
A=mgr/campaigns/addendum; B=mgr/campaigns/darkriscv_ext/baseline
for m in X003 X004 X010 X011 X012 X019 X032 X038 X001; do
  r=$(timeout 120 bash mgr/tools/equiv_check_mutant.sh $B/darkriscv.v $A/darkriscv/pool_darkriscv/mutants/darkriscv__$m.v darkriscv $B FORMAL DARKRISCV_SLTIU_FIX)
  [ -z "$r" ] && r="NOT PROVEN (120 s cap)"; echo "$m: $r"
done
