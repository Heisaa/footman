"""Each role's depth in its side's possession, from DFL tracking, once a
second with the ball in play and a side on it, by the ball's third: metres
from his own goal line, and past the ball. Read as the engine's
`tools/_role_depth.gd`.

  python3 dfl_role_depth.py CACHE_DIR
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dfl_marking import group
from dfl_shapes import load

L = 105.0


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
                s = h.dir[att]
                pos = h.at(k)
                if len(pos) < 20:
                    continue
                bx = b[0] * s
                third = "own" if bx < -L / 6 else "middle" if bx < L / 6 else "final"
                for pid, p in pos.items():
                    if h.team[pid] != att or h.role[pid] == "GK":
                        continue
                    g = group(h.role[pid])
                    a = acc.setdefault((third, g), [0, 0.0, 0.0])
                    a[0] += 1; a[1] += p[0] * s + L / 2; a[2] += p[0] * s - bx
    print("DFL tracking: depth in possession, metres from own goal (past the ball)")
    for third in ("own", "middle", "final"):
        print("  %-6s " % third + "  ".join("%s %.0f (%+.0f)" % (g, acc[(third, g)][1] / acc[(third, g)][0],
              acc[(third, g)][2] / acc[(third, g)][0]) for g in ("CB", "FB", "M", "W", "ST") if (third, g) in acc))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
