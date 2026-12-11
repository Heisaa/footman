# Status

Where the build is. Update when a phase or pass changes. It keeps no
measurements: they go stale with the next mechanic, so re-measure if a quantity
matters.

## Phases (`PLAN.md` §10)

| Phase | State |
|---|---|
| 0-4 Physics, decisions, perception, off-ball, keeper, referee, set pieces | done |
| 5 Tactics, named patterns | built. Against a balanced side the presets separate only on distance run (`./run.sh tactics`); against each other (`tools/_plan_fingerprint_probe.gd`, twelve matches) they separate on line height, length, where the ball is won, passes forward, territory and shots, and not on pass length, passes a spell or shot distance. The exit is the owner's call |
| 6 The look | in progress — figure, 3D view, one panning camera, crowd, animation pass. Not yet judged against its exit, "watchable and charming at 1x", which is the owner's call |
| 7 Whiteboard and attribution | not started |
| 8 Accessibility systems | not started |
| 9 Metagame | data layer — `world/`: names, epithets, traits, a belief table the screens read instead of the truth. `sim/` reads none of it, height and traits included; `SimSquadGen` still generates its own squads for tests and batches. A thin season in the terminal, `./run.sh season`: your match is the engine, the rest of the division a rough rating model in `tools/season_loop.gd` that ignores plans |
| 10 Run structure | not started |

## Current work

- **The match plan** (`docs/PLAN_MATCH.md`, from 2026-12-06): Gap 1 (*No way
  out of pressure*) closed 2026-12-09 and baked in. Gap 2 (*Two ways into
  the box*) is three steps in and paused since 2026-12-09 while faults found
  under it are fixed (*Before gap 2 goes on*: batches 1 to 3 of five are
  done, their twenty-four switches on; batch 4 is worked one fault at a
  time, and a ball in the air is a duel between every man going up for
  it, a man off the ball watches it, and the rest after a run no longer
  bars the box run with the cross on, all closed by the owner's eye; the
  show is for the man on the ball, waiting on the owner's eye;
  batch 5, the body against the ball and the grass, opened
  2026-12-10: its instruments are built and the headers are in and on, a
  head on the ball, off the forehead, at the pace a neck gives, seen and
  liked by the owner, and the drawn head goes to the ball, as high as the
  sim heads it; no ball leaves a boot faster than the leg behind it sends
  it (`SimStrikeModel`, *The leg on the ball*), which makes a long cross a
  higher, slower ball and halves how often one is played; two drawn heads
  do not go through each other, and a running body has no jolt as each
  foot pushes off; all closed by the owner's eye; the other items are
  open);
  then set pieces, the
  chance in doubt, and sides that differ. It is the one thing being worked. Everything below is paused where
  it stands until the owner closes it.

- **Does management matter?** From the critique of 2026-10-17: make the plan
  show on the pitch, give the man on the ball someone to pass to, and play the
  season to find out whether it is fun. Where it stands is `docs/BACKLOG.md`,
  *Management*.

- **Passing and the final third, worked in drills** (from 2026-10-19,
  `docs/BACKLOG.md`, Management 3; the method is `docs/DIAGNOSTICS.md`,
  *The drill lab*). The receive, the pass's price part by part, the carry,
  the shot priced off this engine's strike and keeper, and the one-two are
  baked in (a few switches remain for active or tool-checked knobs;
  Management 3 lists them). Next is penetration, which became the honest-prices mission.
