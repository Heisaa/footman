# Proposal: honest prices

**Status: planned, 2026-10-22. A side mission beside `docs/BACKLOG.md`,
*Management*. Paused with it since 2026-12-06: `docs/PLAN_MATCH.md` takes the
blockers' price and step 6, the rest waits.** Tests and benchmarks may get worse while it runs; every step is
a commit on its own branch, `honest-prices`. If the whole mission leads
nowhere, the branch is dropped. When it is built, it moves to `PLAN.md` and
this file goes.

The man on the ball chooses by price. Where a price is wrong, the engine has
grown a multiplier to make the outcome come out right, and the multiplier is
the same for every side and every player. Each one is a place where neither the
plan nor the squad can make a difference. This mission takes them out and
builds the price they were standing in for.

## The rule

**Every option is priced in one currency, expected goals in the format being
played, by the models that resolve its act.** A prior belongs to a plan
(`SimTactics`) or a player (his attributes), never to the engine. A constant
that exists to make the outcome come out right without a model behind it is
the thing being removed.

The format is real: a match is nine minutes and averages about 3.5 goals
(`docs/THE_FORMAT.md`; `DECISIONS.md`, *the compressed match is fitted to a
scoreline*). The fit stays, but it changes what the act does (the strike, the
keeper), which every price then reads. It never changes the price on top of the
act. Prices already read the act's fit (`SimShotOptions.shot_from_act`), so a
multiplier on the price counts the format twice.

## What masks skill and tactics now, measured

From `diagnose --ablate` (press v press, block v block, seed 1, 20 minutes, 111
and 119 decisions: the share of picks that flip with one term neutralised) and
the `_attack.gd` drills (`docs/BACKLOG.md`, Management 3, *Penetration*).

1. **The possession value drowns the plan.** `possession_value` flips 43-48% of
   picks; the plan's own levers flip `retention_bias` 2.5% and 11.7%,
   `risk_weight` 3.4% and 2.7%, `territory_weight` 1.7% and 1.8%,
   `direct_bias` 0.9% and 0%, `future_discount` 0.8% and 0%. Every plan lever
   multiplies the positional part of an option; the possession value is added
   after it, and in midfield it is about thirteen times that part
   (`SimDecision.hold_score`'s note). At `value_scale` 4 it is about four times
   what possessions there go on to make (0.104 at halfway against 0.012-0.033,
   `tools/_attack_value_probe.gd`). Near their box it is about right (0.18).
2. **The shot appetite** (`SimMatchConfig.shot_appetite_at`, about 5.7x on any
   chance over 0.10 inside 16 m). It multiplies the shot, the chip, the carry
   toward a shot and the ball into the box for a mate's shot. Its own note says
   it counts the fit twice. It was hiding two faults, now behind switches:
   - the keeper frozen in a delayed price (`SimShotOptions.keeper_moves`);
   - a missed shot charged as a counter-attack (`SimDecision.shot_restart`).
   And one not yet fixed: with honest keepers the winger at the byline shoots
   into the bodies (44-46% blocked, priced 0.34, scoring 0.21), so the price of
   a shot from the angle against the bodies is wrong.
3. **The pass-length prior** (`SimPassOptions`, `1 / (1 + d * 0.21 *
   length_tax)` and `SimTempo.length_scale`). It is football's distribution of
   pass lengths applied as a cost, the same curve for every side; the plan's
   `length_tax` only bends it. The presets do not separate on pass length (18.6
   m both, at every depth, `tools/_plan_fingerprint_probe.gd`).
4. **The format's straighter strike.** Aim error is scaled to about 0.42 at
   10x (`SHOT_SIGMA_URGENT`). Inside the box nearly every priced shot reads on
   target at 0.98-1.00, so finishing has almost nothing left to decide there.
   Not yet measured by attribute.
5. **The format's weaker keeper** (`KEEPER_SAVE_URGENT`, `KEEPER_REACH_URGENT`,
   about x0.8 and x0.83). Keeper quality has less room to show. Under
   it, the keeper himself is the earliest model in the engine, and every
   shot's price reads him (`SimKeeper.beaten_chance`, `priced_stand`): an
   honest price for a wrong keeper is still a wrong price. Step 1 makes him a
   model worth pricing against before the shot is priced on him.
6. **Flat penalties for prices that flatter themselves**: `THROUGH_BALL_BIAS`
   0.55 (since deleted, never read), `LOFTED_BIAS` 0.3-0.6, `SQUARE_CONVERT` 0.6, `CARRY_SHOT_CONVERT` 0.9,
   the hold and take-down priors. Each stands in for a part of the act the price
   does not model, the same for a good passer and a bad one. Most flip few
   picks now; each is audited, not assumed.

Skill already shows, but in the wrong places. A 1.0 side beat a 0.6 side 123
goals to 20 over thirty matches (`_goal_story_probe.gd`, the baseline), and
quality "shows in ball control, not in chance creation" (`docs/STATUS.md`).
`PLAN.md` §11.3's 60-70% for a stronger squad is not a requirement here (owner):
once the football is good, the game's range of squad quality is set to give
the spread wanted, and no side in the real game will be 1.0. The aim is not
more or less skill. It is each attribute deciding its own act, and tactics
deciding which acts get played.

## How we know it worked

Instruments first, read before and after every step. The baseline is taken at
the step 0 commit.

- **Tactics.** `diagnose --ablate` on press, block and balanced: each plan
  lever flips a share of picks within a few times of the largest engine term
  (`docs/INVARIANTS.md`: *a plan's prior has to sit among the terms that
  decide*). `tools/_plan_fingerprint_probe.gd`: the presets separate on more of
  its columns, pass length and passes a spell among them. `test_tactics`
  `_plans_change_the_ball_played` passes.

  Where it stands (seed 1, twenty minutes, each plan against itself): the
  plan's levers flip `retention_bias` 6.6% and 13.6% of picks (press,
  block), `risk_weight` 8.2% and 6.1%, `territory_weight` 9.8% and 9.8%,
  `future_discount` 11.5% and 3.0%, `direct_bias` 3.3% and 0%, against the
  baseline's 0-12%, mostly under 3%. The ball's worth still flips 36-53%,
  but it is the measured currency now, not a prior on it; beside it the
  engine's other terms flip 5-39%. Press against block (eight matches of
  thirty minutes, `_plan_fingerprint_probe.gd`) separates on the shape (back
  line 50 against 25 m, t 8), where the ball is won (62 against 36 m),
  forward per pass (5.0 against 1.8 m), the through ball (17% against 7%)
  and shots (3.6 against 0.8); not on pass length (17.0 against 16.9 m) or
  passes a spell (1.79 against 1.87).
