# Backlog

**Paused since 2026-12-06 for `docs/PLAN_MATCH.md`, the owner's call.**
Nothing here is next until that plan closes. Its last section lists the
entries it takes; the rest wait as written.

What is next for the football, in order. Numbers are stable and cited from code;
`docs/THE_FOOTBALL.md` indexes every number, built or open. Entries keep what is
open and what is on; the measurements they came from are in the commits, and the
last long versions are `git show 931380d:docs/THE_FOOTBALL.md` and `git show
3e8f992:docs/BACKLOG.md`.

Order within a pass: how wrong the match looks without it, cheapest first.

## Management

From the critique of 2026-10-17: the squad decides matches, the plan does not,
and goals are mostly scrambles.

1. **The keeper's throw**: done (`SimKeeper.releasing`, `THROW_LANE_OPEN`).
2. **The plan has to change the ball played.** Two instruments.
   `test_tactics` `_plans_change_the_ball_played` prices the same moments under
   the press and the block (`SimPlanPick`) on seed 11, and fails just under its
   bar (best ball differs 21% against 25%). `tools/_plan_fingerprint_probe.gd`
   plays the two plans against each other, ends swapped, and reads the paired
   difference: over twelve matches the presets separate on the back line, the
   side's length, where the ball is won, passes forward, their ball in our
   third and shots, and not on pass length (18.6 m both, at every depth),
   passes a spell, shot distance or PPDA. The patient plan is not patient; it
   lofts more, from deep. Pressing reads `SimTactics.engagement` (pressed short
   of the line, stood off beyond it, `COUNTER_PRESS_SECONDS` anywhere after
   losing it) and `SimShape.press_step_up`. Their carrier in their third
   still has our nearest man 5.7 m off him under either plan. Next: the
   press's second and third men; and why the plan's levers decide so few picks
   (`docs/PROPOSAL_HONEST_PRICES.md`, step 2).
