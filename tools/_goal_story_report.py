"""Reads the `GOAL {json}` lines of tools/_goal_story_probe.gd and says how the
goals were made, split by the scoring side's quality against its opponent's.

    python3 tools/_goal_story_report.py FILE [FILE ...]

A goal is a *scramble* when an opponent touched the ball in the two seconds
before the strike, or it went in off somebody. Otherwise it is *made*, and the
made ones are sorted by what made them: a restart, a worked move (four passes
or more), a ball played to the scorer, or the scorer on his own.
"""
import json
import sys
from collections import Counter, defaultdict

PASSES = {"ground_pass", "lofted_pass", "through_ball", "cross", "header", "throw_in"}


def kind(g):
    o = g.get("origin", "?")
    if o.startswith("penalty"):
        return "penalty"
    if g.get("opp_touches_2s", 0) > 0 or g.get("touched_on_way", 0) > 0 or g.get("rebound"):
        return "scramble"
    if o in ("corner", "free kick", "indirect free kick") and g.get("secs", 99) < 8:
        return "set piece"
    if g.get("passes", 0) >= 4:
        return "worked move"
    if g.get("assist") in PASSES and g.get("assist_aimed"):
        return "played in"
    if g.get("carry", 0) >= 8:
        return "solo"
    return "other"


def beautiful(g):
    """Made, and with something in it worth a replay."""
    if kind(g) in ("scramble", "penalty", "other"):
        return False
    return (g.get("passes", 0) >= 4 or g.get("assist") in ("through_ball", "cross")
            or g.get("carry", 0) >= 12 or g.get("dist", 0) >= 18)


def main(paths):
    goals = []
    for p in paths:
        for line in open(p):
            if line.startswith("GOAL "):
                goals.append(json.loads(line[5:]))
    groups = defaultdict(list)
    for g in goals:
        groups[(g["q_for"], g["q_against"])].append(g)
    order = ["worked move", "played in", "solo", "set piece", "penalty", "scramble", "other"]
    for (qf, qa), gs in sorted(groups.items(), reverse=True):
        n = len(gs)
        print(f"\nscored by a {qf:.2f} side against a {qa:.2f} side: {n} goals")
        c = Counter(kind(g) for g in gs)
        for k in order:
            print(f"  {k:<13} {c[k]:4d}  {100 * c[k] / n:5.1f}%")
        b = sum(beautiful(g) for g in gs)
        print(f"  worth a replay      {b:4d}  {100 * b / n:5.1f}%")
        mean = lambda key: sum(g.get(key, 0) for g in gs) / n
        print(f"  mean passes in the move {mean('passes'):.1f}, men {mean('men'):.1f}, "
              f"seconds {mean('secs'):.1f}, shot from {mean('dist'):.1f} m, xG {mean('xg'):.2f}")
        print("  origin:", ", ".join(f"{k} {v}" for k, v in Counter(g.get('origin') for g in gs).most_common(8)))
        print("  assist:", ", ".join(f"{k} {v}" for k, v in Counter(g.get('assist') for g in gs).most_common(8)))
        print("  strike:", ", ".join(f"{k} {v}" for k, v in Counter(g.get('strike') for g in gs).most_common(5)),
              f"| first time {sum(g.get('first_time', False) for g in gs)}")
        hist = Counter(min(g.get("passes", 0), 6) for g in gs)
        print("  passes in the move:", ", ".join(f"{k if k < 6 else '6+'}: {hist[k]}" for k in range(7)))


if __name__ == "__main__":
    main(sys.argv[1:])