- **Skill.** For each attribute, a drill holding everything else fixed and
  changing it alone (finishing in `_long_shot_drill.gd` and the `_attack.gd`
  rows, passing and vision in `_lane_drill.gd`, first touch in `_keepball.gd`):
  the act it names moves visibly; the keeper's (reflexes, handling, agility,
  positioning, command) in the one-on-one and shot rows of `_attack.gd` and
  in `_long_shot_drill.gd`. The quality ladder (1.0 v 0.6) is read, not held.
- **Prices.** In every drill, price against outcome by row (`_attack.gd` prints
  both): no row priced far from what it scores.
- **The format.** Goals a match are read, not held. They are refit once, in
  step 6.
- **The eye.** Reels of the moments each step changes (`clips-as-moment-reels`):
  one-on-ones, cut-backs, the press against the block.

## The steps

Each step is built behind switches first (`--exp`, bit-identical off), read in
drills, then turned on and committed with `./run.sh record-golden`. A step that
makes the football worse to the eye is reverted, whatever its numbers.

0. **Baseline.** Commit the switches built so far (`keeper_moves`,
   `shot_restart`, `shot_when_met`, `tools/_box_chain_probe.gd`), branch, and
   save every instrument above as the baseline (`scenario --checks --save`, the
   ablation tables, the drill rows, the fingerprint probe).
1. **The keeper, a model worth pricing against.** First find what is wrong,
   by eye and in drills, not by goals: reels of his saves, dives and
   positions in the one-on-ones, the long shot and the cut-back, at
   `clock_rate` 10 with the format's fit off (`--urgency 0`) so the keeper
   seen is the model, not the fit. Then fix the act part by part (where he
   stands, when he sets, how far he reaches, what he holds), each part read
   by the attribute that should own it. His positioning is in it (the arc,
   the angle, the set, the start for a cross, the recovery), and so are the
   moves he needs to read as a keeper (owner): the set stance, the shuffle
   along his line, dives low and high, the collapse and the scoop, the high
   catch and the claim, the tip and the parry, the spread at a man's feet,
   the get-up, the punt and the roll. Then make the price's keeper the
   act's: `priced_stand` is where he gets to, `beaten_chance` is what he
   keeps out, checked against the drill shot by shot. Done when a 1.0 keeper
   and a 0.6 keeper visibly differ, and the price's keeper beats what the
   act's does. The format's fit on him stays until step 6.

   Where it stands. Built and on: the dive as a body (`SimKeeper.honest_dive`:
   arm, push and flight by agility, the reaction by reflexes less a read of
   the plant by awareness, a hand on the ball by how much hand, handling for
   the hold, a keeper caught moving loses the time to stop), the station as
   positioning (`honest_station`: the angle's halving line, a misjudgement by
   positioning, the depth his own model leaves least open, the set on the
   read, going back for a ball over him), and the get-up (`get_up`).
   A shot dropping where he can claim it he goes to meet, and a ball over
   his own head costs him no dive (`_lifted`). His body is a body from the
   strike, and close to the man he spreads, by positioning (`body_blocks`).
   Struck at, he holds where he is until he has reacted (`still_on_strike`);
   with time to set he steps to where he reads the ball passing him, not to
   where it would cross his line (`meets_path`); and he goes for it where he
   has most reach to spare, not where it is nearest (`best_approach`).
   `tools/_keeper_drill.gd` reads it. Against the shot the engine chooses
   (striker 0.75), a 0.6 and a 1.0 keeper keep 0.58 and 0.74 from 6-10 m,
   0.67 and 0.86 from 11-17 m, 0.75 and 0.85 from 17-23 m, 0.78 and 0.86
   from 24-32 m, 0.64 and 0.77 from a tight angle. The price's keeper
   is the act's response run on the forecast of the ball priced
   (`priced_by_forecast`): the ball's own flight to the line, through his
   body anywhere along it, his recovery under one going over him, his claim
   of one coming down in front of him, else where along it he has most reach
   to spare after his reaction, the bend he misreads, his reach there and the
   odds; over the act's draws of the aim error across and up, beaten only by
   balls the error leaves on target (`beaten_on_target`). The keeper's own
   depth search still prices its typical shots on a straight road, for cost.
   A goal is given where the ball went over the line (`SimMatch.goal_at_line`).
   Goals a shot priced against scored (`--chosen`, striker 0.75): 0.66 v 0.64
   from 6-10 m, 0.25 v 0.30 from 11-17 m, 0.13 v 0.16 from 17-23 m, 0.10 v
   0.13 from 24-32 m, 0.19 v 0.23 from the angle; the keeper beaten 0.82 v
   0.73, 0.35 v 0.38, 0.20 v 0.23, 0.16 v 0.20, 0.29 v 0.30. From 6-10 m part
   of the excess is the five-point aim error: when the band where he is
   beaten is narrower than its spacing, a fine grid reads 0.75 to its 0.77.
   An even grid of thirteen (tried) took 6-10 m to 0.77 v 0.74 and 24-32 m
   to 0.11 v 0.22, at a tenth more match time; not taken.
   On target from 24-32 m the bar is read through the
   flight (`SimStrikeModel.bar_by_flight`: a shot from range is struck up and
   dropping, a low one skids in off a bounce): 0.53 -> 0.60 priced, 0.65
   played. The angle's on-target share was the miss read as if struck
   square to the line (`angle_spread`). Ten matches, these on against off:
   shots a side 8.8 -> 5.7, goals 1.70 -> 1.50, and the price of the shots
   taken 1.99 -> 1.46 a side against the goals they scored. Without
   `beaten_on_target` it is 9.6 shots, 1.20 goals and 2.07 priced: the old
   agreement at range was a ball wide counted as the keeper beaten, hiding
   the bar priced too high. `1v1-chased` gets its shot away 32% of the
   time, 72% with the keeper switches off: he carries on for a closer shot against this
   keeper and the chasing man fouls him on the way, which the carry's price
   does not see coming (steps 3-4). The spread has its own pose; a ball
   caught above his standing reach is a claim, taken in the air with both
   hands up and the near knee driven up (`_pose_catch`); the animation
   study's last group shows the claim, the punch, the spread and a chest
   catch close up (`./run.sh animation-study --group 19`, or `./run.sh shot
   --animation-study --group 19` for a frame). Open: the eye.
