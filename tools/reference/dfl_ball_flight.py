"""How a real ball in the air flies, from DFL tracking at 25 Hz (the ball's
height is tracked): for every open-play pass logged as high and completed,
the length it covered before it first came down under a metre, how long it
was up, and the highest it went. A property of the act itself, the same in
any length of match; `tools/_ball_flight_probe.gd` reads the engine's.

  python3 dfl_ball_flight.py DFL_DIR CACHE_DIR
"""
import glob, math, os, pickle, re, sys
from datetime import datetime

FR = re.compile(r'<Frame N="(\d+)" T="([^"]+)" X="([-\d.]+)" Y="([-\d.]+)" Z="([-\d.]+)"')
HZ = 25.0


def ball_frames(path):
    """{section: (t0, [(x, y, z)])} for the ball."""
    out = {}
    cur = None
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("<FrameSet"):
                cur = None
                if 'TeamId="BALL"' in line:
                    sec = re.search(r'GameSection="(\w+)"', line).group(1)
                    cur = out.setdefault(sec, [None, []])
            elif cur is not None and line.startswith("<Frame "):
                m = FR.match(line)
                if cur[0] is None:
                    cur[0] = datetime.fromisoformat(m.group(2)).timestamp()
                cur[1].append((float(m.group(3)), float(m.group(4)), float(m.group(5))))
    return out


def main(src, cache):
    rows = []
    for pos in sorted(glob.glob(os.path.join(src, "DFL_04_03_positions_raw_observed_*.xml"))):
        mid = pos.split("_")[-1][:-4]
        d = pickle.load(open(os.path.join(cache, mid + ".pkl"), "rb"))
        balls = ball_frames(pos)
        for e in d["events"]:
            if e["kind"] != "Play" or e["a"].get("FromOpenPlay") != "true" or e["a"].get("Height") != "high":
                continue
            if not e["a"].get("Evaluation", "").startswith("successful"):
                continue
            for t0, fr in balls.values():
                i = int(round((e["t"] - t0) * HZ))
                if 0 <= i < len(fr):
                    break
            else:
                continue
            # The strike: the first frame within half a second after the
            # logged time that the ball leaves the ground.
            k = None
            for j in range(max(0, i - 12), min(len(fr) - 1, i + 12)):
                if fr[j][2] < 0.3 and fr[j + 1][2] >= 0.3:
                    k = j
                    break
            if k is None:
                continue
            apex, j = 0.0, k + 1
            while j < len(fr) and fr[j][2] >= 0.3 and j - k < 5 * HZ:
                apex = max(apex, fr[j][2])
                j += 1
            if j >= len(fr) or j - k < 3:
                continue
            dist = math.hypot(fr[j][0] - fr[k][0], fr[j][1] - fr[k][1])
            rows.append((dist, (j - k) / HZ, apex))
        print(mid, len(rows), file=sys.stderr)
    print("DFL, completed open-play passes logged high, %d with a clean flight." % len(rows))
    print("From leaving the grass to first coming back under 0.3 m.")
    print("  length     n   time up (median)   highest (median, quartiles)")
    for lo, hi in ((5, 10), (10, 15), (15, 20), (20, 25), (25, 30), (30, 40), (40, 55), (55, 80)):
        g = [r for r in rows if lo <= r[0] < hi]
        if len(g) < 5:
            continue
        ts = sorted(r[1] for r in g)
        ap = sorted(r[2] for r in g)
        q = lambda a, p: a[int(p * (len(a) - 1))]
        print("  %2d-%2d m %4d   %.2f s            %.1f m (%.1f-%.1f)" % (lo, hi, len(g), q(ts, 0.5), q(ap, 0.5), q(ap, 0.25), q(ap, 0.75)))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
