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
    print(f"  {label:38s}" + "".join(f"{v:>18s}" for v in vals))
def per_min(c, k):
    return f"{c[k] / max(c['minutes'], 1e-9):.1f}"
print(f"{'':40s}" + "".join(f"{n:>18s}" for n in names))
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
print("A man without the ball, holding his shape or marking")
row("marking, share of those recomputes", [f"{100 * c['mark.n'] / max(c['mark.asked'], 1):.1f}%" for c in runs])
row("last point to station, metres", [f"{c['mark.centres.apart'] / max(c['mark.centres.n'], 1):.1f}" for c in runs])
row("  over 5 m", [f"{100 * c['mark.centres.5'] / max(c['mark.centres.n'], 1):.1f}%" for c in runs])
row("  over 10 m", [f"{100 * c['mark.centres.10'] / max(c['mark.centres.n'], 1):.1f}%" for c in runs])
row("the two centres give another man", [f"{100 * c['mark.differs'] / max(c['mark.centres.n'], 1):.1f}%" for c in runs])
for k, label in [("other_man", "a different man"), ("station_none", "none from his station"), ("target_none", "none from his last point")]:
    row("  " + label, [f"{100 * c['mark.differs.' + k] / max(c['mark.centres.n'], 1):.1f}%" for c in runs])
row("his man from his station, metres", [f"{c['mark.man_off'] / max(c['mark.n'], 1):.1f}" for c in runs])
row("  beyond his zone", [f"{100 * c['mark.man_out'] / max(c['mark.n'], 1):.1f}%" for c in runs])
row("he from his station, metres", [f"{c['mark.he_off'] / max(c['mark.n'], 1):.1f}" for c in runs])
row("  over 10 m", [f"{100 * c['mark.he_off10'] / max(c['mark.n'], 1):.1f}%" for c in runs])
print("  from one recompute to the next (a minute; of those, his point 4 m or more; metres)")
for k, label in [("same", "the same man"), ("other", "another man"), ("picked", "a man picked up"), ("dropped", "his man dropped")]:
    row("    " + label, [f"{c['mark.change.' + k] / max(c['minutes'], 1e-9):.1f}; {c['mark.jump.' + k] / max(c['minutes'], 1e-9):.1f}; {c['mark.jump.' + k + '.metres'] / max(c['mark.jump.' + k], 1):.1f}" for c in runs])
print("  of those changes, back to what he had before the last one inside 2 s, 4 s")
for k, label in [("other", "another man"), ("picked", "a man picked up"), ("dropped", "his man dropped")]:
    row("    " + label, [f"{100 * c['mark.back2.' + k] / max(c['mark.change.' + k], 1):.0f}%, {100 * c['mark.back4.' + k] / max(c['mark.change.' + k], 1):.0f}%" for c in runs])
print("  why the man he had is not his (a minute; of those, his station moving over 3 m/s)")
for k, label in [("other", "another man"), ("dropped", "dropped")]:
    for w, wl in [("zone", "out of his zone"), ("claimed", "a teammate's"), ("preferred", "another preferred")]:
        row(f"    {label}: {wl}", [f"{c[f'mark.why.{k}.{w}'] / max(c['minutes'], 1e-9):.1f}; {c[f'mark.why.{k}.{w}.moving'] / max(c['minutes'], 1e-9):.1f}" for c in runs])
print("  a man taken on (a minute), and the teammate who last had him away on another errand")
row("    taken on", [per_min(c, "mark.take.n") for c in runs])
for k in sorted({k for c in runs for k in c if k.startswith("mark.take.away.")}, key=lambda k: -runs[0][k])[:6]:
    row("      his last marker on: " + k.split(".")[-1], [per_min(c, k) for c in runs])
row("      and that marker the nearer", [per_min(c, "mark.take.away_nearer") for c in runs])
print("  a marker gone on another errand (a minute), and back marking after so many seconds")
for k in sorted({k for c in runs for k in c if k.startswith("mark.left.")}, key=lambda k: -runs[0][k])[:5]:
    row("    gone on: " + k.split(".")[-1], [per_min(c, k) for c in runs])
for who, label in [("same", "back on the same man"), ("other", "back on another")]:
    for b in ["0.3", "0.6", "1.0", "2.0", "4.0", "over4"]:
        row(f"    {label}, within {b}", [per_min(c, f"mark.back.{who}.{b}") for c in runs])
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