2. **One currency for the shot.** Turn on `keeper_moves`, `shot_when_met` and
   `shot_restart`. Fix the price of a shot against the bodies from the angle
   (`SimDuel.block_survival`, `shot_blockers`) against what blocks it, in
   `cross-pullback`. Then delete the appetite. Done when the shot rows price
   what they score and the one-on-ones and the cut-back look like football.

   Where it stands. On: `keeper_moves`, `shot_restart`, `shot_when_met`,
   and the appetite is deleted.
   With the keeper holding his near post, `cross-pullback` no longer shoots
   into the bodies (blocked 41-53% -> 13%) and pulls it back; the attack
   drill's rows price within about 0.05 of what they score, but
   `1v1-chased` and `through-ball` score 0.12 more than priced and
   `cross-pullback` and `block` less. A ball into the box is priced at the
   receiver's best corner (`best_aim`). Off: `shot_when_met`. Priced on
   arrival the cut-back reads 0.31 -- about what it scores -- where it
   read the cap, 0.92, at the decision; on, it is played in 40% of
   `cross-byline` trials rather than 85%, losing to keeping the ball, which
   the possession value overprices. It waits for step 3. Why the cut-back lost with
   `shot_when_met` on, traced (`cross-byline`): its pass is priced at 0.27,
   space 0.38-0.45, as a ball into space raced to its aimed point (39, 0),
   where a midfielder standing 4 m off reaches it as soon as the receiver.
   Struck, it reaches the receiver in 0.75 s, met at (42, 6) on its road,
   and is almost never lost; the midfielder never moves. Priced instead as a
   ball to feet the lane still runs to the aimed point, past him, and reads
   0.04-0.18. The honest price stops the lane where the receiver meets the
   ball, which the pass model's notes record made ordinary passes worse
   when tried for every ball to feet; it wants its own drill. Tried for the
   cut-back alone (its success priced as a ball to feet up to where he meets
   it, `SimPassModel.meeting`): `cross-byline` cut it back in 98% of trials
   with `shot_when_met` on, but the shot was still priced from the aimed
   point while struck from the meeting, 3 m further out (`cross-pullback`
   goals 22% -> 12%), and `shot_when_met` alone still lost `cross-pullback`'s
   pull-back (100% -> 60%). The meeting has to run through the whole
   cut-back -- its success, its shot, its point -- not one part of it. Every shot not yet chosen -- the ball
   into the box, the carry toward a shot, the shot once he has turned -- is
   read at the best corner; read at the middle in some places and the
   corner in others, goals a side fell 1.8 -> 1.0 (five matches), 2.5 with
   all of them at the corner. `2v1` gets its shot away 48% of 40 trials
   rather than 65%, from 16 m rather than 20, and runs out of the drill's
   six seconds more often.
