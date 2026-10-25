"""How real sides differ in style, and the rhythm of real play, from
StatsBomb open event data.

Styles, per team over its matches (teams with three or more): where it wins
the ball, how hard it presses (PPDA: the other side's passes in their own 60%
over our challenges there), how long and how forward its passes go, the share
in the air, how much of the ball it has, and how many passes its spells
string together. Read as a spread across teams -- how far apart real styles
sit -- beside how far apart the plans sit in the engine
(`tools/_plan_fingerprint_probe.gd`), never as values to reach.

Rhythm, per spell and per restart: how long a spell lasts and how many passes
it holds, what ends it, and how long the ball is dead before each kind of
restart. These are what a stretch of play looks like; how many spells a match
holds is the format's own.

  python3 sb_styles.py DATA_DIR
"""
import glob, json, os, statistics, sys
from collections import defaultdict

DEF_ACTIONS = {"Interception", "Foul Committed", "Block", "Ball Recovery"}


def t_of(e):
    return e["minute"] * 60 + e["second"] + float(e["timestamp"][-4:])


def pct(a, p):
    a = sorted(a)
    return a[int(p * (len(a) - 1))]


def main(src):
    team_rows = defaultdict(list)
    spells = []
    dead = defaultdict(list)
    for path in sorted(glob.glob(os.path.join(src, "events", "*.json"))):
        ev = json.load(open(path))
        teams = sorted({e["team"]["name"] for e in ev if "team" in e})
        if len(teams) != 2:
            continue
        per = {t: defaultdict(float) for t in teams}
        # Possessions, as StatsBomb cuts them.
        poss = defaultdict(list)
        for e in ev:
            poss[(e["period"], e["possession"])].append(e)
        for key, es in poss.items():
            team = es[0]["possession_team"]["name"]
            if team not in per:
                continue
            passes = sum(1 for e in es if e["type"]["name"] == "Pass" and e["team"]["name"] == team
                         and "outcome" not in e["pass"])
            secs = t_of(es[-1]) - t_of(es[0])
            per[team]["spell_secs"] += secs
            per[team]["spells"] += 1
            per[team]["spell_passes"] += passes
            shot = any(e["type"]["name"] == "Shot" and e["team"]["name"] == team for e in es)
            spells.append((secs, passes, shot, es[0]["play_pattern"]["name"]))
            # Where it was won: the first of ours on the ball in a spell from
            # open play.
            if es[0]["play_pattern"]["name"] in ("Regular Play", "From Counter"):
                first = next((e for e in es if e["team"]["name"] == team and "location" in e), None)
                if first:
                    x = first["location"][0] * 105.0 / 120.0
                    per[team]["won_x"] += x
                    per[team]["won_n"] += 1
                    per[team]["won_far"] += 1 if x > 70.0 else 0
        for e in ev:
            if "team" not in e or e["team"]["name"] not in per:
                continue
            team = e["team"]["name"]
            other = teams[1] if team == teams[0] else teams[0]
            n = e["type"]["name"]
            if n == "Pass" and "type" not in e["pass"]:
                p = e["pass"]
                per[team]["passes"] += 1
                per[team]["pass_len"] += p["length"] * 105.0 / 120.0
                per[team]["pass_fwd"] += (p["end_location"][0] - e["location"][0]) * 105.0 / 120.0
                per[team]["lofted"] += 1 if p.get("height", {}).get("name") == "High Pass" else 0
                if e["location"][0] < 72.0:
                    per[other]["ppda_num"] += 1
            if n in DEF_ACTIONS or (n == "Duel" and e["duel"].get("type", {}).get("name") == "Tackle"):
                if "location" in e and e["location"][0] > 48.0:
                    per[team]["ppda_den"] += 1
            if n == "Pass" and e["pass"].get("type", {}).get("name") in ("Throw-in", "Corner", "Goal Kick", "Free Kick"):
                # The ball dead: from the last event before it to the kick.
                i = ev.index(e)
                prev = next((f for f in reversed(ev[max(0, i - 8):i]) if f["type"]["name"] not in
                             ("Substitution", "Tactical Shift", "Referee Ball-Drop", "Injury Stoppage")), None)
                if prev and prev["period"] == e["period"]:
                    gap = t_of(e) - t_of(prev) - float(prev.get("duration", 0.0) or 0.0)
                    if 0.0 <= gap < 120.0:
                        dead[e["pass"]["type"]["name"]].append(gap)
        total = sum(per[t]["spell_secs"] for t in teams)
        for t in teams:
            r = per[t]
            r["possession"] = 100.0 * r["spell_secs"] / total if total else 0.0
            team_rows[t].append(r)

    measures = [
        ("won it: depth from own goal (m)", lambda r: r["won_x"] / r["won_n"]),
        ("won it in their third, share", lambda r: r["won_far"] / r["won_n"]),
        ("PPDA (their passes / our challenges, their 60%)", lambda r: r["ppda_num"] / max(r["ppda_den"], 1)),
        ("pass length (m)", lambda r: r["pass_len"] / r["passes"]),
        ("pass forward (m)", lambda r: r["pass_fwd"] / r["passes"]),
        ("lofted share", lambda r: r["lofted"] / r["passes"]),
        ("possession %", lambda r: r["possession"]),
        ("passes a spell (completed)", lambda r: r["spell_passes"] / r["spells"]),
        ("spell seconds", lambda r: r["spell_secs"] / r["spells"]),
    ]
    sides = {t: rs for t, rs in team_rows.items() if len(rs) >= 3}
    print("Real styles: %d teams with three or more matches (StatsBomb open data)." % len(sides))
    print("Per team, the mean of its matches; across teams the 10th, 50th and 90th percentile, and the")
    print("gap between the top and bottom quarter -- how far apart real styles sit.")
    print("  %-50s  p10     p50     p90    top-bottom quarter" % "")
    for name, f in measures:
        vals = [statistics.mean(f(r) for r in rs) for rs in sides.values()]
        q = sorted(vals)
        k = max(1, len(q) // 4)
        gap = statistics.mean(q[-k:]) - statistics.mean(q[:k])
        print("  %-50s %6.2f  %6.2f  %6.2f   %6.2f" % (name, pct(vals, 0.1), pct(vals, 0.5), pct(vals, 0.9), gap))
    print()
    print("Rhythm: %d spells (StatsBomb possessions)." % len(spells))
    secs = [s[0] for s in spells]
    ps = [s[1] for s in spells]
    print("  spell seconds: median %.1f, quartiles %.1f-%.1f" % (pct(secs, 0.5), pct(secs, 0.25), pct(secs, 0.75)))
    print("  completed passes a spell: mean %.2f; none %.0f%%, one %.0f%%, 2-3 %.0f%%, 4-6 %.0f%%, 7+ %.0f%%" % (
        statistics.mean(ps), 100.0 * sum(p == 0 for p in ps) / len(ps), 100.0 * sum(p == 1 for p in ps) / len(ps),
        100.0 * sum(2 <= p <= 3 for p in ps) / len(ps), 100.0 * sum(4 <= p <= 6 for p in ps) / len(ps),
        100.0 * sum(p >= 7 for p in ps) / len(ps)))
    print("  spells with a shot: %.1f%%" % (100.0 * sum(s[2] for s in spells) / len(spells)))
    print("  the ball dead before the restart, seconds (median, quartiles):")
    for k in ("Throw-in", "Goal Kick", "Corner", "Free Kick"):
        g = dead[k]
        print("    %-10s %5d   %.0f (%.0f-%.0f)" % (k, len(g), pct(g, 0.5), pct(g, 0.25), pct(g, 0.75)))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
