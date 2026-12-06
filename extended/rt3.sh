#!/usr/bin/env bash
# Run SPI .sby tasks quietly; output goes to extended/work/<task> and extended/work/<task>.stdout (git-ignored).
# usage: bash extended/rt3.sh <task>...      (tasks are in examples/spi_core/formal)
root=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$root/extended/work"
cd "$root/examples/spi_core/formal" || exit 1
for t in "$@"; do sby -f -d "$root/extended/work/$t" $t.sby > "$root/extended/work/$t.stdout" 2>&1; echo "exit=$?" >> "$root/extended/work/$t.stdout"; done
