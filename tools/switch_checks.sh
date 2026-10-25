#!/usr/bin/env bash
# The scenario checks with an experiment list against the engine as built:
# the checks saved without it, then run with it and compared, printing only
# what moved by two standard errors or more (`./run.sh scenario --against`).
#
#   tools/switch_checks.sh "SimShape.man_transition=true[,Class.var=v...]"
#
# Two runs of `scenario --checks` side by side, about four minutes.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

exp="$1"
work="runs/work/switch_checks"
mkdir -p "$work"
# Both passes at once, each saving its own; then the comparison is read off
# the two files, which takes seconds.
./run.sh scenario --checks --save "$work/as_built.json" > "$work/as_built.txt" 2>&1 &
./run.sh scenario --checks --exp "$exp" --save "$work/with.json" > "$work/with.txt" 2>&1 &
wait
grep -hE "^ +FAIL " "$work/with.txt" | sed "s/^/  failed with it:/"
./run.sh scenario --now "$work/with.json" --against "$work/as_built.json" 2>&1 | sed -n '/^Against/,$p'
