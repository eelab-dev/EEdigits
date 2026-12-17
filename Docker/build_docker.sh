#!/bin/bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
scripts=Docker/scripts
arches=()
args=(--pull --load -f Docker/Dockerfile)
if [[ -n "${CVC5_TAG:-}" ]]; then
    echo "CVC5_TAG is no longer supported. Builds use the latest stable cvc5." >&2
    exit 1
fi
while (( $# )); do
    case "$1" in
        --amd64|--arm64) arches+=("${1#--}") ;;
        --no-cache) args+=(--no-cache) ;;
        --pull) ;; # Always check for a newer base image.
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
    shift
done
if ! (( ${#arches[@]} )); then
    echo "Usage: $0 [--amd64] [--arm64] [--no-cache]" >&2
    exit 1
fi
python3 "$scripts/images.py" --health
revision=$(python3 "$scripts/images.py" --revision)
inputs=$(python3 "$scripts/images.py" --inputs)
args+=(--label "org.opencontainers.image.revision=$revision"
       --label "dev.eelab.eedigits.inputs=$inputs")
if [[ -n "${BUILD_CPUSET:-}" ]]; then
    args+=(--resource "cpuset-cpus=$BUILD_CPUSET")
fi
for arch in "${arches[@]}"; do
    docker buildx build "${args[@]}" --platform "linux/$arch" -t "danchitnis/eedigits:$arch" .
    python3 "$scripts/images.py" "$arch"
done
