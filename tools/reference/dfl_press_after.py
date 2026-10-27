"""How many of theirs are on a man soon after he receives the ball, from DFL
tracking (the cache `dfl_parse.py` writes, 5 Hz), read the way
`tools/_press_after_receive.gd` reads the engine: a reception is the man
nearest the ball (within 1.5 m) changing to a teammate of the last man on
it, and at the reception, one and two seconds on (while he is still the
nearest to it) the opponents within 3 m and 5 m of him, and those within
10 m closing on him at 2 m/s or more; and beside them, how many of his own
side are within 5 m and closing on him within 10 m, and of theirs within
10 m at any pace.

  python3 dfl_press_after.py CACHE_DIR [--passes]

--passes: only receptions from a man at least PASS_FROM metres off where the
receiver takes it (where the last man was when last on the ball), a ball
that travelled, not the nearest man changing in a scramble.
"""
import glob, math, os, pickle, sys

HZ = 5
OFFSETS = [0, 5, 10]
PASS_FROM = 8.0


def main(src, passes=False):
    tally = [[0, 0, 0, 0, [0, 0, 0, 0], 0, 0, 0] for _ in OFFSETS]
    # A second before each reception, at the spot it is taken on: [n, nearest
    # of theirs summed, within 5 m, within 10 m]; and at the reception.
    before = [0, 0.0, 0, 0]
    # Still the man on it a second on, by whether one of theirs was within
    # 5 m at the reception: {free: [receptions, still on it]}
    kept = {True: [0, 0], False: [0, 0]}
    # How long he is the man on it: from the reception to the sample the
    # nearest man within 1.5 m is somebody else, ours or theirs, or the ball
    # goes dead. {free: {"ours"/"theirs"/"dead": [seconds...]}}
    dwell = {True: {"ours": [], "theirs": [], "dead": []}, False: {"ours": [], "theirs": [], "dead": []}}
    open_dwell = []
    # Per free/pressed, each dwell ended by another man on it: (metres he
    # moved, metres of it toward their goal)
    carried = {True: [], False: []}
    # Free receptions' dwell by the third the ball was taken in, from his side's view.
    by_third = {"own": [], "middle": [], "final": []}
    at_spot = [0, 0.0, 0, 0]
    receptions = 0
    files = sorted(glob.glob(os.path.join(src, "*.pkl")))
    for path in files:
        d = pickle.load(open(path, "rb"))
        for half in d["halves"].values():
            objs = half["obj"]
            ball = next(v for v in objs.values() if v[0] == "BALL")
            people = [(pid, v[0], v[1], v[2]) for pid, v in objs.items() if v[0] != "BALL"]
            n = len(ball[1])
            # Which way each side attacks this half: away from where its men
            # stand on average.
            dirs = {}
            for team in set(t for _, t, _, _ in people):
                xs_all = [x for _, t, xs, _ in people if t == team for x in xs[::25] if x == x]
                dirs[team] = -1.0 if sum(xs_all) / max(len(xs_all), 1) > 0 else 1.0

            def pos(xs, ys, i):
                if i >= len(xs) or math.isnan(xs[i]):
                    return None
                return xs[i], ys[i]

            def count(i, hid, row):
                h = next(p for p in people if p[0] == hid)
                hp = pos(h[2], h[3], i)
                row[0] += 1
                in5 = 0
                for pid, team, xs, ys in people:
                    if pid == hid:
                        continue
                    op = pos(xs, ys, i)
                    if op is None:
                        continue
                    dx, dy = hp[0] - op[0], hp[1] - op[1]
                    dd = math.hypot(dx, dy)
                    if team == h[1]:
                        if dd < 5.0:
                            row[5] += 1
                        a, b = pos(xs, ys, i - 1), pos(xs, ys, i + 1)
                        if dd < 10.0 and dd > 0.1 and a and b:
                            vx, vy = (b[0] - a[0]) * HZ / 2.0, (b[1] - a[1]) * HZ / 2.0
                            if (vx * dx + vy * dy) / dd >= 2.0:
                                row[6] += 1
                        continue
                    if dd < 10.0:
                        row[7] += 1
                    if dd < 3.0:
                        row[1] += 1
                    if dd < 5.0:
                        in5 += 1
                    a, b = pos(xs, ys, i - 1), pos(xs, ys, i + 1)
                    if dd < 10.0 and dd > 0.1 and a and b:
                        vx, vy = (b[0] - a[0]) * HZ / 2.0, (b[1] - a[1]) * HZ / 2.0
                        if (vx * dx + vy * dy) / dd >= 2.0:
                            row[3] += 1
                row[2] += in5
                row[4][min(in5, 3)] += 1

            last = None
            last_at = None
            live = []
            for i in range(1, n - 1):
                if ball[3][i][1] != 1 or math.isnan(ball[1][i]):
                    for od in open_dwell:
                        dwell[od[2]]["dead"].append((i - od[1]) / HZ)
                    open_dwell = []
                    last = None
                    live = []
                    continue
                bx, by = ball[1][i], ball[2][i]
                best, bd = None, 1.5
                for pid, team, xs, ys in people:
                    p = pos(xs, ys, i)
                    if p is None:
                        continue
                    dd = math.hypot(p[0] - bx, p[1] - by)
                    if dd < bd:
                        best, bd = (pid, team), dd
                still = []
                for r in live:
                    if best is None or best[0] != r[0]:
                        continue
                    if r[1] in OFFSETS:
                        count(i, r[0], tally[OFFSETS.index(r[1])])
                    if r[1] == HZ:
                        kept[r[2]][1] += 1
                    r[1] += 1
                    if r[1] <= OFFSETS[-1]:
                        still.append(r)
                live = still
                if best is None:
                    continue
                still_open = []
                for od in open_dwell:
                    if best[0] == od[0]:
                        still_open.append(od)
                    else:
                        dwell[od[2]]["ours" if best[1] == od[3] else "theirs"].append((i - od[1]) / HZ)
                        if od[5] is not None:
                            by_third[od[5]].append((i - od[1]) / HZ)
                        hp = next((pos(xs, ys, i - 1) for pid, team, xs, ys in people if pid == od[0]), None)
                        if hp is not None and od[4] is not None:
                            dx, dy = hp[0] - od[4][0], hp[1] - od[4][1]
                            carried[od[2]].append((math.hypot(dx, dy), dx * dirs[od[3]]))
                open_dwell = still_open
                here = next(pos(xs, ys, i) for pid, team, xs, ys in people if pid == best[0])
                travelled = last_at is not None and here is not None \
                    and math.hypot(here[0] - last_at[0], here[1] - last_at[1]) >= PASS_FROM
                if last is not None and best[0] != last[0] and best[1] == last[1] \
                        and (travelled or not passes):
                    receptions += 1
                    count(i, best[0], tally[0])
                    for j, acc in ((i - HZ, before), (i, at_spot)):
                        near = []
                        for pid, team, xs, ys in people:
                            if team == best[1]:
                                continue
                            op = pos(xs, ys, j) if j >= 0 else None
                            if op is not None:
                                near.append(math.hypot(op[0] - here[0], op[1] - here[1]))
                        if near:
                            acc[0] += 1
                            acc[1] += min(near)
                            acc[2] += sum(1 for d in near if d < 5.0)
                            acc[3] += sum(1 for d in near if d < 10.0)
                    free = all(math.hypot(here[0] - q[0], here[1] - q[1]) >= 5.0
                               for pid, team, xs, ys in people if team != best[1]
                               for q in [pos(xs, ys, i)] if q is not None)
                    kept[free][0] += 1
                    live.append([best[0], 1, free])
                    third = None
                    if free and here is not None:
                        hx = here[0] * dirs[best[1]]
                        third = "own" if hx < -17.5 else "middle" if hx < 17.5 else "final"
                    open_dwell.append([best[0], i, free, best[1], here, third])
                last = best
                last_at = here
    print("DFL tracking, %d matches: %d receptions" % (len(files), receptions))
    for t in ("own", "middle", "final"):
        v = by_third[t]
        m = max(len(v), 1)
        print("  free, taken in the %s third: n %d, kept 2 s or more %.0f%%, 3 s or more %.0f%%" % (
            t, len(v), 100.0 * sum(1 for x in v if x >= 2.0) / m, 100.0 * sum(1 for x in v if x >= 3.0) / m))
    for free in (True, False):
        dd = dwell[free]
        allv = dd["ours"] + dd["theirs"] + dd["dead"]
        m = max(len(allv), 1)
        bands = [(0, 0.41), (0.41, 1.01), (1.01, 2.01), (2.01, 3.01), (3.01, 999)]
        print("  %s, how long he is on it: %s; then ours %.0f%%, theirs %.0f%%, dead %.0f%%" % (
            "free" if free else "pressed",
            " / ".join("%.0f%%" % (100.0 * sum(1 for v in allv if lo < v + 1e-9 <= hi) / m) for lo, hi in bands),
            100.0 * len(dd["ours"]) / m, 100.0 * len(dd["theirs"]) / m, 100.0 * len(dd["dead"]) / m))
        c = carried[free]
        mc = max(len(c), 1)
        print("      moved with it %.1f m, %.1f m of it forward; 5 m or more %.0f%%" % (
            sum(v[0] for v in c) / mc, sum(v[1] for v in c) / mc, 100.0 * sum(1 for v in c if v[0] >= 5.0) / mc))
    for free in (True, False):
        k = kept[free]
        print("  %s: %d receptions, still on it a second on %.0f%%" % (
            "nobody of theirs within 5 m" if free else "one of theirs within 5 m", k[0], 100.0 * k[1] / max(k[0], 1)))
    for name, acc in (("a second before", before), ("at the reception", at_spot)):
        m = max(acc[0], 1)
        print("  theirs about the spot %s: nearest %.1f m, within 5 m %.2f, within 10 m %.2f" % (
            name, acc[1] / m, acc[2] / m, acc[3] / m))
    for k, off in enumerate(OFFSETS):
        r = tally[k]
        m = max(r[0], 1)
        print("  +%.1f s: still on it %3.0f%%  within 3 m %.2f  within 5 m %.2f  closing within 10 m %.2f  within 5 m 0/1/2/3+: %s" % (
            off / HZ, 100.0 * r[0] / max(receptions, 1), r[1] / m, r[2] / m, r[3] / m,
            " / ".join("%.0f%%" % (100.0 * x / m) for x in r[4])))
        print("          ours within 5 m %.2f  ours closing within 10 m %.2f  theirs within 10 m %.2f" % (
            r[5] / m, r[6] / m, r[7] / m))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    main(args[0] if args else ".", "--passes" in sys.argv)
