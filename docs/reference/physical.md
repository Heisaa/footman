# The picture at any moment

How bunched the men are, how fast they move and how close the nearest
opponent is to the man on the ball, real beside the engine, per second with
the ball in play. These are what a still of football looks like, which a
nine-minute match shares with ninety minutes; how far men run in a match is
not read.

- **Real:** DFL tracking, 7 Bundesliga and 2. Bundesliga matches of 2022/23,
  18,223 seconds in play (`docs/REFERENCE_SHAPES.md` has the source).
  `python3 tools/reference/dfl_physical.py runs/realdata/dflcache` after
  `dfl_parse.py`.
- **Engine:** `tools/_physical_probe.gd`, eight matches of `--world 4`
  (seeds 1-8), about 450 seconds in play each. `--pairs` says what the
  teammates standing together were doing.

## Bunching

| | Real | Engine |
|---|---|---|
| Pairs within 1.5 m, a second | 0.76 | 1.6 |
| of them teammates | 0.07 | 0.38 |
| Seconds with 7 or more men within 4 m of one | 1.4% | 3.6-4.9% |
| Most men within 4 m of one man: 2 / 3 / 4 / 5+ | 55% / 28% / 9% / 6% | 22% / 33% / 22% / 20% |

**Reads wrong:** the engine's men stand closer together, and teammates five
times as often stand within 1.5 m of each other. Most of those pairs are two
markers on different men, each several metres off his marking point, passing
through each other on the way there (`--pairs`). Neither a marker giving way
to a teammate's point nor a running man bending round a teammate moved it
over eight seeds; both were tried and taken out.

## Running

Share of time in play by speed (m/s: walk under 2, jog 2-4, run 4-5.5, high
5.5-7, sprint over 7), and the median man's top speed.

| | Real: walk / jog / run / high / sprint, top | Engine |
|---|---|---|
| GK | 87 / 12 / 1 / 0 / 0, 6.1 | 76 / 21 / 2 / 0 / 0, 7.0 |
| CB | 49 / 39 / 9 / 2 / 0, 8.2 | 36 / 31 / 19 / 12 / 2, 7.7 |
| FB | 49 / 36 / 10 / 3 / 1, 8.4 | 31 / 28 / 19 / 16 / 6, 8.2 |
| DM | 38 / 44 / 14 / 3 / 1, 7.8 | 29 / 32 / 22 / 16 / 2, 7.3 |
| CM | 50 / 35 / 11 / 4 / 1, 8.2 | 28 / 30 / 23 / 16 / 3, 7.4 |
| AM | 40 / 41 / 14 / 4 / 1, 8.0 | 24 / 29 / 20 / 17 / 11, 8.9 |
| W | 46 / 36 / 12 / 4 / 1, 8.4 | 25 / 26 / 23 / 20 / 6, 8.1 |
| ST | 49 / 36 / 11 / 4 / 1, 8.3 | 26 / 28 / 23 / 19 / 5, 8.0 |

**Reads wrong:** a real outfielder walks about half the time and is above
5.5 m/s about one second in twenty. The engine's walks a quarter to a third
of the time and is above 5.5 m/s about one second in five, every role,
centre-halves included. Top speeds are right. The format asks for aggressive
football, which is more of the moments that need running, not men running
between them.

## The man on the ball

His nearest opponent, in metres.

| | Real | Engine |
|---|---|---|
| Median | 4.7 | 4.0 |
| Under 2 m / 2-5 / 5-10 / over 10 | 21% / 32% / 27% / 21% | 13% / 51% / 30% / 7% |

Close to football. The engine's man on the ball is seldom left alone (over
10 m) and seldom tight (under 2 m): his nearest man is usually a few metres
off.

## The man receiving

Opponents on a man as he receives, read from positions alone five times a
second: a reception is the man nearest the ball (within 1.5 m) changing to
a teammate of the last man on it. Real is `python3
tools/reference/dfl_press_after.py runs/realdata/dflcache` (4,511
receptions); engine is `tools/_press_after_receive.gd`, four matches of
`--world 4` (630).

| At the reception | Real | Engine |
|---|---|---|
| Opponents within 3 m | 0.27 | 0.45 |
| Within 5 m | 0.60 | 0.97 |
| Within 5 m: none / 1 / 2 / 3+ | 57% / 30% / 10% / 3% | 36% / 44% / 11% / 9% |
| Within 10 m closing on him at 2 m/s or more | 0.79 | 1.45 |
| Still the man on it a second later | 46% | 17% |

**Reads wrong:** the receiver has half again as many men on him as he takes
it, and nearly twice as many running at him. Of outfielders over 5.5 m/s
(`_physical_probe.gd --fast`), the largest share are the defending side
running to their marking points, about 11 m short of them.

