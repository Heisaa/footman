#!/usr/bin/env python3
"""The paired read of `tools/drill_pair.sh`: the flank drill's `TRIAL` and
`FAR` rows under two settings, matched by trial."""
import glob, json, math, sys

label_a, label_b, work = sys.argv[1], sys.argv[2], sys.argv[3]


def load(side):
    trials, far = {}, {}
    for path in sorted(glob.glob("%s/%s-*.log" % (work, side))):
        for line in open(path, errors="ignore"):
            if line.startswith("TRIAL "):
                r = json.loads(line[6:])
                trials[r["trial"]] = r
            elif line.startswith("FAR "):
                r = json.loads(line[4:])
                far[r["trial"]] = r
    return trials, far


def paired(name, xa, xb, fmt="%.3f"):
    n = len(xa)
    if n < 2:
        return
    ma, mb = sum(xa) / n, sum(xb) / n
    d = [y - x for x, y in zip(xa, xb)]
    md = sum(d) / n
    se = math.sqrt(sum((v - md) ** 2 for v in d) / (n - 1) / n)
    t = md / se if se > 1e-12 else 0.0
    print(("  %-34s " + fmt + "  " + fmt + "  %+8.3f  %6.3f  %5.1f  %s") % (
        name, ma, mb, md, se, t, "*" if abs(t) >= 2.0 else ""))


ta, fa = load("a")
tb, fb = load("b")
keys = sorted(set(ta) & set(tb))
if not keys:
    sys.exit("no trials in both runs; see %s/*.log" % work)
same = sum(1 for k in keys if ta[k]["end"] == tb[k]["end"] and ta[k]["secs"] == tb[k]["secs"]
           and ta[k]["passes"] == tb[k]["passes"] and ta[k]["last"] == tb[k]["last"])
print("\n%d trials played both ways; the play differs in %d (%d%%)" % (
    len(keys), len(keys) - same, round(100.0 * (len(keys) - same) / len(keys))))
print("\n  %-34s %7s  %7s  %8s  %6s  %5s" % ("share of trials", "A", "B", "B - A", "se", "t"))
for end in ["out", "forward", "kept", "lost", "dead"]:
    paired(end, [float(ta[k]["end"] == end) for k in keys], [float(tb[k]["end"] == end) for k in keys])
paired("a long ball followed", [float(ta[k]["far"]) for k in keys], [float(tb[k]["far"]) for k in keys])
paired("passes", [float(ta[k]["passes"]) for k in keys], [float(tb[k]["passes"]) for k in keys])

both = [k for k in keys if k in fa and k in fb]
if len(both) >= 2:
    print("\n  the long ball followed, in the %d trials with one both ways" % len(both))
    print("  %-34s %7s  %7s  %8s  %6s  %5s" % ("", "A", "B", "B - A", "se", "t"))
    paired("its price", [fa[k]["p"] for k in both], [fb[k]["p"] for k in both])
    paired("  the way up, as solved", [fa[k]["up"] for k in both], [fb[k]["up"] for k in both])
    paired("  the way down, as solved", [fa[k]["down"] for k in both], [fb[k]["down"] for k in both])
    cut = lambda r: float(r["first"] == 0 and r["after"] < 1.0)
    paired("cut out on the way up", [cut(fa[k]) for k in both], [cut(fb[k]) for k in both])
    paired("first touch ours", [float(fa[k]["first"] == 1) for k in both], [float(fb[k]["first"] == 1) for k in both])
    paired("the trial ends out", [float(fa[k]["end"] == "out") for k in both], [float(fb[k]["end"] == "out") for k in both])
    paired("the trial ends lost", [float(fa[k]["end"] == "lost") for k in both], [float(fb[k]["end"] == "lost") for k in both])
moved = {}
for k in keys:
    if ta[k]["end"] != tb[k]["end"]:
        key = "%s -> %s" % (ta[k]["end"], tb[k]["end"])
        moved.setdefault(key, []).append(k)
if moved:
    print("\n  endings that changed (A -> B), with trials to read alone (`--trace N`):")
    for key in sorted(moved, key=lambda q: -len(moved[q])):
        print("    %-18s %3d   %s" % (key, len(moved[key]), " ".join(str(v) for v in moved[key][:8])))
print("\n  A is %s, B is %s. * is two standard errors or more." % (label_a, label_b))
