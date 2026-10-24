"""How real sides stand at restarts, from StatsBomb open 360 freeze frames.

Each frame is the moment the restart is struck: every player the broadcast
camera sees, with a teammate flag relative to the taker, in the taker's
attacking direction. Converted to metres on a 105x68 pitch, centre origin,
kicking side attacking +x, taker mirrored to z <= 0.

The camera sees part of the pitch. Densities are corrected for it: a cell's
value is players seen there / frames that saw the cell. Region counts are
sums of that corrected density.

  python3 restart_shapes.py DATA_DIR OUT_DIR
"""
import json, math, os, struct, sys, zlib, glob
from collections import defaultdict

L, W = 105.0, 68.0
CELL = 2.0
NX, NZ = int(L / CELL), int(W / CELL)
BOX_X, BOX_Z = L / 2 - 16.5, 20.16
SIX_X, SIX_Z = L / 2 - 5.5, 9.16


def to_m(loc):
    return (loc[0] * L / 120 - L / 2, loc[1] * W / 80 - W / 2)


def kind_of(e):
    t = e["type"]["name"]
    sub = None
    if t == "Pass":
        sub = e["pass"].get("type", {}).get("name")
    elif t == "Shot":
        sub = e["shot"].get("type", {}).get("name")
        if sub != "Free Kick":
            return None
        sub = "Free Kick"
    if sub not in ("Corner", "Goal Kick", "Throw-in", "Free Kick"):
        return None
    x, z = to_m(e["location"])
    if sub == "Corner":
        return "corner"
    if sub == "Goal Kick":
        ex = to_m(e["pass"]["end_location"])[0]
        return "goal kick, played short" if ex < -L / 6 else "goal kick, played long"
    if sub == "Throw-in":
        if x < -L / 6:
            return "throw-in, own third"
        if x < L / 6:
            return "throw-in, middle third"
        return "throw-in, final third"
    d = math.hypot(L / 2 - x, z)
    if d < 25:
        return "free kick, under 25 m to goal"
    if d < 40:
        return "free kick, 25-40 m"
    if d < 60:
        return "free kick, 40-60 m"
    return "free kick, over 60 m (own half)"


KINDS = ["corner", "free kick, under 25 m to goal", "free kick, 25-40 m", "free kick, 40-60 m",
         "free kick, over 60 m (own half)", "goal kick, played short", "goal kick, played long", "throw-in, own third", "throw-in, middle third",
         "throw-in, final third"]


def inside(poly, x, z):
    n, c = len(poly), False
    j = n - 1
    for i in range(n):
        xi, zi = poly[i]
        xj, zj = poly[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi + 1e-12) + xi:
            c = not c
        j = i
    return c


class Acc:
    def __init__(self):
        self.n = 0
        self.seen = [[0] * NZ for _ in range(NX)]
        self.dens = {s: [[0] * NZ for _ in range(NX)] for s in ("us", "them")}
        self.taker = []
        self.near = defaultdict(float)  # sums of per-frame numbers
        self.near_n = defaultdict(int)
        self.ends = []  # (end x, end z, height, outcome) from events, frame or not
        self.events = 0
        self.frames = []  # (visible polygon, us, them)
        self.keepers = []


def add_frame(acc, e, frame):
    tx, tz = to_m(e["location"])
    flip = -1.0 if tz > 0 else 1.0
    tz *= flip
    poly = [to_m(frame["visible_area"][i:i + 2]) for i in range(0, len(frame["visible_area"]), 2)]
    poly = [(x, z * flip) for x, z in poly]
    acc.n += 1
    for i in range(NX):
        for k in range(NZ):
            if inside(poly, -L / 2 + (i + 0.5) * CELL, -W / 2 + (k + 0.5) * CELL):
                acc.seen[i][k] += 1
    us, them = [], []
    keepers = [(to_m(p["location"])[0], to_m(p["location"])[1] * flip) for p in frame["freeze_frame"] if p["keeper"] and not p["actor"]]
    acc.keepers.append(keepers)
    for p in frame["freeze_frame"]:
        if p["actor"] or p["keeper"]:
            continue
        x, z = to_m(p["location"])
        z *= flip
        (us if p["teammate"] else them).append((x, z))
        i, k = int((x + L / 2) / CELL), int((z + W / 2) / CELL)
        if 0 <= i < NX and 0 <= k < NZ:
            acc.dens["us" if p["teammate"] else "them"][i][k] += 1
    acc.taker.append((tx, tz))
    acc.frames.append((poly, us, them))
    # Around the taker: teammates as passing options and how free they are.
    opts = [(x, z) for x, z in us if 8 <= math.hypot(x - tx, z - tz) <= 30]
    free = [o for o in opts if not them or min(math.hypot(o[0] - a, o[1] - b) for a, b in them) > 4]
    def put(k, v):
        acc.near[k] += v
        acc.near_n[k] += 1
    put("teammates 8-30 m from taker", len(opts))
    put("  of them free (no opponent within 4 m)", len(free))
    if us:
        put("nearest teammate to taker, m", min(math.hypot(x - tx, z - tz) for x, z in us))
    if them:
        put("nearest opponent to taker, m", min(math.hypot(x - tx, z - tz) for x, z in them))


