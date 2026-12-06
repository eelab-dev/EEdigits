#!/usr/bin/env bash
# Golden pass + covers for refinement v2 (from any directory).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
C=mgr/campaigns/divider_ext
for t in div_spec_prove div_spec_cover; do
  rm -rf /tmp/g2; mkdir /tmp/g2; cp $C/baseline/*.v $C/refinement_v2/divider_spec_harness.sv $C/refinement_v2/$t.sby /tmp/g2/
  cd /tmp/g2; echo "== $t"; timeout 280 sby -f $t.sby 2>&1 | grep -E 'Reached cover|Unreached|Assert failed|BMC failed|DONE|Elapsed clock' | sed 's/.*engine_0: //;s/(_witness.*//;s/.*\] //'; cd "$ROOT"
done
echo GOLDEN_DONE
