"""Ground passes kept, by the nearest opponent off the ball's line at the
strike and how far along it he stood: real (all of DFL's flat open-play
passes, `dfl_moments.py`) beside the engine playing the same balls from the
same moments (`tools/_real_moments.gd --rows --play`). The act's reference
curve for a man near a lane, over every pass, not only the ones that
arrived.

  python3 lane_curve.py MOMENTS.json LOG [LOG ...]
  python3 lane_curve.py MOMENTS.json --engine LOG [LOG ...]: the engine's
      own matches instead (`tools/_ball_flight_probe.gd`'s LANE lines)
"""
import json, sys

M = json.load(open(sys.argv[1]))
R = []
matches = sys.argv[2] == "--engine"
for p in sys.argv[3:] if matches else sys.argv[2:]:
    for line in open(p):
        if line.startswith("ROW "):
            R.append(json.loads(line[4:]))
        if line.startswith("LANE "):
            d, g, a, k = line.split()[1:5]
            R.append({"height": "flat", "played": "ours" if k == "1" else "theirs",
                      "lane_gap": float(g), "lane_along": float(a)})
gaps = [(0, 0.75), (0.75, 1.5), (1.5, 2.5), (2.5, 4), (4, 99)]
for name, lo_a, hi_a in (("anywhere along", 0, 99), ("within 3 m of the passer", 0, 3), ("further along", 3, 99)):
    print("Nearest opponent %s:" % name)
    print("  off the line   real: n  kept  | engine: n  kept")
    for lo, hi in gaps:
        real = [m for m in M if m["height"] == "flat" and lo <= m["lane_gap"] < hi and lo_a <= m.get("lane_along", -1) < hi_a]
        eng = [r for r in R if r["height"] == "flat" and r["played"] in ("ours", "theirs", "out")
               and lo <= r.get("lane_gap", 99) < hi and lo_a <= r.get("lane_along", -1) < hi_a]
        kr = sum(m["first_ours"] for m in real) / max(len(real), 1)
        ke = sum(r["played"] == "ours" for r in eng) / max(len(eng), 1)
        print("  %4.2f-%-5s     %5d  %3.0f%%  |  %5d  %3.0f%%" % (lo, "" if hi == 99 else "%.2f" % hi, len(real), 100 * kr, len(eng), 100 * ke))
