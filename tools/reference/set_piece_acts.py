"""What a real restart's kick does and what follows it, per kick, from
StatsBomb open event data (and 360 frames for the press at a goal kick).

Per kick, not per match: how a corner is struck (inswinging, outswinging,
short), where it ends, how often it goes straight out, which side reaches it
first, and whether a shot or a goal follows within `AFTER` seconds; a free
kick by its distance from goal; a goal kick short or long by how many of the
other side stood in the kicker's third; a throw-in's length and direction.
These are properties of one act, which the format takes from football
(`docs/THE_FORMAT.md`); how many restarts a match holds is the format's own
and is not read here.

  python3 set_piece_acts.py DATA_DIR      (DATA_DIR holds events/ and three-sixty/)
"""
import json, os, sys, glob, statistics
from collections import Counter, defaultdict

AFTER = 10.0
TOUCHES = {"Pass", "Shot", "Clearance", "Ball Receipt*", "Goal Keeper", "Interception",
           "Block", "Miscontrol", "Ball Recovery", "Carry", "Dribble", "Foul Committed"}
# Events that mean someone played the ball (a receipt is the man it was for).
CONTACT = {"Pass", "Shot", "Clearance", "Goal Keeper", "Interception", "Block",
           "Miscontrol", "Ball Recovery", "Ball Receipt*"}


def secs(e):
    return e["period"] * 10000 + e["minute"] * 60 + e["second"] + float(e["timestamp"][-4:])


def m(loc):
    """StatsBomb 120 x 80 yards to metres from the attacking side's goal line."""
    return loc[0] * 105.0 / 120.0, (loc[1] - 40.0) * 68.0 / 80.0


def pct(n, d):
    return "%3.0f%%" % (100.0 * n / d) if d else "  - "


