#!/usr/bin/env bash
# The run-at drill (`tools/_run_at_drill.gd`) over several cores, pooled:
# the same trials in batches side by side, their rows read as one table.
#
#   tools/run_at_drill.sh [--trials 160] [--name NAME] [drill arguments:
#       --mix --force at --lone --exp "Class.var=v,..." ...]
#
# About 25 s at 160 trials (`DRILL_JOBS=4` batches). The rows are kept under
# runs/work/run_at/NAME-*.log; `python3 tools/_run_at_report.py A-*.log`
# reads a saved run again, and with `--against B-*.log` sets two beside
# each other trial by trial.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.godot-data}"
GODOT="${GODOT:-godot}"

trials=160; name=run; rest=()
while [ $# -gt 0 ]; do
	case "$1" in
		--trials) trials="$2"; shift 2 ;;
		--name) name="$2"; shift 2 ;;
		*) rest+=("$1"); shift ;;
	esac
done
jobs="${DRILL_JOBS:-4}"
work="runs/work/run_at"
mkdir -p "$work"; rm -f "$work/$name"-*.log
each=$(( (trials + jobs - 1) / jobs ))
for (( j = 0; j < jobs; j++ )); do
	"$GODOT" --headless --script res://tools/_run_at_drill.gd -- --rows --trials "$each" --first $(( j * each )) \
		${rest+"${rest[@]}"} > "$work/$name-$j.log" 2>&1 &
done
wait
if grep -l "SCRIPT ERROR" "$work/$name"-*.log >/dev/null 2>&1; then
	echo "script errors in: $(grep -l 'SCRIPT ERROR' "$work/$name"-*.log | tr '\n' ' ')"
fi
python3 tools/_run_at_report.py "$work/$name"-*.log
