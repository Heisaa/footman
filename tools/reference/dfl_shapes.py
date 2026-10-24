"""Team shapes from the DFL open tracking data (all 22 players, Bassek et
al. 2025, CC BY 4.0): at each restart's strike, and in open play by where
the ball is. Metres, centre origin, the side in question attacking +x.

  python3 dfl_shapes.py CACHE_DIR OUT_DIR
"""
import glob, math, os, pickle, sys, random
from collections import defaultdict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from restart_shapes import png, inside  # noqa: E402  (PNG writer)

L, W = 105.0, 68.0
BOX_X, BOX_Z = L / 2 - 16.5, 20.16
SIX_X, SIX_Z = L / 2 - 5.5, 9.16

# DFL position codes to a role, left/right kept.
ROLE = {"TW": "GK", "IVL": "LCB", "IVR": "RCB", "IVZ": "CB", "LV": "LB", "RV": "RB", "HL": "LWB", "HR": "RWB",
        "DML": "LDM", "DLM": "LDM", "DMR": "RDM", "DRM": "RDM", "DMZ": "DM", "ZO": "AM", "OLM": "LW", "LM": "LW",
        "LA": "LW", "ORM": "RW", "RM": "RW", "RA": "RW", "STL": "LST", "STR": "RST", "STZ": "ST"}
SWAP = {"L": "R", "R": "L"}


def mirror_role(r):
    return SWAP[r[0]] + r[1:] if r and r[0] in SWAP else r


class Half:
    def __init__(self, h, step, teams):
        self.n0, self.t0, self.step = h["n0"], h["t0"], step
        self.obj = h["obj"]
        self.ball = next(v for v in self.obj.values() if v[0] == "BALL")
        self.n = len(self.ball[1])
        self.role, self.team = {}, {}
        for pid, v in self.obj.items():
            if v[0] == "BALL":
                continue
            self.team[pid] = v[0]
            info = teams[v[0]]["players"].get(pid, {})
            self.role[pid] = ROLE.get(info.get("pos", ""), "?")
        # Attack direction: a side attacks away from where its keeper stands.
        self.dir = {}
        for tid in set(self.team.values()):
            gx = [x for pid, v in self.obj.items() if self.team.get(pid) == tid and self.role[pid] == "GK"
                  for x in v[1][::50] if x == x]
            self.dir[tid] = 1.0 if sum(gx) / max(1, len(gx)) < 0 else -1.0

    def k(self, t):
        return int(round((t - self.t0) * 25 / self.step))

    def at(self, k):
        """{pid: (x, z)} of everyone on the pitch at sample k."""
        out = {}
        for pid, v in self.obj.items():
            if pid in self.team and k < len(v[1]) and v[1][k] == v[1][k]:
                out[pid] = (v[1][k], v[2][k])
        return out

    def ball_at(self, k):
        if k >= self.n:
            return None
        x, z = self.ball[1][k], self.ball[2][k]
        return (x, z) if x == x else None


def load(cache):
    for path in sorted(glob.glob(os.path.join(cache, "*.pkl"))):
        d = pickle.load(open(path, "rb"))
        halves = [Half(d["halves"][s], d["step"], d["teams"]) for s in ("firstHalf", "secondHalf") if s in d["halves"]]
        yield d, halves


def half_of(halves, t):
    for h in halves:
        if 0 <= h.k(t) < h.n:
            return h
    return None


# ---- restarts ----

def classify(kind, bx, bz, ex):
    """Restart class from the ball spot (kicking side attacks +x)."""
    if kind == "CornerKick":
        return "corner"
    if kind == "GoalKick":
        return "goal kick, played short" if ex is not None and ex < -L / 6 else "goal kick, played long"
    if kind == "ThrowIn":
        return "throw-in, own third" if bx < -L / 6 else "throw-in, middle third" if bx < L / 6 else "throw-in, final third"
    d = math.hypot(L / 2 - bx, bz)
    if d < 25:
        return "free kick, under 25 m to goal"
    if d < 40:
        return "free kick, 25-40 m"
    if d < 60:
        return "free kick, 40-60 m"
    return "free kick, over 60 m (own half)"


KINDS = ["corner", "free kick, under 25 m to goal", "free kick, 25-40 m", "free kick, 40-60 m",
         "free kick, over 60 m (own half)", "goal kick, played short", "goal kick, played long",
         "throw-in, own third", "throw-in, middle third", "throw-in, final third"]


