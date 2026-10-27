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
                    r[1] += 1
                    if r[1] <= OFFSETS[-1]:
                        still.append(r)
                live = still
                if best is None:
                    continue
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
                    live.append([best[0], 1])
                last = best
                last_at = here
    print("DFL tracking, %d matches: %d receptions" % (len(files), receptions))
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
