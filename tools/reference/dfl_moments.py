"""Real passing moments for the engine to be put in, from DFL tracking and
events (the cache `dfl_parse.py` writes): at each open-play pass, all
twenty-two men where they stood and how they were moving, the ball at the
passer's feet, and what he played -- to whom, along the ground or in the air,
where the ball ended and whether it arrived.

`tools/_real_moments.gd` puts each one on the engine's pitch and asks what
the man on the ball would be offered and would choose. Coordinates are
metres from the centre spot, the passer's side attacking +x, z across.

  python3 dfl_moments.py CACHE_DIR OUT.json [--every N] [--lead FRAMES]

`--lead` takes the men that many frames (of 5 a second) before the strike,
where the passer decides: the engine winds the strike up from there, as he
did. The ball is at his feet as it was at the strike, and each man's place
at the strike is kept beside (`sx`, `sz`).
"""
import glob, json, math, os, pickle, sys

HZ = 5.0
LEAD = 0
ROLE = {"TW": "GK", "IVL": "CB", "IVR": "CB", "IVZ": "CB", "LV": "FB", "RV": "FB",
        "DML": "DM", "DMR": "DM", "DMZ": "DM", "ZD": "DM", "DLM": "CM", "DRM": "CM", "ZM": "CM",
        "ZO": "AM", "LM": "W", "RM": "W", "OLM": "W", "ORM": "W", "LA": "W", "RA": "W",
        "STZ": "ST", "STL": "ST", "STR": "ST", "HST": "ST"}


def at(arr, i):
    return arr[i] if 0 <= i < len(arr) else float("nan")


