"""Where the striker stands against their back line, from DFL tracking, once
a second of play with his side on the ball, by how far the ball is from him:
metres past their last outfielder (the deepest of theirs bar the keeper;
negative is in front of the line), and the nearest of theirs to him. Read
as the engine's `tools/_striker_line.gd`.

  python3 dfl_striker_line.py CACHE_DIR
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dfl_shapes import load

BANDS = [(0, 15), (15, 30), (30, 45), (45, 200)]


def main(cache):
    rows = [[0, 0.0, 0.0, 0.0, 0.0, 0.0] for _ in BANDS]  # n, past the line, nearest, their line from their goal, ahead of our last line, the ball's x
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
                s = h.dir[att]
                pos = h.at(k)
                if len(pos) < 20:
                    continue
                theirs = [p for pid, p in pos.items() if h.team[pid] != att and h.role[pid] != "GK"]
                if len(theirs) < 9:
                    continue
                line = max(p[0] * s for p in theirs)
                ours = [p for pid, p in pos.items() if h.team[pid] == att and h.role[pid] != "GK"]
                own_line = min(p[0] * s for p in ours)
                for pid, p in pos.items():
                    if h.team[pid] != att or not h.role[pid].endswith("ST"):
                        continue
                    db = math.hypot(p[0] - b[0], p[1] - b[1])
                    near = min(math.hypot(p[0] - q[0], p[1] - q[1]) for q in theirs)
                    for i, (lo, hi) in enumerate(BANDS):
                        if lo <= db < hi:
                            r = rows[i]
                            r[0] += 1; r[1] += p[0] * s - line; r[2] += near; r[3] += 52.5 - line
                            r[4] += p[0] * s - own_line; r[5] += b[0] * s
    print("DFL tracking: the striker against their last line")
    for (lo, hi), r in zip(BANDS, rows):
        n = max(r[0], 1)
        print("  ball %2d-%3d m from him: n %6d, past their line %+.1f m, nearest of theirs %.1f m, their line %.1f m from their goal; %.1f m ahead of our last line, the ball at %+.1f" % (
            lo, hi, r[0], r[1] / n, r[2] / n, r[3] / n, r[4] / n, r[5] / n))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
