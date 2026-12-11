# The rules, and the traps behind them

What you have to know before changing `sim/`. The rules first; then the bugs that
were invisible from the code, grouped by the layer they bit. Each of those was
real, and the general form is the part worth keeping.

## The rules

**The simulation never touches the engine.** No nodes, no physics server, no
`_process`, no frame delta, no `Time`, no input. The headless entry point is the
enforcement mechanism, not just a tool: if it stops working, the separation has
been violated.

**All randomness comes from `ctx.rng`.** `SimRng`'s methods are `unit_float`,
`range_float`, `range_int`, `gauss` and `gauss_clamped` — deliberately not
`randf`/`randfn`/`randi_range`, which exist in `@GlobalScope`, so an unqualified
call resolves to Godot's global generator instead. That cost real time to find:
matches reproducible in every respect except the gaussian draws. Do not rename
them back.

**A number handed to the sim keeps its double precision.** `Vector2`, `Vector3`
and the packed float32 arrays are single precision: 0.6 carried in one is
0.6000000238, the squads drawn from it differ in the eighth digit, and the
match parts from the headless one within a minute -- the view then shows a
match `./run.sh replay` cannot describe. Options, qualities and seeds cross
into `SimRunner.Options` as plain `float` and `int`.

**One forecast and one value field per tick, shared.** `ctx.trajectory_now()`
computes the ball's future at most once per tick, however many agents ask. No
agent may run its own. It holds two futures: `points`, the ball, and `seen`,
the same flight with its sidespin taken off -- the ball as the eye reads it.
A man reads `traj.at(i, SimTrajectory.bend_read(p))`, a blend by his
`awareness`; the referee, the snapshot and anything that is not a man
deciding where to go read `points`. The keeper commits his save to the read
and pays the gap as extra margin (`SimKeeper._shot_response`).

**A plan's prior has to sit among the terms that decide.** `--ablate` prints
how often each term flips a pick; a plan prior far below the engine's own
(the length bias, `possession_value`, `set_damp`) is a plan the player cannot
see however right its direction. `SimPlanPick` (`tools/plan_pick.gd`) reprices
a moment under two plans and is what `test_tactics` reads.

**Tactics are priors on the decision function, never behaviour switches**
(`PLAN.md` §5.1). Every concept in `SimTactics` resolves to a modifier on a value
the decision or movement layer was going to use anyway. Redesign any tactical
feature that cannot be expressed that way. Named patterns follow the same rule —
a trigger plus a nudge — and what makes them worth having is that they are named,
visible and counted. A pattern that fires and never resolves teaches the player
nothing, and is a bug.

**Match state lives on the context, never in a static.** A static outlives the
match that filled it, so anything a later tick reads — an intent, a latch, a
chase assignment, a corner routine — is a field on `SimContext` and starts blank
with it. So are the whole-match tallies `diagnose` reads (`ctx.tallies`, one
class per module in `sim/tallies/`). A static is only scratch reused inside one
call, a cache of a pure function, or an instrument's switch; the two
instruments that keep counts of their own, `SimAblation` and `SimChoices`, are
reset from `SimMatch.setup`, where a new match is a *fact*, never on
`ctx.tick_index == 0` from inside the layer — a layer that only runs in play
never sees tick 0. Determinism is what this protects, and so does `SimClone`:
a match is copied by copying what it reaches, so a static is outside the copy.
`test_clone` plays a clone and its original on and compares their whole state
to the bit. What is one thing in the match is one thing in the copy,
dictionaries as well as objects: the open shot (`ctx.active_shot`) is its own
event in the log, and copied as two, a clone taken with a shot in the air
logged that shot without its fate.

**The anti-swarm guard lives in `SimChase.assign_chasers`** and nowhere else.
Only an explicitly chosen handful of players per team may move toward the ball.
`TestMatch._whole_match_invariants` measures it.

**The shape reads `ctx.shape_ball` and `ctx.shape_phase`, never the live ball or
the possession flag.** Both are damped, both are advanced once a tick by
`SimContext.advance_shape` before anything reads a station, and between them they
are what stops the formation moving faster than the men in it. Stations slide with
the ball, so whatever the shape reads sets how fast every station in the side
moves — and a shape that moves faster than a footballer cannot be occupied by
one. It was the live ball, and the whole side sat a permanent eight to nine
metres behind its own points, all lagging the same way, which is what the clump
around the ball actually was. Chasing, pressing, marking and every decision keep
reading the real ball: those are about this pass. Only the shape is about the
phase of play. `advance_shape` is never strided — it is an integration, and a
coarse tier stepping it four times as far would build a different shape rather
than a cheaper one.

`shape_phase` is the same rule for the *other* input the shape has. The formation
has an attacking form and a defending one, and four things cross-fade between
them — `ball_pull_shift`'s midfield hold, `_build_up_width`, `lateral_pull` and
the phase shift — worth about fifteen metres of station between them. Switched on
`possession_team == p.team`, all fifteen arrived in one tick at every change of
hands. **A boolean in a positioning rule is a station that teleports**, and the
answer is to compute both forms and lerp, never to branch.

**The possession's phase (`SimTempo`) is a decision prior and nothing else.** It
moves the discount, the dwell, the pass pace, the look, the long ball and the
runs; no station reads it. A phase in a positioning rule is the boolean above,
and it changes in one refresh.

**Any positioning rule is answerable for how fast the point it names moves.**
The general form, and the one that keeps being missed: a target that moves at
7 m/s has no occupant at any pace, so the gap to it measures the target and not
the man. `diagnose`'s `Holding the shape` prints that speed per errand, and the
first cut of a positioning fix should be read there before its distance is.

Four shapes it has taken, all found by that column or the `over 8 m/s` one beside
it — **and read that one for anything that happens at a moment.** A station that
teleports fifteen metres once a turnover and stands still the rest of the time
reads as a gentle drift in the mean; the share of samples where it outran a
sprinter is what sees it, and it halved when the phase was eased.
- **A point defined relative to the ball moves at the speed of the ball.**
  `_support_adjust` returned a 12 m ring round it, so four or five men at a time
  were sent to a circle travelling at 15 m/s. Return a bounded *step* toward such
  a point, never the point.
- **A sign recomputed every tick flips.** `SimDefending.support_press_point` chose its side of
  the ball from `signf(...)` on the presser's own position, and a man near the
  line through the ball crossed ten metres and came back. Latch a discrete choice
  for the length of the act.
- **A boolean is a teleport**, above: `shape_phase`.
- **So is a line on a condition, and the cure is a pace, not a band and not
  a time.** The shoulder run, the link and the support step were each on or
  off at a line (the ball past a tenth of a half, a station six metres ahead
  of the ball) and moved a point up to nine metres in one recompute. A band
  in place of each line removes the step and moves the rule: the shoulder
  run is longest with the ball deepest, so a band about its line added the
  run on three times the recomputes. A fixed time for each to come on
  removes the step and holds the man back: three metres over a second and a
  half is a walk, and the side lost the ball more. Keep the conditions and
  move the point they switch at a sprint (`SimShape.gate`); read how much
  the rule adds beside how often it steps (`tools/station_steps.sh`), and
  what it does to the play from the same moments (`./run.sh branch`).
