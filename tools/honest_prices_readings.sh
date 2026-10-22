#!/usr/bin/env bash
# Every instrument `docs/PROPOSAL_HONEST_PRICES.md` reads before and after a
# step, written to runs/honest-prices/LABEL/, one file each, run five at a time.
#
#   tools/honest_prices_readings.sh LABEL [--exp Class.var=v,...] [--quick]
#
# --exp is passed to every instrument, so a switch is read before it is turned
# on. --quick leaves out the quality ladder, the thirty full matches that are
# most of the time (about 25 minutes in all with it, 10 without).
#
# Read a step against the baseline with `--against`:
#   ./run.sh scenario --checks --against runs/honest-prices/baseline/scenario.json
# and the rest by diffing the files.

set -uo pipefail
cd "$(dirname "$0")/.."

label="${1:?usage: tools/honest_prices_readings.sh LABEL [--exp ...] [--quick]}"
shift
exp=""
quick=""
while [ $# -gt 0 ]; do
	case "$1" in
		--exp) exp="$2"; shift 2 ;;
		--quick) quick=1; shift ;;
		*) echo "unknown argument: $1" >&2; exit 2 ;;
	esac
done

GODOT="${GODOT:-godot}"
out="runs/honest-prices/$label"
mkdir -p "$out"
x=()
[ -n "$exp" ] && x=(--exp "$exp")
git rev-parse --short HEAD > "$out/commit"
[ -n "$exp" ] && echo "$exp" > "$out/exp"

tool() { "$GODOT" --headless --script "res://tools/$1" -- "${@:2}"; }

jobs=()
add() { jobs+=("$1"); }

# Tactics: what each plan lever flips against the engine's terms.
for plan in press block balanced; do
	add "./run.sh diagnose --seed 1 --minutes 20 --ablate --plan $plan --away-plan $plan ${x[*]} > $out/ablate-$plan.txt 2>&1"
done
add "./run.sh scenario --checks --save $out/scenario.json ${x[*]} > $out/scenario.txt 2>&1"
# The drills, price against outcome by row.
add "tool _attack.gd --rows all --trials 100 --def 0.6 ${x[*]} > $out/attack-def0.6.txt 2>&1"
add "tool _attack.gd --rows all --trials 100 --def 1.0 ${x[*]} > $out/attack-def1.0.txt 2>&1"
add "tool _keepball.gd --drill all --trials 100 ${x[*]} > $out/keepball.txt 2>&1"
add "tool _lane_drill.gd ${x[*]} > $out/lane.txt 2>&1"
add "tool _long_shot_drill.gd --trials 300 ${x[*]} > $out/long-shot.txt 2>&1"
# The plans from the stand, eight full matches in four shards.
for s in 1-2 3-4 5-6 7-8; do
	add "tool _plan_fingerprint_probe.gd --seeds $s ${x[*]} > $out/fingerprint-$s.log 2>&1"
done
# The quality ladder, 1.0 v 0.6, thirty full matches in five shards.
if [ -z "$quick" ]; then
	for s in 1-6 7-12 13-18 19-24 25-30; do
		add "tool _goal_story_probe.gd --seeds $s --home 1.0 --away 0.6 ${x[*]} > $out/ladder-$s.log 2>&1"
	done
fi

export -f tool
export GODOT
printf '%s\0' "${jobs[@]}" | xargs -0 -P "$(nproc)" -I{} bash -c '{}'

python3 tools/_plan_fingerprint_report.py "$out"/fingerprint-*.log > "$out/fingerprint.txt"
[ -z "$quick" ] && python3 tools/_goal_story_report.py "$out"/ladder-*.log > "$out/ladder.txt"
echo "written to $out"