def restarts(cache):
    rows = []
    for d, halves in load(cache):
        for e in d["events"]:
            if e["kind"] not in ("GoalKick", "FreeKick", "CornerKick", "ThrowIn"):
                continue
            h = half_of(halves, e["t"])
            if h is None:
                continue
            tid = e["a"].get("Team")
            if tid not in h.dir:
                continue
            k = h.k(e["t"])
            b = h.ball_at(k)
            pos = h.at(k)
            if b is None or len(pos) < 20:
                continue
            s = h.dir[tid]
            bx, bz = b[0] * s, b[1] * s
            flip = -1.0 if bz > 0 else 1.0  # ball side to z <= 0
            later = h.ball_at(k + int(3.0 * 25 / h.step))
            ex = later[0] * s if later else None
            cls = classify(e["kind"], bx, bz, ex)
            us, them = [], []
            for pid, (x, z) in pos.items():
                role = h.role[pid]
                if flip < 0:
                    role = mirror_role(role)
                p = (x * s, z * s * flip, role)
                (us if h.team[pid] == tid else them).append(p)
            # Where the restart went: the ball 3 s on.
            rows.append({"cls": cls, "ball": (bx, bz * flip), "us": us, "them": them,
                         "later": (later[0] * s, later[1] * s * flip) if later else None})
    return rows


def count(players, f):
    return sum(1 for x, z, r in players if r != "GK" and f(x, z))