3. **Keeping the ball and getting through.** Worked in drills since
   2026-10-19 (`docs/DIAGNOSTICS.md`, *The drill lab*). Every entry with its
   measurements is `git show 3e8f992:docs/BACKLOG.md`. Each change below is a
   switch: `--exp Class.var=value` turns it back.

   **On**, each after the owner watched a reel of it:
   - The receive (`SimReceiving`, `docs/PROPOSAL_RECEIVE.md`): the pass is
     agreed before it is struck, the receiver meets it and is set
     (`errand_on`, `no_through`, `through_met`, `behind_met`,
     `early_to_feet`; `SimReceive.touch_with_run`).
   - The pass's price, part by part against what the act does: the lane's
     body, drift and intercept (`lane_body`, `lane_drift`,
     `lane_intercept`), the presser in the wind-up (`press_windup`) and the
     contest he wins there (`press_contest`), the long ball's second ball
     (`SimPassOptions.second_ball`), the
     strike's reach and the race at the meeting (`struck_reach`,
     `feet_time_at_meet`, `feet_time_either`), the through ball to feet and
     its strike (`feet_priced`, `through_struck`), the lofted ball's lane
     (`lofted_body`, `lofted_drop`), and one function for whether a man gets
     to the ball, lane and chase alike (`SimChase.one_reach`).
   - The ball's worth: `value_scale` 4, the next holder's loss
     (`SimDecision.onward_scale`), the attack given up going back, measured
     (`SimPossessionValue.given_back`), own bodies not deflecting our balls
     (`SimTouch.own_body_controls`), and the beat no longer damping passes
     (`SimDecision.DAMP_PASSES` false).
   - The carry priced as the contact rule takes it (`carry_contest`,
     `carry_race`), the touch on a moving ball worth the carries after it
     (`SimDecision.touch_then_carry`), the planted turn
     (`SimPlayer.planted_turn`), and coming round the ball before striking
     it (`SimExecution.plant_first`).
   - The shot priced off this engine's strike and keeper
     (`SimShotOptions.shot_from_act`), the bend priced on the bodies alone
     (`bend_bodies_only`), the format's fit paid by range
     (`SimMatchConfig.fit_by_range`).
   - The run in behind worth the ball there (`SimOffBall.behind_kept`) and
     the one-two (`SimPassOptions.return_into_run`, `SimPatterns.run_past_wall`,
     `run_into_gap`, `gap_follows`, `SimDecision.one_two_outlet`). The owner
     on the one-two: looks great.

   **Off, kept with their reading:**
   - `SimDecision.hold_keeps`: the hold floored at the ball's own worth;
     keep-ball 3v2 19% to 30%, the rest flat.
   - `SimDecision.carry_onward`: orders the next loss, reads about 0.07
     under, moved no row. `SimDecision.carry_pressed` is what the carry is
     charged for what follows it (`docs/PLAN_MATCH.md`, gap 1, fix 4).
   - `SimPassModel.one_contest`, `lane_unseen`: the through ball's lane as
     one contest per defender, and the lane's reaction as the legs run it.
     Honest in `block`, but through balls played fell 21 to 6 and goals with
     them: the side has nothing else to break a settled block with.
   - `SimOffBall.box_by_delivery`: the box run with no cross coming scored
     as the run in behind; the runs come and the ball does not get in
     behind (*Penetration*, below).
   - `SimLegs.enabled`: two legs and the nutmeg; nothing reads them yet.
     The figure's walk cycle off `SimPlayer.gait` first (`pose-audit`'s
     kicks that miss the ball).
   - `SimKeeper.patient`: changed nothing in the drill.
   - `SimDuel.RECEIVE_STRETCH` 0, and `SimReceiving.DEFENCE_READ` 1, the
     owner's: whether the defence reads the plant.
   - `keeper_moves`, `shot_restart`, `shot_when_met`:
     *Penetration*, below, and `docs/PROPOSAL_HONEST_PRICES.md`.

   **Removed**, measured no better: `follow_scale`, `follow_relative`,
   `turnover_scale`, `value_skill`, `pace_skill`, `ground_fail_scale`,
   `prepare_skill`, `through_scale`, `space_meeting`, `struck_meeting`,
   `driven_lane_scale`, `lane_tau_scale`, `late_look`, `through_on_road`,
   `early`, `through_paced`, `quick_release`, `duel_sharpness`,
   `body_blocks`, `leg_reach`, `legs_by_meeting`, `through_driven`,
   `lane_height`, `hold_runs_on`, `carry_horizon`, `turn_through_run`, two
   keeper switches for the long shot (the keeper is not a model to fit to
   yet), the held pace and planted brake in the 90-degree cut, a leg to
   `HEADER_FROM` in `station_reach`.

   **Open**, read on the defaults (direction, not figures to quote):
   - The ground pass in matches reads about 0.79 and is kept about 90%.
     `lane`, `in_time` and `struck` are each about right alone; their
     product counts one difficulty more than once.
   - The through ball: a man the lane rates sure and the chase sends takes
     it about 72%; the per-man logistic is too confident on a fast, bent
     ball. A defender in the lane can refuse the touch because the ball's
     news reached him late (`SimDuel._ready_for`).
   - A pressed man who keeps carrying is still pressed at his next
     decision: each carry is priced right, its worth is not.
   - The race predictor (`SimValueField.time_to_arrive`) prices the turn
     but not the stop on a spot (0.25-0.3 s); unmeasured for a receiver.
   - The long shot beyond `fit_far` is the act's fault, not the price's.
   - In the 90-degree cut the order comes at the turning point, where a
     real player needs a stride or two to plant.

   **Penetration: where the ball into the box breaks** (2026-10-22).
   - Who ends a ball played into their box, in matches (six seeds of 30
     minutes, 1.0 v 0.6 and 1.0 v 1.0, 68 balls): the man it was for 51%, a
     mate 7%, a defender on the way in about a third, at his feet 4%, their
     keeper 4%. About 7 go in a side a 90 at 1.0 v 0.6, 10 at 1.0 v 1.0.
   - `tools/_box_chain_probe.gd`: with the 1.0 side on the ball 20-55 m
     out, their back line stands 20-24 m from goal, so nobody of ours can
     be in the box onside (a mate there at 3-19% of decisions; within 3 m
     of their line or past it 28-53%). Getting in is beating that line.
     Inside 30 m the 1.0 side against 0.6 carries (43 of 80 decisions).
   - In `block` (`tools/_attack.gd`) the ball into the box is on the list
     at 77% of decisions and played at 21%, 76% reaching him. The opening
     through ball to the striker's feet at the box's edge (0.8) is taken on
     the chest with his back to goal and laid wide; then the square ball
     across the box, priced 0.15-0.40 to arrive at a gain of 3.17 (the
     receiver's shot at the cap, 0.92, x `SQUARE_CONVERT` x the appetite's
     5.7), takes the whole softmax.
   - The appetite was standing in for three faults in the shot's price,
     each now a switch, off and bit-identical off:
     - `SimShotOptions.keeper_moves`: a shot struck later meets the keeper
       where he will be (`SimKeeper.priced_stand`), not where he stood at
       the decision. Off, a 1.7 m carry from a 0.37 shot read the cap (beat
       1.00) and won.
     - `SimDecision.shot_restart`: a missed shot is their ball at the
       restart, not a counter charged with our exposure (to 2.5) and the
       stretch (to 2.0). Off, a 29 m shot priced 0.17 was charged 0.155 for
       missing, three times their ball at a goal kick.
     - `SimPassOptions.shot_when_met`: the ball into the box is worth the
       receiver's shot after its flight and wind-up.
   - Near their box the kept ball's price is the engine's own (about 0.18,
     what a possession there makes); in midfield it is about four times
     what possessions make (0.104 at halfway against 0.012-0.033).
   - Rows (`_attack.gd`, 100 trials, goals against 0.6 then 1.0): defaults
     17%, 16%. `appetite_off` alone 12%, 12%: chances let go (2v1 11 to 33)
     and five held scenario checks drop (`1v1-chased` gets the shot away
     88% to 0%). `keeper_moves` 16%, 13%: `1v1-clear` 6% to 20% (priced and
     scored 0.23), `through-ball` 28% to 39%, `cross-pullback` 33% to 15%.
     The three with `appetite_off` 15%, 12%; with `shot_when_met` too,
     `cross-pullback` 20% and 26%, the winger shooting into the bodies
     (44-46% blocked, priced 0.34, scoring 0.21). The default's cut-back
     was priced against a keeper who does not move and an act whose keeper
     is beaten by it. `branch` with `appetite_off`: nothing at two standard
     errors.
   - Next (`docs/PROPOSAL_HONEST_PRICES.md`, step 1): the price of a shot
     from the angle against the bodies (`SimDuel.block_survival`,
     `SimShotOptions.shot_blockers`).

   Instruments: `tools/_storyboard.gd` draws a spell from above as a PNG
   contact sheet; `_support_probe.gd` counts safe passes a decision;
   `_pass_death_probe.gd` says where a lost ground ball died;
   `_reception_probe.gd`, `_quality_probe.gd`, `_act_price_probe.gd`,
   `_attack_value_probe.gd`, `_wall_probe.gd`, `_moments.gd`, the drills.
