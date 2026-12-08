#!/usr/bin/env bash
# Generator-extension addendum: new mutation classes only (mgr/tools/mutant_generator_ext.py), same files as the main campaigns,
# same filter, 20 per design by round-robin over classes (alternating files). Main-campaign mutants and results are not touched.
# Run from the repository root (any directory works).
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd); cd "$ROOT" || exit 1   # repository root
A=mgr/campaigns/addendum
pool() {  # $1 design, $2 baseline dir, $3 filter options, $4.. files (stems)
  local d=$1 b=$2 opt=$3; shift 3; local mans=""
  for f in "$@"; do
    python3 mgr/tools/mutant_generator_ext.py --rtl $b/$f.v --out $A/$d/pool_$f --design ${d}_$f
    python3 mgr/tools/filter_inactive_mutants.py --manifest $A/$d/pool_$f/manifest.json --out $A/$d/filt_$f/manifest.json --keep 500 $opt --include-dir $b | head -1 | sed 's/^/    filter: /'
    mans="$mans $A/$d/filt_$f/manifest.json"
  done
  rm -rf $A/$d/r1; python3 $A/stratify_multi.py 20 $A/$d/r1 $mans | sed 's/^/    /'
}
pool crc mgr/campaigns/crc_ext/baseline "" cfg_crc
pool darkriscv mgr/campaigns/darkriscv_ext/baseline "--define FORMAL --define DARKRISCV_SLTIU_FIX" darkriscv
pool divider mgr/campaigns/divider_ext/baseline "" divider_dshift
pool cache mgr/campaigns/cache_ext/baseline "--define FORMAL_NO_MEMINIT" memory_bank RAMB16_S8 eight_to_one_mux_8bit one_to_eight_demux_8bit
pool spi mgr/campaigns/spi_ext/baseline "" simple_spi_top fifo4
pool aes mgr/campaigns/aes_ext/baseline "" Top_PipelinedCipher Round ShiftRows MixColumns RoundKeyGen KeyExpantion