- **The quick, risky ball** (from 2026-10-26, the receive drill
  `tools/_receive_drill.gd`). Baked in, judged by eye: the ball after taking one
  down priced as struck off a stopped ball, the take-down priced as the touch,
  a lofted ball's flight over its strike's scatter, its second ball raced only
  where it comes down, the leg at the ball off the boot priced as a contest,
  not the ball; still behind switches: a short ground ball laid off across the
  body out to 150 degrees, swivelling where he stands rather than walking round
  it (`SimExecution.lay_off_arc`), and a ball across the hips given only the
  push: full range within 60 degrees of them, 14 m by 95, 0.45 of a shot's pace
  (`SimStrikeModel.swing_reach`).
  With the last, a long ball past the first-time reach is credited to taking
  the arriving ball down (`SimPassOptions._after_touch_only`), with the
  wind-up's turn and none for the touch, which goes where the receive sends
  him (`tools/_after_touch_probe.gd`). What they moved: with the first four,
  in six matches ground passes struck first time 52% -> 37%, lofted balls
  204 -> 98, a spell 4.2 -> 4.65 s; with the lay-off, a pressed man's short
  pass back across his body waits 0.16 s, not 0.73, and pressed carries in
  the drill fell 245 -> 212; with the push, balls sent more than 70 degrees
  off the hips in seeds 1-2 include one lofted ball where there were five.
  Open: more spells end in a carry lost under pressure (pressed dribbles up
  about 60%, spells ended by a lost duel 14% -> 18%); a lofted ball past
  30 m is priced about ten points over what it keeps; taking an arriving
  ball down is priced on its best pass at about 0.93, which is 0.72 on his
  list at his next decision, within 0.6 s, however far round his hips were
  (`tools/_after_touch_probe.gd`, four matches, 95 take-downs; not the turn
  the touch is credited with, which moves it 0.01). Mostly selection: the
  take-down is worth the best of the list (`hold_score`) while he picks by
  softmax, and the best is the lane that happens to look open (its
  intercept 0.99 -> 0.86); over every ball on the list the drop is 0.08,
  most of it the presser in the wind-up (0.99 -> 0.90), not yet placed.
  `SimDecision.hold_expected` (on, judged by eye) values the take-down at
  the softmax's expectation instead: against his next decision's worth as he picks
  (twelve matches), the best read 0.009-0.011 high and the expectation
  0.003-0.006 low. Take-downs deferring to a pass 511 -> 394; in the
  receive drill a free man (7 m+) plays it first time 7% -> 14-19%, carries
  under a man within 2 m 9-14% fewer, seconds kept flat. A receiver
  has nearly twice real football's opponents on him and two and a half
  times its teammates within 5 m (`docs/reference/physical.md`, *The man
  receiving*): the chaser alone is about real football's whole closing, and
  the excess is markers following the men they mark, who crowd him by no
  one errand. On passes alone (8 m or more), his own side is near real and
  theirs are already nearer the spot before the ball is played (nearest
  8.9 m against 10.7) and close about as real football does in the flight.
  Near the ball the engine marked tighter than real football: `mark_full`
  is off and inside 30 m it now reads as real. A man plays the role of the
  slot he is picked for (a quarter were out of position), and in possession
  full-backs stand with their midfield. Open: far from the ball forwards and wingers
  are left looser than real; a free receiver lets the ball go in 1-2 s where
  a real one keeps it 2-3 (*How long the receiver keeps it*), waiting priced
  on the options as they stand.
