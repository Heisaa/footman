# Status

Where the build is. Update when a phase or pass changes. It keeps no
measurements: they go stale with the next mechanic, so re-measure if a quantity
matters.

## Phases (`PLAN.md` §10)

| Phase | State |
|---|---|
| 0-4 Physics, decisions, perception, off-ball, keeper, referee, set pieces | done |
| 5 Tactics, named patterns | built. Against a balanced side the presets separate only on distance run (`./run.sh tactics`); against each other (`tools/_plan_fingerprint_probe.gd`, twelve matches) they separate on line height, length, where the ball is won, passes forward, territory and shots, and not on pass length, passes a spell or shot distance. `test_tactics`' `_plans_change_the_ball_played` fails just under its bar. The exit is the owner's call |
| 6 The look | in progress — figure, 3D view, one panning camera, crowd, animation pass. Not yet judged against its exit, "watchable and charming at 1x", which is the owner's call |
| 7 Whiteboard and attribution | not started |
| 8 Accessibility systems | not started |
| 9 Metagame | data layer — `world/`: names, epithets, traits, a belief table the screens read instead of the truth. `sim/` reads none of it, height and traits included; `SimSquadGen` still generates its own squads for tests and batches. A thin season in the terminal, `./run.sh season`: your match is the engine, the rest of the division a rough rating model in `tools/season_loop.gd` that ignores plans |
| 10 Run structure | not started |

## Current work

- **Does management matter?** From the critique of 2026-10-17: make the plan
  show on the pitch, give the man on the ball someone to pass to, and play the
  season to find out whether it is fun. Where it stands is `docs/BACKLOG.md`,
  *Management*.

- **Passing and the final third, worked in drills** (2026-10-19,
  `docs/BACKLOG.md`, Management 3; the method is `docs/DIAGNOSTICS.md`,
  *The drill lab*). Stack K is on: the beat no longer damps passes, own men
  do not deflect their own balls, the ball is worth keeping
  (`value_scale` 4), every option is charged the next holder's loss
  (`onward_scale`), the receiver meets a led ball on its road and takes it
  in his stride, the lane has bodies and reads the presser's run and the
  chase's intercept, the lofted ball has a lane, and the shot is priced off
  this engine's strike and keeper. Stack L is on with it (2026-10-19, the
  owner watched it): the compressed match's scoring fit is paid by range
  (`SimMatchConfig.fit_by_range`), the through ball is met on the run
  (`SimReceiving.through_met`) and its strike priced as a ball to feet
  (`SimPassModel.through_struck`), and the run in
  behind is scored with the ball's worth there like every other off-ball
  option (`SimOffBall.behind_kept`). And the lane price and the chase ask
  one function whether a man gets to the ball (`SimChase.one_reach`,
  `SimPassModel.station_reach`), with the ball's height off the strike.
  Each is a switch (`--exp Class.var=value` turns one back). Next is
  penetration (the box run in the `block` drill) and the keeper's timing.
- **Honest prices**, a side mission from 2026-10-22
  (`docs/PROPOSAL_HONEST_PRICES.md`): take out the multipliers that make
  outcomes come out right for every side alike (the shot appetite, the flat
  possession value, priors standing in for a price) and build the prices they
  stood in for, so the plan and the squad decide more. Benchmarks may get
  worse while it runs.
- **Football: the defensive pass**, opened 2026-09-02 (`PLAN.md` §11.4). Most
  of it is built; what is left is `docs/BACKLOG.md`.
- **Presentation: the animation pass**, from 2026-09-03. `./run.sh
  animation-study` loops the groups in `presentation/animation_study.gd` and
  `./run.sh clip` records them for the owner to watch away from a screen.
  What is built, what needs work and what is not built is `docs/BACKLOG.md`,
  *The animation pass*.

## Known rough

Four full matches at `clock_rate` 10, 2026-09-26 (`tools/_tempo_probe.gd`), per
team: 98 passes at 70% completed, 7.1 shots, 1.5 goals, 1.0 corners; touches by
third 21/51/28%, 13 in the opposition box. Direction, not a measurement to quote.

- **`take-on` fails its held check** ("knocks it past him"; stack L,
  2026-10-19). The compressed match's shot appetite (`SimMatchConfig`,
  `SHOT_APPETITE_URGENT`) makes the wide man's square ball into the box
  worth 3.2 goals at a 0.37 chance, so it beats the knock past the
  full-back. `appetite_off` brings it back and costs `1v1-chased` its shot.
  The appetite is the owner's call. `2v1`'s "draws the defender and
  passes to the free man" fails at the default 8 trials (0 of 8) and holds
  22-35% at 40: the carrier shoots or plays the through ball first.
  `wanted` checks that hold: `3v2` moves
  it across the front, `build-up` keeps it, `wall-pass` the one-two.
- **Goals came from long shots** under stack K; stack L takes them out and
  gets most of them back from closer in (24 seeds of 30 minutes, 1.0 v 1.0:
  about 4.0 goals a 90 against stack K's 4.5 on eight seeds, with two thirds
  of the shots). Seed 3 at 1.0 v 0.6 lost all seven of its through balls.
- **Four tests fail on their own**: `test_tactics`' `_plans_change_the_ball_played` (21% against 25%, since the press fix of 2026-10-18), `test_value_field` (peak threat 0.13
  against a floor of 0.15) and `test_distances` (lofted passes finish 27.3 m
  and 46.0 m out against ceilings of 26 and 46) since 2026-09-02, and
  `test_match`'s "never anything like the whole pitch" (19 against 15), seen
  2026-09-27.
- **Passes are few**: 98 a team a match against the owner's 132-154 a team a
  match (2026-08-25).
- **Corners** about 1.0-1.6 a team a match.
- **The goals ceiling is suspended** at 16 until the defensive pass closes
  (`GOALS_CEILING_SETTLED`, 8, in `tools/validation.gd`). Goals are 3.0 a match
  now, inside the 2.9-4.1 target.
- **The side stands about 9 m off its own shape** and spreads over 7 of 15 grid
  cells where a side spread properly uses 8 or 9 (`diagnose`, `The clump`).
- **Squad quality shows in ball control, not in chance creation.**
  `match_view_3d.QUALITY_LADDER` walks 0.6 v 0.6, 1.0 v 1.0 and 1.0 v 0.6.

## Checks without the eye

`./run.sh scenario --checks`, `./run.sh pose-audit` and `diagnose`'s "Moments
to watch" (`docs/DIAGNOSTICS.md`). What they found is in `docs/BACKLOG.md`.
Held scenario checks all pass. The pose audit passes on seeds 3 and 7; on seed
11 three footed strikes of nineteen miss the ball by more than its 25 cm
("kick missed the ball", 16% against a 10% limit). Its "snap" category counts
a hand, a boot or the head jumping 35 cm in a frame, 31-39 a minute on all
three, most of them the strike solver taking the boot to the ball.

## Waiting on the owner's eye

- Phase 6's exit.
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
