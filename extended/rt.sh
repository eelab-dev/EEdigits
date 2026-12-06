#!/usr/bin/env bash
# Quick run of SPI .sby tasks. Prints the lines that decide the result; runs are kept in /tmp/<task>.
# usage: bash extended/rt.sh <task>...      (task = .sby name without extension, in examples/spi_core/formal)
cd "$(dirname "$0")/../examples/spi_core/formal" || exit 1
for t in "$@"; do sby -f -d /tmp/$t $t.sby 2>&1 | grep -E 'ERROR|Warning:.*(driver|loop)|DONE|Reached cover|Unreached|Assert failed|BMC failed|summary: engine' | head -20; echo ===; done
