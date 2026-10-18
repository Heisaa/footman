#!/usr/bin/env python3
"""Reads `SIDE {json}` lines from tools/_plan_fingerprint_probe.gd and prints,
per measure, each plan's mean and the paired difference within the same match:
mean, standard error, and t over matches. Both plans play in every match, so the
paired difference is the plan and nothing the match did to both sides.

    python3 tools/_plan_fingerprint_report.py runs/fingerprint/*.log
"""
import json
import math
import sys
from collections import defaultdict

BANDS = ["own third", "middle", "far third"]


def ratio(s, num, den):
    return s[num] / s[den] if s.get(den, 0) > 0 else None


def measures(s):
    m = {}
    for key, label in (("oop", "out of possession"), ("ip", "in possession")):
        n = s[key + "_n"]
        if n <= 0:
            continue
        m[f"{label}: back line from own goal (m)"] = s[key + "_line"] / n
        m[f"{label}: centroid from own goal (m)"] = s[key + "_centroid"] / n
        m[f"{label}: length, back line to front (m)"] = s[key + "_length"] / n
        m[f"{label}: width (m)"] = s[key + "_width"] / n
    for b in range(3):
        if s[f"press_n_{b}"] > 0:
            m[f"their ball in our {BANDS[b]}: nearest of ours (m)"] = s[f"press_near_{b}"] / s[f"press_n_{b}"]
            m[f"their ball in our {BANDS[b]}: ours within 10 m"] = s[f"press_count_{b}"] / s[f"press_n_{b}"]
    for b in range(3):
        n = s.get(f"front3_n_{b}", 0)
        if n > 0:
            m[f"their ball in our {BANDS[b]}: front three at (m from own goal)"] = s[f"front3_at_{b}"] / n
            m[f"their ball in our {BANDS[b]}: front three's station (m)"] = s[f"front3_station_{b}"] / n
            m[f"their ball in our {BANDS[b]}: front three to the ball (m)"] = s[f"front3_to_ball_{b}"] / n
            m[f"their ball in our {BANDS[b]}: press step-up (m)"] = s[f"step_up_{b}"] / s[f"press_n_{b}"]
            m[f"their ball in our {BANDS[b]}: still in possession phase"] = s[f"phase_{b}"] / s[f"press_n_{b}"]
    total_press = sum(s[f"press_n_{b}"] for b in range(3))
    if total_press > 0:
        m["share of their ball in our own third"] = s["press_n_0"] / total_press
        m["share of their ball in their own third"] = s["press_n_2"] / total_press
    m["passes"] = s["passes"]
    m["pass completion"] = s.get("completion")
    m["pass length (m)"] = ratio(s, "pass_len", "passes")
    m["pass forward (m)"] = ratio(s, "pass_fwd", "passes")
    m["pass 30 m or more, share"] = ratio(s, "pass_long", "passes")
    m["pass under 10 m, share"] = ratio(s, "pass_short", "passes")
    m["lofted share"] = ratio(s, "lofted", "passes")
    m["through ball share"] = ratio(s, "through", "passes")
    m["cross share"] = ratio(s, "cross", "passes")
    for b in range(3):
        m[f"from our {BANDS[b]}: pass length (m)"] = ratio(s, f"pass_len_{b}", f"pass_n_{b}")
        m[f"from our {BANDS[b]}: pass forward (m)"] = ratio(s, f"pass_fwd_{b}", f"pass_n_{b}")
        m[f"from our {BANDS[b]}: 30 m+ share"] = ratio(s, f"pass_long_{b}", f"pass_n_{b}")
        m[f"from our {BANDS[b]}: share of passes"] = ratio(s, f"pass_n_{b}", "passes")
    for b in range(3):
        n = s.get(f"dec_n_{b}", 0)
        if n > 0:
            m[f"on the ball in our {BANDS[b]}: best pass completes"] = s[f"dec_best_{b}"] / n
            m[f"on the ball in our {BANDS[b]}: no pass at 0.8+, share"] = s[f"dec_none_{b}"] / n
            m[f"on the ball in our {BANDS[b]}: two or more at 0.8+, share"] = s[f"dec_safe2_{b}"] / n
            m[f"on the ball in our {BANDS[b]}: a forward one at 0.8+, share"] = s[f"dec_fwd_{b}"] / n
    m["spells"] = s["spells"]
    m["spell seconds"] = (s["spell_ticks"] / s["spells"] / 60.0) if s["spells"] else None
    m["passes a spell"] = ratio(s, "spell_passes", "spells")
    m["spells of 3+ passes, share"] = ratio(s, "spells_3plus", "spells")
    m["won it: depth from own goal (m)"] = ratio(s, "spell_start", "spells")
    m["won it in their third, share"] = ratio(s, "won_high", "spells")
    m["won it in our third, share"] = ratio(s, "won_own_third", "spells")
    m["spells with a shot, share"] = ratio(s, "shot_spells", "spells")
    m["PPDA (their passes / our challenges, their 60%)"] = ratio(s, "opp_passes_high", "def_actions_high")
    for cause in ("shot", "pass_lost", "pass_loose", "duel_lost", "out", "foul", "other"):
        if f"end_{cause}" in s and s["spells"]:
            m[f"spell ended: {cause}, share"] = s[f"end_{cause}"] / s["spells"]
    m["challenges"] = s["challenges"]
    m["possession %"] = s["possession"]
    m["distance (km)"] = s["distance_km"]
    m["shots"] = s["shots"]
    m["shot distance (m)"] = s.get("shot_distance") if s["shots"] else None
    m["goals"] = s["goals"]
    return m


