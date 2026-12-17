#!/bin/bash
set -euo pipefail

# Determine the directory where the script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Resolve once so a tag change cannot switch images between test cases.
IMAGE_ID=$(python3 "$SCRIPT_DIR/scripts/images.py" --test "$@")

# Path to examples (one level up from Docker directory)
EXAMPLES_DIR="${SCRIPT_DIR}/../examples/and2bit"

echo "Running simulation using Docker image: $IMAGE_ID"

# Run the simulation inside the container
# We copy to a temp directory to avoid creating root-owned artifacts on the host
docker run --rm --pull=never \
    -v "$EXAMPLES_DIR":/workspace:ro \
    "$IMAGE_ID" \
    sh -c "cp -r /workspace /tmp/sandbox && cd /tmp/sandbox && iverilog -g2012 -o and2bit_test and2bit.v tb_and2bit.v && vvp and2bit_test"

echo "Simulation completed successfully!"
