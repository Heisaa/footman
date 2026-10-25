"""How bunched real players are, how fast they run, and how close the
nearest opponent is to the man on the ball, from DFL tracking (the cache
`dfl_parse.py` writes, 5 Hz).

Per moment of play, never per match: a share of the seconds with the ball in
play, or a distribution over them. These are what a picture of football looks
like at any instant, which the nine-minute format shares with ninety minutes;
how much running a match adds up to is not read here.

`tools/_physical_probe.gd` reads the engine the same way.

  python3 dfl_physical.py CACHE_DIR
"""
import glob, math, os, pickle, sys
from collections import defaultdict

HZ = 5.0
ROLE = {"TW": "GK", "IVL": "CB", "IVR": "CB", "IVZ": "CB", "LV": "FB", "RV": "FB",
        "DML": "DM", "DMR": "DM", "DMZ": "DM", "ZD": "DM", "DLM": "CM", "DRM": "CM", "ZM": "CM",
        "ZO": "AM", "LM": "W", "RM": "W", "OLM": "W", "ORM": "W", "LA": "W", "RA": "W",
        "STZ": "ST", "STL": "ST", "STR": "ST", "HST": "ST"}
# Speed bands, m/s, the usual ones in tracking literature.
BANDS = [("walk", 0.0, 2.0), ("jog", 2.0, 4.0), ("run", 4.0, 5.5), ("high", 5.5, 7.0), ("sprint", 7.0, 99.0)]


def main(src):
    secs = 0
    close_pairs = 0.0
    close_mates = 0.0
    most_hist = defaultdict(int)
    seven = 0
    speed_time = defaultdict(lambda: defaultdict(float))
    top = defaultdict(list)
    gap_hist = []
    for path in sorted(glob.glob(os.path.join(src, "*.pkl"))):
        d = pickle.load(open(path, "rb"))
        role_of = {}
        for tid, t in d["teams"].items():
            for pid, p in t["players"].items():
                role_of[pid] = (tid, ROLE.get(p["pos"], ""))
        for half in d["halves"].values():
            objs = half["obj"]
            ball = next(v for v in objs.values() if v[0] == "BALL")
            people = [(pid, v) for pid, v in objs.items() if v[0] != "BALL"]
            n = len(ball[1])
            peak = defaultdict(float)
            # Speeds over a 0.4 s step, which smooths the 5 Hz jitter.
            for i in range(2, n - 2):
                if ball[3][i][1] != 1:
                    continue
                pts = []
                for pid, (team, xs, ys, _) in people:
                    x, y = xs[i] if i < len(xs) else float("nan"), ys[i] if i < len(ys) else float("nan")
                    if math.isnan(x):
                        continue
                    pts.append((pid, team, x, y))
                    if i + 1 < len(xs) and i - 1 >= 0 and not math.isnan(xs[i + 1]) and not math.isnan(xs[i - 1]):
                        v = math.hypot(xs[i + 1] - xs[i - 1], ys[i + 1] - ys[i - 1]) * HZ / 2.0
                        r = role_of.get(pid, ("", ""))[1]
                        if v < 12.5:
                            for name, lo, hi in BANDS:
                                if lo <= v < hi:
                                    speed_time[r][name] += 1.0 / HZ
                            peak[pid] = max(peak[pid], v)
                # Once a second for the picture.
                if (i - half.get("n0", 0)) % int(HZ):
                    continue
                if len(pts) < 20:
                    continue
                secs += 1
                most = 0
                for a in range(len(pts)):
                    near = 0
                    for b in range(len(pts)):
                        if a == b:
                            continue
                        dd = math.hypot(pts[a][2] - pts[b][2], pts[a][3] - pts[b][3])
                        if dd < 4.0:
                            near += 1
                        if b > a and dd < 1.5:
                            close_pairs += 1
                            if pts[a][1] == pts[b][1]:
                                close_mates += 1
                    most = max(most, near + 1)
                most_hist[most] += 1
                if most >= 7:
                    seven += 1
                # The man on the ball: the nearest to it, within 1.5 m, and
                # his nearest opponent.
                bx, by = ball[1][i], ball[2][i]
                if math.isnan(bx):
                    continue
                c = min(pts, key=lambda p: math.hypot(p[2] - bx, p[3] - by))
                if math.hypot(c[2] - bx, c[3] - by) > 1.5:
                    continue
                opp = [math.hypot(p[2] - c[2], p[3] - c[3]) for p in pts if p[1] != c[1]]
                if opp:
                    gap_hist.append(min(opp))
            for pid, v in peak.items():
                r = role_of.get(pid, ("", ""))[1]
                top[r].append(v)
    print("DFL tracking, %d matches, %d seconds with the ball in play (sampled once a second)." % (
        len(glob.glob(os.path.join(src, "*.pkl"))), secs))
    print()
    print("== Bunching, per second in play")
    print("  pairs within 1.5 m: %.2f a second (teammates %.2f)" % (close_pairs / secs, close_mates / secs))
    print("  the most men within 4 m of one man (him included): " + ", ".join(
        "%d: %.1f%%" % (k, 100.0 * most_hist[k] / secs) for k in sorted(most_hist)))
    print("  seconds with seven or more: %.2f%% of seconds in play" % (100.0 * seven / secs))
    print()
    print("== Running, share of time in play by speed band (m/s: walk <2, jog 2-4, run 4-5.5, high 5.5-7, sprint 7+)")
    for r in ["GK", "CB", "FB", "DM", "CM", "AM", "W", "ST", ""]:
        t = speed_time[r]
        tot = sum(t.values())
        if tot <= 0:
            continue
        tops = sorted(top[r])
        print("  %-3s %s   top speed median %.1f m/s, best %.1f" % (
            r or "?", "  ".join("%s %4.1f%%" % (name, 100.0 * t[name] / tot) for name, _, _ in BANDS),
            tops[len(tops) // 2], tops[-1]))
    print()
    g = sorted(gap_hist)
    print("== The man on the ball's nearest opponent (%d seconds)" % len(g))
    print("  median %.1f m; under 2 m %.0f%%, 2-5 m %.0f%%, 5-10 m %.0f%%, over 10 m %.0f%%" % (
        g[len(g) // 2], 100.0 * sum(x < 2 for x in g) / len(g), 100.0 * sum(2 <= x < 5 for x in g) / len(g),
        100.0 * sum(5 <= x < 10 for x in g) / len(g), 100.0 * sum(x >= 10 for x in g) / len(g)))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
