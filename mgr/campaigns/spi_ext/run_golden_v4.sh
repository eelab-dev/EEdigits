#!/usr/bin/env bash
# v4: golden run on the fixed RTL (SPI_RATE_FIX), control run on the unfixed RTL (must FAIL), covers. Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
cd "$ROOT/mgr/campaigns/spi_ext/refinement_v4"
echo "== golden (SPI_RATE_FIX)"
sby -f spi_spec_prove.sby 2>&1 | grep -E 'Assert failed|DONE|Elapsed clock' | sed 's/.*\] //' | tail -4
echo "== control (unfixed RTL, must fail)"
sby -f spi_spec_prove_nofix.sby 2>&1 | grep -E 'Assert failed|DONE|Elapsed clock' | sed 's/.*\] //' | tail -4
echo "== covers"
sby -f spi_spec_cover.sby 2>&1 | grep -E 'Reached|Unreached|DONE|Elapsed clock' | sed 's/.*\] //; s/ (_witness.*//' | tail -24