def main(src, out, every):
    moments = []
    for path in sorted(glob.glob(os.path.join(src, "*.pkl"))):
        d = pickle.load(open(path, "rb"))
        mid = os.path.basename(path)[:-4]
        role_of, team_of = {}, {}
        for tid, t in d["teams"].items():
            for pid, p in t["players"].items():
                role_of[pid] = ROLE.get(p["pos"], "")
                team_of[pid] = tid
        n_pass = 0
        for e in d["events"]:
            if e["kind"] != "Play" or e["a"].get("FromOpenPlay") != "true":
                continue
            n_pass += 1
            if n_pass % every:
                continue
            half = None
            for h in d["halves"].values():
                ball = next(v for v in h["obj"].values() if v[0] == "BALL")
                i = int(round((e["t"] - h["t0"]) * HZ))
                if 0 <= i < len(ball[1]):
                    half = h
                    break
            if half is None:
                continue
            objs = half["obj"]
            passer = e["a"].get("Player")
            if passer not in objs:
                continue
            # The strike: the frame within a second of the logged time with
            # the ball nearest the passer.
            pxs, pys = objs[passer][1], objs[passer][2]
            best, bi = 99.0, -1
            for j in range(i - 5, i + 6):
                dd = math.hypot(at(ball[1], j) - at(pxs, j), at(ball[2], j) - at(pys, j))
                if dd < best:
                    best, bi = dd, j
            if bi < 1 or best > 2.0 or ball[3][bi][1] != 1:
                continue
            strike = bi
            i = bi - LEAD
            team = objs[passer][0]
            # Which way the passer's side attacks this half: away from its keeper.
            gk = [pid for pid, v in objs.items() if v[0] == team and role_of.get(pid) == "GK" and not math.isnan(at(v[1], i))]
            if not gk:
                continue
            flip = -1.0 if at(objs[gk[0]][1], i) > 0 else 1.0
            men = []
            for pid, (tm, xs, ys, _) in objs.items():
                if tm == "BALL":
                    continue
                x, y = at(xs, i), at(ys, i)
                if math.isnan(x):
                    continue
                x0, y0 = at(xs, i - 1), at(ys, i - 1)
                vx = (x - x0) * HZ if not math.isnan(x0) else 0.0
                vy = (y - y0) * HZ if not math.isnan(y0) else 0.0
                sx, sz = at(xs, strike), at(ys, strike)
                men.append({"id": pid, "ours": tm == team, "role": role_of.get(pid, ""),
                            "x": x * flip, "z": y * flip, "vx": vx * flip, "vz": vy * flip,
                            "sx": (sx if not math.isnan(sx) else x) * flip,
                            "sz": (sz if not math.isnan(sz) else y) * flip})
            if len(men) != 22:
                continue
            # Where the ball went: to the man it was for, the frame it reaches
            # him (a ball in the air passes over others, and the tracking has
            # no height to tell); otherwise the first frame within four
            # seconds it is within 1.5 m of anyone but the passer, or leaves
            # play.
            end, by = None, None
            rec = e["a"].get("Recipient")
            if rec in objs and e["a"].get("Evaluation", "").startswith("successful"):
                rx, ry = objs[rec][1], objs[rec][2]
                for j in range(strike + 2, strike + int(5 * HZ)):
                    if j >= len(ball[1]):
                        break
                    if math.hypot(at(rx, j) - ball[1][j], at(ry, j) - ball[2][j]) < 1.5:
                        end, by = (ball[1][j], ball[2][j]), rec
                        break
            for j in range(strike + 2, strike + int(4 * HZ)):
                if end:
                    break
                if j >= len(ball[1]):
                    break
                bx, byy = ball[1][j], ball[2][j]
                if ball[3][j][1] != 1:
                    end = (bx, byy)
                    break
                for pid, (tm, xs, ys, _) in objs.items():
                    if tm == "BALL" or pid == passer:
                        continue
                    if math.hypot(at(xs, j) - bx, at(ys, j) - byy) < 1.5:
                        end, by = (bx, byy), pid
                        break
                if end:
                    break
            if end is None:
                continue
            # The nearest of theirs to the ball's line at the strike, in the
            # stretch a man can cut it out (a tenth to nine tenths of the way).
            bx0, bz0 = ball[1][strike], ball[2][strike]
            lx, lz = end[0] - bx0, end[1] - bz0
            ll = math.hypot(lx, lz)
            lane_gap = 99.0
            lane_along = -1.0
            if ll > 1.0:
                for pid, (tm, xs, ys, _) in objs.items():
                    if tm == "BALL" or tm == team:
                        continue
                    px, pz = at(xs, strike) - bx0, at(ys, strike) - bz0
                    if math.isnan(px):
                        continue
                    along = (px * lx + pz * lz) / ll
                    if 0.1 * ll < along < 0.95 * ll and abs(px * lz - pz * lx) / ll < lane_gap:
                        lane_gap = abs(px * lz - pz * lx) / ll
                        lane_along = along
            moments.append({
                "lane_gap": lane_gap, "lane_along": lane_along,
                "match": mid, "t": round(e["t"] - half["t0"], 2),
                "passer": passer, "men": men,
                "ball": {"x": ball[1][strike] * flip, "z": ball[2][strike] * flip},
                "kind": "cross" if "Cross" in e["tags"] else "pass",
                "height": e["a"].get("Height", ""),
                "recipient": e["a"].get("Recipient", ""),
                "end": {"x": end[0] * flip, "z": end[1] * flip},
                "first_to_it": by or "",
                "first_ours": bool(by) and team_of.get(by) == team_of.get(passer),
                "success": e["a"].get("Evaluation", "").startswith("successful"),
            })
        print(mid, len(moments), file=sys.stderr)
    json.dump(moments, open(out, "w"))
    print("%d moments" % len(moments))


if __name__ == "__main__":
    every = int(sys.argv[sys.argv.index("--every") + 1]) if "--every" in sys.argv else 1
    LEAD = int(sys.argv[sys.argv.index("--lead") + 1]) if "--lead" in sys.argv else 0
    main(sys.argv[1], sys.argv[2], every)
