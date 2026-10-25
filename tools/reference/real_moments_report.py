"""Pools the `ROW {json}` lines of split `tools/_real_moments.gd --rows`
runs and prints what the engine offers and picks in real moments.

  python3 real_moments_report.py LOG [LOG ...]
"""
import json, sys
from collections import Counter, defaultdict


def main(paths):
    rows = []
    for p in paths:
        for line in open(p):
            if line.startswith("ROW "):
                rows.append(json.loads(line[4:]))
    n = len(rows)
    print("Real moments in the engine: %d" % n)
    off = [r for r in rows if r["offered"]]
    print("\n== Is his ball on the list?")
    print("  offered as he struck it (same man, ground or air): %.0f%%; a ball of any kind to the same man: %.0f%%" % (
        100.0 * len(off) / n, 100.0 * sum(r["to_man"] for r in rows) / n))
    for key, label in (("third", "by third"), ("height", "by height"), ("pro_dir", "by his direction")):
        print("  %s:" % label)
        by = defaultdict(list)
        for r in rows:
            by[r[key]].append(r)
        for k in sorted(by):
            g = by[k]
            go = [r for r in g if r["offered"]]
            print("    %-12s %5d moments, offered %3.0f%%, the engine's share for it when offered %.2f" % (
                k, len(g), 100.0 * len(go) / len(g), sum(r["share"] for r in go) / max(1, len(go))))
    print("\n== The engine's price for his ball, against whether it arrived (first touch ours)")
    for b in range(5):
        g = [r for r in off if min(int(r["success"] * 5), 4) == b]
        if g:
            print("  priced %.1f-%.1f: %5d balls, %3.0f%% arrived" % (b / 5, (b + 1) / 5, len(g),
                                                               100.0 * sum(r["arrived"] for r in g) / len(g)))
    for h in ("flat", "high"):
        g = [r for r in off if r["height"] == h]
        if g:
            print("  %s: priced %.2f on average, %3.0f%% arrived" % (h, sum(r["success"] for r in g) / len(g),
                                                               100.0 * sum(r["arrived"] for r in g) / len(g)))
    print("\n== What the engine picks")
    c = Counter(r["pick_act"] for r in rows)
    print("  " + ", ".join("%s %.0f%%" % (k, 100.0 * v / n) for k, v in c.most_common()))
    for side in ("pick_dir", "pro_dir"):
        c = Counter(r[side] for r in rows)
        print("  %s: forward %.0f%%, square %.0f%%, back %.0f%%" % ("the pick" if side == "pick_dir" else "his",
              100.0 * c["forward"] / n, 100.0 * c["square"] / n, 100.0 * c["back"] / n))
    print("  he went forward and the pick back: %.0f%%; he back and the pick forward: %.0f%%" % (
        100.0 * sum(r["pro_dir"] == "forward" and r["pick_dir"] == "back" for r in rows) / n,
        100.0 * sum(r["pro_dir"] == "back" and r["pick_dir"] == "forward" for r in rows) / n))
    for t in ("own third", "middle", "final third"):
        g = [r for r in rows if r["third"] == t]
        if g:
            c = Counter(r["pick_act"] for r in g)
            cd = Counter(r["pick_dir"] for r in g)
            cp = Counter(r["pro_dir"] for r in g)
            print("  %-12s pick %s; forward: pick %.0f%%, his %.0f%%" % (t, ", ".join("%s %.0f%%" % (k, 100.0 * v / len(g)) for k, v in c.most_common(4)),
                  100.0 * cd["forward"] / len(g), 100.0 * cp["forward"] / len(g)))


def parts(paths):
    """The price of his ball in the air, part by part (`SimPassModel.
    lofted_success`: arrival, rising, contested, delivered), by length."""
    rows = []
    for p in paths:
        for line in open(p):
            if line.startswith("ROW "):
                rows.append(json.loads(line[4:]))
    print("\n== His ball in the air, priced part by part (offered ones)")
    played = any(r.get("played") for r in rows)
    print("  length     n  arrived  price  arrival  rising  contested  delivered" + ("  engine: ours theirs out" if played else ""))
    for lo, hi in ((10, 20), (20, 30), (30, 45), (45, 70)):
        g = [r for r in rows if r["offered"] and r["height"] == "high" and lo <= r["dist"] < hi and len(r["parts"]) == 5]
        if not g:
            continue
        mean = lambda f: sum(f(r) for r in g) / len(g)
        print("  %2d-%2d m %4d   %3.0f%%    %.2f    %.2f    %.2f     %.2f      %.2f" % (
            lo, hi, len(g), 100.0 * mean(lambda r: r["arrived"]), mean(lambda r: r["success"]),
            mean(lambda r: r["parts"][0]), mean(lambda r: r["parts"][2]), mean(lambda r: r["parts"][3]),
            mean(lambda r: r["parts"][4])) + ("   %3.0f%%  %3.0f%%  %3.0f%%" % (
            100.0 * mean(lambda r: r.get("played") == "ours"), 100.0 * mean(lambda r: r.get("played") == "theirs"),
            100.0 * mean(lambda r: r.get("played") == "out")) if played else ""))
    if played:
        print("\n== His ball on the grass, played in the engine (offered ones)")
        print("  length     n  arrived  price  engine: ours theirs out")
        for lo, hi in ((0, 10), (10, 20), (20, 30), (30, 45)):
            g = [r for r in rows if r["offered"] and r["height"] == "flat" and lo <= r["dist"] < hi]
            if not g:
                continue
            mean = lambda f: sum(f(r) for r in g) / len(g)
            print("  %2d-%2d m %4d   %3.0f%%    %.2f      %3.0f%%  %3.0f%%  %3.0f%%" % (
                lo, hi, len(g), 100.0 * mean(lambda r: r["arrived"]), mean(lambda r: r["success"]),
                100.0 * mean(lambda r: r.get("played") == "ours"), 100.0 * mean(lambda r: r.get("played") == "theirs"),
                100.0 * mean(lambda r: r.get("played") == "out")))


if __name__ == "__main__":
    main(sys.argv[1:])
    parts(sys.argv[1:])