- **Rules compose, so the base one is worth fixing first.** `drift` and `ascent`
  are computed on top of the support-adjusted shape and inherited the whole of
  its motion; fixing support brought all three under control and neither of the
  other two needed touching.

**Tune late** (`PLAN.md` §11.1.1). Until the decision and tactics layers stop
changing shape, a fitted coefficient is one that will need fitting again.

**The reduced-fidelity tier strides decisions, never physics.** Off-ball targets,
chase assignment, perception refresh, the value-field ascent and the pressure map
scale by `SimMatchConfig.decision_stride()`. Ball integration, locomotion,
separation and contact never do — they are where the behaviour a coarse run is
checking actually lives. At full fidelity the stride is 1, so every one of those
is a no-op and the goldens are unchanged.

**After adding a script with a new `class_name`, run `./run.sh import` once**, or
the class will not resolve.

### The compressed clock

**The match clock is compressed, and almost nothing may know.** `--clock-rate R`
runs the match clock R times faster than the simulation, so ninety minutes plays
out in `90/R` with the scoreboard still reading 0-90. Read in one place,
`SimMatch._advance_clock`. **It is not a speed multiplier** — players run at the
same metres per second and the tick is still a sixtieth. A compressed match is a
*shorter* match wearing a ninety-minute clock, and holds proportionally fewer
events. Everything defaults to `clock_rate` 10, so the instruments measure the
match the player gets.

Four things scale with it and nothing else may: **fatigue**, because "nothing
left after eighty minutes" is a fact about a match rather than a body; the
**deliberate part of a restart**, because dead time is priced in real seconds;
the **repositioning pace** at a restart, which pays for the shorter window; and
**the scoring fit**. Acceleration, turn rate, ball drag and the tick must never
know.

**The scoring fit is deliberately one object.** `SimMatchConfig.urgency` is a
single scalar, 0 at real time and 1 at 30x, and exactly four constants read it:
`SHOT_SIGMA_URGENT`, `KEEPER_SAVE_URGENT`, `KEEPER_REACH_URGENT`,
`SimPossessionValue.TERRITORY_URGENT`. A fifth goes in that list and in
`SimMatchConfig`'s own block, never beside the mechanic it scales.

**No multiplier on what a shot is worth.** A flat appetite on the shot's score
decides where a side shoots from, not how often: it moves the point at which
shooting beats everything else furthest out exactly where the shot is worst. How
often a sight of goal is taken is the shot's own price against the rest of the
list. **Every
one must be a no-op at `clock_rate` 1**, and `test_clock` guards it: that
property is what keeps `--clock-rate 1` meaning the patient engine. The check
after changing one is `./run.sh diagnose --seed 7 --minutes 10 --clock-rate 1`,
which must return what it returned before. `--urgency U` forces the fit on at any
clock rate for measurement; nothing in `sim/` may read it but `urgency()`.

**Match length is meant to become a player-facing setting**, with goals per match
roughly steady whichever length is chosen. A match holds `5400 / clock_rate`
seconds of football, so holding goals steady needs goals per second to scale
linearly with `clock_rate`. Only fatigue does today, and it is the model to copy:
drain scaled by `clock_rate` over a match `1 / clock_rate` as long cancels
exactly. That constrains *where* scoring knobs live — one scalar derived from
`clock_rate`, reachable from one place. Fitting it is a tuning-freeze job.

## Chasing and off-ball movement

- **Rank chasers on the ball's predicted path, not its current position.** Rank
  on the current position and the passer is the nearest body to his own pass, so
  he chases it while the receiver holds shape. Pass completion was 30%.

- **The cheap prefilter in front of that ranking has to use the whole path too**,
  and count the player's own velocity. Anyone it eliminates can never be chosen,
  however quick; measuring against a single instant drops the men actually in the
  race for a long ball reached thirty metres away.

- **Do not make a change of chase assignment take effect immediately.** The
  designation changes about three times a second, and the ordinary stagger is
  what stops that becoming two players ping-ponging. It is damping, not lag —
  removing it measured worse on both counts.

- **A chaser aimed straight at the ball tailgates the man in front of it.** The
  carrier pushes the ball two to four metres ahead, so the line from a defender
  behind runs through his body and he settles into the slipstream for the whole
  carry. `SimMovement._recovery_point` steps the run sideways and closes again
  over the last few metres.

- **A defender in front of the carrier is a far stronger act than one beside
  him** — pressure from a man he is facing is rated up to three times one at his
  back. A first cut of the recovery run aimed *ahead* of the carrier halved the
  shots in a match. Going round a man means arriving beside the ball.

- **A zone centred on the point it last produced follows whatever it
  picked.** A marker's zone was round the point he was last sent to, and
  marking a man moves that point toward the man: near the ball the zone
  went wherever the man did, and he was man-marking all over the pitch.
  Centre a zone on something the choice does not move, his station
  (`SimMovement._assign_mark`), and give the way out of it a margin the way
  in has not.

- **Whose a man is must outlast a change of errand.** A man was his
  marker's only while that marker's errand was the mark, and the chase
  designation changes three times a second: his man was free for a tenth of
  a second at a time, a neighbour was sent to him, and the marker came back.
  The claim holds a second after (`SimMovement._claimed_from`).

- **A pace rule that reads its own output has to be latched.** `SimMovement.contest_pace`
  sets the chaser's speed cap off the margin between his intercept and his
  rival's — and the intercept is a race with a decelerating ball, so it is very
  sensitive to the speed this rule just set. Recomputed clean every refresh the
  loop closes: the taper eases him off, easing off lengthens his intercept, the
  margin moves, the pace comes back. Measured on `race`, both men's cap went
  8.0, 5.0, 8.0, 6.0, 8.0 over two seconds of a sprint they were four metres
  down on, and the race was decided by whose brakes landed worst. The entry
  window and the release window must differ — enter on the dead heat, release
  only when the race is decided — which is the same medicine as `_press_side`.

- **A man running onto a ball rolling away arrives at its pace, not at a
  stop.** `SimPlayer.steer_to` eases a man to a stand on his spot, and a
  chaser's spot is where he meets the ball: eased to a stop there he slows,
  the meeting moves on, and he trails a ball he had caught (7.3 m/s braked to
  4.6 behind a ball rolling at 4). The chaser carries the ball's pace along
  his way as the pace to arrive at (`SimMovement.run_onto`,
  `SimPlayer.move_arrive`); zero for a ball coming to him or across him, one
  he is settling, and one at one of theirs' feet, where he is closing a man
  and arrives set.

- **"Fast enough to arrive" is the wrong rule when somebody else wants the ball
  too.** Right for a loose ball nobody contests, wrong for a fifty-fifty: two men
  who each pace themselves to turn up jog alongside each other and neither wins
  it. `SimMovement.contest_pace`, `_escape_pace` and `_carry_pace` are the same fix three
  times, which is the sign that the rule needed the exception.

- **A race already lost is not run for the ball.** The chase point is the
  earliest point of the ball's flight a man can reach, which for the loser is
  past the man who wins it, paced to arrive where the ball goes if nobody
  plays it. In front of goal he closes the winner instead
  (`SimDefending.close_receiver`). Read the race off the fine walk
  (`SimMovement.intercept_at`), not `chase_time`: its six samples put one
  striker under one dropping ball at 1.0 s, then 2.1 s, then 0.6 s.

