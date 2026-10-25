# Styles and rhythm

How far apart real sides' styles sit, beside how far apart the engine's
plans sit, and what a stretch of real play looks like spell by spell. The
plans should differ the way real styles differ; the values themselves are
the format's own, so the spread is what is read, not where it sits.

- **Real:** StatsBomb open data, 200 matches, 49 teams with three or more
  (`python3 tools/reference/sb_styles.py runs/realdata/sb`). A spell is
  StatsBomb's possession.
- **Engine:** `tools/_plan_fingerprint_probe.gd`, twelve matches of `press`
  against `block` in the same match (`runs/fingerprint/now.txt`, as built
  on 2026-10-25). Its spell ends at any touch of theirs, where StatsBomb's
  possession carries on through a touch that does not win the ball, so the
  engine's spells read somewhat shorter than the same play would on
  StatsBomb's count.

## How far apart

| | Real: 10th-90th percentile of teams | Real: top quarter less bottom | Engine: press, block | Engine: press less block |
|---|---|---|---|---|
| Where the ball is won, m from own goal | 28-35 | 7.4 | 59, 38 | 20 |
| PPDA (their passes in their 60% a challenge of ours) | 4.6-10.1 | 5.3 | 21, 28 | 5 (t 0.6) |
| Pass length, m | 17.1-19.8 | 2.9 | 17.7, 17.0 | 0.7 |
| Pass forward, m | 3.6-7.2 | 3.7 | 5.8, 3.4 | 2.5 |
| Share in the air | 0.10-0.22 | 0.12 | 0.13, 0.18 | 0.05 |
| Possession, % | 35-56 | 22 | 46, 54 | 8 |
| Passes a spell | 3.3-6.3 | 3.0 | 1.7, 1.6 | 0.1 |

The two plans sit further apart than real sides on where they win the ball,
about as far apart on how hard they press (noisily) and how forward they
pass, and much closer together on pass length, the ball in the air,
possession and how many passes a spell holds.
**Reads wrong:** a watcher names a side's style by how it keeps the ball as
much as by where it wins it, and the engine's plans do not show that.

## Rhythm

| | Real | Engine |
|---|---|---|
| A spell, seconds | median 14 (quartiles 5-31) | about 4.2, mean |
| Passes a spell | 5.3 completed; none 16%, one 15%, 2-3 23%, 4-6 17%, 7+ 28% | 1.6; 3 or more 24% |
| Spells with a shot | 13% | 6-10% |

**Reads wrong:** the engine's ball changes hands every four seconds or so and
a spell holds one or two passes; a real one holds five, and more than a
quarter hold seven or more. Spells with a shot are nearly as common, so the
engine's chances come from short spells where football's come from long ones.
How many spells a match holds is the format's; how long one lasts is how the
play looks. The restarts' dead time is in `set_piece_acts.md`.
