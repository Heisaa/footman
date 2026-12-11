#!/usr/bin/env bash
# The strike drill in four processes, merged: every footed strike in the
# scenarios that ask the most of a boot, or in matches, read against the leg
# that played it (`tools/_strike_drill.gd`).
#
#   tools/strike_drill.sh [--trials 24] [--rows a,b,...] [--matches 3,7,11,13]
#       [--minutes 20] [--exp "Class.var=v,..."] [--worst 6]
#
# About a minute at 24 trials a row; four matches of twenty minutes, half a
# minute.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.godot-data}"
GODOT="${GODOT:-godot}"

jobs="${DRILL_JOBS:-4}"
work="runs/work/strike_drill/$$"
mkdir -p "$work"
started=$SECONDS
files=""
for (( j = 0; j < jobs; j++ )); do
	"$GODOT" --headless --script res://tools/_strike_drill.gd -- "$@" --shard "$j/$jobs" \
		--json "$work/$j.json" > "$work/$j.log" 2>&1 &
	files="$files${files:+,}$work/$j.json"
done
wait
worst=()
args=("$@")
for (( k = 0; k < ${#args[@]}; k++ )); do
	[[ "${args[$k]}" == "--worst" ]] && worst=(--worst "${args[$((k + 1))]}")
done
"$GODOT" --headless --script res://tools/_strike_drill.gd -- --merge "$files" "${worst[@]}" 2>&1 \
	| grep -vE '^(ERROR|   at|Godot Engine|$)' || true
grep -hE 'SCRIPT ERROR|Parse Error|no scenario' "$work"/*.log | sort | uniq -c | head -5
echo "  $(( SECONDS - started )) s"
rm -rf "$work"