- **A carried ball's forecast is its free roll, and the carrier re-takes it
  in a fifth of a second.** Ranked on that roll, the man the touch rolls
  toward is the quickest to it, and in the box that was a midfielder behind
  the striker while the centre-back goal-side of him went to a passing lane.
  In front of goal the chase ranks on the man (`box_carrier_weight`); in open
  play it still ranks on the roll.

- **The man a ground pass is for is not a chaser.** From the plant (if he
  saw it) or the strike, `SimReceiving` runs him: a point on the ball's road
  he can reach `MARGIN` early, short of the first grass a defender can get a
  leg to (`_threat`), and `SimPassModel.meeting` prices the ball at the same
  point by calling the same `meet`. The first cut let it come to its point
  whenever nobody could be *at the point* with it, and a defender stepping
  onto the line ball-side of a set receiver took it in front of him: ground
  passes under the press completed 74% against 82% with the errand off. Read
  the threat along the road, not at the end of it.

- **`ctx.possession_player` is nobody the moment the press arrives.** It is
  -1 whenever an opponent is within 2.2 m of the ball, so a rule that reads it
  to find "their man on the ball" loses him exactly when he is pressed. The
  press's lanes dropped as the first presser landed
  (`SimDefending._pressed_carrier`), and the cross latch had the same hole
  (`SimOfferPoints._wide_on_the_ball`). Ask the ball who touched it last and
  whether he still has it.

- **A latch set on one branch is cleared on the other too.**
  `SimPlayer.making_run` was reset only on the in-possession path, so a
  forward kept the run's pace floor and deadband on his defending station
  until his side had the ball again. When a flag is written inside a branch
  on possession, read what the other branch leaves in it.

- **A man off his feet is ranked from when he is back on them.**
  `SimChase.intercept_time` asks when a man can be at the ball, and a man in
  `recovery_ticks` can neither be steered nor touch it: the time left on the
  floor is his reaction (`SimChase.off_his_feet`).

- **A press is not a race, and telling them apart is the whole difficulty.**
  Both sides always designate a chase-primary, so a carrier and the man closing
  him are that pair by construction and every press scored as a dead heat. The
  guard is that the ball must be genuinely loose — the man who last touched it no
  longer within a dribbler's reach.

## The decision layer

- **Softmax temperature has to be relative to the spread of candidate scores.**
  Scores are goal probabilities and often span less than 0.02, so any fixed
  temperature is either random or argmax.

- **A damp and a bias on opposite sides of one product cannot be tuned against
  each other.** When one of the two is a fixed object, the other has to become
  a gate: the orientation beat on a strike is one (`SET_STRIKE_FLOOR`).

- **A heuristic bias multiplies the gain, not the whole score.** Multiplying a
  negative score by a penalty of 0.5 makes the option *better*.

- **Possession has a value of its own** (`POSSESSION_VALUE`). Without it a
  single-step expected-threat model prefers a fifty-metre punt to a fifteen-metre
  pass, because it only sees where the ball ends up.

- **Clamping a candidate point back inside the pitch hides that it was outside
  it.** A touch played *along* the touchline and one played *over* it came back
  with identical scores, and then the touch was executed along the raw direction.
  `carry_room` prices the direction by the grass it actually has.

- **Price every path to the same outcome, or the softmax just moves the
  problem.** Pricing the carry out of play but not the knock past a man relabelled
  the event and moved nothing.

- **The contact rule and the lane model read the same body.** `SimDuel.REACH_ARC`
  and `_ready_for` decide who can play an arriving ball; `SimPassModel.cut_chance`
  and `SimPassModel.facing_cost` price the same arc and the same reaction; a
  ball over head height is asked the same reaction (`SimDuel.head_reacts`) and
  `SimPassModel._rising_survival` prices it. A charge added to
  one without the other is the drift below, and it was measured the day the
  facing charge went in alone: 0.44 said against 82% cut out.

- **A man closing on the ball is priced as he comes, not as he could.** The
  rules ask no reaction of a man for a ball in its carrier's reach, and a
  presser closes at a few metres a second to a stand-off: he does not sprint
  through. So the pass's press term carries him at the pace he closes at and
  adds his challenge by `SimDuel.take_chance` (`SimPassModel.press_carried`);
  a carry's touch is his to contest when his path over his reaction brings
  the ball into his reach (`SimCarryOptions.met_at_touch`, on the contest's
  own weights), and for a moment past it he has his leg for a ball going by
  him (`met_after`: a knock from 2.5 m passes its man just as he has
  reacted); and what a carry is charged for what follows is that same
  press term read where the touch leaves him (`SimDecision.carry_pressed`).
  The marker of the man a ball to feet is for goes with his man, and pays no
  reaction in its lane (`SimPassModel.marker_follows`).
  And every man in a lane is read where the run he is steering has him when
  he can first go for the ball, not where the velocity he had at the pick
  would (`SimPassModel.carried`, `lane_steered`): a man chasing the ball is
  running at the lane's own start. The forecast is `SimPlayer.steer_to` and
  `SimPlayer.locomote` over again at a coarser step; change either and
  change `_steer` or `_forecast` with it (`tests/test_carried.gd` plays the
  body beside the forecast). The chase's own lane question
  (`SimChase._add_lane_legs`) is asked of a man it is about to steer, and
  reads him on his velocity.
  And a man with a leg already on the ball's road has no run to make to it
  (`SimPassModel.station_reach`, `reach_stands`): the price of getting there
  never falls as he stands further off.

- **One strike, one reach and one error, in the option and in the act.** An
  option is gated on `SimStrikeModel.strike_range` of the longest ball of its
  kind and the act clamps on `strike_range` of `SimTouch.GROUND_RANGE` and
  `AIR_RANGE`: those are the same numbers (38 and 55 m), or a ball is struck
  short of its price (`SimTouch.reach_as_offered`). And the aim error is
  length as well as line in the air: the launch angle takes
  `ELEVATION_SHARE` of it, so whatever a moment adds to `aim_sigma` past the
  calm strike (`calm_sigma`, what the bench's long sigmas are struck at) the
  price adds to the ball's length (`with_aim_length`,
  `SimStrikeModel.long_reads_aim`). `./run.sh strike` reads both, with a
  fresh striker: a strike costs stamina and `aim_sigma` reads it.

- **The local control shortcut counts as the full rule counts.**
  `SimValueField.control_at_local` is `_control` over the men gathered by
  `begin_local`, for speed: each side's men within `PRUNE_SLACK` of its
  nearest, each run to within reach of the point (`time_to_reach`). A rule
  added to one goes into the other (`SimValueField.local_as_full`), or the
  men off the ball judge space by another rule than the passer does;
  `tests/test_value_field.gd` holds the two together on a played match.

