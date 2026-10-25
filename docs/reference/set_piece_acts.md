# Restarts, per kick

What a restart's kick does and what follows it, real beside the engine, one
kick at a time. How many restarts a match holds is the format's own and is
not read here; how one is taken is football's.

- **Real:** StatsBomb open data, 200 matches (Bundesliga 2023/24, Euro 2020
  and 2024, World Cup 2022). `python3 tools/reference/set_piece_acts.py
  runs/realdata/sb`. A shot or goal is the kicking side's within 10 s.
- **Engine:** `tools/_restart_acts.gd`, eight matches of `--world 4` (seeds
  1-8) and forty corners from `corner-left` and `corner-right`. `--save` and
  `--load` pool split runs.

## Corners

| | Real | Engine, matches (21) | Engine, scenarios (47) |
|---|---|---|---|
| Swung in / out, of those delivered | 57% / 43% | 63% / 37% | 55% / 45% |
| Short, under 15 m | 14% | 5% | 4% |
| Straight out over the goal line | 2% | 10% (2 of 20) | 2% |
| Ends in the box / of those in the six-yard box | 91% / 44% | 85% / 24% | 96% / 37% |
| Near half of the goal | 62% | 76% | 67% |
| First to it after the kick: the defence | 61% | 53% | 73% |
| A shot within 10 s / a goal | 31% / 3% | 19% / 0% | 28% / 11% |

Corners read like football. A corner scores more often than a real one in
the scenarios, which is the format asking set pieces to score.

## Free kicks

| From goal | Real | Engine (eight matches) |
|---|---|---|
| Under 25 m | shot direct 81% | shot direct 60% (5) |
| 25-40 m | shot direct 11%; passed: into the box 78%, in the air 78% | shot direct 36% (11); passed: into the box 71%, in the air 86% |
| 40-60 m | passed: short 42%, back 40%, in the air 25%, into the box 16%, completed 84% | short 40%, back 0%, in the air 10%, into the box 0%, ours first 100% (10) |
| Over 60 m | passed: short 31%, back 26%, in the air 31%, completed 81% | short 38%, back 0%, in the air 3%, ours first 93% (29) |

**Reads wrong:** a free kick in the middle or the kicker's own half is never
played back and almost never in the air. It is priced off the open-play list
(`SimSetPiece.priced_restarts`) and a forward ball to feet is always free:
the receivers 8-30 m away are all unmarked at the strike (4.0 of 4.0 against
real 2.7 of 3.9, `docs/REFERENCE_SHAPES.md`).

## Goal kicks

By how many of the other side's outfielders stood within 35 m of the
kicker's goal line (real, in StatsBomb frames that saw it).

| | Real | Engine |
|---|---|---|
| Short, under 30 m, overall | 50% | 96% |
| Nobody up | 4% short (313) | 96% short (48) |
| 1-2 up | 53% short (111) | (1) |
| 3 or more up | 74% short (346) | (1) |

In a match the engine's sides almost never stand up on a goal kick (48 of
50 with nobody in the kicker's third), and then it is played short. Real
sides that stand off see it played long; the cause is probably the other way
round (they stand off because the kicker goes long), so this is a reading,
not a fault. `./run.sh scenario --only goal-kick --away-plan press` is the
press.

## Throw-ins

| | Real | Engine as it was | Engine (`priced_throws`) |
|---|---|---|---|
| Length, median | 15 m | 6 m | 9 m |
| Forward / back | 45% / 44% | 97% / 3% | 52% / 48% |
| The thrower's side first / completed | 86% completed | 84% | 90% |

The throw went to the nearest man, forward. `SimSetPiece.priced_throws`
prices it off the open-play list to a man in range. It is still short: the
side offers few men 8-30 m from a throw.

## The ball dead before the kick

Seconds, median (quartiles).

| | Real | Engine |
|---|---|---|
| Throw-in | 13 (7-20) | 3.5 |
| Goal kick | 25 (17-33) | 3.8 |
| Corner | 32 (25-38) | 6.2 |
| Free kick | 24 (14-39) | 4.1 |

The engine's dead ball is a quarter to a sixth of a real one, which is the
format compressing it (`SimSetPiece.cut`). Real goal kicks and free kicks
take twice as long as a throw; the engine's take about as long.