- **Honest prices**, a side mission from 2026-10-22
  (`docs/PROPOSAL_HONEST_PRICES.md`): take out the multipliers that make
  outcomes come out right for every side alike (the flat possession value,
  priors standing in for a price; the shot appetite is gone) and build the prices they
  stood in for, so the plan and the squad decide more. Benchmarks may get
  worse while it runs. Steps 1-4 are done to the point the format can be
  refitted (step 6, the owner's): the plan's levers flip 3-14% of picks and
  the presets separate on shape, depth won and forward play, not on pass
  length or passes a spell. Open: the lane prices a quicker defender about
  four times as steeply as the act, so his read stays off
  (`SimDuel.read_windup`), and a carry's shot reads high on landing.
- **Set pieces**, from 2026-10-24 (baked into `SimSetPiece`): corners stood for
  by role, the goal kick's shape and a priced kick, free kicks out of delivering
  range priced with men coming for them. `tools/_restart_sheet.gd`
  reads and draws each restart at the strike. Every restart but a kick-off
  or a penalty waits a beat, puts everyone on his spot at once (a cut) and
  is taken from there; the side taking it stands in
  its possession shape around the ball and the other in its defending one,
  both defending at a kick-off. A goal kick
  is pressed from the other side's line of engagement,
  nobody is left on halfway at a corner, and a free kick
  within delivering range is defended in the box.
  Throw-ins are priced. A long lofted ball is priced as his side's after
  the drop (`SimPassOptions.second_ball`): sides go long, about half of those
  balls are ours at the next touch, and a lost one gives ground back
  (`docs/PROPOSAL_HONEST_PRICES.md`). The keeper with the ball at his feet
  (`SimKeeper.priced_feet`) or in his hands chooses from the priced list,
  and a short goal kick's back four stands where a real
  one does. At a dead ball the price sees the press that
  follows the first pass (`SimDecision.restart_press`): against a high
  press a goal kick goes short about two times in three, and is lost before
  the middle third about 45% of the time (`./run.sh scenario --only goal-kick
  --away-plan press`; `tools/_buildout_probe.gd` reads the first receiver's
  options, `tools/_goal_kick_price_probe.gd` the keeper's price against
  what became of it). A free kick's taker and the men who come short are
  the nearest by where the shape stands them; a corner is
  taken by the side's best crosser and bent only as
  much as keeps it in on his ordinary miss
  (`tools/_corner_out_probe.gd`). Outside the boxes one man a side goes up
  for a dropping ball and the second waits goal-side for the knockdown
  (`SimChase.second_ball_off`; `tools/_clump_probe.gd` counts the piles),
  and a ball a teammate has just sent up is left to go over
  (`tools/_touch_trace.gd` lists the
  touches). Perception does not run over a dead ball, so at the cut everyone
  looks round and the taker prices his kick off where men now stand
  (`tools/_fk_price_probe.gd` prints a free kick's
  priced list).
- **Reference shapes**: how real sides stand at restarts and in open play,
  from open tracking data, beside the engine's numbers
  (`docs/REFERENCE_SHAPES.md`; `tools/_shape_sheet.gd` measures the engine).
  The same data read per act and per moment, from 2026-10-25, is in
  `docs/reference/` (real passes and shots put in the engine with
  `tools/_real_moments.gd` and `_real_shots.gd`, restarts, the picture at a
  moment, styles and rhythm, the world). From it the lofted solver lands a
  ball where it was solved to (`SimBallistics.bounce_lands`) and a throw-in
  is priced, and a squad's left-footed
  full-back plays on the left (`WorldGen.flanks_by_foot`); the short clipped
  ball (`SimPassOptions.short_loft`) is off. What each reading changed, and
  that none set a number to a real one, is in `docs/REFERENCE_SHAPES.md`.
  Out of possession a side stands as a block fitted on that data
  (`SimShape.block`), and in possession its depth is fitted the same way
  (baked in), both from 2026-10-24; each man changes
  between the two at a running pace, holding it moves with
  it, and out of possession
  the plan's line moves the whole block. A man the play has
  passed runs back, the back line marks no further than a step out of it,
  and a centre-half on the ball goes no further than ten metres into their
  half (`SimMovement.rest_defence`). `tools/shape_pool.sh`
  reads the shape beside the real numbers. Left: the side on the ball is
  narrower through the middle than a real one (39 m against 47), and a side
  defending its own third holds its line a few metres higher.
- **Football: the defensive pass**, opened 2026-09-02 (`PLAN.md` §11.4). Most
  of it is built; what is left is `docs/BACKLOG.md`.
- **Presentation: the animation pass**, from 2026-09-03. `./run.sh
  animation-study` loops the groups in `presentation/animation_study.gd` and
  `./run.sh clip` records them for the owner to watch away from a screen.
  What is built, what needs work and what is not built is `docs/BACKLOG.md`,
  *The animation pass*.

## Known rough

Direction, not measurements to quote; re-measure if a quantity matters.

- `2v1`'s "draws the defender" holds 12% at the default 8 trials: the
  carrier shoots or plays the through ball first.
- **One fast test fails on its own**: `test_value_field` (peak threat 0.13
  against a floor of 0.15, since 2026-09-02). `test_distances` passes;
  `test_match`'s crowd bound now checks open play (`c017c7f`), and
  `test_tactics`' `_plans_change_the_ball_played` now pools two seeds (`0a7f627`).
- **Passes are few** against the owner's 132-154 a team a match (98 a team
  over four matches, 2026-09-26).
