#!/usr/bin/env bash
# Prove (or fail to prove) that a mutant is equivalent to the baseline RTL with Yosys equiv_* passes.
# A PASS means equivalence was proven for all outputs and state (sound); a FAIL means "not proven" (it may still be equivalent).
# usage: equiv_check_mutant.sh <baseline.v> <mutant.v> <top> <include_dir> [defines...]
# env: SEQ (default 5); EXTRA = space-separated unmutated sub-module files, read once and flattened into both copies
#      PURGE=1 removes unused internal wires before matching (an unused wire that differs by name, e.g. a dead decode, is otherwise compared)
set -u
base=$1; mut=$2; top=$3; inc=$4; shift 4
defs=""; for d in "$@"; do defs="$defs -D$d"; done
extra=""; [ -n "${EXTRA:-}" ] && extra="read_verilog -sv $defs -I$inc $EXTRA;"
yosys -q -p "
$extra
read_verilog -sv $defs -I$inc $base; rename $top gold;
read_verilog -sv $defs -I$inc $mut;  rename $top gate;
hierarchy; proc; flatten; async2sync; memory_map; opt_clean${PURGE:+ -purge};
equiv_make gold gate equiv; hierarchy -top equiv;
equiv_simple -seq ${SEQ:-5}; equiv_induct -seq ${SEQ:-5};
equiv_status -assert" >/tmp/equiv.log 2>&1
if [ $? -eq 0 ]; then echo "EQUIVALENT (proven)"; else echo "NOT PROVEN: $(grep -m1 -E 'unproven|ERROR' /tmp/equiv.log)"; fi
