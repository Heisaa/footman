#!/usr/bin/env bash
# Where a man's point steps and what stepped it, over several matches:
# `tools/_station_probe.gd` on each seed side by side, added up.
#
#   tools/station_steps.sh [--seeds 18] [--minutes 10] [--name NAME] [--exp Class.var=v,...]
#
# About 35 s for 18 seeds of ten minutes. The rows are kept under
# runs/work/station_steps/NAME-SEED.log; `--against OTHER` prints a second
# saved run beside this one.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
seeds=18; minutes=10; name=now; exp=""; against=""
while [ $# -gt 0 ]; do
	case "$1" in
		--seeds) seeds="$2"; shift 2 ;;
		--minutes) minutes="$2"; shift 2 ;;
		--name) name="$2"; shift 2 ;;
		--exp) exp="$2"; shift 2 ;;
		--against) against="$2"; shift 2 ;;
		*) echo "unknown argument $1" >&2; exit 2 ;;
	esac
done
work="runs/work/station_steps"
mkdir -p "$work"
rm -f "$work/$name"-*.log
one() {
	local args=(--seeds "$1" --minutes "$minutes")
	[ -n "$exp" ] && args+=(--exp "$exp")
	godot --headless --script res://tools/_station_probe.gd -- "${args[@]}" > "$work/$name-$1.log" 2>&1
}
export -f one; export minutes exp work name
seq 1 "$seeds" | xargs -P "${STEP_JOBS:-8}" -I{} bash -c 'one {}'
python3 - "$work" "$name" "$against" <<'PY'
import sys, glob, collections
work, name, against = sys.argv[1:4]
def load(n):
    c = collections.Counter()
    for f in glob.glob(f"{work}/{n}-*.log"):
        for l in open(f, errors="replace"):
            if l.startswith("CNT "):
                _, k, v = l.split()
                c[k] += float(v)
    return c
runs = [load(name)] + ([load(against)] if against else [])
names = [name] + ([against] if against else [])
def row(label, vals):
    print(f"  {label:38s}" + "".join(f"{v:>12s}" for v in vals))
def per_min(c, k):
    return f"{c[k] / max(c['minutes'], 1e-9):.1f}"
print(f"{'':40s}" + "".join(f"{n:>12s}" for n in names))
row("minutes of play", [f"{c['minutes']:.1f}" for c in runs])
print("The formation's point over 8 m/s between two samples (a minute)")
row("samples, as the moment counts them", [per_min(c, "base.samples") for c in runs])
for cause in ["leash", "ball", "phase", "keeper", "other"]:
    row(f"  the worst man's cause: {cause}", [per_min(c, f"base.worst.{cause}") for c in runs])
print("The point a man is sent to, 4 m or more between two recomputes")
row("share of recomputes", [f"{100 * c['jump.over'] / max(c['jump.n'], 1):.1f}%" for c in runs])
row("a minute", [per_min(c, "jump.over") for c in runs])
same = lambda c: sum(v for k, v in c.items() if k.startswith("jump.pair.") and len(set(k[10:].split(">"))) == 1)
row("  on the same errand, a minute", [f"{same(c) / max(c['minutes'], 1e-9):.1f}" for c in runs])
pairs = sorted({k for c in runs for k in c if k.startswith("jump.pair.")}, key=lambda k: -runs[0][k])[:14]
for k in pairs:
    row("  " + k[10:].replace(">", " > "), [per_min(c, k) for c in runs])
for side in ["with", "without"]:
    print(f"  holding his shape {side} the ball, by the part that moved furthest (a minute)")
    for k in sorted({k for c in runs for k in c if k.startswith(f"jumpby.{side}.")}, key=lambda k: -runs[0][k]):
        row("    " + k.split(".")[-1], [per_min(c, k) for c in runs])
print("A support presser's point, 4 m or more between two recomputes on that errand (a minute; metres a step)")
row("recomputes on the errand, a minute", [per_min(c, "press.n") for c in runs])
for kind in ["back>back", "lane>back", "back>lane", "lane>other", "lane>lane"]:
    row("  " + kind.replace(">", " > "), [f"{c['press.' + kind] / max(c['minutes'], 1e-9):.1f} ({c['press.' + kind + '.metres'] / max(c['press.' + kind], 1):.1f})" for c in runs])
print("A gate opening or shutting: what one adjustment adds, 1.5 m or more between two recomputes (a minute)")
for gate in ["shoulder", "link", "support"]:
    row(f"{gate}: adds anything, share of recomputes", [f"{100 * c[f'adds.{gate}.on'] / max(c['adds.n'], 1):.1f}%" for c in runs])
    row("  metres added a recompute, when it does", [f"{c[f'adds.{gate}.metres'] / max(c[f'adds.{gate}.on'], 1):.2f}" for c in runs])
    row("  metres added a recompute, over all", [f"{c[f'adds.{gate}.metres'] / max(c['adds.n'], 1):.3f}" for c in runs])
    tot = lambda c: sum(v for k, v in c.items() if k.startswith(f"gate.{gate}.") and not k.endswith(".metres"))
    row("  steps a minute", [f"{tot(c) / max(c['minutes'], 1e-9):.1f}" for c in runs])
    row("  metres a step", [f"{c[f'gate.{gate}.metres'] / max(tot(c), 1):.1f}" for c in runs])
    whys = sorted({k.split(".")[2] for c in runs for k in c if k.startswith(f"gate.{gate}.") and not k.endswith(".metres")},
        key=lambda w: -sum(v for k, v in runs[0].items() if k.startswith(f"gate.{gate}.{w}.")))
    for w in whys:
        cells = []
        for c in runs:
            parts = [c[f"gate.{gate}.{w}.{s}"] for s in ["1.5-4", "4-9", "9+"]]
            cells.append(f"{sum(parts) / max(c['minutes'], 1e-9):.1f}")
        big = [f"{(c[f'gate.{gate}.{w}.4-9'] + c[f'gate.{gate}.{w}.9+']) / max(c['minutes'], 1e-9):.1f}" for c in runs]
        row(f"  {w}  (4 m or more: {', '.join(big)})", cells)
PY