def report_restarts(rows, out, lines):
    lines.append("== Restarts, all 22 players at the strike (DFL open data, 7 Bundesliga matches 2022/23)")
    lines.append("   the kicking side attacks +x; the ball's side is mirrored to z <= 0 for every kind,")
    lines.append("   with L and R roles swapped where mirrored, so an R role is on the ball's side.")
    lines.append("   Both sides' spots are in the kicking side's frame, so for the other side")
    lines.append("   it is an L role (its own left) that is on the ball's side.")
    lines.append("")
    regions = [
        ("in the box they attack", lambda x, z: x > BOX_X and abs(z) < BOX_Z),
        ("  six-yard box", lambda x, z: x > SIX_X and abs(z) < SIX_Z),
        ("  box edge to 25 m out", lambda x, z: L / 2 - 25 < x <= BOX_X and abs(z) < BOX_Z),
        ("in the kicking side's own box", lambda x, z: x < -BOX_X and abs(z) < BOX_Z),
        ("own half", lambda x, z: x < 0),
        ("own third", lambda x, z: x < -L / 6),
        ("middle third", lambda x, z: abs(x) <= L / 6),
        ("attacking third", lambda x, z: x > L / 6),
    ]
    for cls in KINDS:
        rs = [r for r in rows if r["cls"] == cls]
        if not rs:
            continue
        n = len(rs)
        lines.append("== %s: %d" % (cls, n))
        for name, f in regions:
            u = sum(count(r["us"], f) for r in rs) / n
            t = sum(count(r["them"], f) for r in rs) / n
            lines.append("  %-32s kicking %4.1f   other %4.1f" % (name, u, t))
        # Lines: the kicking side's last outfield man and the other side's
        # highest, from the kicking side's goal line.
        def ext(ps, fn):
            xs = [x for x, z, r in ps if r != "GK"]
            return fn(xs) + L / 2 if xs else float("nan")
        lines.append("  kicking side's deepest outfield man, m from own goal line   %5.1f" % (sum(ext(r["us"], min) for r in rs) / n))
        lines.append("  other side's highest outfield man, m from that goal line    %5.1f" % (sum(ext(r["them"], min) for r in rs) / n))
        lines.append("  other side's deepest outfield man, m from that goal line    %5.1f" % (sum(ext(r["them"], max) for r in rs) / n))
        def near(r, lo, hi):
            bx, bz = r["ball"]
            opts = [(x, z) for x, z, ro in r["us"] if ro != "GK" and lo <= math.hypot(x - bx, z - bz) <= hi]
            free = [o for o in opts if min((math.hypot(o[0] - x, o[1] - z) for x, z, _ in r["them"]), default=99) > 4]
            return len(opts), len(free)
        a = [near(r, 8, 30) for r in rs]
        lines.append("  teammates 8-30 m from the ball %.1f, of them free (no opponent within 4 m) %.1f" % (
            sum(x[0] for x in a) / n, sum(x[1] for x in a) / n))
        lr = [r["later"] for r in rs if r["later"]]
        if lr:
            lines.append("  ball 3 s on: own third %.0f%%, middle %.0f%%, final third %.0f%%, in the box %.0f%%" % (
                100 * sum(1 for x, z in lr if x < -L / 6) / len(lr), 100 * sum(1 for x, z in lr if abs(x) <= L / 6) / len(lr),
                100 * sum(1 for x, z in lr if x > L / 6) / len(lr), 100 * sum(1 for x, z in lr if x > BOX_X and abs(z) < BOX_Z) / len(lr)))
        # Mean spot per role.
        means = {}
        for side in ("us", "them"):
            acc = defaultdict(lambda: [0.0, 0.0, 0])
            for r in rs:
                for x, z, ro in r[side]:
                    a_ = acc[ro]; a_[0] += x; a_[1] += z; a_[2] += 1
            means[side] = {ro: (v[0] / v[2], v[1] / v[2], v[2]) for ro, v in acc.items() if v[2] >= max(3, n // 4) and ro != "?"}
        for side, nm in (("us", "kicking"), ("them", "other")):
            lines.append("  %s side, mean spot by role (x from centre, z; n): %s" % (nm, ", ".join(
                "%s %+.0f,%+.0f" % (ro, v[0], v[1]) for ro, v in sorted(means[side].items(), key=lambda kv: kv[1][0]))))
        name = cls.replace(",", "").replace(" ", "_").replace("(", "").replace(")", "")
        draw_frames(rs, os.path.join(out, "dfl_" + name + "_examples.png"),
                    means, sum(r["ball"][0] for r in rs) / n, sum(r["ball"][1] for r in rs) / n)
        lines.append("")


# ---- open play ----

def open_play(cache, out, lines):
    """Every second of play with the ball in and a side on it, binned by the
    ball's third from the side on the ball's view and mirrored so the ball is
    on z <= 0."""
    bins = defaultdict(lambda: {"n": 0, "len": [0.0, 0.0], "wid": [0.0, 0.0], "last": [0.0, 0.0], "high": [0.0, 0.0],
                                "roles": [defaultdict(lambda: [0.0, 0.0, 0]), defaultdict(lambda: [0.0, 0.0, 0])],
                                "ball": [0.0, 0.0], "frames": []})
    for d, halves in load(cache):
        home = next(t for t, v in d["teams"].items() if v["role"] == "home")
        away = next(t for t, v in d["teams"].items() if v["role"] == "guest")
        for h in halves:
            for k in range(0, h.n, int(25 / h.step)):
                poss, status = h.ball[3][k]
                if status != 1 or poss not in (1, 2):
                    continue
                b = h.ball_at(k)
                if b is None:
                    continue
                att = home if poss == 1 else away
                if att not in h.dir:
                    continue
                s = h.dir[att]
                bx, bz = b[0] * s, b[1] * s
                flip = -1.0 if bz > 0 else 1.0
                third = "own third" if bx < -L / 6 else "middle third" if bx < L / 6 else "final third"
                side = "ball wide" if abs(bz) > 34 - 20 else "ball central"
                key = (third, side)
                pos = h.at(k)
                if len(pos) < 20:
                    continue
                B = bins[key]
                B["n"] += 1
                B["ball"][0] += bx; B["ball"][1] += bz * flip
                frame = ([], [])
                for pid, (x, z) in pos.items():
                    i = 0 if h.team[pid] == att else 1
                    ro = h.role[pid]
                    if flip < 0:
                        ro = mirror_role(ro)
                    X, Z = x * s, z * s * flip
                    frame[i].append((X, Z, ro))
                    a = B["roles"][i][ro]; a[0] += X; a[1] += Z; a[2] += 1
                for i in (0, 1):
                    xs = [x for x, z, r in frame[i] if r != "GK"]
                    zs = [z for x, z, r in frame[i] if r != "GK"]
                    B["len"][i] += max(xs) - min(xs)
                    B["wid"][i] += max(zs) - min(zs)
                    B["last"][i] += min(xs) + L / 2 if i == 0 else L / 2 - max(xs)
                    B["high"][i] += max(xs) + L / 2 if i == 0 else L / 2 - min(xs)
                if random.random() < 0.01:
                    B["frames"].append({"us": frame[0], "them": frame[1], "ball": (bx, bz * flip)})
    lines.append("== Open play, one sample a second, by the ball's third (from the side on the ball)")
    lines.append("   length = deepest to highest outfield man; width = widest pair; 'last line' = deepest")
    lines.append("   outfield man from own goal line; 'highest' = the most advanced, from own goal line.")
    lines.append("   ball wide = more than 14 m from the middle (outside the box's width)")
    lines.append("   Spots are in the frame of the side on the ball, mirrored so the ball is on")
    lines.append("   z <= 0: an R role of the side on the ball, an L role of the other, is on the")
    lines.append("   ball's side.")
    order = [(t, s) for t in ("own third", "middle third", "final third") for s in ("ball central", "ball wide")]
    panels = []
    for key in order:
        B = bins[key]
        n = B["n"]
        if not n:
            continue
        lines.append("  %s, %s (%d s): on the ball length %.0f width %.0f last line %.0f highest %.0f | "
                     "out of it length %.0f width %.0f last line %.0f highest %.0f" % (
                         key[0], key[1], n, B["len"][0] / n, B["wid"][0] / n, B["last"][0] / n, B["high"][0] / n,
                         B["len"][1] / n, B["wid"][1] / n, B["last"][1] / n, B["high"][1] / n))
        means = {}
        for i, side in ((0, "us"), (1, "them")):
            means[side] = {ro: (v[0] / v[2], v[1] / v[2], v[2]) for ro, v in B["roles"][i].items() if v[2] >= n / 6 and ro != "?"}
            lines.append("     %s, mean spot by role: %s" % ("on the ball" if i == 0 else "out of it", ", ".join(
                "%s %+.0f,%+.0f" % (ro, v[0], v[1]) for ro, v in sorted(means[side].items(), key=lambda kv: kv[1][0]))))
        panels.append((key, means, (B["ball"][0] / n, B["ball"][1] / n)))
    draw_means(panels, os.path.join(out, "dfl_open_play_shapes.png"))
    lines.append("")


# ---- drawing ----

SC = 5


def canvas(cols, rows):
    pw, ph = int(L * SC), int(W * SC)
    w, h = cols * (pw + 6), rows * (ph + 6)
    return w, h, pw, ph, bytearray([25] * (w * h * 3))


def pitch(px, w, h, ox, oy, pw, ph):
    def put(x, y, c):
        if 0 <= x < w and 0 <= y < h:
            o = (y * w + x) * 3
            px[o:o + 3] = bytes(c)
    for y in range(ph):
        for x in range(pw):
            put(ox + x, oy + y, (40, 105, 45))
    def P(x, z):
        return ox + int((x + L / 2) * SC), oy + int((z + W / 2) * SC)
    def line(a, b):
        m = int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) * SC) + 1
        for t in range(m + 1):
            put(*P(a[0] + (b[0] - a[0]) * t / m, a[1] + (b[1] - a[1]) * t / m), (200, 215, 200))
    hl, hw = L / 2 - 0.01, W / 2 - 0.01
    for a, b in [((-hl, -hw), (hl, -hw)), ((-hl, hw), (hl, hw)), ((-hl, -hw), (-hl, hw)),
                 ((hl, -hw), (hl, hw)), ((0, -hw), (0, hw))]:
        line(a, b)
    for s_ in (-1, 1):
        for bx, bz in ((BOX_X, BOX_Z), (SIX_X, SIX_Z)):
            line((s_ * hl, -bz), (s_ * bx, -bz)); line((s_ * hl, bz), (s_ * bx, bz)); line((s_ * bx, -bz), (s_ * bx, bz))
    def dot(x, z, c, r=4):
        cx, cy = P(x, z)
        for dx in range(-r, r + 1):
            for dy in range(-r, r + 1):
                if dx * dx + dy * dy <= r * r + 1:
                    put(cx + dx, cy + dy, c)
    return dot, put, P


