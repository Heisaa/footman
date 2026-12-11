#!/usr/bin/env bash
# A clip reel: marked moments of matches, each recorded from its bookmark,
# captioned, and joined into one .mp4 for the owner's eye.
#
#   tools/reel.sh OUT.mp4 "EXP" "BOOKMARK|caption" ["BOOKMARK|caption" ...]
#
# EXP is the --exp switch list ("" for none); "BOOKMARK|caption|EXP2" plays
# that section from the build's own match with EXP2 turned on a second
# before the mark (the view's `--exp-late`; `EXP_LEAD=S` for S seconds
# before it, which may be before the section starts), so a reel can set one
# moment before and after a switch. BOOKMARK is a seedN-tT name
# under bookmarks/reel/ (`tools/_moments.gd --bookmarks` writes them), or
# scenario:NAME:SEED for one trial of a set situation (`./run.sh scenario
# --only NAME --each` lists them with their seeds): that section is the trial
# from its start to where the view ends it, at the bench's quality
# (`QUALITY`, 0.6), and its EXP2 is on from the start. Each
# section is the five seconds before the tick and AFTER seconds past it, at
# real speed, without the debug panels, at a quality that keeps a reel of ten
# under the 30 MB a phone is sent. `REEL_JOBS` sections are recorded at
# once (default 2: software GL draws on about half the cores). The seek to each
# moment starts from the match's saved states (`ToolCheckpoints`), which
# `_moments.gd` leaves behind, so a moment it found costs its own seconds.
# `VIEW_ARGS` goes to the view for a bookmark's section (`--layers 3 --runs
# show`: the shows drawn as arrows, with the shirt numbers).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

out="$1"; exp="$2"; shift 2
AFTER="${AFTER:-4}"
keep=$(awk -v a="$AFTER" 'BEGIN { printf "%.1f", 5.0 + a }')
# Recorded past the section by the seek's frames. From a saved state it lands
# on the first frame; from the kick-off it can take seconds, and the section
# comes out short (it says so): run the moments' finder first.
SLACK="${SLACK:-1}"
record=$(awk -v k="$keep" -v s="$SLACK" 'BEGIN { printf "%.1f", k + s }')
# A scenario section is recorded this long and cut where its trial ends: the
# longest row and the view's hold after it.
SCENARIO_SECONDS="${SCENARIO_SECONDS:-12}"
QUALITY="${QUALITY:-0.6}"
font=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf
[ -f "$font" ] || font=$(fc-match -f '%{file}' sans)
work="$(mktemp -d)"
parallel="${REEL_JOBS:-2}"
list="$work/list.txt"

section() {
	local n="$1" item="$2"
	local mark="${item%%|*}"
	local caption="${item#*|}"
	local flag=(${exp:+--exp "$exp"})
	if [[ "$caption" == *"|"* ]]; then
		local late="${caption#*|}"
		caption="${caption%%|*}"
		flag=(${late:+--exp-late "$late"} ${late:+${EXP_LEAD:+--exp-lead "$EXP_LEAD"}})
	fi
	local raw="$work/raw$n.mp4"
	local frame start text length="$keep"
	if [[ "$mark" == scenario:* ]]; then
		# One trial of a set situation, whole: the view prints the frame it
		# ends on, and the next seed's trial starts on the one after.
		local rest="${mark#scenario:}"
		local all="$exp"
		[[ "$item" == *"|"*"|"* ]] && all="${all:+$all,}${item##*|}"
		./run.sh clip --seconds "$SCENARIO_SECONDS" --out "$raw" --scenario "${rest%%:*}" --seed "${rest#*:}" \
			--home "$QUALITY" --away "$QUALITY" --clean ${all:+--exp "$all"} > "$work/log$n.txt" 2>&1 \
			|| { echo "clip $mark failed:"; tail -5 "$work/log$n.txt"; return; }
		# A trial that outlasts the recording prints no end frame: the section
		# is then the whole recording, not dropped (`pipefail` on an empty grep).
		frame=$(grep -o 'scenario over at frame [0-9]*' "$work/log$n.txt" | grep -o '[0-9]*$' | head -1 || true)
		start=0
		length=$(awk -v f="${frame:-0}" -v s="$SCENARIO_SECONDS" 'BEGIN { printf "%.2f", (f > 0 ? f / 30.0 : s) }')
	else
	./run.sh clip --seconds "$record" --out "$raw" --from-bookmark "res://bookmarks/reel/$mark" \
		--clean --play-through --mark-speed 1 --seek-ms 2000 "${flag[@]}" ${VIEW_ARGS:-} > "$work/log$n.txt" 2>&1 \
		|| { echo "clip $mark failed:"; tail -5 "$work/log$n.txt"; return; }
	# From the frame the run-up starts on (the view prints it): the load and
	# the seek are before it.
	frame=$(grep -o 'run-up from frame [0-9]*' "$work/log$n.txt" | grep -o '[0-9]*$' | head -1 || true)
	start=$(awk -v f="${frame:-0}" 'BEGIN { printf "%.2f", f / 30.0 }')
	if awk -v s="$start" -v l="$SLACK" 'BEGIN { exit !(s > l) }'; then
		echo "  $n: the seek took $start s, past SLACK $SLACK s: the section is short"
	fi
	fi
	text="${caption//:/\\:}"
	# A comma ends a filter and a quote ends the text.
	text="${text//,/\\,}"
	text="${text//\'/}"
	ffmpeg -loglevel error -y -ss "$start" -t "$length" -i "$raw" \
		-vf "drawtext=fontfile=$font:text='$n. $text':x=16:y=h-44:fontsize=22:fontcolor=white:box=1:boxcolor=black@0.6:boxborderw=8" \
		-an -c:v libx264 -pix_fmt yuv420p -crf 28 "$work/sec$n.mp4"
	echo "  $n/$total $mark: $caption"
}

total=$#
n=0
for item in "$@"; do
	n=$((n + 1))
	section "$n" "$item" &
	while [ "$(jobs -rp | wc -l)" -ge "$parallel" ]; do wait -n || true; done
done
wait || true
# In the order given, whichever finished first.
for (( i = 1; i <= total; i++ )); do
	[ -s "$work/sec$i.mp4" ] && echo "file '$work/sec$i.mp4'" >> "$list"
done
ffmpeg -loglevel error -y -f concat -safe 0 -i "$list" -c copy -movflags +faststart "$out"
rm -rf "$work"
echo "wrote $out"