def region(acc, side, f):
    tot = 0.0
    for i in range(NX):
        for k in range(NZ):
            if acc.seen[i][k] >= 5:
                x, z = -L / 2 + (i + 0.5) * CELL, -W / 2 + (k + 0.5) * CELL
                if f(x, z):
                    tot += acc.dens[side][i][k] / acc.seen[i][k]
    return tot


def counted(acc, f, box):
    """Players in a region, over the frames whose camera saw nearly all of
    it: (kicking, other, frames used)."""
    x0, x1, z0, z1 = box
    pts = [(x0 + (x1 - x0) * (i + 0.5) / 8, z0 + (z1 - z0) * (k + 0.5) / 6) for i in range(8) for k in range(6)]
    pts = [p for p in pts if f(*p)]
    u = t = n = 0
    for poly, us, them in acc.frames:
        if sum(1 for p in pts if inside(poly, *p)) < 0.95 * len(pts):
            continue
        n += 1
        u += sum(1 for p in us if f(*p))
        t += sum(1 for p in them if f(*p))
    return (u / n, t / n, n) if n else None


def unseen(acc, f):
    cells = [(i, k) for i in range(NX) for k in range(NZ)
             if f(-L / 2 + (i + 0.5) * CELL, -W / 2 + (k + 0.5) * CELL)]
    return sum(1 for i, k in cells if acc.seen[i][k] < 5) / max(1, len(cells))


# ---- PNG ----

def png(path, w, h, px):
    raw = b"".join(b"\x00" + bytes(px[y * w * 3:(y + 1) * w * 3]) for y in range(h))
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


S = 6  # px a metre
PW, PH = int(L * S), int(W * S)


def draw(acc, path):
    """Two panels: the kicking side (blue), the other (red). Grey where the
    camera rarely looked. The taker's spots as yellow dots."""
    w, h = PW * 2 + 12, PH
    px = bytearray([25] * (w * h * 3))
    def put(x, y, c):
        if 0 <= x < w and 0 <= y < h:
            o = (y * w + x) * 3
            px[o:o + 3] = bytes(c)
    for panel, side, col in ((0, "us", (70, 130, 255)), (1, "them", (255, 80, 70))):
        ox = panel * (PW + 12)
        vals = sorted(acc.dens[side][i][k] / acc.seen[i][k] for i in range(NX) for k in range(NZ) if acc.seen[i][k] >= 20)
        top = max(1e-6, vals[int(0.97 * (len(vals) - 1))]) if vals else 1.0
        for i in range(NX):
            for k in range(NZ):
                if acc.seen[i][k] < 20:
                    c = (60, 60, 60)
                else:
                    v = min(1.0, acc.dens[side][i][k] / acc.seen[i][k] / top) ** 0.7
                    base = (30, 80, 35)
                    c = tuple(int(base[j] + (col[j] - base[j]) * v) for j in range(3))
                for y in range(int(k * CELL * S), int((k + 1) * CELL * S)):
                    for x in range(int(i * CELL * S), int((i + 1) * CELL * S)):
                        put(ox + x, y, c)
        def line(a, b):
            n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) * S) + 1
            for t in range(n + 1):
                x = a[0] + (b[0] - a[0]) * t / n
                z = a[1] + (b[1] - a[1]) * t / n
                put(ox + int((x + L / 2) * S), int((z + W / 2) * S), (220, 230, 220))
        hl, hw = L / 2 - 0.01, W / 2 - 0.01
        for a, b in [((-hl, -hw), (hl, -hw)), ((-hl, hw), (hl, hw)), ((-hl, -hw), (-hl, hw)),
                     ((hl, -hw), (hl, hw)), ((0, -hw), (0, hw))]:
            line(a, b)
        for s in (-1, 1):
            for bx, bz in ((BOX_X, BOX_Z), (SIX_X, SIX_Z)):
                line((s * hl, -bz), (s * bx, -bz))
                line((s * hl, bz), (s * bx, bz))
                line((s * bx, -bz), (s * bx, bz))
        for t in range(73):
            a = t / 72 * 2 * math.pi
            put(ox + int((9.15 * math.cos(a) + L / 2) * S), int((9.15 * math.sin(a) + W / 2) * S), (220, 230, 220))
        for tx, tz in acc.taker:
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    put(ox + int((tx + L / 2) * S) + dx, int((tz + W / 2) * S) + dy, (255, 230, 40))
    png(path, w, h, px)


