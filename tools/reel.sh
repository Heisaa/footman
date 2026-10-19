#!/usr/bin/env bash
# A clip reel: marked moments of matches, each recorded from its bookmark,
# captioned, and joined into one .mp4 for the owner's eye.
#
#   tools/reel.sh OUT.mp4 "EXP" "BOOKMARK|caption" ["BOOKMARK|caption" ...]
#
# EXP is the --exp switch list ("" for none). BOOKMARK is a seedN-tT name
# under bookmarks/reel/ (`tools/_moments.gd --bookmarks` writes them). Each
# section is the five seconds before the tick and AFTER seconds past it, at
# real speed, without the debug panels.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

out="$1"; exp="$2"; shift 2
AFTER="${AFTER:-4}"
keep=$(awk -v a="$AFTER" 'BEGIN { printf "%.1f", 5.0 + a }')
record=$(awk -v k="$keep" 'BEGIN { printf "%.1f", k + 5.0 }')
font=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf
work="$(mktemp -d)"
list="$work/list.txt"
n=0
for item in "$@"; do
	mark="${item%%|*}"
	caption="${item#*|}"
	n=$((n + 1))
	raw="$work/raw$n.mp4"
	./run.sh clip --seconds "$record" --out "$raw" --from-bookmark "res://bookmarks/reel/$mark" \
		--clean --play-through --mark-speed 1 --seek-ms 2000 ${exp:+--exp "$exp"} > "$work/log$n.txt" 2>&1 \
		|| { echo "clip $mark failed:"; tail -5 "$work/log$n.txt"; continue; }
	# From the frame the run-up starts on (the view prints it): the load and
	# the seek are before it.
	frame=$(grep -o 'run-up from frame [0-9]*' "$work/log$n.txt" | grep -o '[0-9]*$' | head -1)
	start=$(awk -v f="${frame:-0}" 'BEGIN { printf "%.2f", f / 30.0 }')
	text="${caption//:/\\:}"
	ffmpeg -loglevel error -y -ss "$start" -t "$keep" -i "$raw" \
		-vf "drawtext=fontfile=$font:text='$n. $text':x=16:y=h-44:fontsize=22:fontcolor=white:box=1:boxcolor=black@0.6:boxborderw=8" \
		-an -c:v libx264 -pix_fmt yuv420p -crf 23 "$work/sec$n.mp4"
	echo "file '$work/sec$n.mp4'" >> "$list"
	echo "  $n/$# $mark: $caption"
done
ffmpeg -loglevel error -y -f concat -safe 0 -i "$list" -c copy -movflags +faststart "$out"
rm -rf "$work"
echo "wrote $out"
