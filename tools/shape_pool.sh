#!/usr/bin/env bash
# Open-play shape over four seeds of 10 minutes, pooled, beside the real
# numbers (`docs/REFERENCE_SHAPES.md`). Each bin: length / width / last line /
# highest man, metres, for the side on the ball and the side out of it.
#
#   tools/shape_pool.sh [--exp "Class.var=v,..."] [--of pos|station|target] [--roles]
#       [--settled]: only a side settled on the ball (`_shape_sheet.gd --settled`)
#       [--plan NAME] [--away-plan NAME]: both sides' plans (balanced if not
#       given); the numbers pool both sides, so give both for one plan's shape
#       [--seeds "1 2 3 4"]: the matches pooled (four takes ~15 s, twelve ~30 s)
#
# --roles adds each role's mean depth from its own goal line and distance
# off the middle, by bin, the plain mean of the four seeds'. ~15 s.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.godot-data}"

exp=""; of="pos"; roles=""; plans=(); seeds="1 2 3 4"
while [ $# -gt 0 ]; do
	case "$1" in
		--exp) exp="$2"; shift 2 ;;
		--of) of="$2"; shift 2 ;;
		--roles) roles="--roles"; shift ;;
		--settled) plans+=("--settled"); shift ;;
		--plan|--away-plan) plans+=("$1" "$2"); shift 2 ;;
		--seeds) seeds="$2"; shift 2 ;;
		*) echo "unknown: $1"; exit 1 ;;
	esac
done

work="runs/work/shape_pool"
mkdir -p "$work"
for seed in $seeds; do
	godot --headless --script res://tools/_shape_sheet.gd -- --seed "$seed" --minutes 10 \
		--of "$of" $roles ${exp:+--exp "$exp"} "${plans[@]}" > "$work/seed$seed.txt" 2>&1 &
done
wait

echo "exp: ${exp:-none}, of $of, plans: ${plans[*]:-balanced}   (len / wid / last / high)"
python3 -I - "$work" $seeds <<'EOF'
import re, sys, collections
work = sys.argv[1]
REAL = {"own central": ("38/47/19/57", "36/38/46/82"), "own wide": ("38/46/17/55", "37/39/48/84"),
        "middle central": ("33/47/37/70", "30/36/33/63"), "middle wide": ("34/48/36/70", "31/38/33/64"),
        "final central": ("36/38/54/90", "31/29/14/45"), "final wide": ("36/43/53/88", "31/34/15/46")}
acc = collections.defaultdict(lambda: [0.0] * 9)
roles = collections.defaultdict(lambda: collections.defaultdict(lambda: [0.0, 0.0, 0.0]))
key = None
for seed in sys.argv[2:]:
    for line in open("%s/seed%s.txt" % (work, seed)):
        m = re.match(r"(\w+) third, ball (\w+)\s+(\d+) \|\s+([\d\s]+)\|\s+([\d\s]+)", line)
        if m:
            key = "%s %s" % (m.group(1), m.group(2))
            n = int(m.group(3))
            v = [float(x) for x in (m.group(4) + " " + m.group(5)).split()]
            a = acc[key]
            a[0] += n
            for i in range(8):
                a[i + 1] += v[i] * n
            continue
        r = re.match(r"\s+(on the ball|out of it)\s*:(.*)", line)
        if r and key:
            for name, depth, side in re.findall(r"(\w+) (\d+)/(\d+)", r.group(2)):
                b = roles[(key, r.group(1))][name]
                b[0] += 1; b[1] += float(depth); b[2] += float(side)
for k in ("own central", "own wide", "middle central", "middle wide", "final central", "final wide"):
    a = acc.get(k)
    if not a or not a[0]:
        continue
    n = a[0]
    on = "/".join("%.0f" % (a[i] / n) for i in range(1, 5))
    off = "/".join("%.0f" % (a[i] / n) for i in range(5, 9))
    print("  %-15s n %4d   on %-12s (real %s)   off %-12s (real %s)" % (k, n, on, REAL[k][0], off, REAL[k][1]))
    for side in ("on the ball", "out of it"):
        rb = roles.get((k, side))
        if rb:
            print("      %-11s %s" % (side, "  ".join("%s %.0f/%.0f" % (name, v[1] / v[0], v[2] / v[0]) for name, v in rb.items())))
EOF
