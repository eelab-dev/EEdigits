#!/usr/bin/env bash
# Phase 0/1 setup for the SPI campaign. Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/spi_ext
# baseline golden run: see first run (PASS 17 s)
cd "$ROOT"
for f in simple_spi_top fifo4; do
  [ -d $C/mutants/pool_$f ] || python3 mgr/tools/mutant_generator.py --rtl $C/baseline/$f.v --out $C/mutants/pool_$f --design spi_$f --max-mutants 200 2>&1 | tail -1
  python3 mgr/tools/filter_inactive_mutants.py --manifest $C/mutants/pool_$f/manifest.json --out $C/mutants/filt_$f/manifest.json \
      --keep 200 --include-dir $C/baseline | head -1
done
rm -rf $C/mutants/r1
python3 $C/stratify_multi.py 20 $C/mutants/r1 $C/mutants/filt_simple_spi_top/manifest.json $C/mutants/filt_fifo4/manifest.json