def main(src):
    corners = []
    fks = defaultdict(list)
    gks = []
    throws = []
    for path in sorted(glob.glob(os.path.join(src, "events", "*.json"))):
        ev = json.load(open(path))
        frames = {}
        ts = os.path.join(src, "three-sixty", os.path.basename(path))
        if os.path.exists(ts):
            for f in json.load(open(ts)):
                frames[f["event_uuid"]] = f
        for i, e in enumerate(ev):
            if e["type"]["name"] != "Pass":
                continue
            kind = e["pass"].get("type", {}).get("name")
            if kind not in ("Corner", "Free Kick", "Goal Kick", "Throw-in"):
                continue
            team = e["team"]["id"]
            t0 = secs(e)
            first = None
            shot = goal = header = False
            for f in ev[i + 1:i + 60]:
                if secs(f) - t0 > AFTER or f["period"] != e["period"]:
                    break
                n = f["type"]["name"]
                failed = n == "Ball Receipt*" and "outcome" in f.get("ball_receipt", {})
                if first is None and n in CONTACT and not failed and f.get("player", {}).get("id") != e["player"]["id"]:
                    first = "ours" if f["team"]["id"] == team else "theirs"
                if n == "Shot" and f["team"]["id"] == team:
                    shot = True
                    goal = goal or f["shot"]["outcome"]["name"] == "Goal"
                    header = header or f["shot"]["body_part"]["name"] == "Head"
            p = e["pass"]
            x, z = m(e["location"])
            ex, ez = m(p["end_location"])
            row = {
                "x": x, "z": z, "ex": ex, "ez": ez, "len": p["length"] * 105.0 / 120.0,
                "height": p.get("height", {}).get("name", ""),
                "tech": p.get("technique", {}).get("name", ""),
                "out": p.get("outcome", {}).get("name") == "Out",
                "done": "outcome" not in p,
                "first": first, "shot": shot, "goal": goal, "header": header,
                "frame": frames.get(e["id"]),
            }
            if kind == "Corner":
                corners.append(row)
            elif kind == "Goal Kick":
                gks.append(row)
            elif kind == "Throw-in":
                throws.append(row)
            else:
                d = ((105.0 - x) ** 2 + z ** 2) ** 0.5
                band = "under 25 m" if d < 25 else "25-40 m" if d < 40 else "40-60 m" if d < 60 else "over 60 m"
                fks[band].append(row)
        # A free kick shot direct is a Shot with type Free Kick.
        for e in ev:
            if e["type"]["name"] == "Shot" and e["shot"].get("type", {}).get("name") == "Free Kick":
                x, z = m(e["location"])
                d = ((105.0 - x) ** 2 + z ** 2) ** 0.5
                band = "under 25 m" if d < 25 else "25-40 m" if d < 40 else "40-60 m" if d < 60 else "over 60 m"
                fks[band].append({"shot_direct": True, "goal": e["shot"]["outcome"]["name"] == "Goal",
                                  "on": e["shot"]["outcome"]["name"] in ("Goal", "Saved", "Saved To Post")})

    n_matches = len(glob.glob(os.path.join(src, "events", "*.json")))
    print("Restarts per kick, StatsBomb open data, %d matches. Within %.0f s of the kick." % (n_matches, AFTER))
    print()
    c = corners
    n = len(c)
    short = [r for r in c if r["len"] < 15]
    long_ = [r for r in c if r["len"] >= 15]
    print("== corner: %d" % n)
    print("  struck: inswinging %s, outswinging %s, straight %s, other %s; short (under 15 m) %s" % (
        pct(sum(r["tech"] == "Inswinging" for r in c), n), pct(sum(r["tech"] == "Outswinging" for r in c), n),
        pct(sum(r["tech"] == "Straight" for r in c), n),
        pct(sum(r["tech"] not in ("Inswinging", "Outswinging", "Straight") for r in c), n), pct(len(short), n)))
    ln = len(long_)
    out_goal = [r for r in long_ if r["out"] and r["ex"] >= 104.0]
    out_side = [r for r in long_ if r["out"] and r["ex"] < 104.0]
    print("  delivered (%d): straight out over the goal line %s, over the touchline %s; completed %s" % (
        ln, pct(len(out_goal), ln), pct(len(out_side), ln), pct(sum(r["done"] for r in long_), ln)))
    box = [r for r in long_ if r["ex"] >= 88.5 and abs(r["ez"]) <= 20.16]
    print("    ends in the box %s; of those, six-yard box %s; near half %s / far half %s (of the goal's width either side)" % (
        pct(len(box), ln), pct(sum(r["ex"] >= 99.5 and abs(r["ez"]) <= 9.16 for r in box), len(box)),
        pct(sum((r["ez"] * (1 if r["z"] > 0 else -1)) > 0 for r in box), len(box)),
        pct(sum((r["ez"] * (1 if r["z"] > 0 else -1)) <= 0 for r in box), len(box))))
    print("    end, metres from goal line: median %.1f; across from the goal's middle, median %.1f" % (
        statistics.median([105 - r["ex"] for r in box]), statistics.median([abs(r["ez"]) for r in box])))
    firsts = [r for r in long_ if r["first"]]
    print("    first to it after the kick: ours %s, theirs %s (%d with a contact)" % (
        pct(sum(r["first"] == "ours" for r in firsts), len(firsts)),
        pct(sum(r["first"] == "theirs" for r in firsts), len(firsts)), len(firsts)))
    print("  a shot by the kicking side within %.0f s: %s (headed %s of them); a goal %s" % (
        AFTER, pct(sum(r["shot"] for r in c), n), pct(sum(r["header"] for r in c), max(1, sum(r["shot"] for r in c))),
        pct(sum(r["goal"] for r in c), n)))
    print("    short corners: %s; delivered: %s" % (pct(sum(r["shot"] for r in short), len(short)),
                                                    pct(sum(r["shot"] for r in long_), ln)))
    print()
    for band in ("under 25 m", "25-40 m", "40-60 m", "over 60 m"):
        rows = fks[band]
        direct = [r for r in rows if r.get("shot_direct")]
        passes = [r for r in rows if not r.get("shot_direct")]
        n = len(rows)
        print("== free kick, %s from goal: %d" % (band, n))
        print("  shot direct %s (on target %s, scored %s of those)" % (pct(len(direct), n),
              pct(sum(r["on"] for r in direct), len(direct)), pct(sum(r["goal"] for r in direct), len(direct))))
        if passes:
            pn = len(passes)
            into_box = [r for r in passes if r["ex"] >= 88.5 and abs(r["ez"]) <= 20.16]
            back = [r for r in passes if r["ex"] < r["x"] - 2.0]
            print("  passed (%d): into the box %s, short (under 15 m) %s, backwards %s, in the air %s, completed %s, out %s" % (
                pn, pct(len(into_box), pn), pct(sum(r["len"] < 15 for r in passes), pn), pct(len(back), pn),
                pct(sum(r["height"] == "High Pass" for r in passes), pn), pct(sum(r["done"] for r in passes), pn),
                pct(sum(r["out"] for r in passes), pn)))
            print("  a shot by the kicking side within %.0f s: %s" % (AFTER, pct(sum(r["shot"] for r in passes), pn)))
        print()
    # Goal kicks: how many of the other side stood in the kicker's third
    # (35 m from his goal line), in frames that saw that third.
    by_press = defaultdict(list)
    for r in gks:
        f = r["frame"]
        if not f:
            continue
        press = sum(1 for p in f["freeze_frame"] if not p["teammate"] and not p.get("keeper") and m(p["location"])[0] < 35.0)
        key = "0" if press == 0 else "1-2" if press <= 2 else "3+"
        by_press[key].append(r)
    print("== goal kick: %d (%d with a frame)" % (len(gks), sum(len(v) for v in by_press.values())))
    print("  played short (under 30 m) overall %s; completed short %s, long %s" % (
        pct(sum(r["len"] < 30 for r in gks), len(gks)),
        pct(sum(r["done"] for r in gks if r["len"] < 30), sum(r["len"] < 30 for r in gks)),
        pct(sum(r["done"] for r in gks if r["len"] >= 30), sum(r["len"] >= 30 for r in gks))))
    for key in ("0", "1-2", "3+"):
        rows = by_press[key]
        print("  with %s of theirs in the kicker's third (%d): short %s; first to it ours %s" % (
            key, len(rows), pct(sum(r["len"] < 30 for r in rows), len(rows)),
            pct(sum(r["first"] == "ours" for r in rows if r["first"]), sum(1 for r in rows if r["first"]))))
    print()
    n = len(throws)
    print("== throw-in: %d" % n)
    print("  length median %.0f m; forward %s, backward %s; completed %s; a shot within %.0f s %s" % (
        statistics.median([r["len"] for r in throws]), pct(sum(r["ex"] > r["x"] + 2 for r in throws), n),
        pct(sum(r["ex"] < r["x"] - 2 for r in throws), n), pct(sum(r["done"] for r in throws), n), AFTER,
        pct(sum(r["shot"] for r in throws), n)))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