4. **Goals, looked at again** (`tools/_goal_story_probe.gd`, thirty matches a
   pairing): scrambles fell from 46% to 35% of goals between 1.0 sides, most of
   it the keeper's throw (13 goals to 1). Worked moves did not rise (9.5%,
   3.8% and 5.7% scored by 1.0 v 1.0, 1.0 v 0.6 and 0.6 v 0.6), and a move
   still averages one pass. The 1.0 side beat the 0.6 side 131 goals to 16,
   from 103 to 21. Bookmarks for seeds 1-6 at 1.0 v 1.0 are written; whether
   a good side's goals look made is the owner's eye.
5. **A season to play**: `./run.sh season`. Is it fun is the owner's call.

## The current pass: defence

Opened 2026-09-02 (`PLAN.md` §11.4). Goals are meant to fall as it lands.

Built: the block and the box defended, the keeper narrowing the angle, where a
parry goes (3), the escort, the wall, the deliberate foul, the offside trap, the
jockey, the step-in, cover, the committed move (52), and in the box the man a
dropping ball goes to closed as it drops (5). A scenario re-watch of the attack
at n=160 was done the same day.

Left:

1. **50, corners.** About 1.6 a team a match since the put-out and the cross
   block (sixteen halves). The clearing header now goes behind when his body
   faces his own goal, 3 of 67 in the crossing and corner scenarios
   (`tools/_cross_defence_probe.gd`); open-play crosses are about one a
   ten-minute match, so the count waits on the attack (29, 51).
   The second ball is an even race (`tools/_second_ball_probe.gd`, five rows,
   n=40): after the defence's first touch the next touch was theirs 68 times
   and ours 62, the faster man to it usually won it, and the two sides needed
   about the same time. Nothing here to fix but the attack. What was wrong
   was a clearing header looping over its own header's head read as his to
   carry (`SimMovement.at_his_feet`); it moved no count. Left, by eye: a man
   running under his own header does not head it again, and the attacker
   coming the other way does -- the aerial contest's facing, not the
   defence.
