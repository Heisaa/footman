#!/usr/bin/env python3
"""Reads `REC {json}` lines from tools/_reception_probe.gd (one log per seed,
or several) and prints the loss budget the receive is judged on: completion,
completion by length, by the receiver's intent and errand at the strike, the
share with a run to undo, the balls that got to him and were not ours, and his
pace in the first 0.3 s after the strike.

    python3 tools/_reception_report.py runs/reception/*.log
"""
import json
import math
import sys
from collections import defaultdict

UNDO = 4.5


def ours(r):
    return r["outcome"] in ("target", "mate")


def pct(rows, f):
    return 100.0 * sum(1 for r in rows if f(r)) / len(rows) if rows else float("nan")


def mean(rows, key):
    vals = [float(r[key]) for r in rows if key in r]
    return sum(vals) / len(vals) if vals else float("nan")


def undo(r):
    """The part of his velocity at the strike that is not toward the aim: all of
    it across the line, and all of it going away."""
    v = float(r["rec_speed_0"])
    t = float(r["rec_toward_aim_0"])
    return math.sqrt(max(v * v - t * t, 0.0) + min(t, 0.0) ** 2)


def main(paths):
    rows = []
    for p in paths:
        with open(p) as f:
            for line in f:
                if line.startswith("REC "):
                    rows.append(json.loads(line[4:]))
    n = len(rows)
    if n == 0:
        print("no rows")
        return
    print(f"{n} ground passes to a man; lost {pct(rows, lambda r: not ours(r)):.1f}%")
    for lo, hi in ((0, 10), (10, 15), (15, 20), (20, 99)):
        b = [r for r in rows if lo <= float(r["dist"]) < hi]
        print(f"  {lo:>2}-{hi:<2} m: n {len(b):4d}  completed {100 - pct(b, lambda r: not ours(r)):.1f}%")
    before = [r for r in rows if r["outcome"] == "theirs" and not r["level"]]
    reached = [r for r in rows if r["level"]]
    missed = [r for r in reached if not ours(r)]
    print(f"  cut out before it reached him: {100.0 * len(before) / n:.1f}% of passes")
    print(f"  reached him: {len(reached)}, not ours {100.0 * len(missed) / max(len(reached), 1):.1f}%;"
          f" off the line at level: ours {mean([r for r in reached if ours(r)], 'lat_at_level'):.2f} m,"
          f" not ours {mean(missed, 'lat_at_level'):.2f} m")
    for th in (3.0,):
        w = [r for r in rows if undo(r) >= th]
        print(f"  run to undo >= {th} m/s: {100.0 * len(w) / n:.1f}% of passes, lost {pct(w, lambda r: not ours(r)):.1f}%")
    u = [r for r in rows if undo(r) >= UNDO]
    print(f"  run to undo >= {UNDO} m/s: {100.0 * len(u) / n:.1f}% of passes, lost {pct(u, lambda r: not ours(r)):.1f}%")
    print(f"  first 0.3 s: pace {mean(rows, 'early_pace'):.2f} of top, toward the aim {mean(rows, 'early_toward'):+.2f} m/s;"
          f" with a run to undo: pace {mean(u, 'early_pace'):.2f}, toward {mean(u, 'early_toward'):+.2f}")
    won = sum(1 for r in rows if r.get("contest") == "won")
    lost = sum(1 for r in rows if r.get("contest") == "lost")
    print(f"  contests at the arrival, the man it was for in them: won {won}, lost {lost}")
    for key in ("rec_intent_0", "rec_errand_0"):
        groups = defaultdict(list)
        for r in rows:
            groups[r[key]].append(r)
        cells = [f"{k} {len(v)} ({pct(v, lambda r: not ours(r)):.0f}%)"
                 for k, v in sorted(groups.items(), key=lambda kv: -len(kv[1]))]
        print(f"  lost by {key[4:-2]}: " + ", ".join(cells))
    after = defaultdict(int)
    for r in rows:
        if "after" in r:
            after[r["after"]] += 1
    taken = sum(after.values())
    if taken:
        lost_after = sum(v for k, v in after.items() if k.startswith("lost"))
        print(f"  after he took it (2 s): lost {100.0 * lost_after / taken:.1f}% of {taken}")


if __name__ == "__main__":
    main(sys.argv[1:])