3. **The ball worth what it makes.** Replace the flat `POSSESSION_VALUE x
   value_scale x tilt` with the measured worth of having the ball at a point
   (`measured_worth`, refit after step 2 because it is measured off the
   engine's own shots), in the same currency as the shot. Then put the plan's
   levers where they can act on it: retention and tempo on the kept ball's
   worth and its discount, risk on the loss, territory on the curve itself,
   not only on the positional part. Done when the ablation and fingerprint
   readings above move.

   Where it stands. Re-measured after steps 1 and 2 (ten
   matches): possessions make 0.044 from their own box, 0.08 about halfway,
   0.19 at +25 m and 0.26 from +30 m -- two to four times the old fit, and
   steeper than the flat value, which is about right at halfway and a third
   too little at both ends. `SimPossessionValue.measured` puts that curve in
   place of the flat value, the plan's territory weight bending it about
   halfway; on its own it changes little (the worth still flips half the
   picks). `plan_on_worth` with it lets the plan act on the ball itself --
   the side's retention scales what keeping it is worth, its tempo
   discounts it -- and the levers come up among the terms that decide
   (`--ablate`, block v block: retention 1.9% -> 17%, territory weight 4.9%
   -> 11%; press v press: retention 2.8% -> 5.7%), the worth 48-50% -> 40-43%.
   Both on, with two more: a kept option is worth the better of what it
   buys and the ball's worth where it ends, not both -- the measured worth
   already holds the shots possessions from there take (`one_currency`) --
   and the cut-back's receiver, priced meeting it first time, no longer
   pays `SQUARE_CONVERT` for taking and hitting it (`square_priced`, the
   first of step 4's priors). `cross-byline` cuts it back in 88% of 40
   trials; `--ablate` block v block has retention flipping 16.5% and
   territory weight 10.2%, press v press its tempo 10.9%, the worth 47%.
   Measured again by width, the worth near their goal is the angle the
   posts make as much as the depth: inside the box's depth 0.47 in the
   middle, 0.14 wide of the box (`by_angle`). With it the cut-back is 92%
   and the pull-back 100%, five matches give 1.8 goals a side and 7.7
   shots, `1v1-chased` gets its shot away 62% of 40 trials, and
   `through-ball` finds its runner 35% (48% without). `shot_when_met` still
   loses the cut-back (32% of trials), though its shot on arrival is now
   priced about what it scores (0.31): the winger carries in instead, three
   dribbles a trial, which is the carry toward a shot and its prior
   (`CARRY_SHOT_CONVERT`, step 4). `SimShotOptions.blockers_run` (built,
   off) counts a body in a shot's lane by whether his legs get him there in
   time rather than a corridor widened by the delay (`bodies_by_reach`,
   step 2, now prices the shot's bodies). The loss is the larger of the
   threat a ball lost hands them and their measured worth of it there, as
   the gain is, not both (`SimDecision.loss_one_currency`); the plan's risk
   scales it. Ten matches 1.45 -> 1.80 goals a side, the shots taken
   priced 1.76 against them. The possession value decides about half the
   picks (`--ablate`, 47%): with `one_currency` the ball's measured worth
   is what keeping it is priced at, so that share is the price doing its
   job, and the plan's levers act on it (retention 17%, territory weight
   10%, tempo 11% of picks flipped) -- what this step asked of it.

4. **Priors that stand in for a price.** One at a time, each in item 3 and 6:
   name the part of the act it stands in for, price that part, delete the
   prior, or move it to the plan or an attribute (the length prior becomes the
   plan's length and the passer's range). Done when each is gone or has a
   stated owner.

   Where it stands. `SQUARE_CONVERT` is gone from the cut-back, where the
   first-time strike it stood in for is priced (`square_priced`).
   `THROUGH_BALL_BIAS` was never read and is deleted. Most priors now
   multiply only an option's positional gain, which with `one_currency` is
   read only where it beats the ball's measured worth: `--ablate` (press and
   block, twenty minutes) finds `LOFTED_BIAS` never applied and the plan's
   `direct_bias` applied to 4-30% of picks and flipping none, while the
   length prior still flips 14-20% where it applies. It is now the plan's
   alone (`SimPassModel.length_plan_only`): the generic curve is gone -- a
   pass's length is priced by its lane, the strike's error over distance and
   the receiver's time -- and the plan's lean bends it, so a direct plan
   gains on a long ball and a patient one loses. Press v block: passes a
   spell 1.86 v 2.28, forward per pass 6.4 v 2.6 m, 30 m+ balls 10% v 7%. The lane's width and
   centre were refitted to the engine's defender (`SimPassModel.LANE_TAU`),
   which let the block keep the ball again: 2.13 passes a spell against the
   press's 1.71 (they had converged at 1.75), and the first difference in
   pass length between the plans (19.1 m against 17.8). Ground passes still
   say 0.82 and arrive 0.89; a joint fit of their parts against arrival has
   the end contest and the strike's error about twice as harsh as the act.
   A lane asked with no pace -- the carry's knock-on, the burst, the
   shielded ball -- is timed over its own travel (`lane_travel`); it had
   been timed as a one-second ball whatever its length. The race for a
   carry's landing is the lane's race, on the same fitted defender
   (`SimCarryOptions.escape_by_lane`), not a width of its own three times
   as wide: in matches a dribble under pressure said 0.78 and was kept
   0.90, now 0.85 and 0.92; the keep-ball drills keep it 40-67% of trials
   rather than 20-53%. Taking the body's charge (`carry_facing`) off the
   carry as well overpriced the touch across the body and lost keep-ball
   ground, so it stands for something the act has. A ball into space is
   contested at its point, and past it, on the lane's width too
   (`SimValueField.space_race`), not the neutral race's, seven times as
   wide: the lane drill's Brier 0.1215 -> 0.1063, `through-ball` plays its
   ball 35% -> 92% of 40 trials and finds the runner 30% -> 75%, ten
   matches 1.45 -> 1.65 goals a side. A ball to feet struck off its man
   is a ball on other grass, his unless one of theirs wins the race to it
   there (`feet_miss`), not lost: ground passes in matches said 0.85 and
   arrived 0.93, now 0.88 and 0.90, every price bucket within about 0.07.
   Priced instead by the neutral race where it lands (`landed`, as the
   ball into space), they said 0.75. A shot's bodies are each man's
   thrown block or the ball running into him within his reach where his
   run takes him through the wind-up and the flight, a man sent to the
   ball running at the striker (`SimShotOptions.bodies_by_reach`): most
   cut-back shots were blocked by the man pressing the shooter from in
   front, standing when the shot was chosen. Attack drill, through the
   bodies priced against played: 12-16 m 0.95 v 0.83 -> 0.96 v 0.94;
   `cross-byline` blocked 26% -> 11%; ten matches 1.45 -> 1.70 goals a
   side. It moved the scenario `cross-byline` (both sides 0.60) the other
   way, goals 32% -> 12% of 40 trials: the shot it was pulled back for
   had carried an overpriced pay-off that hid the cut-back pass's own
   price, 0.34 against 97-100% arriving (space, lane and strike each
   about 0.7). That pass was priced at its point, 6.5 m past a striker
   who meets it 8 m short of there on its road: a ball into space met
   well short of its point is now the ball to feet he meets there
   (`space_met`), and his race to it runs to the edge of his reach, not
   its line (`time_leg_reach`). Pass Brier in the cut-back rows 0.236 ->
   0.132, the lane drill's 0.1063 -> 0.0971; `cross-pullback` scores 20%
   of 40 trials and loses it 22% (5% and 68%), `cross-byline` 22% (12%).
   With the meeting priced, `shot_when_met` no longer loses the cut-back
   (`cross-byline` cuts it back 98%, `cross-pullback` pulls it back 88%),
   and the shot is struck from where he meets it (`shot_from_meeting`): it
   is on, and step 2's three switches with it. Ten matches 1.65 -> 1.75
   goals a side, headers 1.20 -> 1.55. The met-on-road branch keeps the
   ball to feet's fallback, the point if he is late to the meeting
   (`met_either`): the attack drill's passes Brier 0.077. In twenty
   matches it took goals a side 1.63 -> 1.25 while the price of the shots
   taken rose 1.61 -> 1.90 (seeds 11-20): the shots those balls lead to
   are priced above what they score at the strike. Read shot by shot
   (`tools/_goal_chain_probe.gd` with `SHOTS=1`), the strike drew 1.2-1.35
   times the aim error priced, because the price read the pressure at the
   decision and the strike comes a wind-up later: priced against the
   pressure forecast for the strike (`SimShotOptions.windup_pressure`),
   shots from 12-20 m in matches price 0.31 and score 0.34 (0.31 and 0.16
   before), and twenty matches score 1.45 a side. From beyond 20 m the
   keeper, 3-12 m off his line, was priced beaten 0.71 where the act's
   steps to the ball's path before he dives; the price takes that step on
   his own legs (`SimKeeper.priced_step`): beyond 20 m 0.18 priced and
   0.21 scored, every shot of twenty matches 74.6 priced against 74
   goals. `SQUARE_CONVERT` stays for now: without it the square ball
   across the box is chosen over the pull-back and lost (`cross-pullback`
   94%), to a centre-back standing on its line a few metres from the
   passer. The lane read him through the driven ball's flat lift
   (`DRIVEN_LANE`) on top of its road's own heights, and through a reach
   that stopped at a leg's height where the contact rule's does not: a
   driven ball's lane is now its road's (`driven_by_road`), reached as
   the contact rule reaches (`lane_contact_reach`). The lane drill's Brier
   0.0958 -> 0.0909; ten matches 1.70 -> 1.45 goals a side. A man 0.6 m
   off the line close to the passer, too soon to react, is still priced
   to let it past three times in five and stops it nearly always. The
   act's stop before a reaction is the body rule (`SimTouch`'s
   `BODY_RADIUS`, which `BODY_LINE` mirrors), not the contact reach; the
   lane at the contact reach (tried, with and without its falloff, with
   the reach arc) fitted those rows and read the random drill worse
   (Brier 0.0909 -> 0.106-0.124).
   With the lane fixed, the square ball without `SQUARE_CONVERT` no longer
   collapses `cross-pullback`: attack drill goals 18% a trial either way,
   `cross-byline` 31% -> 38%, `cross-pullback` 28% -> 20%. Mixed, so the
   prior stays. Read on the act (`tools/_attack.gd` with `SQUARE=1`, about
   135 square balls into the box): the receiver's shot scores what it is
   priced (0.25 v 0.24 at 0.6, 0.39 v 0.30 at 1.0), but only 25-32% of
   those balls become his shot, and per ball they score 0.06-0.13 against
   0.11-0.14 priced with the prior and 0.18-0.23 without. The prior is
   about right, and what it stands for is the share of balls that become
   his shot -- the thing to price in its place. Half those shots are first
   time and half come after a controlling touch, a median 1.7 s after the
   pass. Priced as the better of the two (first time with the arriving
   ball's turn charged, or set after `PREPARE_SECONDS`; tried), a ball read
   0.25 and scored 0.06, against 0.14 and 0.09 with the prior: the
   shortfall is before any shot. Split (127 balls at 0.75 and 1.0): priced
   to arrive 0.79, reached him 0.68 (theirs first 0.20); reached, he shot
   37% of the time, and those shots scored 0.41 against 0.23 priced;
   otherwise the ball was lost (25) or no shot came (16). The prior nets
   out a chain: the shot he gets on arrival reads too low to him, he
   passes it up for options that lose the ball. Traced: a free man meeting
   it 13 m out took it down -- the hold 0.72, the best ball after control
   times the take-down's lift for a free receiver (`RECEIVE_FREE_BIAS`,
   the owner's composed receive, 1.68 with the plan's retention) -- over a
   shot priced 0.15. The lift is now open play's and not their box's
   (`SimHoldOptions.take_down_box`): attack drill goals 19% -> 20% a
   trial, `cross-byline` 31% -> 39%, ten matches 1.80 -> 1.85. The
   owner's knob is otherwise untouched. With it, the square ball without
   the prior is still priced twice what it scores (0.23 v 0.10 a ball,
   0.12 v 0.08 with it), so `SQUARE_CONVERT` stays. Its arrival (priced
   0.79, reaches him 0.68) is lost two ways: a full-back or midfielder
   reaching its point from 5-8 m while the receiver is late (`space`
   0.94-1.00), and a man 2-4 m out from the passer stepping into its line,
   some at 5-9 m/s, between the decision and the strike. At the decision
   the lane sees a man already on the line (body 0.7-0.9, foot 0.99).
   `./run.sh control` block F sets a man pressing the
   passer 3.5 m out at 5 m/s: priced against arrived, 1.0 m off the line
   0.55 v 55%, 1.5 m 0.51 v 80%, 2.0 m 0.75 v 95% -- right or a little
   harsh. The square balls lost to him are another shape -- not the
   first-time ball, which is struck the tick it reaches the passer and is
   priced so. Drawn one by one (`tools/_attack.gd --draw`, `shot-edge`
   t52), a lost square ball is as often the full-back reaching its point
   as the winger arrives, priced 0.73 -- the price's own odds of losing
   it. The arrival's 0.11 over 127 balls is spread over those cases, not
   one mechanism yet found. The bigger loss is after it arrives
   (`tools/_attack.gd`, 90 square balls at 0.75 and 1.0): reached, its man
   has his shot priced 0.29 at his best aim -- what the ball was priced on
   -- but he is offered it at 0.16, since he aims by `pick_shot_aim`'s
   lottery over its own score (distance from the keeper, height) and the
   shot is priced at the aim drawn; under 0.025 it is not offered at all.
   He shoots 17% of them. Aiming where his own price is highest
   (`SimShotOptions.aim_by_price`, off): he shoots 45%, a ball scores 0.12
   against 0.07; but where the keeper comes at the striker the low corner
   is priced over what it scores (`1v1-clear` 0.54 v 0.35), the act's
   keeper taking those on his body 2-6 m from the ball, so it stays off.
   On that road, the strike's error priced with the press and the
   challenge on him at the strike, the keeper's included, every man carried
   on at his pace (`strike_closing`, off): in `1v1-clear` the challenge went
   0.14 at the decision to 0.70 at the strike, and the strike drew 1.18
   times the error priced; with it, 1.0. In matches it changed nothing in
   the error (1.08 times the priced at the median either way), read on
   target worse (0.61 v 0.52, 0.60 v 0.58 off) and cut shots a side 6.05 ->
   4.40. Pricing the keeper's run through the wind-up and
   the ball struck where it has rolled to (both tried) changed nothing.
   Each struck ball priced at the strike, the keeper where he is and no
   aim error, reads him beaten as often as he is (0.60 v 0.59, at every
   distance from the ball), and the same ball priced with the keeper and
   the ball forecast from the decision moves it 0.05 either way. With the
   corner aimed at (`aim_by_price`) the same balls priced from where the
   keeper was at the decision read him beaten 0.82 where he was beaten
   0.70; carried on at his pace through the wind-up, 0.69. A shot struck
   now is priced so (`keeper_carries`, on): ten matches, goals a side 2.25
   -> 1.65 against a price of 1.92 -> 1.74, shots 6.05 -> 5.45. With it,
   aiming by price reads 12-16 m 0.43 v 0.42 in the attack drill (0.43 v
   0.36 before) and a square ball scores 0.145 against 0.20 priced; but
   from 16-20 m the corner goes on target 0.41 against 0.58 priced, and in
   matches shots from 23-40 m went 14 -> 31, from 17-23 m priced 0.22 and
   scored 0.12. Read by outcome in the attack drill (goal or saved, blocks
   left out), the corner aimed at goes on target 0.70 v 0.70 priced from
   12-16 m, 0.51 v 0.61 from 16-20 m (41 shots), 0.42 v 0.54 beyond (26);
   the strike's error there is the error priced (0.076 v 0.077), and the
   bent ball's solve lands within 0.2 m of its aim. Open: too few shots to
   say whether the corner at range is priced high. Priced as he will take
   it -- the lottery's own aims, each by its weight, and no
   `SQUARE_CONVERT` (tried) -- a square ball read 0.13 a ball and scored
   0.09 (0.10 and 0.08 with the prior), its man still shot 24% of them, and
   at 1.0 `cross-pullback` fell 28% -> 19% goals as the cut-back, priced
   lower, lost to balls that were lost (25% -> 58%). Not taken: what is
   left is his choice once it reaches him. Traced (`cross-pullback` t28 at
   1.0): a striker 9 m out with his shot priced 0.57 held (the ball's worth
   there 0.58) and then carried, each carry priced 0.70-0.83 for the shot
   it led to at his best aim, until a man was on him and the shot read
   0.23. Every shot not yet chosen priced by the lottery (tried, the ball
   into the box without the prior): a square ball 0.11 v 0.07, its man
   shooting 20%, `cross-pullback` 28% -> 16% goals. The cut-back priced at
   the best aim is about what it scores; by the lottery it reads low. In
   that trace the carry's shot was priced with nobody in its way a second
   on and was blocked when it came: the man pressing him, run at the spot
   it would be struck from, ended beside it. Run with the carrier instead,
   keeping his side of him (tried), the drill's rows moved a trial or two.
   The hold there (0.58 against the shot's 0.57) is the take-down: the
   same shot struck under control a touch later (`as_controlled`), which
   is an option; it was the carries after it, each priced at the best aim
   a second on, that lost the ball. The carry's shot is now priced over
   the aims he draws (`SimCarryOptions.carry_by_lottery`): balls lost in the
   attack drill 50.8% -> 47.6% at 0.75 and 43.3% -> 39.7% at 1.0, goals as
   they were; ten matches 1.65 -> 1.50 goals a side, shots 5.45 both. The
   ball into the box stays priced at the best aim, where the cut-back
   scores what it is priced. Open: the square ball's man still shoots about
   a fifth of the balls that reach him. Pricing the shot his take-down
   defers to a beat later, as the setting touch prices its own (tried),
   changed nothing (18% against 20%). Measured across the attack drill,
   the shot a carry leads to was priced about twice the best shot its man
   had when the carry landed (4v3 0.24 v 0.03, `shot-edge` 0.20 v 0.03,
   `1v1-clear` 0.42 v 0.35), and priced again at landing the function
   agreed with what was on offer: the gap was the bodies, the lane read
   clear a second ahead (0.86-1.00) and shut when he got there
   (0.29-0.74), by men level with the carry's end or behind it, chasing,
   jockeying or covering, who got goal-side of it. Over a delay those men
   are now priced where their errands take them relative to the ball, for
   a ball the striker carries there (`SimDuel.goal_side_bodies`): ten
   matches 1.50 -> 1.70 goals a side against a price of 1.66 both, shots
   5.45 -> 5.75. For every strike after a delay (tried) the ball into the
   box read 0.002 to a man it scored 0.09 for. The men's own movement
   targets for everyone else (tried) changed nothing. With that, the
   square ball (93 at 0.75 and 1.0): the shots its man takes are priced
   0.43 and score 0.45 (first time 0.46 v 0.47, after control 0.36 v
   0.40), and the ball reads 0.095 with `SQUARE_CONVERT` against 0.097
   scored. He shoots about a fifth of the balls that reach him and the
   prices say why: what he declines is priced low. `SQUARE_CONVERT` is
   still a prior -- it stands for the aim he draws, the ball reaching him
   and his choice, each tried as a price and none taken -- and it is
   calibrated.

   The priors left, and who owns each (`diagnose --ablate`, seeds 3 and 4,
   on the engine above). `SQUARE_CONVERT` 0.6: the square ball's man's
   aim, arrival and choice, calibrated as above. `CARRY_SHOT_CONVERT` 0.9:
   that a shot a touch from now may not be taken. Pooled over 95 carries
   toward a shot in the attack drill (`tools/_attack.gd`'s carry tally, six
   600-trial runs) the shot reads 0.56 at the decision, 0.50 with the
   prior, and his best shot on landing 0.44: the prior points the right way
   and is too small. At the middle aim the parts agree from decision to
   landing (on target, beaten, blocked, the error), so what reads high is
   the aims he draws once he lands -- likely his body after the carry, not
   the defence -- and that is the part to price next. 
   `CARRY_DELIVERY_CONVERT` 0.55: a delivery two acts away, not measured.
   `SimPassModel.LANE_POSITION` 0.08 s: a defender's positioning as a head
   start on every pass lane; no act of his carries it (step 5), and it has
   no owner until `SimDuel.read_windup` or `position_read` is on.
   `LOFTED_BIAS` is deleted, with the switch's lift that softened it: it
   never parted a pair in `branch` (268) and the golden replays did not
   move. `SET_PASS_SUCCESS`, the flat 0.62 on the long ball a setting touch
   buys, is replaced by that ball's price (`SimHoldOptions.set_priced`).
   The plan's levers --
   `BREAK_BIAS` (1% of picks, no flips), `GIVE_AND_GO_BIAS` (2-3%, at most
   one pick in eight of those), the patterns' and calls' biases -- are the
   plan's, owned by its presets. `RECEIVE_FREE_BIAS` is the owner's
   composed receive. Together the priors flip about one pick in ten,
   mostly a hold that would otherwise have been a pass.
5. **Each attribute decides its act.** The per-attribute drills above. Where an
   attribute saturates (finishing inside the box, item 4), move the format's
   fit to a place that keeps the spread between players. Done when every
   attribute moves its act.

   Where it stands. The keeper's attributes each move their act (step 1).
   Finishing was saturated inside the box by the format's straighter strike:
   a 0.5 and a 1.0 striker on target 0.91 and 0.97 from 11-17 m with it,
   0.73 and 0.94 without (`tools/_keeper_drill.gd --att`). Goals a side held
   in the band without it (1.95 -> 1.65, ten matches; on target 56% -> 44%
   of shots), so the fit is off the strike (`SimMatchConfig.strike_fit`);
   the weaker keeper is still on, and step 6 is still the owner's. Read in
   keep-ball (ours 0.75, one attribute set to 0.3 or 1.0, 80 trials a
   drill): `decisions` moves the act (kept 25-56% -> 42-61%); `passing`
   and `first_touch` hardly do. Passing's error is real but a receiver
   steps across to it: a 25 m ball from a 0.0 passer to a free man arrives
   every time. And in matches a first touch almost never loses the ball --
   his side has the next touch 96-100% of the time, whatever the touch's
   quality -- so a worse touch decides little. A touch made harder by how
   far off its line it is met (tried) took quality from 0.42 to 0.33 on
   the most stretched and kept the ball as often. Split by the press on
   him (`tools/_goal_chain_probe.gd` with `TOUCHES=1`, ten matches): 708 of
   715 first touches were taken with pressure under 0.3, kept 98-100%
   whatever their quality; the five under pressure were kept 60%. The act
   does charge a poor touch under pressure; first touch decides little
   because the ball is played to free men -- a fact about selection, not a
   missing cost. In the attack drill (`tools/_attack.gd --set`, ours 0.75,
   one attribute at 0.3 and 1.0, 400 trials): finishing takes goals a trial
   6.8% -> 16.7%, pace 9.7% -> 13.5%, technique 10.3% -> 13.5%, composure
   7.9% -> 11.6%; dribbling 9.0% -> 10.5% and crossing hardly move it. A
   better first touch plays rather than runs the clock down (`3v2` none 58%
   -> 32%) and loses more balls for a little more scored. Dribbling moves
   the take-on's price (the full-back beaten 0.73 -> 0.91), but against a
   full-back the winger passes forward first: the carry past him is worth
   the grass it reaches, a fifth of the ball inside. Pace in `1v1-chased`
   loses the ball more (53% -> 66%, 300 trials): the fast man knocks it 13
   m on and then tries the through ball; the long carry itself keeps the
   ball as priced or better (0.90 priced, 0.94-0.98 kept at both paces).
   `decisions` (how sharply the best-priced option is taken, 1200 trials a
   setting): goals 11.3% -> 12.9% a trial, balls lost 49.4% -> 44.3%,
   shots 40 -> 49 a row, each priced as it scores (0.32 v 0.34 and 0.31) --
   sharper choosing on honest prices plays better.

   Their attributes (`--def-set`: theirs 0.6, one outfield attribute at 0.3
   and 1.0, 600 trials a setting on the same seeds) do not decide our
   goals: 11.7-13.3% a trial at every setting, inside the noise (about 1.3
   points). `tackling` takes the ball -- lost 36.9% -> 45.8%, passes cut
   out 118 -> 142, balls lost off a carry or a touch of ours 78 -> 89 --
   and fouls less (free kicks to us 53 -> 28); what it takes comes out of
   shots (232 -> 214), and the shots left score as priced. `aggression`
   (his challenge rate 0.5x -> 1.6x) wins a few balls and gives away many
   fouls. Lost 39.7% and 39.5%. His challenges on a man of ours before a
   shot (the drill's challenge tally): 115 -> 198, won 12% -> 16% of them,
   most from behind or the side where a challenge wins 0.32-0.6 of its
   weight; a challenge won on the man leaves the ball loose, and it went
   to them 4 -> 13 times, back to us 10 -> 18. Every challenge lost rolls
   for a foul, and fouls went 23 -> 73 (penalties 2 -> 6); 44 of the 73
   are the professional foul in `1v1-chased` (`SimDuel._cynical`, which
   aggression scales), the rest 8 -> 29. So at 1.0 about one challenge in
   fifteen gives them the ball and one in three gives us a free kick (at
   0.3 one in thirty and one in five). The
   drill stops at the free kick, so what the free kick and a card are
   worth is not read here. Most balls lost off a carry are not challenges
   at all (84 lost, 4-13 by a challenge): a contest at a loose ball, which
   tackling decides. The carry's price of the man on him
   (`SimDuel.take_chance`, `tools/_attack.gd --takes`: each carry of ours
   with a man near, against what he did inside the touch's time) reads a
   challenge won 0.039 a carry and he won 0.024; at aggression 0.3 0.029 v
   0.010, at 1.0 0.057 v 0.040 (300-400 carries a setting, 4-12 won). It
   moves with aggression as the act does and reads a little high; as a
   ball lost it reads two or three times high, since a challenge won gives
   them the ball four times in ten. At a few points a carry it moves few
   choices. The foul he draws instead (0.03-0.08 a carry) is not priced.
   `work_rate` moves nothing. `positioning`, in a defender's acts, scales
   his shot block alone, and blocks end 2% of trials; in the pass price it
   is a head start of up to 0.08 s on every lane (`LANE_POSITION`, step 4)
   that no act of his gives him. At 1.0 passes near him are priced riskier,
   ours play others, and fewer are cut out (133 -> 105, one sweep).
   `SimDuel.position_read` (off) makes it an act: a defender reads the
   other side's pass or knock up to `READ_POSITION` 0.08 s inside his
   reaction at 1.0 and as much past it at 0.0 -- in the contact rule, his
   unseen pace and the chase's forecast of him -- and the lane prices the
   same seconds as reaction already spent, in place of `LANE_POSITION`.
   Off it is bit-identical. On, it does not yet decide anything: passes
   cut out 130 -> 115 from 0.3 to 1.0 (attack drill, 600 trials), goals
   12.5% and 12.2%; through balls arriving 0.755 and 0.783, other balls
   0.922 and 0.898; keep-ball (`--def-set`, 80 trials a drill) kept within
   noise. A twelfth of a second on a reaction of 0.16-0.36 s moves few
   balls, and most balls lost in both drills are lost on the ball, not
   read in a lane. `SimMovement.position_station` (off) makes it where he
   stands: out of possession the tolerance off his station or his mark,
   which `steer_to` brings him to rest at the edge of, is
   `DEADBAND_POOR` 5.4 m at 0.0 to `DEADBAND_GOOD` 2.4 m at 1.0 (3.9 m,
   as before, at 0.5), eased with his side's phase; the lane prices him
   where he stands and drops `LANE_POSITION`. Off it is bit-identical.
   On, from 0.3 to 1.0: passes cut out 128 -> 140, goals 12.7% -> 11.6%,
   shots 242 -> 215 (attack drill, 600 trials; off, 133 -> 105 and 12.3%
   -> 13.3%), the right way and about the size of the noise; keep-ball
   within noise. In matches at the drawn attributes (`branch`, 268
   pairs) nothing moves by two standard errors (shots -0.019 a moment,
   t -1.5). What it would sharpen is mostly not happening: in a match
   (`tools/_mark_sheet.gd`, seed 1, 30 minutes) a marker whose man is
   within 16 m of the ball stands 10.3 m from him and on his wrong side
   43% of the time, and 48% of markers have a man another is marking too
   (`_assign_mark` never asked who was claimed). Three switches, on since
   2026-10-24 on the owner's eye: `SimMovement.mark_claims` (one marker a man, 48% -> 1%),
   `mark_pace` (near the ball he goes at his man's pace and keeps to 1.2
   m of his point, where shape-holding had him jogging at 2.8 m/s to his
   man's 3.8 and resting 3.9 m off it). Both on: wrong side 43% -> 27%,
   9.3 m from his man. The rest is the point he is sent to, a blend of
   his man and his zone by press intensity (`pull`). `mark_full` takes
   that point to his man as the ball nears him. All three on: the point
   3.0 m goal-side of his man near the ball (4.6 as built), the marker
   8.6 m from his man and on his wrong side 39%; the attack drill's goals
   12.3% -> 8.6% a trial (cut-backs 23% -> 7%, 4v3 12% -> 5%), and in
   matches (`branch`, 268 pairs) the side on the ball loses it in six
   seconds 0.44 -> 0.55 (t 2.9), goals a moment 0.022 -> 0.011 (t -1.3).
   Claims and pace without it move neither. The owner watched the two
   reels and turned all three on: the tight marking made both sides' play
   look skilful. Marking is now the plan's (`SimTactics.marking`, zonal 0
   to man 1, 0.5 the numbers above). Their marking in the attack drill:
   0.0 concedes 13.3% a trial, 0.5 8.6%, 1.0 11.9% -- zonal lets in 4v3
   (20%) and stops the through ball (7%), man-to-man the reverse plus
   cut-backs and `block` (one sweep, 60 trials a row). Near the ball a
   marker is still about 8 m from his man; 71% of take-ups there come
   straight from a chase or a press, 9 m off. The belief he marks
   (refreshed with fresh noise, `SimPerception.believed_pos`) and the
   zone-to-man weight read off the live ball move his point at 5.5 m/s
   to his man's 4; read off his man's true position and the eased ball
   (tried) it moves at 3.2 m/s and a marker three seconds on his man
   stands 4.7 m from him rather than 5.9. `SimPerception.smooth_error`
   (on since 2026-10-24) keeps each misreading and lets it drift, held about a second,
   instead of drawing it afresh each scan: the point moves at 4.1 m/s, a
   marker three seconds on his man stands 5.3 m from him, wrong side 35%
   -> 29%; scenario checks, `branch` and the attack drill within noise.
   A marker held to a man far off (a forward 56 m from his, seed 3) is 2%
   of readings; finding his zone's men from his station rather than his
   last target (tried) left that at 1-2% and put markers near the ball on
   the wrong side 39% against 29%, the men handed on as they left it.
   With markers on their men, positioning still decides little (attack
   drill, theirs 0.3 -> 1.0, 600 trials): off 9.6% -> 10.0% goals,
   `position_station` 10.6% -> 10.8% with balls lost 40.3% -> 45.3% and
   shots 225 -> 201, `position_read` 9.6% -> 9.0%. In matches both sides
   marking zonal against both man-to-man (`branch`, 278 pairs,
   `SimTactics.marking_override`) moves nothing by two standard errors
   (lost 0.53 -> 0.58, t 1.6). Until
   this sweep the drill counted any restart before a shot as a ball lost;
   it is now its own end (`ours`). The balls lost quoted above from the
   attack drill, here and in step 4, include fouls on us, corners and
   throws to us: 7.8% of trials at the baseline.

6. **Refit the format, once.** Goals a match back in the band with the fewest
   knobs, each on an act, none on a price. The owner's call on which.
   `docs/THE_FORMAT.md` is the reference: real football's chain to a goal,
   the engine's, and a sketch of the format's.
7. **Confirm in matches.** `branch`, the quality ladder, the season loop, the
   owner's eye.

## Open for the owner

1. Step 6: which knobs may carry the format. The match length is fixed.
   `docs/THE_FORMAT.md` argues for knobs on how many chances a match holds,
   not on how a chance behaves (the strike, the keeper), where skill shows.
2. Defenders' attributes decide few goals (step 5). The attack drill
   with theirs at 0.6 and one attribute at 0.3 and 1.0 (600 trials a
   setting, about 1.9 points on a difference): awareness 12% -> 10% goals,
   pace 13% -> 11% (`1v1-clear` 57% -> 42%), strength 10% -> 11%; tackling,
   aggression, work rate and positioning as in step 5. Positioning as the
   read of the pass he really gets a head start from is built,
   `SimDuel.read_windup` (off): a man who has the passer in his eyes reads
   the wind-up from the plant at 1.0, at the strike at 0.5 (the engine as
   built), a wind-up late at 0.0, and the lane prices the same seconds. The
   act moves (`tools/_lane_drill.gd --def-set positioning=`, 450 balls a
   setting: arrived 0.69 at 0.0, 0.63 at 0.5, 0.62 at 1.0) and the price
   moves four times as far (0.78, 0.68, 0.47). That is not the read's own
   fault: awareness, which is the defender's reaction (0.36 -> 0.16 s),
   shows the same with the switch off (priced 0.75 -> 0.60, arrived 0.66 ->
   0.62). The lane prices a faster reaction as balls cut out 2-3 m off his
   line that the act's defender never reaches, and most of the act's cuts
   are balls run into a standing man's reach, which reaction hardly
   changes. The chaser meeting their pass where the lane's own reach has
   him (`station_reach`) and flat out from the strike (tried, together)
   meet some of those balls -- at awareness 1.0 priced 0.60, arrived 0.59
   -- but leave the act's slope where it was (0.64 -> 0.59). Until the
   lane and the act agree on what a quicker reaction buys, the read stays
   off. Aggression
   doubles his challenges, which at 1.0 win a ball for them one time in
   fifteen and give us a free kick one time in three: whether that is the
   trade it should be.
3. The long ball, settled by eye: the man it is aimed at wins none of 58
   (`_restart_sheet.gd`), so priced as his control it read 0.00-0.01 and a
   side never went long. `SimPassOptions.second_ball` (on) prices a lofted
   ball of 30 m or more as his side's after the drop, by the race to where it
   comes down. In five matches 54 such balls, 41% ours at the next touch
   (Bundesliga long goal kicks are won 41%); ground gained in six seconds
   1.9 -> -0.2 m (`branch`, t -2.2), a long ball lost coming back. The owner
   watched a reel of them (`_moments.gd --long --lofted`) and they look
   right. The press after a short goal kick's first pass is seen by
   `SimDecision.restart_press` (on): at a dead ball the way out is read
   when the ball gets to it, the men the restart holds in the kicking
   side's half set off at the kick, and the man it is played on to is
   charged too. Against a press the short ball's onward loss 0.00 -> 0.41
   (lost by the first two men 44%), the long ball's 0.16 (0 of 14 lost once
   won); short 100% -> 65%, lost before the middle third 33% -> 30%
   (`tools/_goal_kick_price_probe.gd`, `scenario --only goal-kick
   --away-plan press`, 60 trials). Balanced plan and `branch` unchanged.
4. A carry was priced at the threat of where it ends, a pass at that plus
   the run its receiver makes on (`SimPassModel.arrival_gain`): a striker
   clean through priced carrying on 15 m at 0.05 against a ball to a
   teammate arriving beside him at 0.25. `SimCarryOptions.carry_runs_on`
   (on since 2026-10-25) credits the carry with the same function, the
   carrier as the man arriving. The 1v1 rows still shoot less than before
   the possession shape (`1v1-chased` 8% against 28%): their trials are now
   lost to defenders who run back (`SimMovement.recover_goal_side`), which
   is the football; whether the rows' expectations should change is the
   owner's.
