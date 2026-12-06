#!/usr/bin/env bash
# Equivalence proofs for round-1 survivors where applicable. Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/spi_ext
for m in M038 M054 M055 M023; do
  r=$(EXTRA=$C/baseline/fifo4.v timeout 120 bash mgr/tools/equiv_check_mutant.sh $C/baseline/simple_spi_top.v $C/mutants/pool_simple_spi_top/mutants/simple_spi_top__$m.v simple_spi_top $C/baseline)
  [ -z "$r" ] && r="NOT PROVEN (120 s cap)"; echo "$m: $r"
done