- **The strike has a tick, and the readers read it.** A shot, a lofted
  ball, a cross, a pass to feet and every kicked restart are two-phase since
  2026-09-02: the decision plants him (`SimExecution.wind_up`) and the ball
  leaves at `SimPlayer.strike_at`, `SimTouch.windup_for` seconds later. That
  is one state on the body -- `strike_at` and `strike_act`, fired by
  `tick_windups`, held through `commit_move`'s planted mode, which runs a
  tick past the strike so the strike tick's step is the plant's and `fire`
  ends it -- never a timer per act, and nothing else may start a strike or decide again for a man in
  it. Inside the window the body runs to the spot, turns his hips onto the
  line by `SimStrikeModel.windup_turn` and no other rate (`plant_face`,
  `plant_turn`, landed on the strike tick) and brakes over the supporting
  leg (`plant_ticks`). The approach keeps the incoming velocity and uses
  bounded acceleration and braking; neither the plant nor the release may
  replace it. Locomotion runs before contacts, so an expiring plant stays
  committed until `fire` or cancellation releases it. The kick anim starts
  at the plant, with the view blending the backswing over the approach.
  The strike is priced on the
  body after that turn (`SimStrikeModel.faced_line`) and struck with it: a price
  read on the hips he had at the decision was the ball going where the
  body did not say. Everything that used to pretend a backlift reads the real one: the
  block's window is the wind-up plus the flight (`block_chance`, thrown on
  the plant and re-timed at the strike, never rolled twice), the keeper's
  clock runs through it (`SimKeeper.REACTION_SET`). The lane does not charge
  it: nothing sends a man into a lane before the strike and his reaction runs
  from it (`SimDuel.ball_news_age`), so the wind-up delays him exactly as much
  as the ball, and he is raced against the ball as it rolls to him
  (`SimPassModel.lane_survival`'s `speed`). The price and the act read one function: a
  window priced from a wind-up the strike does not take, or taken from one
  the price did not charge, is the drift above over again. A first-time
  strike has no wind-up, on purpose: its backlift was the flight, which
  `readiness` already counts.

- **A solved bent ball bows away from its push.** Every strike is solved to
  land on its aim with the spin in hand, so it leaves the boot out one side
  and bends back: the path lies on the side opposite the Magnus force.
  `SimBallistics.curl_bow` returned the force's side until 2026-09-27, validated
  against an unsolved pair of flights, and the bent lane and the bent shot's
  corridor were priced on the wrong side of the chord. `curl_accel` and
  `curl_swerve` are the push's side; `curl_bow` is the path's. Check a
  predictor against the ball the engine strikes, not a ball it never does.

- **A damp in the price is a claim about the act; check the act reads it.**
  `SimDecision._apply_set_damp` charged a pass up to half its chance in the
  first 0.8 s on the ball and nothing in the strike read `readiness`, so the
  quick pass went as well as the set one and was almost never chosen. And
  taking a damp off *some* kinds moves the choice between kinds: off the ball
  to feet alone, the midfielder in `through-ball` played the through ball
  48% against 98%. Passes are undamped; only shots keep the beat
  (`SimDecision._apply_set_damp`).

- **Price the ball that is struck, not the ball that is aimed.** Every strike
  carries an error the decision layer knows (`aim_sigma`, `long_sigma`), and a
  term that asks its question on the aimed line alone is certain where the
  ball is not: a defender 1.2 m off the aimed line was a near-certain leg and
  took the ball 55% of the time, three men at a half each multiplied to an
  eighth, and a lofted ball within seven metres of its aim counted as
  delivered while its man stood 7.6 m from where it came down. Average over
  the scatter, with every defender judged against the same struck line
  (`SimPassModel.lane_survival`'s `sigma`, `SimPassModel.landed`). A tolerance
  is a hit-or-miss answer to a question about *where*.

- **The chase for a pass is a leg, not a body.** A man plays a ball on the
  floor from `CONTROL_RANGE` off its line, so asking when he can stand on the
  path ranks the man in the lane behind everybody and sends him nowhere.
  `SimChase.leg_point`, for a pass in flight only: counted for every chase, it
  made each presser first to a carrier's rolled touch and shots fell by two
  fifths.

- **The bent lane is the chord plus an offset, and nothing tighter.**
  `SimPassModel.cut_chance` and `SimExecution.near_segment` price a curled ball by shifting the path
  `4*bow*u*(1-u)` sideways at each defender's station; the station and the local
  direction stay the chord's, a few degrees off on a real bend. The metres of
  offset are what move a leg in or out of reach and those are real; anything
  that needs the exact station or heading re-derives it rather than trusting
  this.

- **Two models of the same event drift apart unless something makes them agree.**
  `expected_goals` is calibrated against real shots; `SimOffBallTally.shot` decided where
  the ball went from an aim error nothing reconciled with it — five times the
  ground pass's, so the least accurate act in the engine was the one a footballer
  practises most. It showed up only as summed expected goals at three times the
  goals scored, which reads like finishing and is units.

- **A man who reaches the point before the ball is a man standing there, not a
  man in a race.** The ball into space floors every arrival at the ball's — right
  for a through ball, where the race is decided as it lands — and that levelled a
  full-back seven metres from the touchline, marker seven metres off, with any
  defender who could reach the spot by the time the ball did: `space` 0.46 for a
  ball football completes nine times in ten. `there_first` in `SimPassOptions.add_passes` hands
  that ball to the aimed model, where the defender pays `AIMED_STEP_IN`. The bench
  saw it first and nobody read it: `./run.sh control` row C had a sprinting
  receiver at 0.39 while 90% arrived.

- **A defender does not run to the line of a pass, he sticks a leg out.**
  Charging him the full locomotion cost of standing in the lane, when the first
  `CONTROL_RANGE` costs him nothing but his reaction, had a quarter of all passes
  played within a metre and a half of an opponent, completing at about 40%.

- **A gap is not a distance over the grass, and a gate written in one frame
  cannot test the other.** The knock past a man was gated at five metres of
  *gap*, which at 5 m/s is a twenty-one metre ball arriving four seconds later —
  so the engine's only take-on was a hoof into the corner wearing a take-on's
  name, and honest pricing gave it `succ 0.00`. Everything a knock has to clear
  — a defender, a touchline, a goalkeeper — is a distance over the grass, so the
  test belongs there: `carry_push_for` is the conversion and `BURST_CLEAR` is
  the test.

- **Price the man an act is *about* once.** The knock past a defender charged
  him in `_escape_value` as the race and again in `SimPassModel.lane_survival` as a leg in
  the lane. `control_at_time` had always taken him as its `ignore_id`; the third
  term missed the convention, and the double charge was `succ` 0.02 where one
  charge is 0.44. When a candidate names an opponent, check every term that
  walks the opponents. The ordinary carry had the same man three times for
  most of a year -- escape, landing and lane -- and was priced 0.55 for a
  touch kept 79%.

- **A carrier arrives at his own touch with the ball, so its landing is a ball
  to feet, not loose grass.** The neutral race gave every body half a second
  behind the play a third of a two-metre touch, which was men six metres off
  who could not reach it: `ctrl` 0.81 for a free man with nine metres in front
  of him. `control_at_pass` with himself as the receiver; the knock that
  outruns him is a ball into space for a named runner, and takes the through
  ball's clock.

- **The distance the ball runs before he plays it again is a third number, and
  it is not `carry_travel`.** That one answers "where would it be if he never
  touched it again", which is the *burst's* question -- not re-touching is what
  makes a burst a burst. Every other carry is re-taken as soon as the cooldown
  lapses and the ball is inside `CONTROL_RANGE`. Run against each other for the
  first time: `carry_travel` claims 11 m for a 1.08 m touch at a sprint, and
  `diagnose`'s own count of the ball at consecutive dribble touches in the same
  match says **0.55 m**. `touch_travel` is the honest one; `SimCarryModel.in_play_odds` and
  the probe horizon were both charging the long journey.

- **A touch size is a gap and a horizon is a distance over the grass**, and
  `SimCarryOptions.add_dribbles` had one expression standing for both. It only survived because
  the term that dominated it was the overstated `carry_travel`; corrected, the
  forward probe collapsed to two metres in front of the carrier's own feet.
  `CARRY_HORIZON_SECONDS` is the horizon, in his own running.

- **Risk belongs to the touch and reward belongs to the direction.** Reading
  both at the horizon meant asking `control_at_time` who owns grass six metres
  nearer the keeper than the ball was going: at twenty-two metres from goal with
  nobody within twenty metres, a forward carry came back at `success` 0.07 beside
  its own gain of 0.517. Score `success`, `escape` and the lane at the ball's
  landing; score `gain` and `loss` at the horizon.

- **A touch is sized by the men down its road as well as by the grass, and
  there are two sizes.** A touch stays inside his reach and is played again a
  stride on, or leaves it and is gone for several metres
  (`SimCarryModel.touch_travel`). `SimCarryOptions._reach_still_his` picks
  between the touch his pace asks for and the one under his foot. Searching
  for the biggest touch the price calls safe puts every touch on that step,
  where the price and the ball disagree as often as not.

- **Do not compare what two touches of different lengths risk by the
  second.** The challenge on a carrier (`SimDuel.take_chance`) is charged for
  as long as the touch takes, so a shorter touch always reads safer and has
  bought nothing: he is challenged again on the next. What sizes a touch
  reads only where the ball goes.

- **A ball met out of its carrier's reach is not a contest.** The contact
  rules settle a ball between the men who can reach it
  (`SimDuel.resolve_contacts`); a touch past the edge of his reach leaves one
  man there. `SimCarryOptions.met_first` charges the contest's share only
  while the carrier is still on the ball.

- **The distance a carrier *looks* and the distance he *knocks it* are two
  numbers.** Sizing the probe off the touch makes the risk model as short-sighted
  as the touch: a jogging carrier asks about the grass 1.5 m ahead, where there is
  never a defender and never a touchline. `carry_room` and `close_control` say how
  far a direction can be pursued; that is the horizon, and the touch is a step
  along it. Related: ask `SimCarryModel.in_play_odds` about the carry he *wanted*, not the one
  the touchline already cut down, or the protection collapses to the shortening.

## The touch and the ball

- **The man chasing his own knock accelerates, and a model that reads his pace
  now is not the man.** `carry_travel` and `carry_time` were the sprint's
  closed form, exact at top speed and a fiction at a jog: a man at 3.5 m/s who
  pushed it six metres was modelled running fifteen metres for 4.2 s to reach
  it, when his legs have him on it in two, and every term priced at the end of
  the knock was charged for the longer journey. `_meet_ball` solves the meeting
  under the body's own law (`SimValueField.ground_in`), and `carry_push_for`
  inverts it by halving. The same rule as the predictor's: the model of the man
  is the man.

- **The distance a carry needs is the ball's catch-up distance, not its roll to a
  stop.** Three lengths are easy to confuse: where the touch puts the ball
  relative to the carrier (far too short), where it would stop rolling (far too
  long — he catches this one), and the ground it covers until it has slowed to his
  pace, which is the one that matters. At a sprint that is 15 m against 27, and
  charging the larger took nearly every forward touch in the attacking half off
  the table.

- **The room a carry has ends at the goalkeeper, not at the paint.** `run_room`
  measures to the line, and on a run at goal the line is the wrong end of it: a
  ball knocked that way comes to rest in his hands twenty metres early. Measured,
  that was `1v1-clear` played as a single 6.4 m knock from thirty metres out —
  the ball ran 24 m untouched, the keeper collected it, and it was the carrier's
  only touch of the situation. `SimCarryModel.keeper_room` is the race for the
  ball's resting place, and it is confined to the area his hands work in: outside
  the box a ball at rest is nobody's in particular, and a rule that forgot to say
  so would ban the forward carry.

- **A ball in a goalkeeper's hands is not a loose ball, and only one place could
  say so.** `SimDuel.resolve_contacts` skips keepers as contenders and then
  contested the ball at his chest like any other, so the striker he had just
  taken it from stood over it and took it back. The general form: skipping the
  *player* is not the same as skipping the *ball he has*.

- **A carry's ball is not struck from rest, and two things followed from
  pretending it was.** `SimTouch.dribble` sized the strike to open a *further*
  `ahead` on top of wherever the ball already lay — and a carrier's ball is never
  at his feet, it is most of a metre in front, because that is where his last
  touch put it. And `SimStrikeModel.perturb` scaled the *whole* velocity, which for a carry is
  mostly the momentum the ball already shares with a running man. At 8.8 m/s the
  gap he wants is worth **0.93 m/s** of relative speed and a twenty per cent
  mis-hit on the total is **1.95** — the error was twice the intent, so the size
  of a carry was decided by the draw. Measured, the longest a ball ran between
  two touches of one carry was **16.8 m**; fixed, 4.3. `dribble_opening` is the
  first, and striking `along + delta * weight` is the second. Elsewhere
  `SimStrikeModel.perturb` is right: a pass, a shot and a clearance really are struck from
  nothing.

- **A settling touch is a check, and a sprinting man cannot make one.**
  `SimTouch.settle` leaves the ball about a metre away *measured against the
  grass*, with none of his pace on it — and he keeps all of his. Nothing priced
  the overrun: the hold read `success` 0.90 for a man doing nine metres a second,
  and measured he settled it at 9.1 m/s, the ball left his foot at 3.0, and it
  was 1.3 m *behind* him a quarter of a second later. The distance he needs to
  pull up in is his own, `v² / 2a`; when that is longer than where the ball comes
  to rest he runs past it. An *arriving* ball is exempt — that is
  `SimReceive.first_touch`, a cushion that leaves pace on the ball.

- **The goalkeeper coming out is not a body in your lane.** `_carry_pace` counts
  opponents in the carrier's lane and withdraws his pace floor as they fill it,
  which is right for a defender and exactly backwards for a keeper: measured, a
  striker through on goal was capped at 8.05 and walked down to **5.06** as the
  keeper advanced, decelerating while the ball ran on at 6.3 — so the gap grew
  and the keeper collected it. `SimMovement.contest_pace` cannot cover this either; it is
  guarded to a ball nobody has, and this one is still his.

- **A race solved in closed form cannot see the other man's velocity.**
  `keeper_room`'s arithmetic assumed a keeper starting from rest, so a knock it
  said was won by three metres was collected by an onrushing one. Solve it by
  bisection against `SimValueField.time_to_arrive`, which is the function every
  other race in the engine is settled by.

- **A hard room test is the wrong shape for a line you are running beside.** It
  is right for one you run *at*. A winger up the touchline has all the grass in
  the world along his direction and none beside it, and what puts that touch out
  is the aim error — so price it in `success` and the softmax turns him infield on
  its own. Shortening the touch instead is worse than nothing: he stays beside the
  line longer.

- **A reach wider than the body hides where the body stands.** A header was
  taken anywhere inside 1.4 m of his centre, so a man waiting where the ball
  would reach his chest headed it on the way past, a metre before it got to
  him, and nothing in the movement had to put a head under a ball. Given the
  reach a neck has, the same men took it on the chest: 24 headers in 24
  `cross-open` trials became 2. The reach was doing the movement's work,
  and both had to change together: he is sent to where the ball comes into
  his head's reach (`SimMovement.intercept_at`, `SimChase.leg_point`), and
  he watches it in (`SimMovement.orient_receiver`). Before narrowing a
  contact rule, read who was standing where when it fired.

- **A contest read on one tick is a race to that tick.** Contact is asked
  every tick of who is within reach of the ball, and the first man in
  reach plays it that tick. With a reach of a head, 0.8 m, and a ball
  moving a third of a metre a tick, two men were almost never in reach
  together, so a duel in the air was the first man along the ball's way
  taking it alone: 16 of 179 headers were a duel, and the man up a moment
  later out-leapt the one who headed it in 60% of the close ones. A contest
  is between everyone who could be on the ball within the time the act
  takes (`SimDuel._add_late_in_the_air`, `SimAerial.duel_join`). The
  narrower a reach is made, the more a per-tick rule has to ask who is
  coming.

- **A flight asked for without the leg is a ball struck harder than a leg
  can.** A lofted ball is solved for the flight it is asked
  (`SimBallistics.solve_lofted`), and the flights were functions of the
  distance alone, so a 40 m cross asked for in 1.8 s left at 32 m/s and a
  far-post corner at 45, where the hardest shot there is leaves at 27.
  Nothing between the option and the ball asked what the strike cost the
  man. The bound is his leg's (`SimStrikeModel.boot_speed`, the boot behind
  his hardest shot), and three places read it and have to agree: the flight
  an option is priced with (`strikable_flight`, so the cross on the list is
  the cross he can strike), the flight the act solves
  (`SimTouch.lofted_pass`), and the ball that leaves once its error is
  drawn (`struck`: the error cannot add to a leg giving all it has, as for
  the neck). A ball past the furthest his pace carries is not an option,
  and a restart that sends one anyway comes down short. A new kind of
  struck ball goes through `struck`, and a new flight through
  `strikable_flight`.

- **A price may not have the body do what the movement does not.** The
  header's pace is his head's on top of his own run, and the cross was
  priced with the run that would have him arrive as the ball drops. He goes
  as fast as he can and waits: at a header at goal his body moves into the
  ball at 0.1 m/s at the median. The priced header was worth twice the one
  played, and the man at the byline crossed first in 35 of 40 trials where
  he had in 8. Read the body's state at the act (`tools/header_drill.sh`'s
  `into`) before pricing with it.