def shadows(by_match):
    tot = defaultdict(float)
    for d in by_match.values():
        for raw in d.values():
            for k, v in raw.items():
                if k.startswith("sh_"):
                    tot[k] += v
    if not tot:
        return
    n = tot["sh_in_range"]
    b = tot["sh_blocked"]
    print(f"\nThe cover shadow (teammates 6-20 m from the man on the ball, every on-ball sample, both plans)")
    print(f"  {n:.0f} teammates in range, {tot['sh_open'] / n:.0%} lane open, {b / n:.0%} an opponent within 2 m of the line")
    print("  of the blocked, the blocker is:")
    for k in sorted(k for k in tot if k.startswith("sh_by_")):
        print(f"    errand {k[6:]:12s} {tot[k] / b:5.0%}")
    print(f"    within 4 m of the ball {tot['sh_blocker_on_ball'] / b:5.0%}  (set aside below)")
    o = tot["sh_off_ball"]
    if not o:
        return
    print(f"  the other {o:.0f}, blocked by a man away from the ball ({o / n:.0%} of all in range):")
    for k in ("sh_blocker_on_him", "sh_blocker_between"):
        print(f"    {k[11:]:19s} {tot[k] / o:5.0%}")
    print("  and the teammate is:")
    for k in sorted(k for k in tot if k.startswith("sh_mate_")):
        print(f"    {k[8:]:19s} {tot[k] / o:5.0%}")
    print("  the step sideways that opens the lane, everyone else where they are:")
    for k in ("sh_step_1", "sh_step_2", "sh_step_3", "sh_step_5", "sh_step_more"):
        print(f"    {k[8:]:6s} m  {tot.get(k, 0) / o:5.0%}")


def mean_se(xs):
    n = len(xs)
    if n == 0:
        return float("nan"), float("nan")
    mu = sum(xs) / n
    if n < 2:
        return mu, float("nan")
    var = sum((x - mu) ** 2 for x in xs) / (n - 1)
    return mu, math.sqrt(var / n)


def main(paths):
    by_match = defaultdict(dict)
    raw = defaultdict(dict)
    for path in paths:
        for line in open(path):
            if not line.startswith("SIDE "):
                continue
            s = json.loads(line[5:])
            by_match[(path, s["seed"])][s["plan"]] = measures(s)
            raw[(path, s["seed"])][s["plan"]] = s
    plans = sorted({p for d in by_match.values() for p in d})
    if len(plans) != 2:
        print("need exactly two plans, got", plans)
        return
    a, b = plans[1], plans[0]
    if "press" in plans:
        a, b = "press", [p for p in plans if p != "press"][0]
    keys = []
    for d in by_match.values():
        for k in d.get(a, {}):
            if k not in keys:
                keys.append(k)
    print(f"{len(by_match)} matches, {a} v {b}. diff = {a} - {b} in the same match\n")
    print(f"{'measure':58s} {a:>8s} {b:>8s} {'diff':>8s} {'se':>6s} {'t':>6s}")
    for k in keys:
        va, vb, diffs = [], [], []
        for d in by_match.values():
            x, y = d.get(a, {}).get(k), d.get(b, {}).get(k)
            if x is not None:
                va.append(x)
            if y is not None:
                vb.append(y)
            if x is not None and y is not None:
                diffs.append(x - y)
        ma, _ = mean_se(va)
        mb, _ = mean_se(vb)
        md, se = mean_se(diffs)
        t = md / se if se and se > 0 else float("nan")
        flag = " **" if abs(t) >= 3 else (" *" if abs(t) >= 2 else "")
        print(f"{k:58s} {ma:8.2f} {mb:8.2f} {md:8.2f} {se:6.2f} {t:6.1f}{flag}")
    shadows(raw)


if __name__ == "__main__":
    main(sys.argv[1:])
