"""Real open-play shots for the engine to be put in, from StatsBomb open
event data: the shooter, every man in the shot's freeze frame (the keeper
flagged), StatsBomb's expected goals for it, and what became of it.

`tools/_real_shots.gd` puts each one on the engine's pitch and prices the
shot there, and can play it. How a chance behaves is what the format takes
from football (`docs/THE_FORMAT.md`), so this is the one place a real price
is set straight beside the engine's: per shot, never per match.

Metres from the centre spot, the shooting side attacking +x, z across.

  python3 sb_shots.py DATA_DIR OUT.json
"""
import glob, json, os, sys


def m(loc):
    return loc[0] * 105.0 / 120.0 - 52.5, (loc[1] - 40.0) * 68.0 / 80.0


def main(src, out):
    shots = []
    for path in sorted(glob.glob(os.path.join(src, "events", "*.json"))):
        for e in json.load(open(path)):
            if e["type"]["name"] != "Shot":
                continue
            s = e["shot"]
            if s.get("type", {}).get("name") != "Open Play" or "freeze_frame" not in s:
                continue
            body = s["body_part"]["name"]
            x, z = m(e["location"])
            men = []
            for f in s["freeze_frame"]:
                fx, fz = m(f["location"])
                men.append({"x": fx, "z": fz, "ours": f["teammate"],
                            "keeper": f["position"]["name"] == "Goalkeeper"})
            shots.append({
                "match": os.path.basename(path)[:-5], "x": x, "z": z, "men": men,
                "xg": s.get("statsbomb_xg", 0.0), "goal": s["outcome"]["name"] == "Goal",
                "on": s["outcome"]["name"] in ("Goal", "Saved", "Saved To Post"),
                "blocked": s["outcome"]["name"] == "Blocked",
                "head": body == "Head", "first_time": bool(s.get("first_time", False)),
                "pressured": bool(e.get("under_pressure", False)),
            })
    json.dump(shots, open(out, "w"))
    print("%d open-play shots, %d goals, xG %.1f" % (len(shots), sum(s["goal"] for s in shots),
                                                     sum(s["xg"] for s in shots)))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
