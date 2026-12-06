#!/usr/bin/env bash
# A switch read in the flank drill trial by trial: the same trials played
# under two settings, and what moved between them. A trial is its seed, so
# the two differ only where the switch bites, and the pair needs 4-14 times
# fewer trials than two runs read side by side for the same certainty.
#
#   tools/drill_pair.sh [--a "Class.var=v,..."] [--b "Class.var=v,..."]
#       [--trials 120] [drill arguments: --force far --onto --press 4 ...]
#
# A and B are `--exp` lists; either left out is the engine as built. About
# 45 s at 120 trials: four batches at once (`PAIR_JOBS=2` a side), which is
# what this machine plays at full speed. The rows are kept under
# runs/work/drill_pair/ (`a-*.log`, `b-*.log`) for a closer read.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.godot-data}"
GODOT="${GODOT:-godot}"

a=""; b=""; trials=120; rest=()
while [ $# -gt 0 ]; do
	case "$1" in
		--a) a="$2"; shift 2 ;;
		--b) b="$2"; shift 2 ;;
		--trials) trials="$2"; shift 2 ;;
		*) rest+=("$1"); shift ;;
	esac
done
jobs="${PAIR_JOBS:-2}"
work="runs/work/drill_pair"
mkdir -p "$work"; rm -f "$work"/*.log
each=$(( (trials + jobs - 1) / jobs ))
started=$SECONDS
for (( j = 0; j < jobs; j++ )); do
	"$GODOT" --headless --script res://tools/_flank_drill.gd -- --rows --trials "$each" --first $(( j * each )) \
		${rest+"${rest[@]}"} ${a:+--exp "$a"} > "$work/a-$j.log" 2>&1 &
	"$GODOT" --headless --script res://tools/_flank_drill.gd -- --rows --trials "$each" --first $(( j * each )) \
		${rest+"${rest[@]}"} ${b:+--exp "$b"} > "$work/b-$j.log" 2>&1 &
done
wait
python3 tools/_drill_pair_report.py "${a:-as built}" "${b:-as built}" "$work"
echo "  $(( SECONDS - started )) s"
