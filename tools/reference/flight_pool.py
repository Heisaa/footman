"""Pools the `FLIGHT kind length seconds highest` and `GROUND length launch
average` lines from split `tools/_ball_flight_probe.gd` runs into tables.

  python3 flight_pool.py LOG [LOG ...]
"""
import sys
from collections import defaultdict

rows = defaultdict(list)
ground = []
for p in sys.argv[1:]:
    for line in open(p):
        if line.startswith("GROUND "):
            ground.append(tuple(float(x) for x in line.split()[1:]))
        if line.startswith("FLIGHT "):
            k, d, t, a = line.split()[1:]
            rows[k].append((float(d), float(t), float(a)))
for k, rs in rows.items():
    print("The engine's %s balls: %d" % (k, len(rs)))
    print("  length     n   time up (median)   highest (median, quartiles)")
    for lo, hi in ((5, 10), (10, 15), (15, 20), (20, 25), (25, 30), (30, 40), (40, 55), (55, 80)):
        g = [r for r in rs if lo <= r[0] < hi]
        if len(g) < 3:
            continue
        ts = sorted(r[1] for r in g)
        ap = sorted(r[2] for r in g)
        q = lambda a, p: a[int(p * (len(a) - 1))]
        print("  %2d-%2d m %4d   %.2f s            %.1f m (%.1f-%.1f)" % (lo, hi, len(g), q(ts, 0.5), q(ap, 0.5), q(ap, 0.25), q(ap, 0.75)))
print("The engine's ground passes, to the next man: %d" % len(ground))
print("  length     n   launch speed (median, quartiles)   average to the man")
for lo, hi in ((5, 10), (10, 15), (15, 20), (20, 25), (25, 30), (30, 40)):
    g = [r for r in ground if lo <= r[0] < hi]
    if len(g) < 5:
        continue
    ls = sorted(r[1] for r in g)
    av = sorted(r[2] for r in g)
    q = lambda a, p: a[int(p * (len(a) - 1))]
    print("  %2d-%2d m %4d   %4.1f m/s (%.1f-%.1f)                %4.1f m/s" % (lo, hi, len(g), q(ls, 0.5), q(ls, 0.25), q(ls, 0.75), q(av, 0.5)))
