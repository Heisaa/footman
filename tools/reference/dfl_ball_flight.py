"""How a real ball in the air flies, and how fast a real ball along the
ground travels, from DFL tracking at 25 Hz (the ball's height is tracked).
For every open-play pass logged as high and completed, the length it
covered before it first came down under 0.3 m, how long it was up, and the
highest it went. For every completed pass logged flat, its speed over the
first 0.2 s and its average speed to the man it was for, by how far he was.
Properties of the act itself, the same in any length of match;
`tools/_ball_flight_probe.gd` reads the engine's.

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


def _flat(e, balls, d, flats):
    """A ground pass's launch speed and its average speed to the man."""
    for t0, fr in balls.values():
        i = int(round((e["t"] - t0) * HZ))
        if 0 <= i < len(fr):
            break
    else:
        return
    # The strike: the frame within half a second where the ball's speed jumps most.
    best, k = 0.0, None
    for j in range(max(1, i - 12), min(len(fr) - 6, i + 12)):
        v0 = math.hypot(fr[j][0] - fr[j - 1][0], fr[j][1] - fr[j - 1][1]) * HZ
        v1 = math.hypot(fr[j + 5][0] - fr[j][0], fr[j + 5][1] - fr[j][1]) * HZ / 5.0
        if v1 - v0 > best:
            best, k = v1 - v0, j
    if k is None or best < 3.0:
        return
    launch = math.hypot(fr[k + 5][0] - fr[k][0], fr[k + 5][1] - fr[k][1]) * HZ / 5.0
    # Where it was taken: the ball's speed falling by half or turning, within
    # four seconds; the distance and the average speed to there.
    for j in range(k + 6, min(len(fr) - 2, k + int(4 * HZ))):
        v = math.hypot(fr[j + 1][0] - fr[j][0], fr[j + 1][1] - fr[j][1]) * HZ
        a = (fr[j][0] - fr[j - 3][0], fr[j][1] - fr[j - 3][1])
        b = (fr[j + 2][0] - fr[j][0], fr[j + 2][1] - fr[j][1])
        turned = a[0] * b[0] + a[1] * b[1] < 0.3 * math.hypot(*a) * math.hypot(*b)
        if v < 0.5 * launch or turned:
            dist = math.hypot(fr[j][0] - fr[k][0], fr[j][1] - fr[k][1])
            flats.append((dist, launch, dist / ((j - k) / HZ)))
            return


def main(src, cache):
    rows = []
    flats = []
    for pos in sorted(glob.glob(os.path.join(src, "DFL_04_03_positions_raw_observed_*.xml"))):
        mid = pos.split("_")[-1][:-4]
        d = pickle.load(open(os.path.join(cache, mid + ".pkl"), "rb"))
        balls = ball_frames(pos)
        for e in d["events"]:
            if e["kind"] == "Play" and e["a"].get("FromOpenPlay") == "true" and e["a"].get("Height") == "flat" \
                    and e["a"].get("Evaluation", "").startswith("successful") and e["a"].get("Recipient"):
                _flat(e, balls, d, flats)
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
    report_flat(flats)


def report_flat(flats):
    print()
    print("Completed open-play passes logged flat, %d with a clean strike." % len(flats))
    print("  length     n   launch speed (median, quartiles)   average to the man")
    for lo, hi in ((5, 10), (10, 15), (15, 20), (20, 25), (25, 30), (30, 40)):
        g = [r for r in flats if lo <= r[0] < hi]
        if len(g) < 5:
            continue
        ls = sorted(r[1] for r in g)
        av = sorted(r[2] for r in g)
        q = lambda a, p: a[int(p * (len(a) - 1))]
        print("  %2d-%2d m %4d   %4.1f m/s (%.1f-%.1f)                %4.1f m/s" % (lo, hi, len(g), q(ls, 0.5), q(ls, 0.25), q(ls, 0.75), q(av, 0.5)))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