def examples(acc, path, count=8, seed=7):
    """Single frames as they were: blue the kicking side, red the other,
    keepers dark, the taker yellow, the camera's view outlined."""
    import random
    rnd = random.Random(seed)
    idx = sorted(rnd.sample(range(len(acc.frames)), min(count, len(acc.frames))))
    cols = 2
    rows = (len(idx) + cols - 1) // cols
    sc = 4
    pw, ph = int(L * sc), int(W * sc)
    w, h = cols * (pw + 6), rows * (ph + 6)
    px = bytearray([25] * (w * h * 3))
    def put(x, y, c):
        if 0 <= x < w and 0 <= y < h:
            o = (y * w + x) * 3
            px[o:o + 3] = bytes(c)
    for n, fi in enumerate(idx):
        ox, oy = (n % cols) * (pw + 6), (n // cols) * (ph + 6)
        poly, us, them = acc.frames[fi]
        for y in range(ph):
            for x in range(pw):
                X, Z = x / sc - L / 2, y / sc - W / 2
                put(ox + x, oy + y, (40, 105, 45) if inside(poly, X, Z) else (28, 60, 32))
        def P(x, z):
            return ox + int((x + L / 2) * sc), oy + int((z + W / 2) * sc)
        def line(a, b):
            m = int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) * sc) + 1
            for t in range(m + 1):
                put(*P(a[0] + (b[0] - a[0]) * t / m, a[1] + (b[1] - a[1]) * t / m), (200, 215, 200))
        hl, hw = L / 2 - 0.01, W / 2 - 0.01
        for a, b in [((-hl, -hw), (hl, -hw)), ((-hl, hw), (hl, hw)), ((-hl, -hw), (-hl, hw)),
                     ((hl, -hw), (hl, hw)), ((0, -hw), (0, hw))]:
            line(a, b)
        for s_ in (-1, 1):
            for bx, bz in ((BOX_X, BOX_Z), (SIX_X, SIX_Z)):
                line((s_ * hl, -bz), (s_ * bx, -bz)); line((s_ * hl, bz), (s_ * bx, bz)); line((s_ * bx, -bz), (s_ * bx, bz))
        def dot(x, z, c):
            cx, cy = P(x, z)
            for dx in range(-4, 5):
                for dy in range(-4, 5):
                    if dx * dx + dy * dy <= 13:
                        put(cx + dx, cy + dy, c)
        for x, z in us:
            dot(x, z, (70, 120, 255))
        for x, z in them:
            dot(x, z, (240, 60, 50))
        for x, z in acc.keepers[fi]:
            dot(x, z, (20, 20, 20))
        dot(*acc.taker[fi], (255, 230, 40))
    png(path, w, h, px)


