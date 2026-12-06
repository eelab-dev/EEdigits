#!/usr/bin/env bash
# Repeat the AES launch-timing check. Inputs are read from examples/aes-128_pipelined_encryption
# (override with AES_DIR). Pass a new directory for the results.
# Optional second argument: fixed-repeat, to repeat just the two fixed-launch solvers.
set -euo pipefail
results=${1:?new output directory required}
case "${2:-matrix}" in
    matrix) cells=(fixed_yices fixed_z3 free_z3 free_yices) ;;
    fixed-repeat) cells=(fixed_z3_2 fixed_yices_2 fixed_yices_3 fixed_z3_3) ;;
    *) echo "Expected matrix or fixed-repeat" >&2; exit 2 ;;
esac
mkdir "$results"
results=$(cd "$results" && pwd)
aes=${AES_DIR:-$(cd "$(dirname "$0")/../../../examples/aes-128_pipelined_encryption" && pwd)}
scratch=$(mktemp -d)
cd "$scratch"
for module in Top_PipelinedCipher AddRoundKey KeyExpantion MixColumns Round RoundKeyGen SBox ShiftRows SubBytes; do
    cp "$aes/$module.v" .
done
cp "$aes/formal_spec/aes_spec_harness.sv" .
source_config=$aes/formal_spec/aes_spec_bmc_k45.sby
template=template.sby
tr -d '\r' < "$source_config" > "$template"
grep -qx 'depth 45' "$template"
grep -Eq '^read -formal +aes_spec_harness.sv$' "$template"
grep -qx 'smtbmc bitwuzla' "$template"
sha256sum *.v aes_spec_harness.sv "$source_config" > "$results/inputs.sha256"
{
    echo "Image: ${REPLAY_IMAGE:-unspecified}"
    yosys -V
    sby --version
    yices-smt2 --version
    z3 --version
} > "$results/versions.txt"
printf 'launch,solver,depth,cap_s,result,wall_s\n' > "$results/results.csv"
for cell in "${cells[@]}"; do
    IFS=_ read -r launch solver _ <<< "$cell"
    # The frozen file refers to RTL in the parent directory; all inputs are local copies here.
    sed -e 's|^\.\./||' -e "s/^smtbmc bitwuzla$/smtbmc $solver/" "$template" > "$cell.sby"
    if [[ $launch == free ]]; then
        sed -i -E 's/^read -formal +aes_spec_harness.sv$/read -formal -DFV_FREE_LAUNCH aes_spec_harness.sv/' "$cell.sby"
    fi
    cp "$cell.sby" "$results/"
    start=$(date +%s)
    rc=0
    timeout --kill-after=5s 300s sby "$cell.sby" > "$results/$cell.log" 2>&1 || rc=$?
    wall=$(( $(date +%s) - start ))
    if [[ $rc == 124 ]]; then
        result=TIMEOUT
    elif [[ $rc == 0 ]] && grep -q 'DONE (PASS' "$results/$cell.log"; then
        result=PASS
    elif grep -q 'DONE (FAIL' "$results/$cell.log"; then
        result=FAIL
    else
        echo "Unexpected return code $rc for $cell" >&2
        exit 1
    fi
    printf '%s,%s,45,300,%s,%s\n' "$launch" "$solver" "$result" "$wall" | tee -a "$results/results.csv"
done
