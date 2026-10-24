"""DFL open data (Bassek et al. 2025, CC BY 4.0) to a compact cache: every
object's position at 5 Hz per half, the ball's status and possession, the
events that matter here, and the line-ups.

  python3 dfl_parse.py DFL_DIR CACHE_DIR
"""
import glob, os, pickle, re, sys
from datetime import datetime
from array import array

STEP = 5  # of 25 Hz frames
FS = re.compile(r'<FrameSet GameSection="(\w+)"[^>]*TeamId="([^"]+)" PersonId="([^"]+)"')
FR = re.compile(r'<Frame N="(\d+)" T="([^"]+)" X="([-\d.]+)" Y="([-\d.]+)"(.*?)/>')
ATTR = re.compile(r'(\w+)="([^"]*)"')


def ts(s):
    return datetime.fromisoformat(s).timestamp()


def positions(path):
    halves = {}  # section -> {"n0", "t0", "obj": {pid: (team, xs, ys)}, "ball": ...}
    cur = None
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("<FrameSet"):
                m = FS.match(line)
                sec, team, pid = m.groups()
                h = halves.setdefault(sec, {"n0": None, "t0": None, "obj": {}})
                if team == "referee":
                    cur = None
                    continue
                xs, ys, extra = array("f"), array("f"), []
                h["obj"][pid] = (team, xs, ys, extra)
                cur = (h, xs, ys, extra, team == "BALL")
            elif cur is not None and line.startswith("<Frame "):
                m = FR.match(line)
                n = int(m.group(1))
                h, xs, ys, extra, ball = cur
                if h["n0"] is None:
                    h["n0"], h["t0"] = n, ts(m.group(2))
                i = n - h["n0"]
                if i < 0 or i % STEP:
                    continue
                k = i // STEP
                while len(xs) < k:
                    xs.append(float("nan")); ys.append(float("nan"))
                    if ball:
                        extra.append((0, 0))
                xs.append(float(m.group(3))); ys.append(float(m.group(4)))
                if ball:
                    a = dict(ATTR.findall(m.group(5)))
                    extra.append((int(a.get("BallPossession", 0)), int(a.get("BallStatus", 0))))
    return halves


def events(path):
    s = open(path, encoding="utf-8").read()
    out = []
    for m in re.finditer(r'<Event [^>]*?EventTime="([^"]+)"[^>]*>(.*?)</Event>', s, re.S):
        head = m.group(0)[:m.group(0).index(">") + 1]
        body = m.group(2)
        a = dict(ATTR.findall(head))
        tag = re.search(r"<(\w+)", body)
        if not tag:
            continue
        kind = tag.group(1)
        inner = dict(ATTR.findall(body[:body.index(">") + 1]))
        rest = re.findall(r"<(\w+)", body)
        out.append({"t": ts(a["EventTime"]), "kind": kind, "x": float(a.get("X-Position", "nan")),
                    "y": float(a.get("Y-Position", "nan")), "a": inner, "tags": rest,
                    "body": body if kind in ("GoalKick", "FreeKick", "CornerKick", "ThrowIn") else ""})
    return out


def lineups(path):
    s = open(path, encoding="utf-8").read()
    teams = {}
    for t in re.finditer(r'<Team TeamId="([^"]+)" TeamName="([^"]+)" Role="(\w+)"[^>]*LineUp="([^"]*)"(.*?)</Team>', s, re.S):
        players = {}
        for p in re.finditer(r"<Player ([^>]*)/>", t.group(5)):
            a = dict(ATTR.findall(p.group(1)))
            players[a["PersonId"]] = {"pos": a.get("PlayingPosition", ""), "start": a.get("Starting") == "true",
                                      "name": a.get("Shortname", "")}
        teams[t.group(1)] = {"name": t.group(2), "role": t.group(3), "lineup": t.group(4), "players": players}
    return teams


def main():
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    for pos in sorted(glob.glob(os.path.join(src, "DFL_04_03_positions_raw_observed_*.xml"))):
        mid = pos.split("_")[-1][:-4]
        dst = os.path.join(out, mid + ".pkl")
        if os.path.exists(dst):
            continue
        ev = glob.glob(os.path.join(src, "DFL_03_02_events_raw_*%s.xml" % mid))[0]
        info = glob.glob(os.path.join(src, "DFL_02_01_matchinformation_*%s.xml" % mid))[0]
        d = {"halves": positions(pos), "events": events(ev), "teams": lineups(info), "step": STEP}
        pickle.dump(d, open(dst, "wb"))
        print(mid, {k: len(next(iter(v["obj"].values()))[1]) for k, v in d["halves"].items()}, len(d["events"]), flush=True)


main()
