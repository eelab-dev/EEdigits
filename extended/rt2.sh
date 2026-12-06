#!/usr/bin/env bash
# Quick run of .sby tasks of any design. Runs are kept in /tmp/<task>.
# usage: bash extended/rt2.sh <design_dir_under_examples> <task>...     (tasks are in <design>/formal)
d=$1; shift
cd "$(dirname "$0")/../examples/$d/formal" || exit 1
for t in "$@"; do sby -f -d /tmp/$t $t.sby 2>&1 | grep -E 'ERROR|Reached cover|Unreached|Assert failed|DONE|summary: (Elapsed clock)' | head; echo ===; done