2. **Close the pass.** The owner calls it by eye. Then restore the goals ceiling
   (`GOALS_CEILING_SETTLED` in `tools/validation.gd`) and re-watch the attack:
   every attacking row was judged against no defence, so expect rework and treat
   it as scheduled, not a regression.

## Open proposals

Numbers are `docs/THE_FOOTBALL.md`'s.

1. **33 — the runner ahead of the ball.** The chain runs end to end: the run
   in behind is offered to most committed runners, and is played when the
   carrier picks the through ball. What is left is how often the run is made
   and picked, and the through ball's price at the bottom (Management 3).
2. **51 — nothing takes the ball to the byline.** The cut-back and the cross
   from the line are built (`cross-byline` reaches the line and cuts it back
   in every trial). In open play the value map prices the byline cell level
   with the infield one, and the facing tax (0.46-0.72 on any carry off the
   man's goal-facing) steers carries infield (`tools/_byline_probe.gd`). Open:
   should a multi-touch carry pay first-touch facing on its whole direction,
   when locomotion already charges the turn as time?
3. **29 — a corner the attacking side attacks.** The delivery lands 5-13 m off
   the post aimed at and the nearest of ours is 5-9 m from it; headers on a
   corner from ours 12-38% of trials. In open play the run and the cross are
   rarely live in the same tick: the off-ball layer re-assigns intent only
   when a man on the ball is deciding, and the wide moment falls between.
4. **30 — the rest of positional play.** The link station is built; touches by
   third are about 21/51/28%. The owner wants fewer offsides, by eye.
5. **28 — touch rate.** Passes are too few against the owner's 132-154 a team
   a match (*Pass density*). Carries and passes are both calibrated, so the
   balance is a value question.
6. **24 — the pass model's calibration**, measured on balls it would not have
   chosen (`tools/_pass_explore_probe.gd --explore 0.35`,
   `tools/_pass_explore_report.py`). Left:
   - **The bottom of a ball to feet is mostly the wrong man of ours**: a
     tenth of balls priced under 0.2 reach another of ours 25-30 m from the
     ball. Open: whether a ball the side keeps through another man is the
     pass the model should price.
   - **Crosses read high**: the crossing rows put the cross on the list in
     half or more of decisions at a success of 0.02-0.11 and never play it;
     a cross that is played is mostly headed away by the first defender.
   - **A mis-struck ball is not chased down**: the receiver ends a median
     1.2 m from a ball in flight two seconds.
   - **The through ball misses its aim**, a median 4.9-5.7 m, leaving the
     boot 2.2-2.5 m off line: the strike's error, or a ball touched first.
   - On 15% of ground passes the receiver is not his side's chaser for most
     of the flight, because another man is 1.4-2 s nearer the ball's path.
7. **The switch.** Generated, and aimed where the far winger wins it
   (`SimPassModel.lofted_lead`); the long diagonal is still never played in
   `switch` (on the list 30 of 33 decisions at 0.13).
8. **27 — the direct plan plays the shorter ball.** `direct_bias` values
   forward, and forward is not long. Whether it should prefer length is a
   football question (`docs/PROPOSAL_HONEST_PRICES.md`, the length prior);
   `test_tactics`'s directional check is t-gated until it is decided.
9. **38 and 44 — traits beside the attributes.** Roles have weaknesses
   (`SimRole._WEAKNESSES`, `tools/_role_shape_probe.gd`). What is left is the
   owner's shape: traits, a layer that makes two men in one role differ.
   Open: does a trait attach to a candidate's score or its generation; drawn
   or authored; can a viewer see one unprompted. At quality 0.30 the draw
   sits at the man's own level, so 4.2 men a squad fall under
   `WorldNickname`'s absolute calamity bar.
10. **43 — a goal kick is nine passes in his own half and a turnover.**
    Nowhere forward to put the ball: 30 and 33 seen from the keeper.

### The shape's lag

`Holding the shape` reads 7-8 m of "not getting there" on every errand: the
stations move at 2.6-3.8 m/s against a 1.9 m/s holding jog, and many men stand
inside their errand's deadband (3-4 m, by design). Pacing the man by his
station's speed read off consecutive ticks sent men to a near-sprint (the
station is recomputed in steps); a fix needs the station's pace over its
recompute interval, and a view of whether the deadband is the look wanted.