- **An error drawn on the ball's velocity is an error on the touch only when
  the ball was still.** A glance changes a 14 m/s ball by under 1 m/s; the
  header's weight error, a factor on the whole velocity, slowed that ball by
  a tenth, and the push that does that comes off the back of his head. Draw
  the error on what the body gave the ball (`SimAerial._glance`), or bound it
  by what the body can give (`SimTouch.header`'s `top`).

- **A fallback act carries the whole weight of the branch that has no other
  answer.** `SimAerial.play` offered three headers and used the defender's one --
  `head_clear`, aimed at the far goal and wide -- for every man who found no
  teammate to head it to. Measured, that was `aerial`: 25 duels won, 25 headers,
  **25 losses**, every one of them a clearance played by a striker in the
  opposition half. Read what the last `return` in a decision does before reading
  what the branches above it are worth.

- **The lofted solver's descent test must use a height the ball can reach.**
  Testing against y = 0 never fires, so the solver "corrects" every cross into a
  flat drive.

- **A solver that takes spin has to correct sideways as well as along the line.**
  `solve_lofted` iterated on how far the ball got and how long it took, both
  measured along the straight line to the target, and a curled ball's whole point
  is that it does not travel down that line. So every bend the game put on a ball
  was a bend *away* from where it was aimed: measured, 1.5 m off at the engine's
  old cross curl and six metres off at a footballer's. The fix is a yaw on the
  launch, iterated like the other two -- in both solvers. `solve_direct` had the
  same hole; it was closed before the bent shot went in, which is the day it
  would have bitten.

- **A closed form of the ball is a model of a strike the touch may not make.**
  The ground pass was priced off a slide-then-roll formula for a spinless flat
  ball, and the touch strikes a backspun roller or a skimming drive. Measured
  2026-09-01, the priced journey was 5-17% long over 15-40 m and 8-11% short
  on a slow roller, and `SimPassModel.pass_success` prices every interception off it.
  `SimBallistics` now reads the four ground predictors off a table of the
  engine's own strike, integrated once per surface; change `drive_loft`,
  `drive_backspin` or the integrator and the table follows. Add a predictor of
  the ball by integrating the ball, or by proving in a test that the closed
  form matches it -- `test_ball` does both.

- **Inverting a roll distance means inverting the square.** Travel goes as the
  square of launch speed, so scaling a knock by `room / travel` does not make the
  ball fit the room — it cleared a 5 m knock that left the ball rolling 28 m. The
  launch speed that stops the ball on the line is `sqrt(2 * decel * room)`.

- **A recovery that zeroes a man's velocity is a different act from the one it is
  named for.** Losing a duel set `recovery_ticks`, and that branch braked at
  *twice* his maximum deceleration with no steering — a carrier at 3.0 m/s went to
  **0.0 in three tenths of a second**, and with `SimDuel`'s 0.55–1.1 s touch
  lockout on top he could not play the ball he still owned while it rolled two
  metres off him. That is the "ball runs away from the player" the owner watched,
  and it fires on every lost duel in the match, not just in a one-on-one.
  Off balance is not stopped: `SimPlayer.RECOVERY_BRAKE`.

- **A predictor of the man is the man, or it is the ball bug over again.**
  `SimValueField.time_to_arrive` settles every race in the engine, and
  `reach_in` aims every ball into a run; both solve the law `SimPlayer.locomote`
  integrates -- acceleration off the mark falling linearly to nothing at top
  speed, `SimPlayer.accel_at`. Change the body's law and change theirs;
  `test_locomotion` holds them to it. The body itself went to that law on
  2026-09-01, with braking cut from 7-15 m/s^2 to 5.5-8: a constant push to
  top speed had every player there in 1.5 s and 7 m, and the brakes stopped him
  from a sprint in 3.5 m, so the overrun the turn model is built on was mostly
  erased before it could show.

- **The body is its own state, and the predictor keeps the velocity's view.**
  `SimPlayer.facing` is the hips; `look_target` holds them off the run and
  `body_slaved` is the latch: slaved with no look or above `STRAFE_SHARE` of top
  speed, released only below `STRAFE_SHARE * STRAFE_RELEASE`. The latch is not
  optional -- a desired speed on the threshold flips the body every tick
  (`SimMovement.contest_pace`, `_press_side`, the same medicine) -- and a slaved run is
  bit-identical to a run with no body at all, so a chase is never slowed by a
  look. `time_to_arrive` and `reach_in` stay the velocity's view: a slaved
  runner is nearly everyone and they are exact for him, and a side-on start
  costs a hip turn the test bounds rather than a term the predictor fits.
  Where a look is set, it ends: `SimMovement.recompute_target` clears it every cadence,
  the receiver's ends at his touch (a carrier held on his receiving look was
  capped to a shuffle), and a restart clears it because a restart is a fact.
  The strike's run-up is the pace *along* the hips (`SimStrikeModel.drive_of`), one
  helper for `momentum_of` and `strike_scale` so the two cannot drift.

