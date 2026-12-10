#!/usr/bin/env python3
"""Pools the run-at drill's rows (`tools/_run_at_drill.gd --rows`).

    python3 tools/_run_at_report.py LOG... [--against LOG...]

Every carry's price against kept, by where the nearest man of theirs stood
from the ball's road, by price and by how near he was; how the trials ended.
With --against, the trials' endings in both runs and the trials that ended
differently, a trial being its seed.
"""
import sys

IN_ROAD = 1.2
KEYS = ["gap", "along", "beside", "closing", "pace", "ahead", "travel", "price", "ctrl", "escape", "take", "met",
        "met_share", "face", "lane", "lane_him"]


def read(paths):
    decs, trials = [], {}
    for path in paths:
        for line in open(path, errors="replace"):
            w = line.split()
            if line.startswith("DEC ") and len(w) >= 40:
                row = {"trial": int(w[1]), "t": int(w[2]), "kind": w[3], "forced": w[4] == "forced"}
                for i in range(5, 5 + 2 * len(KEYS), 2):
                    row[w[i]] = float(w[i + 1])
                row["man"] = row["gap"]
                rest = w[5 + 2 * len(KEYS):]
                row["out"], row["after"], row["errand"] = rest[0], float(rest[1]), rest[2] if len(rest) > 2 else ""
                for i in range(3, len(rest) - 1, 2):
                    row[rest[i]] = float(rest[i + 1])
                decs.append(row)
            elif line.startswith("TRIAL "):
                trials[int(w[1])] = w[6]
    return decs, trials


def line(name, rows):
    rows = [r for r in rows if r["out"] in ("kept", "lost")]
    if not rows:
        print(f"  {name:46s} none")
        return
    n = len(rows)
    kept = sum(1 for r in rows if r["out"] == "kept")
    price = sum(r["price"] for r in rows) / n
    brier = sum((r["price"] - (1.0 if r["out"] == "kept" else 0.0)) ** 2 for r in rows) / n
    mean = lambda k: sum(r[k] for r in rows) / n
    print(f"  {name:46s} n {n:4d}  priced {price:.2f}  kept {kept / n:.2f}  brier {brier:.3f} | escape {mean('escape'):.2f} "
          f"take {mean('take'):.2f} met {mean('met'):.2f} lane {mean('lane'):.2f}, with him {mean('lane_him'):.2f}")


def ends(trials):
    count = {}
    for how in trials.values():
        count[how] = count.get(how, 0) + 1
    return "  ".join(f"{k} {count[k]}" for k in ["goal", "saved", "off", "blocked", "lost", "none"] if k in count)


def report(decs, trials):
    print(f"Running at a man, {len(trials)} trials: {ends(trials)}")
    carries = [r for r in decs if r["kind"] == "carry"]
    in_road = lambda r: r["along"] > 0.0 and r["beside"] < IN_ROAD
    print("Carries, price against kept (kept: ours decides on the ball next):")
    line("every carry", carries)
    line("the ball goes past a man in its road", [r for r in carries if in_road(r) and r["travel"] > r["along"]])
    line("the ball stops short of a man in its road", [r for r in carries if in_road(r) and r["travel"] <= r["along"]])
    line("  ... and he is within 2 m of the ball", [r for r in carries if in_road(r) and r["travel"] <= r["along"]
                                                    and r["man"] < 2.0])
    line("  ... and he is 2-3 m off", [r for r in carries if in_road(r) and r["travel"] <= r["along"]
                                       and 2.0 <= r["man"] < 3.0])
    line("across or away, the man within 2 m", [r for r in carries if not in_road(r) and r["man"] < 2.0])
    line("across or away, the man 2-3 m off", [r for r in carries if not in_road(r) and 2.0 <= r["man"] < 3.0])
    line("across or away, the man further off", [r for r in carries if not in_road(r) and r["man"] >= 3.0])
    line("the knock past a man", [r for r in decs if r["kind"] == "knock"])
    print("By price:")
    for lo, hi in [(0.0, 0.2), (0.2, 0.4), (0.4, 0.6), (0.6, 0.8), (0.8, 0.9), (0.9, 1.01)]:
        line(f"priced {lo:.1f}-{min(hi, 1.0):.1f}", [r for r in carries if lo <= r["price"] < hi])
    print("By how near the man is, every carry:")
    for lo, hi in [(0.0, 1.0), (1.0, 1.5), (1.5, 2.0), (2.0, 3.0), (3.0, 5.0), (5.0, 99.0)]:
        line(f"man {lo:.1f}-{min(hi, 9.0):.1f} m off", [r for r in carries if lo <= r["man"] < hi])
    kept = [r for r in carries if r["out"] == "kept" and "ran" in r]
    if kept:
        print("The touch as priced against the touch as played, kept carries (the ball's run and the seconds to his next decision):")
        for lo, hi in [(0.0, 0.95), (0.95, 1.3), (1.3, 1.8), (1.8, 9.0)]:
            rows = [r for r in kept if lo <= r["ahead"] < hi]
            if rows:
                n = len(rows)
                m = lambda k: sum(r[k] for r in rows) / n
                print(f"  touch {lo:.2f}-{min(hi, 4.5):.2f} m ahead   n {n:4d}  pace {m('pace'):.1f}  priced to run {m('travel'):.1f} m in "
                      f"{m('when'):.2f} s   ran {m('ran'):.1f} m in {m('after'):.2f} s")
    settled = [r for r in carries if r["out"] in ("kept", "lost") and "widest" in r]
    if settled:
        print("How far the ball got from him, by the touch asked for (every settled carry):")
        for lo, hi in [(0.0, 0.95), (0.95, 1.3), (1.3, 1.8), (1.8, 9.0)]:
            rows = [r for r in settled if lo <= r["ahead"] < hi]
            if rows:
                n = len(rows)
                left = [r for r in rows if r["out_of_reach"] > 0.15]
                m = lambda k, rs: sum(r[k] for r in rs) / max(len(rs), 1)
                print(f"  touch {lo:.2f}-{min(hi, 4.5):.2f} m ahead   n {n:4d}  pace {m('pace', rows):.1f}  widest {m('widest', rows):.2f} m  "
                      f"out of his reach over 0.15 s: {len(left) / n:.2f} of them, for {m('out_of_reach', left):.2f} s; "
                      f"kept {sum(1 for r in rows if r['out'] == 'kept') / n:.2f}, "
                      f"of those that left his reach {sum(1 for r in left if r['out'] == 'kept') / max(len(left), 1):.2f}")
    picks = {}
    for r in decs:
        picks[r["kind"]] = picks.get(r["kind"], 0) + 1
    print("Acts:", ", ".join(f"{k} {v}" for k, v in sorted(picks.items(), key=lambda kv: -kv[1])))


def main():
    args = sys.argv[1:]
    against = []
    if "--against" in args:
        i = args.index("--against")
        args, against = args[:i], args[i + 1:]
    decs, trials = read(args)
    report(decs, trials)
    if against:
        decs_b, trials_b = read(against)
        print("\nAgainst:")
        report(decs_b, trials_b)
        both = sorted(set(trials) & set(trials_b))
        moved = {}
        for t in both:
            if trials[t] != trials_b[t]:
                key = f"{trials[t]} -> {trials_b[t]}"
                moved[key] = moved.get(key, 0) + 1
        print(f"\nTrials in both: {len(both)}; ended differently: {sum(moved.values())}")
        for k, v in sorted(moved.items(), key=lambda kv: -kv[1]):
            print(f"  {k}: {v}")


if __name__ == "__main__":
    main()
