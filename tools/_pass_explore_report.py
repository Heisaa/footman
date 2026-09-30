#!/usr/bin/env python3
"""Reads `tools/_pass_explore_probe.gd` CSVs: the pass model against the ball.

    python3 tools/_pass_explore_report.py FILE... [--kind ground] [--explored]

`arrived` is the first touch after the strike being ours (the target or a
mate), or the ball going out for our restart. Lost is theirs, their keeper,
out for theirs, or offside. Fouls and balls nobody touched in ten seconds are
left out. Residual is arrived minus said: positive means the model is too
harsh on that population.
"""
import csv
import sys
from collections import defaultdict

ARRIVED = {"target", "mate", "out_ours"}
LOST = {"theirs", "keeper", "out_theirs", "offside"}


def load(paths):
    rows = []
    for p in paths:
        with open(p) as f:
            for r in csv.DictReader(f):
                for k, v in list(r.items()):
                    if k in ("kind", "outcome"):
                        continue
                    try:
                        r[k] = float(v)
                    except ValueError:
                        pass
                if r["outcome"] in ARRIVED:
                    r["arr"] = 1
                elif r["outcome"] in LOST:
                    r["arr"] = 0
                else:
                    r["arr"] = None
                rows.append(r)
    return rows


def mean(xs):
    xs = list(xs)
    return sum(xs) / len(xs) if xs else float("nan")


def table(title, rows, key, bins, fmt="%6.2f"):
    print("  " + title)
    print("    %-14s %5s %6s %7s %7s" % ("bin", "n", "said", "arrived", "resid"))
    for lo, hi in bins:
        sel = [r for r in rows if lo <= key(r) < hi and r["arr"] is not None]
        if len(sel) < 5:
            continue
        s = mean(r["said"] for r in sel)
        a = mean(r["arr"] for r in sel)
        lab = (fmt % lo).strip() + "-" + (fmt % hi).strip()
        print("    %-14s %5d %6.2f %7.2f %+7.2f" % (lab, len(sel), s, a, a - s))


def main():
    args = sys.argv[1:]
    kind_only = None
    explored_only = False
    paths = []
    i = 0
    while i < len(args):
        if args[i] == "--kind":
            kind_only = args[i + 1]
            i += 2
            continue
        if args[i] == "--explored":
            explored_only = True
        else:
            paths.append(args[i])
        i += 1
    rows = load(paths)
    kinds = sorted(set(r["kind"] for r in rows))
    print("Outcomes by kind  (n; share of each outcome)")
    outs = ["target", "mate", "out_ours", "theirs", "keeper", "out_theirs", "offside", "foul", "none", "goal"]
    print("  %-9s %-4s %5s " % ("kind", "set", "n") + " ".join("%8s" % o for o in outs))
    for k in kinds:
        for ex in (0, 1):
            sel = [r for r in rows if r["kind"] == k and r["explored"] == ex]
            if not sel:
                continue
            cnt = defaultdict(int)
            for r in sel:
                cnt[r["outcome"]] += 1
            print("  %-9s %-4s %5d " % (k, "exp" if ex else "nat", len(sel))
                  + " ".join("%7.0f%%" % (100.0 * cnt[o] / len(sel)) for o in outs))
    print()
    print("Resolved by the engine's own tally (the calibration diagnose reads)")
    for k in kinds:
        sel = [r for r in rows if r["kind"] == k and r["explored"] == 0]
        res = [r for r in sel if r["resolved"] == 1]
        if not sel:
            continue
        print("  %-9s natural %4d, resolved %3.0f%%, ok of resolved %3.0f%%, arrived (first touch) %3.0f%%, said %.2f"
              % (k, len(sel), 100.0 * len(res) / len(sel), 100.0 * mean(r["ok"] for r in res),
                 100.0 * mean(r["arr"] for r in sel if r["arr"] is not None), mean(r["said"] for r in sel)))
    print()
    buckets = [(0, .1), (.1, .25), (.25, .4), (.4, .55), (.55, .7), (.7, .85), (.85, 1.01)]
    for k in kinds:
        if kind_only and k != kind_only:
            continue
        for ex in (0, 1):
            if explored_only and ex == 0:
                continue
            sel = [r for r in rows if r["kind"] == k and r["explored"] == ex]
            if len(sel) < 10:
                continue
            print("%s, %s  (n %d)" % (k, "explored" if ex else "natural", len(sel)))
            table("by said", sel, lambda r: r["said"], buckets)
            ok = [r for r in sel if r["arr"] == 1]
            no = [r for r in sel if r["arr"] == 0]
            if ok and no:
                print("  which factor knew   arrived  lost  spread")
                for f in ("space", "in_time", "lane", "control", "struck", "said"):
                    a = mean(r[f] for r in ok)
                    b = mean(r[f] for r in no)
                    print("    %-9s %8.2f %6.2f %+7.2f" % (f, a, b, a - b))
            print()


if __name__ == "__main__":
    main()
