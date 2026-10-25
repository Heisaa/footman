"""Pools the `SHOT {json}` lines of split `tools/_real_shots.gd --rows` runs:
per band of distance, StatsBomb's expected goals and what really happened,
beside the engine's price and, played, what the engine's shot did.

  python3 real_shots_report.py LOG [LOG ...]
"""
import json, math, sys

rows = []
for p in sys.argv[1:]:
    for line in open(p):
        if line.startswith("SHOT "):
            rows.append(json.loads(line[5:]))
played = any(r["played"] for r in rows)
print("%d footed open-play shots" % len(rows))
print("  from goal    n   SB xG  scored  on target  blocked |  engine price%s" % (
    "  scored  on target  blocked" if played else ""))
for lo, hi in ((0, 8), (8, 12), (12, 16), (16, 20), (20, 25), (25, 35)):
    g = [r for r in rows if lo <= math.hypot(52.5 - r["x"], r["z"]) < hi]
    if not g:
        continue
    n = len(g)
    mean = lambda f: sum(f(r) for r in g) / n
    line = "  %2d-%2d m %5d   %.3f   %.3f    %.2f      %.2f  |   %.3f" % (
        lo, hi, n, mean(lambda r: r["xg"]), mean(lambda r: r["goal"]), mean(lambda r: r["on"]),
        mean(lambda r: r["blocked"]), mean(lambda r: r["price"]))
    if played:
        line += "     %.3f    %.2f      %.2f" % (mean(lambda r: r["played"] == "goal"),
            mean(lambda r: r["played"] in ("goal", "saved")), mean(lambda r: r["played"] == "blocked"))
    print(line)
n = len(rows)
print("  all      %5d   %.3f   %.3f    %.2f      %.2f  |   %.3f%s" % (
    n, sum(r["xg"] for r in rows) / n, sum(r["goal"] for r in rows) / n, sum(r["on"] for r in rows) / n,
    sum(r["blocked"] for r in rows) / n, sum(r["price"] for r in rows) / n,
    ("     %.3f    %.2f      %.2f" % (sum(r["played"] == "goal" for r in rows) / n,
     sum(r["played"] in ("goal", "saved") for r in rows) / n, sum(r["played"] == "blocked" for r in rows) / n)) if played else ""))