### Faults found and not fixed

- `line_broken` corrects the through ball only; the lofted ball measured worse
  with it.

### Found by the checks, 2026-10-22

`scenario --checks` at 8 trials on the defaults. Watch a check's bookmark
before building on it.

- **Never in 8 trials**: chipping or rounding the keeper (the chip on the list
  16 of 43 decisions, never played), every crossing row's cross and a runner
  meeting it (29), the first-time finish off the pull-back, the long diagonal
  (`switch`), the volley first time off the drop, both curl rows, a throw-in
  in the final third kept (7 of 8 back out for their throw), the rondo
  keeping it five passes, the ball round the outside to the overlap, the
  one-two in `wall-pass` (the carry is played 40 times in 53).
- **Rare**: `3v2` shoots 12% (the shot on the list 26 of 42 decisions at
  0.09), `long-range` 12%, `offside-trap` steps up 12%, `counter-press` wins
  it back 25%, `build-up` keeps it with short passes 25%, `hold-up` shields it
  38%, `2v1` draws the defender 12%.
- The instruments' rare acts: the chip 0 of 49, the dummy 0 of 17, open it 0
  of 79 and the feint 0 of 15 offered are never played.

### Found by the act audit, 2026-10-22

`./run.sh act-audit --seed 3`, one match:

- **A ball played behind him**: 20 of 166 dribbles and 5 of 149 ground passes
  on a ball more than 110 degrees off his facing.
- **Headers are not bounded**: a header to a man up to 161 degrees off his
  facing, at goal 150.
- **A first-time strike can go behind him**: a ground pass sent 168 degrees
  off his facing.
- **Touches snap the body**: at a first touch he turns at a median 9.7 and
  up to 28 times his turn rate in a tick (by design the hips swing toward
  where the ball is set, but unbounded by time).

### Reverted, to retry later

Left in the code with their numbers: `_worth_at`, `QUOTA` show 1 to 2 and
`CROSS_ON` were reverted on goal cost, measured in an engine missing 33 and 51;
retry after those. `CORRELATED` and `line_broken` on the lofted ball failed on
mechanism and are closed.

