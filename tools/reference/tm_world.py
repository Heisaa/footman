"""How real squads are made, from the open Transfermarkt dataset
(dcaribou/transfermarkt-datasets, players.csv.gz): age, height and foot by
position, and where in a career a man is worth most. A reference for whether
the generated world reads like football, not a target.

Players whose last season is the latest in the file (current squads of the
first divisions it covers). Age on 1 September of that season. "Big five" is
the English, Spanish, Italian, German and French first divisions; "other" the
rest the file covers (Dutch, Portuguese, Belgian, Scottish, Turkish, ...).

  python3 tm_world.py PLAYERS_CSV_GZ
"""
import csv, gzip, sys, statistics as st
from collections import defaultdict, Counter

ROLE = {
    "Goalkeeper": "GK", "Centre-Back": "CB", "Left-Back": "FB", "Right-Back": "FB",
    "Defensive Midfield": "DM", "Central Midfield": "CM", "Attacking Midfield": "AM",
    "Left Midfield": "W", "Right Midfield": "W", "Left Winger": "W", "Right Winger": "W",
    "Centre-Forward": "ST", "Second Striker": "ST",
}
ORDER = ["GK", "CB", "FB", "DM", "CM", "AM", "W", "ST"]
BIG5 = {"GB1", "ES1", "IT1", "L1", "FR1"}


def pct(xs, q):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(q * len(xs)))]


def main(path):
    rows = list(csv.DictReader(gzip.open(path, "rt", encoding="utf-8")))
    latest = max(int(r["last_season"]) for r in rows if r["last_season"])
    by = defaultdict(list)
    for r in rows:
        if r["last_season"] != str(latest) or r["sub_position"] not in ROLE or not r["date_of_birth"]:
            continue
        y, m, d = (int(x) for x in r["date_of_birth"][:10].split("-"))
        age = latest - y - (1 if (m, d) > (9, 1) else 0)
        if age < 15 or age > 45:
            continue
        h = int(r["height_in_cm"]) if r["height_in_cm"] else None
        v = float(r["market_value_in_eur"]) if r["market_value_in_eur"] else None
        tier = "big5" if r["current_club_domestic_competition_id"] in BIG5 else "other"
        by[ROLE[r["sub_position"]]].append((age, h, r["foot"], v, tier, r["sub_position"]))
    print("Transfermarkt, last season %d: %d players" % (latest, sum(len(v) for v in by.values())))
    print("\nAge by role (all / big five / other): median, 10th-90th, share 30+, share 33+")
    for k in ORDER:
        out = []
        for tier in (None, "big5", "other"):
            a = [x[0] for x in by[k] if tier is None or x[4] == tier]
            out.append("%4.1f %2d-%2d %3.0f%% %3.0f%%" % (st.median(a), pct(a, .1), pct(a, .9),
                100 * sum(1 for x in a if x >= 30) / len(a), 100 * sum(1 for x in a if x >= 33) / len(a)))
        print("  %-3s n %4d   %s" % (k, len(by[k]), "   |   ".join(out)))
    print("\nOldest share by role: 35 and over, per thousand")
    print("  " + "  ".join("%s %.0f" % (k, 1000 * sum(1 for x in by[k] if x[0] >= 35) / len(by[k])) for k in ORDER))
    print("\nHeight by role, cm: mean, sd, 10th-90th, share 190+, share under 175")
    for k in ORDER:
        h = [x[1] for x in by[k] if x[1]]
        print("  %-3s %5.1f %4.1f  %d-%d  %3.0f%%  %3.0f%%" % (k, st.mean(h), st.pstdev(h), pct(h, .1), pct(h, .9),
            100 * sum(1 for x in h if x >= 190) / len(h), 100 * sum(1 for x in h if x < 175) / len(h)))
    print("\nFoot by role: left / right / both (of those with a foot given)")
    side = defaultdict(Counter)
    for k in ORDER:
        c = Counter(x[2] for x in by[k] if x[2])
        n = sum(c.values())
        print("  %-3s left %3.0f%%  right %3.0f%%  both %3.0f%%" % (k, 100 * c["left"] / n, 100 * c["right"] / n, 100 * c["both"] / n))
        for x in by[k]:
            if x[2]:
                s = "left" if x[5].startswith("Left") else "right" if x[5].startswith("Right") else ""
                if s:
                    side[s][x[2]] += 1
    allf = Counter(x[2] for k in ORDER for x in by[k] if x[2])
    n = sum(allf.values())
    print("  all left %.0f%%, both %.0f%%" % (100 * allf["left"] / n, 100 * allf["both"] / n))
    for s in ("left", "right"):
        c = side[s]; n = sum(c.values())
        print("  on the %s (full-backs, wide midfielders, wingers): left-footed %.0f%%" % (s, 100 * c["left"] / n))
    print("\nWhere a career is worth most: median market value by age, big five, EUR m")
    ages = list(range(17, 38, 2))
    print("  age  " + " ".join("%5d" % a for a in ages) + "   peak")
    for k in ORDER:
        line = []
        best = (0, 0)
        for a in ages:
            v = [x[3] for x in by[k] if x[4] == "big5" and x[3] and a <= x[0] <= a + 1]
            m = st.median(v) / 1e6 if len(v) >= 8 else float("nan")
            line.append("%5.1f" % m)
            if v and len(v) >= 8 and m > best[1]:
                best = (a, m)
        print("  %-3s  %s   %d-%d" % (k, " ".join(line), best[0], best[0] + 1))


if __name__ == "__main__":
    main(sys.argv[1])
