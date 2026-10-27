"""How near the nearest of theirs stands to each man of the side on the ball,
from DFL tracking (the cache `dfl_parse.py` writes), once a second of play
with a side on the ball, by how far the man is from the ball. Read the same
way as the engine's `tools/_marking_gap.gd`.

  python3 dfl_marking.py CACHE_DIR
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dfl_shapes import load

BANDS = [(0, 10), (10, 20), (20, 30), (30, 45), (45, 200)]


def group(role):
    if role in ("LB", "RB", "LWB", "RWB"):
        return "FB"
    if role in ("LW", "RW", "LM", "RM"):
        return "W"
    if "CB" in role:
        return "CB"
    if role.endswith("ST"):
        return "ST"
    return "M"


def main(cache):
    rows = [[0, 0.0, 0, 0] for _ in BANDS]  # n, nearest summed, within 3 m, within 5 m
    far = {}  # role group -> [n, nearest summed], for men 30 m or more from the ball
    seconds = 0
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
                pos = h.at(k)
                if len(pos) < 20:
                    continue
                seconds += 1
                theirs = [p for pid, p in pos.items() if h.team[pid] != att]
                for pid, p in pos.items():
                    if h.team[pid] != att or h.role[pid] == "GK":
                        continue
                    db = math.hypot(p[0] - b[0], p[1] - b[1])
                    near = min(math.hypot(p[0] - q[0], p[1] - q[1]) for q in theirs)
                    if db >= 30:
                        g = group(h.role[pid])
                        f = far.setdefault(g, [0, 0.0])
                        f[0] += 1; f[1] += near
                    for i, (lo, hi) in enumerate(BANDS):
                        if lo <= db < hi:
                            r = rows[i]
                            r[0] += 1; r[1] += near
                            r[2] += near < 3.0; r[3] += near < 5.0
    print("DFL tracking: %d seconds with a side on the ball" % seconds)
    for (lo, hi), r in zip(BANDS, rows):
        n = max(r[0], 1)
        print("  %2d-%3d m from the ball: n %6d, nearest of theirs %.1f m, within 3 m %3.0f%%, within 5 m %3.0f%%" % (
            lo, hi, r[0], r[1] / n, 100.0 * r[2] / n, 100.0 * r[3] / n))
    print("  30 m or more from the ball, by role: " + ", ".join(
        "%s n %d %.1f m" % (g, f[0], f[1] / max(f[0], 1)) for g, f in sorted(far.items())))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