- **A body off its feet is not steered, and one state says so.** The block's
  lunge was a `move_target` under the ordinary steering, the dive was an
  animation over a keeper still walked to his station, and the owner watched a
  slide change direction and a keeper turn in the air, then a fouled man slide
  about face down. `SimPlayer.commit_move` is the one entry -- the slide, the
  dive, the leap, the fall -- and `locomote` reads
  `commit_ticks` before anything else; it holds `recovery_ticks` for the whole
  of it, so every reader that skips a man on the floor skips a man in the air.
  Do not add a per-act freeze beside it, and do not have an act steer a body
  it has thrown: what steering a committed man wants is thrown away. Nor does
  the soft separation push a man on the floor (`SimPlayer.down`): the fouler
  stands on the man he fouled, and shoving him clear each tick slid him about
  the turf until he got up.

- **`TURN_COMMIT` needs its `TURN_PIVOT` guard or locomotion deadlocks**, and
  silently. A stationary man facing the wrong way may not accelerate until he has
  turned; `vel` is `new_dir * cur_speed`, so a speed of zero cannot express a
  turn, and `facing` is only written while moving. Mean speed fell from 2.4 m/s to
  0.6 and every other number still looked like a match.

- **A correct constraint layered on a broken controller composes badly.** Capping
  turn rate by lateral grip is right in itself and made the swing worse on a
  controller that re-accelerated mid-turn. Fix the controller first.