BLUE, RED, YEL = (70, 120, 255), (240, 60, 50), (255, 230, 40)


def draw_frames(rs, path, means, mbx, mbz, count=7, seed=3):
    """The first panel: each role's mean spot (ringed); then single frames."""
    rnd = random.Random(seed)
    idx = sorted(rnd.sample(range(len(rs)), min(count, len(rs))))
    total = 1 + len(idx)
    w, h, pw, ph, px = canvas(2, (total + 1) // 2)
    for n in range(total):
        ox, oy = (n % 2) * (pw + 6), (n // 2) * (ph + 6)
        dot, put, P = pitch(px, w, h, ox, oy, pw, ph)
        if n == 0:
            for side, c in (("us", BLUE), ("them", RED)):
                for ro, (x, z, _) in means[side].items():
                    dot(x, z, (255, 255, 255), 6)
                    dot(x, z, (20, 20, 20) if ro == "GK" else c, 4)
            dot(mbx, mbz, YEL, 3)
            continue
        r = rs[idx[n - 1]]
        for side, c in (("us", BLUE), ("them", RED)):
            for x, z, ro in r[side]:
                dot(x, z, (20, 20, 20) if ro == "GK" else c)
        dot(*r["ball"], YEL, 3)
    png(path, w, h, px)


def draw_means(panels, path):
    w, h, pw, ph, px = canvas(2, (len(panels) + 1) // 2)
    for n, (key, means, ball) in enumerate(panels):
        ox, oy = (n % 2) * (pw + 6), (n // 2) * (ph + 6)
        dot, put, P = pitch(px, w, h, ox, oy, pw, ph)
        for side, c in (("us", BLUE), ("them", RED)):
            for ro, (x, z, _) in means[side].items():
                dot(x, z, (255, 255, 255), 6)
                dot(x, z, (20, 20, 20) if ro == "GK" else c, 4)
        dot(*ball, YEL, 3)
    png(path, w, h, px)


def main():
    cache, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    random.seed(1)
    lines = []
    report_restarts(restarts(cache), out, lines)
    open_play(cache, out, lines)
    txt = "\n".join(lines)
    open(os.path.join(out, "dfl_summary.txt"), "w").write(txt)
    print(txt)


if __name__ == "__main__":
    main()
