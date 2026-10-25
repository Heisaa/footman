# Reference shapes

How real sides stand, from open positional data, set beside the engine. A
reference for the eye and for shape work, not a target to tune to: the format
is its own game (`docs/THE_FORMAT.md`), but the pitch is the same 105 x 68 and
the sides are eleven, so where men stand carries over.

## Sources

- **DFL** (Bassek et al. 2025, *Scientific Data*, CC BY 4.0): 7 Bundesliga and
  2. Bundesliga matches of 2022/23, every player tracked at 25 Hz.
  [figshare](https://figshare.com/articles/dataset/An_integrated_dataset_of_spatiotemporal_and_event_data_in_elite_soccer/28196177),
  2.6 GB. Whole shapes, but few restarts (51 corners, 96 goal kicks).
- **StatsBomb open data, 360 frames** (credit StatsBomb if published):
  Euro 2024 and Bundesliga 2023/24, 85 matches, about 7,000 restarts. Every
  player the broadcast camera sees at the event. Good for what happens near
  the ball (box counts, where the kick goes); blind to the far half.
  [github](https://github.com/statsbomb/open-data).

Full numbers: `docs/reference/dfl_summary.txt` and
`docs/reference/statsbomb_summary.txt`. The same data, and Transfermarkt's
squads, read per act and per moment beside the engine: `docs/reference/
real_moments.md` (real passes and shots put in the engine, and how a ball in
the air flies), `set_piece_acts.md` (each restart's kick and what follows),
`physical.md` (bunching, running, the man on the ball), `styles.md` (how far
apart real styles and the plans sit, and the rhythm of a spell) and
`world_reference.md` (the generated world's age, height and foot). The data
lives under `runs/realdata/` (git-ignored); each page names the script that
fetches or reads it. Pictures: `docs/reference/`. The
first panel of each `dfl_*_examples.png` is every role's mean spot, the rest
single moments. Blue is the kicking side (or the side on the ball), red the
other, keepers black, the ball yellow. The kicking side attacks right.

## What the readings changed, and what they did not

The rule for all of them: a reading says where the engine may not look like
football; the change, if any, is a mechanism judged by eye, and no constant
is set to bring a number to a real one.

| Reading | Changed | Set from real numbers? |
|---|---|---|
| Real passes put in the engine | `SimPassOptions.short_loft`, off: it offers the clipped ball, which football has and the engine never generated. Off because the engine then chooses it and loses it | No. Where it starts (10 m) is where real clipped balls start; it decides only what is on the list |
| Prices against real acts | Nothing. The shot's price matching football only with the format's fit, and the engine's taste for the first-time ball, are the owner's (the refit, the format's balance) | No |
| The picture at a moment | Nothing kept. A running man bending round a teammate and two markers keeping apart, for the owner's "players would spread out not to collide", were tried and did not move it over eight seeds | No |
| Restarts per kick | `SimSetPiece.priced_throws`, on: the throw went to the nearest man, forward, every time, which is not a throw-in. It now chooses the way any pass does. By eye, eight throws of `throw-in` each way top-down (`tools/_restart_sheet.gd --scenario throw-in`): before, all eight to the same man a few metres down the line; after, five down the line and three back infield to the deeper man. Found on the way: the lofted solver missed a bounce (`SimBallistics.bounce_lands`, on) | No. The throw's length (9 m, real 15) is reported, not chased; the solver fix is physics |
| Styles and rhythm | Nothing. That the plans differ on where they win the ball and not on how they keep it is the owner's | No |
| The world | `WorldGen.flanks_by_foot`, on: a squad's left-footed full-back plays on the left. Each role's age and height drawn from real squads' means was tried and taken out | No. The fitted two were what the rule forbids; the facts they stood for (keepers tallest and lasting longest) are the owner's to set |

Two findings are left open on purpose, because closing them would be tuning
to real football: the engine plays a pass along a clean lane priced about
0.83 and loses it about that often (its passes priced 0.8-0.9 are kept 83%),
where professionals do not play it; and it plays the first-time ball half the
time against a fifth, with both prices honest. Both are the format's
appetite for the risky, quick ball, which is the owner's balance
(`docs/reference/real_moments.md`).

## Restarts at the strike

Metres from the kicking side's goal line. "Real" is DFL (all 22) unless
marked SB (StatsBomb). "Sim" is `tools/_restart_sheet.gd` on its scenarios
(`corner-left`, `goal-kick`, `fk-deep`, 16 trials each; `--away-plan` for the
press), as built when this was written. Real sides mostly press a goal kick,
so the pressing plan is the one to set beside the real numbers.

| | Real | Sim |
|---|---|---|
| **Corner**: in the box, kicking / other | 5.0 / 9.1 (SB 5.7 / 9.4) | 5.0 / 8.0 |
| six-yard box | 1.2 / 3.2 (SB 1.8 / 4.4) | |
| kicking side's deepest man | 72 (no one in own half in 51 of 51) | 72 (`corner_rest`) |
| other side's highest man | 87, i.e. 18 m from its goal; nobody further than 30 m out in 49 of 51 | 84, its forward at the outlet (`corner_rest`) |
| the kick (SB) | 15% short, 77% end in the box, 46% completed | |
| **Goal kick played short** (57% of them, SB) | | |
| kicking side's deepest man | 11 | 10 |
| other side's highest (the press) | 22 (5 m outside the box) | 37 balanced, 19 pressing (`gk_press_front`: its line of engagement) |
| other side's deepest (its back line) | 60 (7 m into its own half) | 62 balanced, 56 pressing |
| teammates 8-30 m from ball, free | 2.6, 2.3 | 3.0, 2.9 |
| centre-halves / full-backs out, off the middle | 12-13 / 11-14; 24-25 / 26-27 | the same (`gk_shape_fit`). The holding man at the real 31 m rather than 22 was tried: the press's midfield marks him wherever he stands (4.6 m free), lost 37% -> 38%; left. The press's front held at the real 22 m instead of 19 changes nothing (37% lost): the pressers close the gap after the kick |
| **Goal kick played long** (43%, SB; median 59 m, 41% won) | | |
| kicking side's deepest | 29 | |
| other side's highest | 33 | |
| **Free kick in own half** | | |
| kicking side's deepest | 32 | 25 |
| other side's highest / deepest | 38 / 68 | 28 / 79 |
| teammates 8-30 m, free | 3.9, 2.7 | 4.0, 4.0 |
| the kick (SB) | 31% short; 41% end in own third, 41% middle | |
| **Free kick 40-60 m from goal** (SB) | 44% short, 75% along the ground, 84% completed, 16% into the box | |
| **Free kick 25-40 m** (SB) | 80% into the box, 13% shot direct | |
| in the box, kicking / other (DFL) | 5.1 / 7.8 | 3.3 / 6.5 wide (`fk-wide`), 3.7 / 8.1 central (`fk-shot`; `fk_box_defence`). A fifth attacker for a ball that will be crossed was tried: 4.4 in the box, but crosses cut out 13 -> 22 of 40 and the header check fell to 0%; left at four |
| **Throw-in** | median 14-16 m (SB), 83-91% completed; 5-6 teammates 8-30 m away, 2-3 free | |

Where the men stand at a short goal kick (DFL means, metres from the goal line
and from the middle): keeper at the six; centre-backs 12-13 out, 11-14 wide,
inside the box at its corners; full-backs 24-25 out, 26-27 wide, near the
touchline; the two holding midfielders 31-32 out; wingers and strikers near
halfway. The other side's strikers 22-24 out, its wingers 35 out and 14
wide, its back four 54-58 out.

## Open play

Every second with the ball in play, by the ball's third (from the side on
the ball) and whether it is wide (over 14 m from the middle). Length is
deepest to highest outfield man, width the widest pair, last line the deepest
outfield man and high the most advanced, both from the side's own goal line.
Real is DFL; sim is `tools/_shape_sheet.gd`, four seeds of 10 minutes,
pooled, before the block below (which changes the out-of-possession side).

| ball | on the ball: len / wid / last / high | | out of it: len / wid / last / high | |
|---|---|---|---|---|
| | real | sim | real | sim |
| own third, central | 38 / 47 / 19 / 57 | 47 / 52 / 23 / 70 | 36 / 38 / 46 / 82 | 46 / 45 / 30 / 77 |
| own third, wide | 38 / 46 / 17 / 55 | 47 / 47 / 16 / 63 | 37 / 39 / 48 / 84 | 50 / 48 / 36 / 86 |
| middle, central | 33 / 47 / 37 / 70 | 40 / 51 / 25 / 66 | 30 / 36 / 33 / 63 | 38 / 46 / 25 / 63 |
| middle, wide | 34 / 48 / 36 / 70 | 45 / 49 / 26 / 71 | 31 / 38 / 33 / 64 | 41 / 46 / 28 / 68 |
| final third, central | 36 / 38 / 54 / 90 | 50 / 46 / 36 / 86 | 31 / 29 / 14 / 45 | 43 / 44 / 18 / 61 |
| final third, wide | 36 / 43 / 53 / 88 | 54 / 50 / 33 / 87 | 31 / 34 / 15 / 46 | 46 / 47 / 16 / 62 |

Read across: real sides stay 30-38 m long whichever side has the ball, and
defend 29-39 m wide. Before the block, in the engine both sides were 8-18 m
longer and defended 8-15 m wider. The side on the ball leaves its back line behind (last line 33-36
against 53-54 when the ball is in the final third). The side out of it keeps
its forwards up (high 61-62 against 45-46) and does not narrow. Against a
build-up in its own third, the pressing side's back line sits 10-18 m deeper
than a real one.

### The block (`SimShape.block`, on)

Out of possession, the station is fitted on the DFL matches
(`SimShape.block_station`): the formation's depth halved about its middle,
its width at 0.6, sliding 0.55 m along and 0.38 m across for a metre of
ball. The plan's line, the press and the score still move it. Four seeds of
10 minutes, positions, out of possession:

| ball | real | as built | block |
|---|---|---|---|
| own third, central | 36 / 38 / 46 / 82 | 46 / 45 / 30 / 77 | 43 / 38 / 39 / 83 |
| middle, central | 30 / 36 / 33 / 63 | 38 / 46 / 25 / 63 | 29 / 36 / 32 / 61 |
| middle, wide | 31 / 38 / 33 / 64 | 41 / 46 / 28 / 68 | 35 / 42 / 31 / 66 |
| final third, central | 31 / 29 / 14 / 45 | 43 / 44 / 18 / 61 | 30 / 39 / 19 / 49 |
| final third, wide | 31 / 34 / 15 / 46 | 46 / 47 / 16 / 62 | 32 / 41 / 22 / 54 |

At a short goal kick the other side's back line stands 63 m from the kicking
goal (real 60, as built 81). In `branch` (258 pairs), the side on the ball
gained 2.5 m less in 6 s (t -2.1). Nothing else moved by two standard
errors.

### In possession (`SimShape.possession_depth`, on)

The side on the ball, depth only (`SimShape.possession_x`): the formation's
depth at 0.8 about its middle, the middle 13 m ahead of the formation's with
the ball on halfway, sliding 0.58 m for a metre of ball. Width is the
owner's and untouched. Four seeds of 10 minutes, the block on in both,
positions, on the ball:

| ball | real | without | with |
|---|---|---|---|
| own third, central | 38 / 47 / 19 / 57 | 39 / 45 / 16 / 55 | 34 / 42 / 14 / 48 |
| middle, central | 33 / 47 / 37 / 70 | 31 / 40 / 32 / 64 | 28 / 39 / 36 / 64 |
| middle, wide | 34 / 48 / 36 / 70 | 37 / 45 / 29 / 66 | 31 / 42 / 38 / 69 |
| final third, central | 36 / 38 / 54 / 90 | 46 / 45 / 40 / 86 | 32 / 39 / 54 / 87 |
| final third, wide | 36 / 43 / 53 / 88 | 40 / 42 / 40 / 80 | 30 / 37 / 59 / 89 |

Where the shape sends them is closer than where they are: with the ball in
the middle third the stations' last line and highest man are 40 and 74,
targets 39 and 77, positions 36 and 64. The forwards trail their stations.
In `branch` (292 pairs) the side on the ball made 0.2 fewer passes in 6 s
(t -2.5) and conceded more in them (+0.027 goals, t 2.6); its own chances
and goals rose without reaching two standard errors.

### Transitions (`SimShape.man_transition`, on)

The block and the possession shape are far apart -- 25 m for a striker --
and a side's phase eases over 2.5 s, so at a turnover his station crossed
the gap at 10 m/s. Each man now changes shape at 5 m/s over his own gap.
`tools/shape_pool.sh` reads the shape pooled over four seeds beside the
real numbers; `tools/_shape_sheet.gd --errands ST` splits one role's depth
by what he was doing.

### As it stands

Every switch above on, with `SimShape.block_unit`, `SimMovement.recover_goal_side`
and `SimMovement.mark_holds_line` (a block moves as one, a man the play has
passed runs back, the back line marks no further than a step out of it).
`tools/shape_pool.sh`, four seeds of 10 minutes:

| ball | on the ball: real | engine | out of it: real | engine |
|---|---|---|---|---|
| own third, central | 38 / 47 / 19 / 57 | 37 / 43 / 22 / 60 | 36 / 38 / 46 / 82 | 35 / 34 / 45 / 80 |
| own third, wide | 38 / 46 / 17 / 55 | 44 / 45 / 19 / 63 | 37 / 39 / 48 / 84 | 41 / 37 / 45 / 86 |
| middle, central | 33 / 47 / 37 / 70 | 30 / 40 / 36 / 67 | 30 / 36 / 33 / 63 | 28 / 32 / 30 / 58 |
| middle, wide | 34 / 48 / 36 / 70 | 33 / 47 / 41 / 74 | 31 / 38 / 33 / 64 | 29 / 37 / 30 / 59 |
| final third, central | 36 / 38 / 54 / 90 | 35 / 43 / 59 / 93 | 31 / 29 / 14 / 45 | 30 / 35 / 13 / 44 |
| final third, wide | 36 / 43 / 53 / 88 | 38 / 47 / 54 / 92 | 31 / 34 / 15 / 46 | 33 / 37 / 15 / 47 |

Left: through the middle with the ball central the side on it is 7 m
narrower than a real one, and a side out of possession in midfield stands
3-5 m deeper. Taking the phase shift's drop out of the block (it is in the
fit already) closed the midfield gap and opened the same one, the other way,
in the own third: the drop is not one number up the pitch. Tried and left.

The narrowness on the ball is a transition, not the shape: a side settled
in possession (`tools/shape_pool.sh --settled`) is 35 / 47 / 40 / 74 through
the middle with the ball central, as wide as a real one. Over all its
possession it is 40, because a side that has just won the ball is still
partly in its block. Two tries left off: the widest man on each flank
holding his station's width (no change: the stations are the narrow part
while the side turns round), and a man's change of shape across the pitch on
its own clock from his change along it (40 -> 42, the other bins mixed).

The block slides with the ball to the goal line, so a ball five metres out
has the back line on it and the midfield in the six-yard box: 15-18
outfielders within ten metres of the ball on five seeds of six, where
`tests/test_match.gd` wants fewer than 15. A floor on the slide (the block
standing as if the ball were 12 or 20 m out) took the crowds from 16
samples to 5-7, and took the cut-back and the pull-back from 98% to 50% and
35% (40 trials): the six-yard box is where a real defence stands with the
ball on the byline. Tried and left. The crowds were mostly the other side:
a side chasing a game had its centre-halves in the box it attacked, the
score's push on top of the possession shape (`tools/_crowd_probe.gd`). Rest
defence (`SimMovement.rest_defence`, on) holds a centre-half on the ball to
ten metres into their half; no crowd of 15 on four seeds.

## Running it again

    # Engine side (seconds each)
    godot --headless --script res://tools/_shape_sheet.gd -- --seed 1 --minutes 10
    godot --headless --script res://tools/_restart_sheet.gd -- --scenario goal-kick --trials 16

    # Real side: download the data, then
    python3 tools/reference/restart_shapes.py STATSBOMB_DIR OUT_DIR
    python3 tools/reference/dfl_parse.py DFL_DIR CACHE_DIR
    python3 tools/reference/dfl_shapes.py CACHE_DIR OUT_DIR

StatsBomb files are `data/events/ID.json` and `data/three-sixty/ID.json`,
saved as `ev_ID.json` and `360_ID.json` in one directory. DFL files go in one
directory as downloaded. Python 3, no packages.
