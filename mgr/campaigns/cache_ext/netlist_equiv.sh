#!/usr/bin/env bash
# Structural equivalence for port-widened mutants: flatten baseline and mutant inside the same wrapper (original widths),
# optimise, purge internal wires, name the rest structurally (autoname, counters stripped), and compare the netlists.
# Identical netlists => the mutant is equivalent at the wrapper ports. M003 (killed) is the control. Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/cache_ext; B=$C/baseline
net() {
  yosys -q -p "read_verilog -DFORMAL_NO_MEMINIT $B/RAMB16_S8.v $B/bufif0_8bit.v $B/eight_to_one_mux_8bit.v $B/one_to_eight_demux_8bit.v $B/three_to_eight_decoder.v $1 $C/wrap_mb.v;
    hierarchy -top wrap; proc; flatten; opt -full; opt_clean -purge; autoname; write_verilog -noattr /tmp/$2.v" 2>&1 | grep -i error
  grep -v -e '^/\*' -e '^$' /tmp/$2.v | sed -E 's/\$[0-9]+/$N/g' > /tmp/$2.n
}
net $B/memory_bank.v base
for m in M004 M005 M006 M007 M008 M003; do
  net $C/mutants/pool_memory_bank/mutants/memory_bank__$m.v $m
  if cmp -s /tmp/base.n /tmp/$m.n; then echo "$m: IDENTICAL netlist"; elif cmp -s <(sort /tmp/base.n) <(sort /tmp/$m.n); then echo "$m: IDENTICAL netlist up to order of continuous assigns"; else echo "$m: differs ($(diff /tmp/base.n /tmp/$m.n | grep -c '^[-+][^-+]') changed lines)"; fi
done
grep -c '_' /tmp/base.n