## Fundamentals, left

The bend is built (the misread, the bend chosen for the shot, the dip, the
doubled curl the owner asked for, a bent lofted ball kept in play). Left:

- **The trivela is offered more than the inside bend**: its only price is
  `TRIVELA_CONTROL`, while `TRIVELA_SIGMA`'s wider aim is not in
  `expected_goals`.
- **The cross's swing is the foot's**, misread by everyone, never chosen; it
  wants the cross's price first (24, 29).
- **The dipping shot in open play**: the decision prices blocks on a flat line
  (`block_survival`), so it cannot see what a dip clears.
- **The clipped ball that checks**: benched (backspin trims a lofted ball's
  run-on by a fifth; clipped higher it halves). Building it means pricing the
  run-on, which `LOFT_RUNON_SHARE` fixes as a share (24).

Known absent and listed elsewhere: advantage (`PLAN.md` §3.5 has it,
`SimReferee` does not), substitutions and injuries, morale.

## The animation pass

Every pose is procedural: one function per `SimConsts.Anim` state in
`presentation/match_view_3d.gd`, laid over the gait, with the leg contact
solver for boots on the ball and the turf. The `.glb` carries the sixteen
joints and no clips; Blender (`art/`) builds the figure, not the motion.
`./run.sh animation-study` loops eighteen groups and `./run.sh clip` records
any of them, or a bookmark, to an `.mp4`.

The sim publishes observations for the poses and reads none of them back:
the scan, the strike's style, a ball in the air about to reach a man, body
contacts, the keeper's dive point and each man's gesture
(`SimSnapshot.player_scan_*`, `_strike_style`, `_aerial_*`, `_bump_*`,
`_dive_at`, `_gesture`). Built on them and waiting on the owner's eye in a
match: heads on the ball and the scan, the jog's flight, tiredness in the
run, a man standing, kicks by style, take-off before a header, directional
falls and get-ups, the brace and the knock in a contest, the block, the
keeper's set, dive, diving catch and get-up, the keeper's overarm throw,
gestures and reactions, celebrations per man.

### Needing work

1. **Touches snap the body and some balls go behind him** -- the act audit's
   entries above. The view draws what the sim publishes; the fix is there,
   and a back-heel or a drag-back is not a pose until the sim chooses one.
2. **The standing catch** (`_pose_catch`) sets arm angles by height and does
   not put the hands on the ball.
3. **The slide** keeps no hand or hip on the turf.
4. **The keeper's hold** sways his head on a clock of the view's own: the
   sim does not scan for a keeper.
5. **The runner's raised arm** is always the R arm, whichever side the
   camera sees.

### Not built

1. **The throw-in's approach**: picked up and walked to the line. The sim
   starts the wind-up at the pick-up.
2. **Applause, a shout at the defence, the keeper's parry hand** placed on
   the ball rather than reaching along the dive.
3. **Hands on the head.** This figure's arms are about as long as its head is
   wide and cannot reach it; dejection crouches or puts the hands on the hips
   instead.

## Pass density

The owner's call, by eye: 132-154 passes a team a match. A match is nine
minutes of football, so no count is judged against real football's. Tempo priors
saturate and cannot deliver it; the release rate is 28 and 37's subject.

## Watching

What an eye will see because it is not built yet. Seeing one is the list
working. Mark anything wrong that is *not* here with `M`: the engine has it and
does it badly, which is the valuable kind.

- A man ahead of the ball stands still, or runs and is never found (33).
- The ball is played on within a second of arriving, every time (28).
- A corner comes down metres from the nearest attacker (29).
- A header in the box goes anywhere but at goal (29).
- Nobody takes the ball to the byline (51).
- The last ten minutes look like the first ten, whatever the score (34).
- The better side is more accurate and plays the same football (38).
- The ball almost never goes behind for a corner (50).
- A carrier runs into a defender and loses it: the softmax declining the shield
  and the cut, a tuning fact.
