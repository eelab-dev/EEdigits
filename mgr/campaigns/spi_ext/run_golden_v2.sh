#!/usr/bin/env bash
# Golden run (unmodified RTL) and covers for refinement v2. Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
cd "$ROOT/mgr/campaigns/spi_ext/refinement_v2"
sby -f spi_spec_prove.sby 2>&1 | grep -E 'Assert|failed|DONE|Elapsed clock' | sed 's/.*\] //' | tail -6
sby -f spi_spec_cover.sby 2>&1 | grep -E 'Reached|Unreached|DONE|Elapsed clock' | sed 's/.*\] //' | tail -16
