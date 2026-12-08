#!/usr/bin/env bash
# Addendum audits: each design against the harness it ended with in the main study (refined v2 divider, v3 SPI, frozen otherwise),
# same solver and depth as its main campaign. Results under mgr/campaigns/addendum/<design>/runs. Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
A=mgr/campaigns/addendum; M=mgr/campaigns
audit() {  # $1 design, $2 file stem, $3 timeout, $4 harness file, $5 sby, $6.. rtl files
  local d=$1 f=$2 t=$3 h=$4 s=$5; shift 5
  [ -f $A/$d/r1/$f/manifest.json ] || return 0
  [ "$(python3 -c "import json;print(len(json.load(open('$A/$d/r1/$f/manifest.json'))['mutants']))")" = 0 ] && return 0
  python3 mgr/tools/audit_runner.py --manifest $A/$d/r1/$f/manifest.json --rtl-files "$@" --harness-files $h --sby $s \
    --workdir $A/$d/runs/$f --timeout $t > $A/$d/audit_$f.log 2>&1
  python3 -c "import json;s=json.load(open('$A/$d/runs/$f/summary.json'));print('$d', '$f', s['counts'])"
}
B=$M/darkriscv_ext/baseline
audit darkriscv darkriscv 60 $B/dark_spec_harness.sv $B/dark_spec_prove.sby $B/darkriscv.v $B/config.vh
B=$M/cache_ext/baseline
for f in memory_bank eight_to_one_mux_8bit one_to_eight_demux_8bit; do
  audit cache $f 180 $B/cache_spec_harness.sv $B/cache_spec_prove.sby $B/memory_bank.v $B/RAMB16_S8.v $B/bufif0_8bit.v $B/eight_to_one_mux_8bit.v $B/one_to_eight_demux_8bit.v $B/three_to_eight_decoder.v
done
B=$M/divider_ext/baseline
audit divider divider_dshift 300 $M/divider_ext/refinement_v2/divider_spec_harness.sv $B/div_spec_prove.sby $B/timescale.v $B/CLA_fixed.v $B/shifter.v $B/divider_dshift.v
B=$M/spi_ext/baseline
audit spi simple_spi_top 240 $M/spi_ext/refinement_v3/spi_spec_harness.sv $M/spi_ext/refinement_v3/spi_spec_prove_flat.sby $B/timescale.v $B/fifo4.v $B/simple_spi_top.v
B=$M/aes_ext/baseline
for f in Top_PipelinedCipher ShiftRows MixColumns RoundKeyGen KeyExpantion; do
  audit aes $f 300 $B/aes_spec_harness.sv $B/aes_spec_prove.sby $B/Top_PipelinedCipher.v $B/AddRoundKey.v $B/KeyExpantion.v $B/MixColumns.v $B/Round.v $B/RoundKeyGen.v $B/SBox.v $B/ShiftRows.v $B/SubBytes.v
done
echo DONE