- **Corners** about 1.0-1.6 a team a match.
- **Against real football, per act** (`docs/reference/`): a spell holds one
  or two passes against five, and the ball is lost where football keeps it --
  a pass along a clean lane (one in seven against one in thirty) and the
  first-time ball, which the engine plays half the time against a fifth; the
  short clipped ball is not on the list and the long ball past 35 m is kept
  62% against 89%; the plans differ on where they win the ball and hardly on
  how they keep it; men walk a quarter of the time against half, and
  teammates stand within 1.5 m of each other five times as often; a free
  kick away from goal is never played back. The lane with a man near it, the
  ground pass's pace, the mid-length ball in the air, corners, the man on
  the ball's nearest opponent and the shot's price (with the format's fit)
  read like football.
- **The goals ceiling is suspended** at 16 until the defensive pass closes
  (`GOALS_CEILING_SETTLED`, 8, in `tools/validation.gd`).
- **The side stands about 9 m off its own shape** and spreads over 7 of 15 grid
  cells where a side spread properly uses 8 or 9 (`diagnose`, `The clump`).
- **Squad quality shows in ball control, not in chance creation.**
  `match_view_3d.QUALITY_LADDER` walks 0.6 v 0.6, 1.0 v 1.0 and 1.0 v 0.6.

## Checks without the eye

`./run.sh scenario --checks`, `./run.sh pose-audit` and `diagnose`'s "Moments
to watch" (`docs/DIAGNOSTICS.md`). What they found is in `docs/BACKLOG.md`.
Two held scenario checks fail (*Known rough*). The pose audit passes on seeds 3 and 7; on seed
11 three footed strikes of nineteen miss the ball by more than its 25 cm
("kick missed the ball", 16% against a 10% limit). Its "snap" category counts
a hand, a boot or the head jumping 35 cm in a frame, 31-39 a minute on all
three, most of them the strike solver taking the boot to the ball. Its
wanted rows (the part on the ball at every touch, and anything sliding on
the grass) and the act audit's body readings are over where a body
allows, the header's aside; they are batch 5 of `docs/PLAN_MATCH.md`, which
has the reading. The header's row is held: the drawn head is on the ball.

## Waiting on the owner's eye

- The show is for the man on the ball (`SimOffBall.show_moves_on`, batch 4):
  `tools/reel.sh` of `seed1-t251`, `seed1-t2215`, `seed2-t250`,
  `seed3-t2301`, `seed3-t3496`, `seed4-t1484`, `seed1-t3989`
  (bookmarks/reel, 30-minute matches), the switch `=false` from 2 s
  before the mark, `VIEW_ARGS="--layers 3 --runs show"`.
- Phase 6's exit.
- Two choices the real-data readings left for the format's balance, not to
  be closed by aiming at real numbers (`docs/REFERENCE_SHAPES.md`): the
  engine plays a pass along a clean lane priced about 0.83 that
  professionals do not, and the first-time ball about a third of the time
  against a fifth.
- Closing the defensive pass (`docs/BACKLOG.md`): nothing left on it but
  corners, which wait on the attack. `view3d --scenario volley --seed 4004`
  (the centre-back closing a dropping ball) and `--scenario corner-left
  --seed 4007` (the second ball) are the two newest acts.
- Every animation change, in a match rather than the study.
- The figure (`./run.sh parade --seed N`): whether a leg at 0.26 of height reads
  as a stride from the match camera, and whether kit trim should be ink — 
  `contrast_for` gives a light shirt black collar, cuffs and hoops, which reads
  as the outline the eighth amendment removed. The owner's references trim in
  white.
- Crease shading's frame cost is unmeasured: `./run.sh perf --profile`, switch
  `SimCharacterBuilder.add_crease_shading`.
- A decision costs 30 ms at the median and up to 62 ms (seed 1, ten minutes,
  `tools/_tick_cost_probe.gd`; `tools/_decision_bench.gd` times the
  generation alone, 28 ms mean); every other tick is under 4.6 ms at p99.
  About 60% of a decision is still the lane (`SimPassModel.lane_survival`, 11
  opponents x 3 struck lines per pass priced), spread thin over the work done
  per opponent; `_best_lead` already prices only the stations that can
  matter.
  The 3D view replays each goal from behind it at half speed, any key back
  to live (`MatchGoalReplay`, `--no-replays`).
  Watching in the 3D view, the debug overlay, scenarios and the study
  included, runs the sim on its own thread ahead of the picture (`MatchFeed`:
  half a second of the picture, never less than a second of football); what
  the overlay reads is copied out beside each snapshot (`MatchDebugTap`). The
  overlay's bottom-right panel (`MatchPerf`) says what the frames and the
  ticks cost, how busy the match's thread is, how far ahead it is and how
  long the picture waited for it. A decision no longer drops a frame: seed 1, 30 s at 1x on
  the virtual display, the worst frame's stepping 3.1 ms against 95 ms on the
  main thread, 4.4 ms against 80 ms with the overlay on. At 8x, with the
  virtual display's 130 ms frames, the thread holds about 4 s ahead, 80% busy,
  and the picture does not wait. Seeks and the pose audit still step the sim on the main thread; so
  does the 2D view.
- The bend: keepers beaten by a ball bent away from them, a free kick dipped
  over the wall (`view3d --scenario fk-shot`), and whether a man reading a
  curling ball short looks like a misjudgement or a bug.
- Scenario rows after the block: `shot-edge` carries into two centre-backs
  instead of shooting; `volley` takes it down and carries, now with the
  centre-back closing him; `1v1-angle` ends `lost` about 78%. Is the feint
  readable as a feint?

## What every figure here is worth

**Measure at `clock_rate` 10, and nowhere else.** The nine-minute match is the
match the player gets, so it is what the numbers are tuned to. The scoring fit
runs at about 0.68 strength there and is the format, not inflation. **Do not run
`--clock-rate 1`**: a figure from it describes a match nobody plays. Use
`--urgency U` when the fit itself is the question.

The clock rate changes scoring and almost nothing else: a cross offered 11.7%
against 11.7% of chains, a through ball 53.5% against 59.1%, the ball out of
play 1.4% against 1.6% (n=20 against n=10 at real time).