- **A ball is under control by the pace it meets him at, not the pace it has.**
  `SimDecision._generate` called a ball that was not his uncontrolled above
  5 m/s over the grass, so one rolling at 4 toward a man running at it at 3.5
  got a set strike with a wind-up and ran through him inside it. The closing
  pace is `SimTouch.first_time_incoming`, the one the first-time aim is
  already priced on.

- **A strike needs the ball where the leg is, at the tick it is struck.**
  The wind-up plans where he and the ball will be, and neither has to be
  there: his momentum carries him past his spot, or the ball is laid off
  from where he stands with the line across his body. `tick_windups` asked
  only for distance, so he struck balls behind his own hips. The hips' turn
  is held to what keeps the ball in his leg's arc, read every tick off where
  the two will be (`SimExecution.turn_in_reach`), and a ball outside the arc
  at the strike is not struck (`in_strike_reach`). Anything queued for later
  checks the body's geometry when it fires, not when it was queued.

- **A fallback rule written for one situation is reached from another.**
  `SimReceiving.meet`'s last branch, the earliest sample he can reach at all,
  is the loose-ball rule. A pass to feet falls into it in its last quarter
  second, when no sample has the margin left, and the earliest reachable
  sample is then where the ball has slowed, ten metres past him: he turned
  and ran from a ball at his feet. When a branch is the else of several
  tests, ask which states arrive there, not which one it was written for.

- **A bisector has no direction when its two ends are opposite.**
  `SimMovement.orient_receiver` opens the receiver half-way between the ball
  and the goal and returned with no look when they were on one line through
  him, which is every pass straight up the pitch. With no look his hips
  followed his last step. A rule built on a sum of two directions needs its
  answer for the case they cancel.

- **The same-side rule is for a loose ball, and a carry is not one.** The
  nearest man who can touch takes it, and the man who touched it last cannot
  for the length of his cooldown, so a mate in reach played the ball off a
  carrier's feet between two touches. The ball belongs to the man whose
  keeping touch it was while it is inside his reach (`SimDuel.mate_has_it`).

- **A throw is not a kick with a different name.** The throw-in borrowed the
  lofted pass and with it the hips' facing penalty, the weaker foot, a kick's
  upward launch and a flight chosen for a struck ball. `SimTouch.is_thrown`
  already said none of the feet's facts apply; what borrows a primitive
  takes every term in it, so read them all.

- **The same code at another step is another ball.** The forecast and the
  solvers called `SimBall.integrate` at 1/30 s and the match at 1/60. Semi-
  implicit Euler under drag does not land in the same place at two steps:
  0.1 m apart after a second, and a shot solved to pass under the bar went
  4-19 cm over the height asked. Anything that claims to know where the
  ball goes steps it as the match does (`SimTrajectory.advance`,
  `SimBallistics._h`), and tests fly their truth at `SimConsts.DT`.

- **The air does not stop at the grass.** Drag was in `_flight_step` and not
  in `_ground_step`, so a ball rolling at 20 m/s shed less than the same
  ball a hand above the turf, and a firm pass ran half as far again as it
  should. In the ground step the slip is read before the drag is taken:
  drag slows the ball and not its spin, and read after, a rolling ball
  counted as sliding every tick and was pushed back up to its spin's pace.

- **A constant in `v2 / 2a` is a model of the ball.** The knock, the carry,
  the dummy, the first touch's drift and the rolling forecast each had the
  rolling ball as a constant deceleration written out. When the ball's law
  changed, each was a second ball. They read `SimBallistics.roll_curve`,
  which is the rolling step run once and kept, and a test rolls a ball
  beside it.

- **The goal frame is in the ball's step, not the match's.** So the forecast
  has it for nothing, a keeper reads a ball coming back off a post, and a
  clone carries it. Balls that are a question rather than a flight (a
  solver's trial launch, a price, the keeper's long read of a shot) set
  `meets_frame` false and fly in free air: a launch solved through a post
  is the launch that reaches the point. `SimEnv.duplicate_env` leaves the
  goals behind for the same reason. A rolling ball's forecast is a straight
  line off the curve, so near a frame it is stepped instead.

- **With a frame standing, a goal is judged at the back of the frame.**
  "The whole ball over the line" was read where the ball was a ball's
  width past it; a ball across the goal inside the far post is behind that
  post by then, and was given out. `SimMatch._where_over` traces it back to
  the line.

- **The sim's frame is the frame drawn.** The view's posts are thicker than
  a regulation post, on purpose. A sim frame at regulation width under them
  has the ball pass through paint the eye can see, so there is one radius,
  `SimConsts.GOAL_FRAME_RADIUS`, and the view builds from it.

## The value field

- **Pitch control has to count everybody who can get there, not the fastest man
  on each side.** Comparing the two best arrival times cannot see a crowd at all:
  one defender near a point and five come back identical. `SimValueField._control`
  weighs everyone by how far behind the earliest arrival they are — a strict
  generalisation, collapsing to the old logistic with one man per side — and it is
  where a long ball into a packed box gets priced properly.

## Restarts, shape and the keeper

- **A restart taker has to be placed comfortably inside `CONTROL_RANGE`, not on
  it.** Stood at the boundary he arrives, stops, and never becomes ready, so every
  free kick sat for the full eight-second timeout and was then taken by
  teleporting him onto the ball.