def main():
    data, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    accs = {k: Acc() for k in KINDS}
    matches = 0
    for evp in sorted(glob.glob(os.path.join(data, "ev_*.json"))):
        mid = os.path.basename(evp)[3:-5]
        ffp = os.path.join(data, "360_%s.json" % mid)
        if not os.path.exists(ffp) or os.path.getsize(ffp) < 100:
            continue
        matches += 1
        ev = json.load(open(evp))
        ff = {f["event_uuid"]: f for f in json.load(open(ffp))}
        for e in ev:
            k = kind_of(e)
            if k is None:
                continue
            a = accs[k]
            a.events += 1
            if e["type"]["name"] == "Pass":
                ex, ez = to_m(e["pass"]["end_location"])
                tz = to_m(e["location"])[1]
                ez *= -1.0 if tz > 0 else 1.0
                a.ends.append((ex, ez, e["pass"].get("height", {}).get("name", "?"),
                               e["pass"].get("outcome", {}).get("name", "Complete"),
                               e["pass"].get("length", 0) * L / 120))
            else:
                a.ends.append((None, None, "shot", "shot", 0))
            if e["id"] in ff:
                add_frame(a, e, ff[e["id"]])
    lines = ["%d matches with 360 frames (StatsBomb open data)." % matches, ""]
    in_box = lambda x, z: x > BOX_X and abs(z) < BOX_Z
    own_box = lambda x, z: x < -BOX_X and abs(z) < BOX_Z
    for k in KINDS:
        a = accs[k]
        if a.n == 0:
            continue
        lines.append("== %s: %d restarts, %d with a frame" % (k, a.events, a.n))
        sides = {"us": "kicking side", "them": "other side"}
        def row(name, f, box):
            r = counted(a, f, box)
            if r and r[2] >= 15:
                lines.append("  %-34s kicking %4.1f   other %4.1f   (%d frames saw all of it)" % (name, r[0], r[1], r[2]))
        hl, hw = L / 2, W / 2
        row("in the box they attack", in_box, (BOX_X, hl, -BOX_Z, BOX_Z))
        row("  in the six-yard box", lambda x, z: x > SIX_X and abs(z) < SIX_Z, (SIX_X, hl, -SIX_Z, SIX_Z))
        row("  box edge to 25 m out", lambda x, z: L / 2 - 25 < x <= BOX_X and abs(z) < BOX_Z, (hl - 25, BOX_X, -BOX_Z, BOX_Z))
        row("in the kicking side's own box", own_box, (-hl, -BOX_X, -BOX_Z, BOX_Z))
        row("own third", lambda x, z: x < -L / 6, (-hl, -L / 6, -hw, hw))
        row("own half", lambda x, z: x < 0, (-hl, 0, -hw, hw))
        row("middle third", lambda x, z: abs(x) <= L / 6, (-L / 6, L / 6, -hw, hw))
        row("their half", lambda x, z: x > 0, (0, hl, -hw, hw))
        row("attacking third", lambda x, z: x > L / 6, (L / 6, hl, -hw, hw))
        row("within 20 m of the taker", lambda x, z: math.hypot(x - a.taker[-1][0], z - a.taker[-1][1]) < 20, (-hl, hl, -hw, hw)) if False else None
        for key in a.near:
            lines.append("  %-50s %5.1f" % (key, a.near[key] / a.near_n[key]))
        # Where the kick went (every restart, not only those with a frame).
        passes = [t for t in a.ends if t[0] is not None]
        if passes:
            def share(f):
                return 100.0 * sum(1 for t in passes if f(t)) / len(passes)
            lines.append("  kick: %d passes; length median %.0f m; ground %.0f%% low %.0f%% high %.0f%%; completed %.0f%%" % (
                len(passes), sorted(t[4] for t in passes)[len(passes) // 2],
                share(lambda t: t[2] == "Ground Pass"), share(lambda t: t[2] == "Low Pass"),
                share(lambda t: t[2] == "High Pass"), share(lambda t: t[3] == "Complete")))
            lines.append("        ends: own third %.0f%%, middle %.0f%%, final third %.0f%%, in the box %.0f%%" % (
                share(lambda t: t[0] < -L / 6), share(lambda t: abs(t[0]) <= L / 6),
                share(lambda t: t[0] > L / 6), share(lambda t: in_box(t[0], t[1]))))
            if k.startswith("free kick") or k == "corner":
                lines.append("        short (under 15 m) %.0f%%" % share(lambda t: t[4] < 15))
        shots = len(a.ends) - len(passes)
        if shots:
            lines.append("  shot direct: %d (%.0f%%)" % (shots, 100.0 * shots / len(a.ends)))
        name = k.replace(",", "").replace(" ", "_").replace("(", "").replace(")", "")
        draw(a, os.path.join(out, name + ".png"))
        examples(a, os.path.join(out, name + "_examples.png"))
        lines.append("")
    txt = "\n".join(lines)
    open(os.path.join(out, "summary.txt"), "w").write(txt)
    print(txt)


if __name__ == "__main__":
    main()
