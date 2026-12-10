#!/usr/bin/env bash
# The header drill in four processes, merged: every header in the scenarios
# that put a ball in the air, read against the body that played it
# (`tools/_header_drill.gd`).
#
#   tools/header_drill.sh [--trials 40] [--rows a,b,...] [--exp "Class.var=v,..."]
#
# About three minutes at 40 trials a row. What each process read is kept
# under runs/work/header_drill/.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.godot-data}"
GODOT="${GODOT:-godot}"

jobs="${DRILL_JOBS:-4}"
work="runs/work/header_drill/$$"
mkdir -p "$work"
started=$SECONDS
files=""
for (( j = 0; j < jobs; j++ )); do
	"$GODOT" --headless --script res://tools/_header_drill.gd -- "$@" --shard "$j/$jobs" \
		--json "$work/$j.json" > "$work/$j.log" 2>&1 &
	files="$files${files:+,}$work/$j.json"
done
wait
"$GODOT" --headless --script res://tools/_header_drill.gd -- --merge "$files" 2>&1 \
	| grep -vE '^(ERROR|   at|Godot Engine|$)' || true
echo "  $(( SECONDS - started )) s"
rm -rf "$work"