- **A station is bounded across the pitch as well as along it, and the plan
  says where.** The formation's width, the build-up's split and the slide
  with the ball are each sound and add up to a point past the touchline;
  the outlet a wide man holds had a margin of its own. One margin for every
  rule that stands a man somewhere (`SimShape.in_from_touchline`), let down
  for the back line building out, and a run is not bound by it.

- **The shape slides with the ball, and a dead ball is somewhere no shape should
  slide to.** A goal kick put the back four on the goal line they were defending.
  Restarts pass `SimSetPiece.RESTART_SHAPE_DEPTH`, and the keeper is not an
  outfielder — he takes `SimKeeper.station` instead.

- **A ball leaving the keeper's hands is his until it has left them**
  (`SimKeeper.releasing`, Law 12). Nobody may play it or block it within
  `RELEASE_CLEAR` of him. Without it a forward who stood beside the keeper
  since the catch headed the throw on the tick it left the hand, 7% of all
  goals. Anything new that lets a man touch the ball asks it too.

- **A restart is in play before it is struck.** `SimSetPiece.release` sets
  `in_play` and then strikes, so nothing at the strike can tell a restart
  from open play by `in_play`; `ctx.restart_kind` is still set and can. The
  offside exemption for a throw-in, a goal kick and a corner reads it
  (`SimReferee.on_pass`).

- **A keeper carrying the ball needs a limit on the destination, not the step.**
  The target is recomputed every tick from where he now is, so `pos + forward * 6`
  walks him upfield for as long as he holds it.

## Presentation

- **Foot constraints follow the simulated strike.** The snapshot carries the
  plant tick, contact position and strike direction through the follow-through.
  A cancelled plant clears them; an instant touch has no planted-foot lock.
  Solve the legs after posing, clamp their reach, and release the supporting
  foot into the next step. Joint corrections never move the simulated player
  or ball. Use the rig's own ankle height and scale when meeting the grass.

- **The pose drawn at a contact is the one before it.** A named pose that
  starts at the touch is cross-faded in from the last frame
  (`SimMatchView3D._fade`), so its first frame is never seen as written: at
  the header the figure is drawn as the leap's last frame left it. What has
  to be true at the contact -- the head on the ball -- has to be true of the
  anticipation (`_pose_aerial`), and the anticipation has to be told the
  right tick.

- **What the snapshot says is coming is said of the ball as the snapshot has
  it.** The tick's shared forecast is made before the ball moves, so read
  from `write_snapshot` its times are a tick late; it is sampled every other
  tick, so "the first sample in his reach" names a later tick on every other
  one; and it starts a sample ahead, so a ball in his reach now was told as
  two ticks off. Together the header came with the leap still rising and the
  body arched back (`SimMatch._write_aerial_forecast`, `_ball_in`).

- **A length read off the figure is in metres only after its scale.** A man
  is the figure scaled to his height; joint positions are in the figure's
  own units. `_head_height` added the two unscaled and a short man's head
  was read 8 cm over where it is drawn.

- **Never set one component of a `Node3D.rotation`.** It is a read-modify-write,
  and Godot decomposes Euler angles with the pitch folded into ±90°, so the next
  component write builds a wholly different orientation. Arms raised overhead came
  back as `(0.29, π, π)` and goals were celebrated with the arms hanging down.
  Write whole vectors.

- **Anything the pose layer measures over time is measured in seconds, never in
  frames.** Two measurements were quietly using the old ten-frame quantum as their
  filter, and both collapse when the same code plays smoothly.

- **A pose has to read in the plane the camera watches from.** Play is seen
  roughly in profile, so a celebration spread sideways foreshortens to a stub, and
  it has to clear a head wider than the arms are long.

## Tests

- **A test that builds the engine's state by hand tests the hand.**
  `test_box_handshake` set `strike_act` to the candidate itself, the reader
  it tested read it that way, and the engine writes the candidate under
  `strike_act["c"]`: the branch passed its test and never fired in a match.
  Build state through the function the engine builds it with
  (`SimExecution.wind_up`), and count the arm in a match once (link 0,
  `docs/DIAGNOSTICS.md`).

## Four traps that are the same shape

**A per-tick probability is a roll until it succeeds.** `SimKeeper._try_gather`
catches with probability `handled` — about 0.14 for a shot at 25 m/s — asked
*every tick the ball is within 1.45 m*. A ball crossing that radius spends about
seven ticks inside it, and `1 - 0.86^7` is 65%. The number in the expression is
not the number the mechanic produces; the dwell time decides, and the dwell time
is usually an accident. The same shape as the swarm guard and the challenge commit
roll. What made it hard to see is that the carefully modelled keeper sits right
beside it and is bypassed.

**A factor with no spread is a constant, whatever it is named.**
`SimPassModel.pass_success` charged a 14% discount for the receiver's first touch. It reads
like a probability — attribute-driven, varies by receiver, real football meaning —
and it could not decide a single ball, because a pass here completes when a
teammate *reaches* it. Neither the mean nor the calibration can see this. What
sees it is each factor's mean on the balls that arrived beside its mean on the
ones that did not: `control` read 0.86 against 0.85, `in time` 0.96 against 0.99.
**A term is a model only if the balls it liked did better.** If it did not
separate them, its value is a coefficient.

**A model of the engine is not checked by anything the engine prints.**
`SimStrikeModel.execution_accuracy` is the decision layer's estimate of `SimTouch`'s own
strike, and they had drifted apart three ways at once: different base sigma,
different weight sigma, and a linear weight-to-range map where range goes as the
square. The engine believed it could drop a thirty-metre ball inside seven metres
84% of the time; it does it 33%. Nothing a match prints could have found it — a
diagnose measures what the ball did, a calibration measures a model against an
outcome, and neither measures a model against *the thing it is a model of*. What
finds it is a bench that runs both: `./run.sh strike`. **The general form: any
function whose name is a claim about another function is unchecked until something
runs both.** Look for the pattern in the name.

**And when the bench exists, believe it over the derivation.** A closed form that
reproduced the measured total at two of three distances was still wrong: cutting
the elevation error to a third moved the real ball by 7% where the formula said
60%. A sum that matches is not a split that matches.

## Words that are not synonyms

**Pressure and challenge.** Pressure is company; challenge is a man arriving to
take it off you. A diagnostic bucketed on pressure calls the tailgated carrier
*free*.

**A carry and a hold.** Both are `dribble` touches in the log and they are
opposite acts: one covers ground, one refuses to.

**Horizon and reach.** The distance a carry's direction is *judged* over, against
the distance the ball is *knocked*. Two numbers, deliberately.

**`ahead` and how far the ball travels.** `ahead` is the gap struck open against a
man who keeps running; the ball's own journey is two or three times that. Every
touchline bug in this engine's history was a check of the room against the first.

**At his feet and near him.** A ball within a dribbler's reach of a man over
the grass may be three metres over his head. `SimMovement.at_his_feet` asks
both, and every test of "he has it" goes through it: over the grass alone,
a clearing header was carried by the man who headed it, and the man going
for the drop jockeyed him.

**A body and an option.** Counting teammates near the ball says nothing about
whether there is a pass on.

**Completed and good.** A side that rolls every ball back to its centre halves
completes 95% of them and has done nothing. `xT gained` is the honest measure.
