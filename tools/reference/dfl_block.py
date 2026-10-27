"""How the two sides stand about the ball, from DFL tracking, once a second of
play with a side on the ball: each side's outfielders within 10, 20 and
30 m of the ball, its width and depth (the spread of its outfielders across
and along the pitch, 10th to 90th percentile), and how far its centre is
from the ball across the pitch. Read as the engine's `tools/_block_gap.gd`.
By the ball's third, from the side on the ball's view.

  python3 dfl_block.py CACHE_DIR
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dfl_shapes import load
L = 105.0


def pct(v, q):
    v = sorted(v)
    return v[min(len(v) - 1, int(q * (len(v) - 1) + 0.5))]


def main(cache):
    acc = {}
    for d, halves in load(cache):
        home = next(t for t, v in d["teams"].items() if v["role"] == "home")
        away = next(t for t, v in d["teams"].items() if v["role"] == "guest")
        for h in halves:
            for k in range(0, h.n, int(25 / h.step)):
                poss, status = h.ball[3][k]
                if status != 1 or poss not in (1, 2):
                    continue
                b = h.ball_at(k)
                if b is None:
                    continue
                att = home if poss == 1 else away
                if att not in h.dir:
                    continue
                pos = h.at(k)
                if len(pos) < 20:
                    continue
                bx = b[0] * h.dir[att]
                third = "own third" if bx < -L / 6 else "middle third" if bx < L / 6 else "final third"
                for side in ("attack", "defence"):
                    ps = [p for pid, p in pos.items() if (h.team[pid] == att) == (side == "attack") and h.role[pid] != "GK"]
                    if len(ps) < 9:
                        continue
                    key = (third, side)
                    a = acc.setdefault(key, [0, 0, 0, 0, 0.0, 0.0, 0.0])
                    a[0] += 1
                    ds = [math.hypot(p[0] - b[0], p[1] - b[1]) for p in ps]
                    a[1] += sum(d < 10 for d in ds); a[2] += sum(d < 20 for d in ds); a[3] += sum(d < 30 for d in ds)
                    zs = [p[1] for p in ps]; xs = [p[0] for p in ps]
                    a[4] += pct(zs, 0.9) - pct(zs, 0.1)
                    a[5] += pct(xs, 0.9) - pct(xs, 0.1)
                    a[6] += abs(sum(zs) / len(zs) - b[1])
    print("DFL tracking")
    for third in ("own third", "middle third", "final third"):
        for side in ("attack", "defence"):
            a = acc.get((third, side))
            if not a:
                continue
            n = a[0]
            print("  %-12s %-7s n %6d: within 10/20/30 m %.2f / %.2f / %.2f; width %.1f, depth %.1f, centre %.1f m across from the ball" % (
                third, side, n, a[1] / n, a[2] / n, a[3] / n, a[4] / n, a[5] / n, a[6] / n))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
