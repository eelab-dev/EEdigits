#!/usr/bin/env bash
# Run .sby tasks of any design quietly; output goes to extended/work/<task> and extended/work/<task>.stdout (git-ignored).
# usage: bash extended/rtd.sh <design_dir_under_examples> <task>...   (tasks are in <design>/formal_spec if it exists, else <design>/formal)
root=$(cd "$(dirname "$0")/.." && pwd)
d=$1; shift
mkdir -p "$root/extended/work"
cd "$root/examples/$d/$([ -d "$root/examples/$d/formal_spec" ] && echo formal_spec || echo formal)" || exit 1
for t in "$@"; do sby -f -d "$root/extended/work/$t" $t.sby > "$root/extended/work/$t.stdout" 2>&1; echo "exit=$?" >> "$root/extended/work/$t.stdout"; done
