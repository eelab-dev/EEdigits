#!/usr/bin/env bash
# Structural equivalence for AES port-widened mutants: flatten baseline and mutant inside the same wrapper (original widths), optimise,
# purge internal wires, name the rest structurally (autoname, counters stripped), compare (exact, then order-insensitive).
# Control: killed mutant ShiftRows M002 must differ. Memory capped (ulimit 4 GB). Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/aes_ext; B=$C/baseline
ALL="Top_PipelinedCipher AddRoundKey KeyExpantion MixColumns Round RoundKeyGen SBox ShiftRows SubBytes"
net() {  # $1 = file to replace (or none), $2 = replacement, $3 = tag
  local src="" g
  for g in $ALL; do if [ "$g" = "$1" ]; then src="$src $2"; else src="$src $B/$g.v"; fi; done
  ( ulimit -v 4000000; timeout 600 yosys -q -p "read_verilog $src $C/wrap_aes.v; hierarchy -top wrap; proc; flatten; opt -full; opt_clean -purge; autoname;
      write_verilog -noattr /tmp/$3.v" ) 2>&1 | grep -i -m1 error
  grep -v -e '^/\*' -e '^$' /tmp/$3.v | sed -E 's/\$[0-9]+/$N/g' > /tmp/$3.n
}
net none none base; echo "baseline netlist: $(wc -l < /tmp/base.n) lines"
for spec in Top_PipelinedCipher:M004 ShiftRows:M003 Round:M001 ShiftRows:M002; do
  f=${spec%%:*}; m=${spec##*:}; net $f $C/mutants/pool_$f/mutants/${f}__$m.v $f$m
  if cmp -s /tmp/base.n /tmp/$f$m.n; then echo "$f $m: IDENTICAL netlist"
  elif cmp -s <(sort /tmp/base.n) <(sort /tmp/$f$m.n); then echo "$f $m: IDENTICAL netlist up to statement order"
  else echo "$f $m: differs ($(paste -d'\n' <(sort /tmp/base.n) | wc -l) vs $(wc -l < /tmp/$f$m.n) lines; $(comm -3 <(sort /tmp/base.n) <(sort /tmp/$f$m.n) | wc -l) lines not shared)"; fi
done
