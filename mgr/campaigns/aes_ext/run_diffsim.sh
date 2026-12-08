#!/usr/bin/env bash
# Differential simulation of AES round-1 survivors against the baseline (whole cipher, Top_PipelinedCipher ports).
# Two counts per mutant over 3 seeds x 20000 cycles: cycles where valid_out or cipher_text differ at all, and those differing cycles where
# valid_out=1 in either run (the spec defines cipher_text only when valid_out=1).
# Controls: killed mutants ShiftRows M002 and MixColumns M028 must differ. Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/aes_ext; B=$C/baseline; TB=extended/sim/tb_aes_diff.v
ALL="Top_PipelinedCipher AddRoundKey KeyExpantion MixColumns Round RoundKeyGen SBox ShiftRows SubBytes"
build() {  # $1 = output, $2 = file to replace (or none), $3 = replacement
  local src="" g
  for g in $ALL; do if [ "$g" = "$2" ]; then src="$src $3"; else src="$src $B/$g.v"; fi; done
  [ "$2" != none ] && { [ -f "$3" ] || { echo "missing mutant file $3"; return 1; }; }
  iverilog -g2005 -o $1 $TB $src 2>/tmp/iv.log || { echo "build failed: $(head -1 /tmp/iv.log)"; return 1; }
}
build /tmp/base.vvp none none
for s in 1 2 3; do vvp -n /tmp/base.vvp +seed=$s | grep -v '^VCD\|finish' > /tmp/base_$s.txt; done
echo "baseline: $(wc -l < /tmp/base_1.txt) cycles x 3 seeds; valid_out=1 cycles (seed 1): $(awk '$2==1' /tmp/base_1.txt | wc -l)"
for spec in Top_PipelinedCipher:M011 ShiftRows:M011 MixColumns:M046 RoundKeyGen:M013 Top_PipelinedCipher:M004 ShiftRows:M003 Round:M001 ShiftRows:M002 MixColumns:M028; do
  f=${spec%%:*}; m=${spec##*:}
  build /tmp/mut.vvp $f $C/mutants/pool_$f/mutants/${f}__$m.v || continue
  full=0; vis=0
  for s in 1 2 3; do
    vvp -n /tmp/mut.vvp +seed=$s | grep -v '^VCD\|finish' > /tmp/mut_$s.txt
    # line-by-line comparison (the container's diff prints unified format, so do not count '<' lines)
    full=$((full + $(paste -d' ' /tmp/base_$s.txt /tmp/mut_$s.txt | awk '$2!=$5 || $3!=$6' | wc -l)))
    vis=$((vis + $(paste -d' ' /tmp/base_$s.txt /tmp/mut_$s.txt | awk '($2==1 || $5==1) && ($2!=$5 || $3!=$6)' | wc -l)))
    [ $(wc -l < /tmp/mut_$s.txt) -eq $(wc -l < /tmp/base_$s.txt) ] || echo "  WARNING: trace length differs (seed $s)"
  done
  echo "$f $m: cycles differing (full trace) = $full ; differing cycles with valid_out=1 in either run = $vis"
done
