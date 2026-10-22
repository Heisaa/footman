# Backlog

What is next for the football, in order. Numbers are stable and cited from code;
`docs/THE_FOOTBALL.md` indexes every number, built or open. The long entries
these came from, with every measurement, are `git show
931380d:docs/THE_FOOTBALL.md`.

Order within a pass: how wrong the match looks without it, cheapest first.

## Management

From the critique of 2026-10-17: the squad decides matches, the plan does not,
and goals are mostly scrambles.

1. **The keeper's throw**: done. Nobody plays or blocks a ball leaving his
   hands (`SimKeeper.releasing`), and he does not throw through a man in the
   lane (`THROW_LANE_OPEN`).
2. **The plan has to change the ball played.** Two instruments.
   `test_tactics` `_plans_change_the_ball_played` prices the same moments under
   the press and the block (`SimPlanPick`) on seed 11; it was at its edge and
   now fails (best ball differs 21% against 25%, long share 0.157 against
   0.159): its match is balanced v balanced, and the press fix below changed
   how balanced sides defend, so it samples other moments. The plan also sets
   the territory tilt (`territory_weight`), the length tax (`length_tax`), one
   more or one fewer runner in behind (`extra_behind`) and where the side
   breaks from (`counter`, `break_depth`).
   `tools/_plan_fingerprint_probe.gd` plays the two plans **against each
   other**, ends swapped, and reads the paired difference. Over twelve
   matches the presets separate at |t| > 3 on the back line (42 m from goal
   against 22), the side's length (38 m against 46), where the ball is won
   (55 m against 38; their third 31% against 11%), passes forward (9.3 m
   against 7.0), their ball in our third (12% against 27%), men within 10 m
   of their carrier, distance and shots (9.5 against 4.5). They do not
   separate on pass length (18.6 m both, at every depth), passes a spell
   (1.28 against 1.38), shot distance, or PPDA (14 against 19, t 1.1:
   about eight challenges a side a match is too few to read). The patient
   plan is not patient; it lofts more (0.14 against 0.10), from deep.
   Found by it: `press_on_weight` pressed only *beyond* `press_line`, so the
   high press stepped in nowhere short of their corner flag and the deep
   block everywhere past its own third. Now `SimTactics.engagement`: pressed
   short of the line, stood off beyond it, plus `COUNTER_PRESS_SECONDS` of
   pressing anywhere after losing it. PPDA turned the right way (21 against
   13 before). And `SimShape.press_step_up`: an engaged pressing side slides
   up harder with the ball in their half, 3.3 m on average in their third
   (the side is still a third in its possession shape there, spells being
   3.5 s). Their carrier in their third still has our nearest man 5.7 m
   off him under either plan. Next: the press's second and third men, and
   whether a patient plan can keep the ball at all (3).
3. **Support**: open, and not a support problem. `teamwork` lowers the bar to
   move for the passer (`SimOffBall.hold_margin`), `positioning` weighs the
   lane in choosing where to stand (`lane_power`), and a drift is re-pointed
   once the ball has been passed. 60% of spells end with a pass that fails,
   7% with a duel lost (`tools/_plan_fingerprint_probe.gd`). The pass model is
   honest on the ground ball (`_pass_explore_probe`: said 0.79, arrived 0.79;
   a lead of 6-9 m said 0.64, arrived 0.56) and flatters the lofted ball (0.56
   against 0.38) and the through ball (0.53 against 0.40). So the man on the
   ball knows what he is playing, and what he has is poor: his best pass
   completes 0.82 in his own third, 0.77 in midfield, 0.65 in theirs.
   Where a ground pass to a man is lost (`tools/_reception_probe.gd`, five
   matches, 773 passes, 32% lost): cut out in the lane 9.4% of passes,
   a lead he did not reach 6.9%, taken at the passer's foot 4.5% (3.4% since `foot_cut`, below),
   on his line and taken in front of him 2.6%, contested at his feet and lost
   2.3%, his own run having to be undone 2.2%, mis-hit 1.3%. No cause is a
   third of the losses, which is why no single change has moved the total.
   Completion is 80% under 10 m, 74% at 10-15, 64% at 15-20, about ten
   points under football at every length, and 70% at 1.0 v 1.0 against 68%
   at 0.6: both sides get better together.
   What is missing is bigger than a support term, and has two halves:
   - **The receive is a chase.** The man a pass is for keeps his own errand
     until it is struck and he has reacted, then runs the loose-ball rule:
     the earliest point he can just make, at the pace that just makes it.
     He is not set, he does not come to meet it, he does not step onto its
     line. 16% of passes go to a man with 4.5 m/s or more of run to undo,
     sprinting back on a mark or away on a drift, and half of those are
     lost; a pass whose run fits is still lost 23%. A real pass is agreed
     before it is struck: the receiver shows, checks, opens up, and the ball
     goes where he is going.
   - **The ball's end belongs to the defence.** A ball that reached its man
     untouched was not ours 22% of the time (football: a few per cent).
   Tried and taken out: a step out of the cover shadow (offered on 16% of
   space probes, lanes open 51% either way); the receiver running at full
   pace (his pace did not move, 0.42-0.52 of top: the cap was not what held
   him); the receiver making for the nearest point of the ball's path (lost
   after reaching rose to 24-35%); a body term in `cut_chance` (the man a
   ball comes off near the strike was 1.9 m off the line when it was struck,
   not in it). `tools/_arrive_bench.gd` holds the predictor of a run against
   the body: within 0.2 s but on a full reversal, +0.35 s.
   Conflicts found in the chain from decision to first touch:
   - **Fixed: the lane model and the contact rule disagreed at the passer's
     foot.** `SimDuel._ready_for` waives the reaction while the ball is
     within `CONTROL_RANGE` of the striker; `cut_chance` charged the presser
     standing there his reaction and turn, and nobody inside half a metre
     along. Passes were played through the man a metre in front of the
     passer and taken off the boot (`tools/_chargedown_probe.gd`: every case
     0.5-0.9 m off the line at the decision, closing 0.5-1.7 m in the
     wind-up). `SimPassModel.foot_cut` prices that stretch as the contact
     rule resolves it, with the man where the wind-up brings him. Taken at
     the foot 6.1% to 3.4% of passes; over five matches completion 61.9% to
     66.2%, passes 96 to 88 a side, passes a spell 1.24 to 1.17, spells
     lost on a touch 23% to 28%: the man under pressure now carries into his
     presser instead, and loses it there.
   - The rest of the lane is priced without the wind-up (`lane_survival`
     gets `travel`; `space`, `in_time`, `meeting`, `landed` get
     `travel + windup`).
   - At the strike the receiver drops the run the passer priced and runs the
     loose-ball chase; only the run in behind is carried on.
   - A contest at the arrival is two men at a loose ball: the receiver
     contests his own pass with `tackling`, with the aggression and closing
     terms that favour the man running in, where the pass model prices an
     aimed contest. About a dozen in 780 passes.
   - `BOX_EASE` holds a box runner six metres short while the ball is on the
     ground and `destination_for` gives the passer the full point (balls to
     box runners lost 61%).
   - Passes to a man on an offer run are lost 47%, on a drift 39%, holding
     his station 21%, supporting 11%.
   **Built: the receive** (`docs/PROPOSAL_RECEIVE.md`, all four parts;
   `SimReceiving`). Over ten matches at 0.6 v 0.6 (`_reception_probe`,
   `tools/_reception_report.py`) ground passes to a man lost 35.0% before
   and 25.8% after; cut out before him 15.7% to 12.1%, reached him and not
   ours 23.9% to 16.2%. By part: the plant's warning 30.7%, the errand
   27.6%, the receive contest 27.5%, the passer aiming at it 25.8%. Balls to
   box runners did not move (55-56% lost). Not yet looked at by eye.
   Open for the owner: whether the defence reads the plant too
   (`SimReceiving.DEFENCE_READ`): at the plant, half-way, or the marker
   alone, each lost 28.4-28.8% against 25.8%.
   **After the receive, measured** (twenty matches of `_reception_probe`, ten
   press v block, sixty goal stories between 1.0 sides per variant; a
   reception mean moves about 0.8 points by seed): the man on the ball has no
   pass the engine prices at 0.8 in 38-55% of moments, half of all lanes a
   pass away are blocked (54% of those by the presser), and two fifths of
   wound-up passes are played at a price under 0.6. Taken:
   `POSSESSION_VALUE` doubled (lost 26.4% to 23.6%). Left as switches, both
   off, with their numbers: `SimDecision.DAMP_PASSES` (the beat is a price
   with no act behind it; off, possession lengthens by a third and with the
   value doubled worked moves were 13% of goals against 8%, but the through
   ball is priced above what it does and `1v1-chased` stops shooting) and
   `SimDuel.RECEIVE_STRETCH` (the receiver reaching 0.35 m further: lost
   22.9%, box-runner balls 42% against 57%, but only because the defender's
   leg is not lengthened). Tried and taken out: firmer passes (the touch
   loses more than the lane gains), two men showing at once, an open body or
   a check of the ball for men a pass away (88% of wound-up passes already
   go to a man who saw the plant), a step out of the cover shadow (men trail
   their own targets by about 9 m, so a 1-4 m step never shows), a cooler
   softmax, and a higher success floor (it cut the final ball). Next: the
   through ball's price (`pass_success` on `into_space` balls), then
   `DAMP_PASSES` off; or the rushed strike in the strike.
   **Overshoot, then degrade** (2026-10-19): the aim is a good side that
   almost never gives the ball away, made worse afterwards. Measured with
   `tools/_quality_probe.gd` (passes a *controlled* spell, eight seeds of 30
   minutes, 1.0 v 0.6 unless said), switches set with `--exp
   Class.var=value` (`tools/experiments.gd`; `diagnose`, `replay`,
   `view3d` and the probes take it). Every switch is off, and off is
   bit-identical to the engine.
   - Execution is not the ceiling: `SimStrikeModel.noise_scale` 0 (no aim
     or weight error for anyone) moved the 1.0 side's ground passes 79% to
     82% and its spell length not at all (2.60 against 2.49 on the stack
     below).
   - The price is wrong both ways, and both push the same way
     (`_reception_probe`, chosen balls): ground passes said 0.51 arrived
     0.78, said 0.71 arrived 0.90; through balls said 0.48-0.65 arrived
     0.30-0.43. 21% of the 1.0 side's passes were through balls. The
     under-priced ground ball is mostly `DAMP_PASSES`: after his controlling
     touch a man's 0.95 pass reads 0.58, he carries for half a second, and
     the presser arrives (`replay --seed 5 --tick 1562 --home 1.0 --away
     0.6`). `SimDecision.prepare_skill` spares the better-prepared man the
     beat instead; it did no better than the switch off.
   - The ball comes off our own bodies about once in two deflections
     (`tools/_deflection_probe.gd`): a carry into a teammate, or a pass off
     the man it was for. `SimTouch.own_body_controls` hands both to the
     contact rules; the own-side ricochets go to zero.
   - Stack A: `DAMP_PASSES` off, `own_body_controls`, through balls priced
     at 0.7 (`SimDecision.through_scale`). Then the ball handed over made
     dearer, alone (`SimPossessionValue.turnover_scale`) or with having it
     (`value_scale`). Passes a controlled spell, base / A / A+value 4 /
     A+turnover 4: 1.0 v 1.0 1.9 / - / 3.35 / 4.0; 1.0 v 0.6, the 1.0
     side 1.74 / 2.14 / 3.20 / -, the 0.6 side 1.82 / 2.04 / 2.36 / -. 5+
     pass spells 1.0 v 1.0 9% to 29%; completion 71% to 81%. Possession
     now separates by quality. Spells still last 6-7 s whatever the switch.
   - What it costs: shots and goals. 1.0 v 1.0 goals 4.1 to 2.2-2.6 a
     match, 0.6 v 0.6 3.75 to 0.4 (A+value 4); shots exempt from the
     turnover price did not bring them back. The patient side keeps it and
     does not get through: the man on the ball has a 0.85 pass in 70% of
     decisions, and 1.7 teammates within 15 m. Next is penetration, which
     is movement, not a price.
   - Tried and no better: a cooler ground-ball fail (`ground_fail_scale`),
     possession worth more to a better side (`value_skill`: a weaker side's
     ball is then cheap to give away), firmer passes from a better side
     (`SimPassModel.pace_skill`, +0.1 passes a spell).
   - The owner watched C (A + value 4) and D (A + turnover 4), seed 2, 1.0 v
     1.0: C reads calm and intentional, D pinball -- afraid to lose it, and
     unable to see that the man it is given to is about to lose it. Which is
     the model's: `receiver_time` reaches only the ball's worth, through his
     touch (`receiver_touch`, at most 28%). Measured
     (`tools/_follow_loss_probe.gd`): a ball that reaches a man with no time
     is lost inside 2 s about 38% of the time, under half a second 30%,
     under one 22%; almost no pass reaches a man with more than 1.5 s.
     Charged on the pass (`SimDecision.follow_scale`), passes a spell fell
     3.35 to 1.9 on C: every pass paid it and the hold and the carry did
     not, so he kept it. Charged only beyond what keeping it costs him
     (`follow_relative`), 2.5. Each term added to one option's one-step
     price leaves the others unbalanced.
   - Two ways on from here. A state value: what having the ball at a point
     *with this much time* is worth, read the same by every option -- the
     pass at the receiver's arrival, the carry where it ends, the hold
     where he is when it does. And the owner's (2026-10-19): define skill
     as outcomes in set situations -- a few men, one geometry, many trials
     on the scenario bench -- and iterate on one until a 1.0 side does what
     we want before going back to whole matches.
   - **The keep-ball lab** (`tools/_keepball.gd`): `rondo` (5v2) and three
     open drills in midfield (4v2, 3v1, 3v2), nobody else on but the keepers,
     ours 1.0 against theirs 0.6, kept to 12 s or not; 100 trials in about
     a minute. `--trace N` prints trial N's touches, decisions and the
     receiver's gates; `--draw N` writes it as a contact sheet
     (`tools/board.gd`). Kept, base: rondo 15%, 4v2 20%, 3v1 27%, 3v2 12%.
     The attackers are not told it is keep-ball, so they also attack.
     Found by it, each a switch:
     - A ball led along a run (`receive_through`) has him make for a step
       past its point along *his* run. Across the ball's road that target
       is a metre or two beside it, and he jogs alongside a ball he cannot
       reach; on a ball that dies at its point he waits three metres beyond
       it. `SimReceiving.no_through` meets every ground ball where `meet`
       meets a ball to feet: 3v1 22% to 48%. (`through_on_road`,
       `through_paced`, `early`: worse.)
     - A man taking a ball at a sprint sets it where he wants to go, not
       where he will be, and runs on past it; a second later it is behind
       him and theirs. `SimReceive.touch_with_run` carries part of his own
       velocity into the touch: 3v1 48% to 58%.
     - A free receiver plays a 0.64 ball first time because the hold is
       priced as the best option a moment later, and all of them were poor;
       having the ball, free, was worth nothing. `SimDecision.hold_keeps`
       floors it at the ball's own worth: 3v2 19% to 30%, the rest flat.
     - Contest weights (`SimDuel.duel_sharpness`) and a body screening the
       ball (`body_blocks`) moved nothing: the drill's losses after a touch
       were the defender alone in reach of a ball the touch left loose, not
       contests.
     Stack G (C + `onward_scale` 1 + `no_through` + `touch_with_run`), 100
     trials: rondo 39%, 4v2 45%, 3v1 57%, 3v2 19%. In matches it holds C's
     possession (1.0 v 1.0: 3.4 passes a controlled spell, completion 81%)
     and gives back goals, 3.75 a match against C's 2.6. Left in the drills:
     passes cut out or off the lone defender's body.
   - **Two legs** (`SimLegs`, `enabled`): a stride phase (`SimPlayer.gait`)
     advanced by the ground covered; a running man's planted foot reaches
     `PLANTED_REACH` (0.4 m) until it lifts and his free one the whole
     `CONTROL_RANGE`; a stance width by errand (jockeying, closing, lunging
     open the feet); and a low ball crossing between open feet front to back
     goes through (`through`, tallied as `nutmegs`) and is not his for
     `THROUGH_LOST`. The contact rule, the body and the lane
     (`cut_chance`, `foot_cut`, at the ball's arrival) read the same legs; the
     nutmeg is not priced. About 4 nutmegs in 90 match-minutes at 1.0 v 1.0,
     about one per 100 drill trials. It moved neither the drills nor
     possession: with a shorter reach the ball meets the body instead
     (`leg_reach`, the momentum-shaped reach alone, the same).
   - Quicker release for the better passer (`SimTouch.quick_release`, the
     wind-up shortened by skill, priced and struck alike): in 3v2 balls off a
     presser stepping in during the backswing fell 20 to 8 and balls cut out
     rose 17 to 37. Nothing moved overall. What is left is the lane: which
     ball is picked and where the defence reads it.
   - **The lane drill** (`tools/_lane_drill.gd`): a passer, the man it is for
     at 10-25 m, one defender at a share of the way along and a distance off
     the line, standing or walking in, facing either man. The passer plays
     the ground ball the engine offers, its price kept; then who touched it.
     At 15 m the price is soft where the ball is a step: a man half a metre
     off the middle priced 0.54 and took it 10 in 10, two metres off priced
     0.86 and never got there. Two causes. The best ball was driven, and
     `SimDecision.DRIVEN_LANE` credits it 40% of a clear lane for being in
     the air -- it passed the man at 0.4-0.95 m, at his leg
     (`SimPassModel.driven_lane_scale`). And `LANE_TAU` is wide
     (`lane_tau_scale`). Both off and sharpened to 0.4, the 15 m cells
     agree to within about 0.1. At 10 m a man a metre off still reads 0.84
     and takes it 7 in 10; at 25 m a man three metres off the middle reads
     0.96 and takes it 7 in 10: the race in `cut_chance` is wrong at both
     ends. Sharpened before the race is right, the keep-ball drills got
     worse (rondo 39% to 31%, more balls cut out): a confident price is
     only worth having if it is a true one.
     The grid misled. `--why` prints the race per ball: in the 10 m cell
     the defender was jockeying at the passer and his run carried him into
     the lane through his reaction, which the lane does not read
     (`lane_drift` carries him on his velocity through the wind-up and the
     reaction: no better). With `--settle S` the passer holds it first, so
     the man is moving when the ball is chosen, and his spot in the table
     stops meaning much -- the "3 m off" ball at 25 m found him 5-6 m off at
     the strike. `--random N` draws the geometry and scores the price by
     Brier: 1000 balls, 0.107 against 0.134 for the base rate, and the best
     recalibration of the price (`a=1.5`) only reaches 0.103. The lane is
     calibrated on average; what it lacks is resolution, and no variant
     (`driven_lane_scale`, `lane_tau_scale`, `lane_drift`) moved the score
     beyond noise. The late look (`SimExecution.late_look`: at the strike a
     floor pass whose lane has fallen under 0.6 is pulled out of, by the
     passer's reading) fires 6-17 times in 100 trials and moved nothing:
     the balls cut out read as open even at the strike. The act and the lane
     part company after the strike, in how the defender goes to it.
     Asking the chase's own question of the planned line
     (`SimPassModel.lane_intercept`: the earliest station his leg makes,
     `SimChase.leg_point`) scored 0.106: no better. Replayed with only the
     random stream changed (`--replays 6`), the same geometry ends
     differently with a variance of 0.051, so about two thirds of the price's
     error is predictable and missed. By feature (`--rows`): with the
     defender 4-9 m off the line the ball is priced 0.82 and arrives 97%;
     the lane part reads 0.99 there, and what pulls it down is `space`
     (0.59-0.70 with nobody near the meeting point) and `struck` (0.79-0.91
     for a 1.0 passer at 11 m). A sure ball reads as a gamble.
     Both were the receiver on the move: a ball led into space is raced at
     its aim point, where he takes it on its road. `space_meeting` and
     `struck_meeting` price it at the meeting, as a ball to feet: the lane
     drill's top buckets came honest (0.86 said, 0.87 arrived) -- and the
     keep-ball drills got worse (rondo 39% to 27%, the 0.8+ balls 0.93 said
     and 0.85 arrived). One defender chasing the passer is not play.
   - **Price against arrival inside the keep-ball drills** (`_keepball.gd`
     prints it; `--dump on` writes each pass with its parts): the
     instrument to trust. Stack G: 0.8+ balls 0.92 said, 0.91 arrived;
     0.6-0.8 balls 0.73 said, 0.53 arrived; Brier 0.122. Nearly every lost
     ball dies at the passer's feet: off a body a median 0.08 s after the
     strike, cut out 0.3 s after. The lane had no body: a man on the line is
     hit whether or not he has reacted, and the race charged him a reaction.
     `SimPassModel.lane_body` (his body, carried on his velocity through the
     wind-up and the flight, on the ball's line) takes Brier to 0.111 and
     the drills to rondo 38%, 4v2 50%, 3v1 62%, 3v2 22%, deflections about
     halved. Left: the presser's leg in the first few metres, and the
     0.6-0.8 balls (0.73 said, 0.55 arrived).
     With the body, the two that did nothing alone now work: `lane_drift`
     (the presser carried on his run through his reaction) and
     `lane_intercept` (the chase's own earliest station). Stack H (G +
     `lane_body` + `lane_drift` + `lane_intercept`): pass Brier 0.095, 0.8+
     balls 0.92 said and 0.93 arrived, 0.6-0.8 0.73 and 0.83; balls cut out
     in the rondo 12-18 to 4; kept rondo 47%, 4v2 47%, 3v1 54%, 3v2 30%. The
     biggest loss is now a carry. In matches (eight seeds of 30 minutes):
     1.0 v 0.6, the 1.0 side completes 86% at 3.75 passes a controlled spell
     against the 0.6 side's 75% and 2.6; 1.0 v 1.0, 80-82% and 3.2. Shots
     3-4 a side and about two goals a match: the honest price keeps the
     ball and the side still does not get through.
   - **The final third** (`tools/_attack.gd`: 2v1, 3v2, a 4v3 from 30 m,
     both 1v1s, shot-edge, pocket, through-ball, cut-back; outcome, the
     shot's price against the best seen in the move, the keeper at the
     strike). The shot was priced at a third to a half of what it scored:
     pocket and through-ball 0.13 against 0.42-0.49, 4v3 0.24 against 0.48,
     1v1-clear 0.29 against 0.43. `expected_goals` is a curve fitted to
     real shots; the engine's own keeper enters only as a ratio between
     strikes. A forward told a near-certain chance is one in eight passes it
     up -- 3v2 shot in 3 trials of 80. `SimShotOptions.shot_from_act` prices
     it off the engine: on target by the strike's own aim error, past the
     keeper by `beaten_chance`, past the bodies as before. Row by row the
     price and the scoring agree (0.26/0.25, 0.33/0.35, 0.45/0.44,
     0.42/0.39, 0.42/0.43); shots in 4v3 23 to 54, the cut-back 22 to 72,
     `1v1-chased` shoots again (10 to 72); moves lost in 4v3 70% to 32%.
     With stack H, in matches: 1.0 v 1.0 7-11 shots a side and 5.6 goals a
     match; 1.0 v 0.6 17 shots to 3, 6.75 goals to 0.75, the good side's
     goals off moves of 3, 4, 5, 8 and 14 passes; 0.6 v 0.6 4.9 goals.
     Left: pocket shots now struck into blocks (68%), 3v2 still lost 84%,
     and the keeper (owner: comes too early), 9 m off his line in
     1v1-clear before the shot was priced right. With it he meets the strike
     about 4 m out and dives 0.3-0.7 s after it, never before;
     `SimKeeper.patient` (out only inside 16 m, by 0.4 of the way, at most
     8 m, against 22 m, 0.55 and 15.5 m) changed nothing in the drill,
     because the striker now shoots first. What reads as early by eye is not
     yet found: a bookmark is wanted.
     Removing the compressed match's shot appetite
     (`SimMatchConfig.appetite_off`: the 5.8x bias on any shot over 0.10,
     there to coax shots out of the old price) barely moved the shot count;
     the honest price drives it.
   - **The lofted ball** (owner, seed 7: lofted balls in our half that led
     to danger; seed 4: a long carry that ended in a 28 m lofted ball back,
     under a challenge). In the keep-ball drills on the full stack ground
     balls are honest (0.87 said, 0.92 arrived) and lofted balls are not
     (0.91, 0.60). Lost a fifth of a second after the strike, 1.5-1.9 m up,
     to the man pressing the passer: headed on the way up, off his body,
     or tackled in the backlift. The lofted model had no lane at all.
     `SimPassModel.lofted_body`: over the stretch until the ball clears a
     leaping head (`RISING_CLEAR`, 2.6 m) on the flight the strike really
     makes (it lands short and runs on, `LOFT_RUNON_SHARE`, so it is lower
     than the priced flight), a body within a head's reach of the line,
     carried on his run, takes it; and the man on the boot in the backlift
     (`foot_cut`). `lofted_drop` contests the way down as well. Lofted balls
     played fell 182 to 100 a 300-trial run and arrived 77%; pass Brier
     0.095 to 0.085; seed 7's own-half lofted balls in twelve minutes 5 (3
     lost) to 1. Stack K (all of the above) in matches, 1.0 v 1.0: ground
     passes 87-88%, lofted 68-77%, 3.3-3.5 passes a controlled spell, 25-30%
     of spells five passes or more. Keeper throws read 0 of 11 completed:
     bookkeeping (`SimTelemetry.is_pass_kind` leaves the throw out, so no
     outcome is logged).
   - **Stack K applied, 2026-10-19**, as the owner watched it: the switch
     defaults are now `DAMP_PASSES` false, `own_body_controls`,
     `through_scale` 0.7, `value_scale` 4, `onward_scale` 1, `no_through`,
     `touch_with_run`, `lane_body`, `lane_drift`, `lane_intercept`,
     `shot_from_act`, `lofted_body`, `lofted_drop`. Goldens recorded. Four
     held scenario checks dropped (`docs/STATUS.md`, Known rough): the
     honest shot price shows that the compressed match's scoring fit makes a
     30 m shot worth taking. Next: the fit by range (the act), then the four
     checks; then `through_scale` out (the through ball priced right); then
     penetration.
   - **The fit by range** (`SimMatchConfig.fit_by_range`, off; `fit_near` 16
     m, `fit_far` 30 m): the straighter strike, the weaker keeper and the
     appetite are paid in full on a shot struck from 16 m or closer, in
     proportion out to 30 m and not at all beyond. The strike reads its own
     distance, the keeper the distance it was struck from
     (`ball.last_touch_pos`), and the price the same through
     `beaten_chance`; the appetite reads the distance of whatever shot an
     option is worth (the shot, the carry toward one, the square ball). In
     the attack drill (`tools/_attack.gd`, 60 trials a row, all rows) shots
     from 24 m or further fell from 259 of 431 to 88 of 334, and goals
     25% to 18% of trials. 90-minute matches at 1.0 v 0.6, seeds 2 and 3
     (`tools/_moments.gd`): shots 23 and 23 to 9 and 7, from 22 m or
     further 17 and 17 to 3 and 2, goals 5 and 11 to 2 and 2. The
     compressed match's goals were coming from long shots.
     - The price against the act by range (`_attack.gd`'s table, the fit
       on): close in, on target said 0.93 and did 0.77-0.88; past 28 m the
       bodies said 0.85 got through and 0.59 did; the keeper beaten at 20-24
       m said 0.26 and did 0.48.
     - `take-on` still fails, and not on range: the wide man's square ball
       into the box reads gain 3.17 (`square_xg` times the appetite's 5.7)
       at a success of 0.37, so it beats the knock past the full-back every
       time. `SimMatchConfig.appetite_off` on top brings `take-on` back
       (25%) and costs `1v1-chased` its shot (100% to 38%; in the attack
       drill goals 37% to 13%): a 21 m shot priced 0.2 loses to keeping the
       ball, and the keeper 6-8 m off his line prices the carry in at
       0.13-0.24, so he creeps sideways. Appetite on or off is the owner's.
   - **The through ball's receive** (`tools/_through_drill.gd`: a passer, a
     runner on the shoulder of two centre-backs, their keeper; the geometry
     drawn per trial; the through ball the engine offers, price against who
     touched it first). Priced 0.02 on average, arrived 44%, Brier 0.369
     against 0.246 for the base rate, and 16% ran out of play. One trace
     (trial 7) is the fault: `SimReceiving.announce` takes ground passes
     only, so a man not already on a run in behind takes a through ball as
     a loose ball, and the chase stops him to meet a ball struck at his pace
     to a point 13 m past him; it goes by him a metre away at 16 m/s.
     `SimReceiving.through_met` (off) announces it and has him meet it on
     the run at its point: out of play 64 to 7 in 400, arrived 51%, and the
     price gained resolution -- said 0.47 arrived 96%, a lane over 0.9
     arrived 100%. The ball is under-priced, not over-priced: the match
     figure behind `through_scale` (said 0.48-0.65, arrived 0.30-0.43) was
     this act failing.
     - `SimPassModel.through_struck` (off) prices its strike as a ball to
       feet, the length a stride either way: `struck` read 0.74 on balls
       that all arrived, now 1.00. Brier 0.380 to 0.352.
     - Left: `lane` is too sharp at the bottom (read 0.01 arrives 25%, 0.19
       arrives 42%) and `space` adds nothing beside it (Brier of `lane`
       alone 0.231, `space` alone 0.230, the product 0.293, `sqrt` of the
       product 0.213). The ball is lost as it passes the centre-backs,
       0.6-1.6 s after the strike. `lane_intercept`, `lane_body` and
       `lane_drift` off each moved it a little and none fixed it
       (`lane_intercept` off: Brier 0.305, but a lane over 0.9 then arrives
       56%).
     - With the fit by range, `through_met`, `through_struck` and
       `through_scale` 1, the scenario checks against stack K
       (`--against`): `through-ball` played 0% to 88%, the runner found 0%
       to 75%, `jockey` 38/12% to 88/75%, `cross-pullback` holds, nothing
       held drops by two standard errors; `take-on` fails (2% at 40
       trials). Attack drill `through-ball` goals 10% to 32%. Matches:
       through balls 2 to 7-8 a match at 1.0 v 0.6, about half reach the
       man. Reels for the owner: `runs/clips/reel-2026-10-19-off.mp4` (the
       long shots now) and `-on.mp4` (the same seeds, switches on).
   - **Penetration: the `block` drill** (`tools/_attack.gd --rows block`):
     six of ours against a settled back four 18 m out and two holding
     midfielders, the ball with a midfielder 35 m out. Scored on shots and a
     man in behind (a touch of ours, before any shot, by a man deeper than
     every outfield player of theirs), with the share of ticks a man of ours
     is on a run in behind and, by role, what beat the run when it was on
     his list (`SimOffBall.choice_probe`). Stack K: the carrier shoots at
     once from 30 m (51 of 58 shots from 22 m or further, 55% blocked), a
     man in behind in 1 of 60. With the fit by range and the through-ball
     switches: 27 shots, 8 long, a man in behind 7 of 60, lost 53% -- a
     U round the block and then a 0.25 ball into the box the appetite
     prices at 3.1 goals.
     - A man of ours is on a run in behind 1% of ticks. When it is on the
       striker's list it scores 0.051 against holding his station's 0.070
       and the box run wins 37-40 times in 43; on a wide man's 0.007
       against 0.072, and he holds width. Holding, showing, drifting and
       width are scored by `value_of`, which carries the possession value
       `value_scale` 4 made four times larger; the run in behind and the
       box run are threat alone. `SimOffBall.behind_kept` (off) adds the
       possession at the point to the run in behind: the striker's run
       0.078 against 0.070, 4% of ticks on a run, outcomes unmoved.
     - The box run with the ball 35 m out centrally is the striker's
       default, and `BOX_EASE` holds it 6 m short while the ball is on the
       floor -- at the line. The run in behind, too, holds onside at the
       line until the pass is agreed. So a man gets in behind only when the
       carrier picks the through ball, and its lane is too sharp at the
       bottom (the through-ball drill above). Next: the lane at the bottom,
       then whether the box run wants the ease with no cross coming.
   - **In matches** (`_quality_probe`, eight seeds of 30 minutes; "on" is
     the fit by range, `through_met`, `through_struck`, `through_scale` 1;
     "+b" adds `behind_kept`). 1.0 v 1.0, both sides together: goals a 90
     4.5 / 2.6 / 4.9, shots 19.8 / 10.1 / 12.7, through balls played 2 /
     19 / 18 (79% / 61% completed), passes a controlled spell 3.4 / 3.7 /
     3.4. 1.0 v 0.6, the 1.0 side: goals 4.1 / 2.6 / 3.75, shots 17.2 /
     11.6 / 15.0, through balls 2 / 16 / 17 (88% / 82%), passes a 90 101 /
     106 / 131; the 0.6 side's goals 0.75 / 0.38 / 0.75. About a dozen goals
     a variant, so a goal count moves about 3.5 by chance. The owner
     watched "on" (`reel-2026-10-19-on.mp4`): the play reads beautiful.
     Sixteen more seeds (9-24), "on" against "+b": 1.0 v 1.0 goals a 90
     2.4 / 3.6 (13 / 19 goals), shots 10.5 / 12.7; 1.0 v 0.6 the 1.0 side
     2.25 / 3.56 (12 / 19), the 0.6 side 0.38 / 0.19. Over all 24 seeds,
     39 goals against 61, about two standard errors. Keep-ball drills
     unmoved (rondo 48%, 4v2 42%, 3v1 55/58%, 3v2 28%); scenario checks
     the same as "on"; the `block` drill at 100 trials unmoved (a man in
     behind 9 / 8): the box run still wins the striker's choice 95 times
     in 111. Where the extra goals come from in matches is not yet read.
   - **Stack L applied, 2026-10-19**, after the owner watched
     `reel-2026-10-19-onb.mp4`: `fit_by_range`, `through_met`,
     `through_struck`, `behind_kept` on and `through_scale` 1. Goldens
     recorded; scenario checks saved to `runs/stack-l.json` for `--against`.
     Held checks failing: `take-on` (the appetite) and `2v1` "draws the
     defender" at 8 trials.
   - **The through ball's lane, after stack L** (`_through_drill.gd`, 400
     balls; Brier 0.348 against 0.250 for the base rate). Asked again with
     each defender left out, a defender the lane rates over 0.8 to cut it
     touches it first 52% of the time (0-1 m off the line 72%, 3-5 m off
     41%). Split by what the chase gave him a fifth of a second after the
     strike: sent (`chase`, 119 of 213) he takes it 80%; left marking (90 of
     213) 14%. The lane is right about the man who goes and wrong about the
     man the chase does not send, because the two ask whether he gets there
     with different models: in trial 1 the lane says 0.97 and
     `SimChase.intercept_time`, at the same moment, 3 s. Next: one function
     for both.
     - Tried, off: `SimChase.legs_by_meeting` (the lane legs raced against
       where the receiver means to meet it, not his earliest grass): no
       change. `SimPassOptions.through_driven` (priced as the driven ball
       its pace makes it, nearly all of them): Brier 0.312, the block drill's
       goals 8% to 17%, but in matches at 1.0 v 1.0 through balls 18 to 33
       a 90 at 61% to 55% completed and goals 13 to 9 (eight seeds): the
       flat driven credit over-prices the bottom (read 0.46, arrived 32%).
       `SimPassModel.lane_height` (a leg only where the ball is under 0.6 m,
       a body under 1.8 m, off the engine's own strike; the bent ball's
       `BEND_LIFT` included): Brier 0.302 but arrived 50% to 43%, and the
       keep-ball drills worse (4v2 42% to 32%, Brier 0.085 to 0.090). Every
       through ball in the drill is bent and so lifted (vy 3.4 m/s), up to
       1.3 m over its first fifteen metres and back under a leg by the line.
     - **One reach** (`SimChase.one_reach`, off): one function,
       `SimPassModel.station_reach`, says how long a man takes to get a leg
       to the ball at a station -- under `SimChase.LEG_HEIGHT` -- or his body
       above it, nobody over `LANE_BODY_TOP`; drifted, turned and up off the
       floor. The lane prices with it, reading the strike's height off the
       ground table (`SimBallistics.ground_height_at`, the bent ball lifted);
       the chase sends a man into the lane of their pass on it, along the
       real forecast, up to where the receiver means to meet it. Through
       ball drill (the breakdown now passes the candidate's bend and matches
       the priced lane within 0.01): Brier 0.348 to 0.302, arrived 50% to
       45%; of the defenders the lane rates sure, left marking 61 to 28, and
       a sure cut taken 55% to 60%. Keep-ball at 100 trials unmoved (rondo
       55/54%, 4v2 49/46%, 3v1 52/55%, 3v2 30/34%; Brier 0.083/0.085).
       Scenario checks against stack L: nothing moved. Sixteen seeds: 1.0 v
       1.0 goals 23 to 17, through balls 43 at 70% to 49 at 65%; 1.0 v 0.6
       the 1.0 side 22 to 23 goals, through balls 35 at 80% to 40 at 72%.
       Seed 3 at 1.0 v 0.6, which lost all seven of its through balls,
       gets six of seven to the man. Left: a man the lane rates sure and
       the chase sends takes it 72%, so the per-man logistic is still too
       confident on a fast, bent ball. On by default since 2026-10-19, after
       the owner watched `reel-2026-10-19-onereach.mp4`; goldens recorded,
       scenario checks saved to `runs/stack-m.json`, `take-on` the one held
       check failing.
   - **Switches removed, 2026-10-19**, each measured no better (the numbers
     are in the entries above): `follow_scale`, `follow_relative`,
     `turnover_scale`, `value_skill`, `pace_skill`, `ground_fail_scale`,
     `prepare_skill`, `through_scale`, `space_meeting`, `struck_meeting`,
     `driven_lane_scale`, `lane_tau_scale`, `late_look`, `through_on_road`,
     `early`, `through_paced`, `quick_release`, `duel_sharpness`,
     `body_blocks`, `leg_reach`, `legs_by_meeting`, `through_driven`,
     `lane_height`. Bit-identical without them. The ground table's heights
     (`SimBallistics.ground_height_at`) stay; `station_reach` reads them.
   - **The legs, next** (`SimLegs`, off): measured as nothing because
     nothing read them. Three places they would: the figure's walk cycle
     driven off `SimPlayer.gait`, so the planted foot is where the sim's is
     and the touch is on the foot that made it (`pose-audit`'s "kick missed
     the ball", 16% on seed 11, is that mismatch); the strike's release
     waiting on a planted standing foot, the physical beat `DAMP_PASSES`
     priced with no act behind it; and the first touch on the free foot.
     The animation first.
   - **The box run, by delivery** (`SimOffBall.box_by_delivery`, off): with
     nobody wide to cross it, the box run scored as the run in behind is
     (the race and the lane) rather than the threat there and his header.
     In `block` the striker's box run scored 0.138 against the run in
     behind's 0.078 and won 37 times in 42; with it, a man of ours is on a
     run in behind 37% of ticks against 3%. But a man got in behind no more
     often (9 against 8 in 100), through balls played fell 18 to 7 (all
     seven arrived), and in sixteen seeds goals fell (1.0 v 1.0 17 to 13;
     the 1.0 side against 0.6, 23 to 15) and `1v1-onrushing` shot 100% to
     50%. The runs come and the ball does not: a through ball on the list
     in `block` reads 0.19-0.21 and is played about one time in twenty
     (`_attack.gd` prints what beat it). That is the through ball's price,
     which the through-ball drill finds too low where `space` and `lane`
     both charge the same centre-backs (each alone Brier 0.23, their
     product 0.29). Next: the through ball's price, one contest per
     defender over the road and the point.
   - **The through ball as one contest** (`SimPassModel.one_contest`,
     off): no `space` term; each defender's best chance over the whole
     road and at the point, each station his only if he is there before
     the ball and, by `AIMED_STEP_IN`, before the receiver -- wherever his
     run to the point has him when the ball gets there. In `block` (100
     trials) the first version, whose road stopped `LANE_TAIL` short of
     the point, read 48 through balls 0.6-0.8 (said 0.68) that arrived
     23%: one centre-back stood 3 m off the road cut nearly all of them
     16-19 m along a 23 m road, the striker 3-5 m on, beyond the last
     station priced (`_attack.gd --balls 0.6-0.8`). With the whole road
     and the receiver: 60 played, Brier 0.346 to 0.250, 51 of them said
     0.51 and arrived 24%; off, 18 played at Brier 0.219. The through-ball
     drill: 0.276 to 0.286 (off 0.303, base rate 0.249); the whole road
     without the receiver read 0.321, its runner level with the defender
     there. What is left in `block` is the same centre-back: he covers
     3.5 m from a standstill in a second, about 0.1-0.3 s sooner than his
     reaction to the strike allows (he is tracking the striker's run, not
     reacting to the ball), and takes a ball 0.55-0.7 m up with his foot,
     where `station_reach` gives no leg over `SimChase.LEG_HEIGHT` and the
     contact rule (`SimDuel`, `CONTROL_RANGE` to `HEADER_FROM`) does.
   - **The lane's reaction, as the legs run it** (`SimPassModel.lane_unseen`,
     off): through his reaction the man in the lane goes for the ball at
     `SimMovement.UNSEEN_PACE` or the pace he has, as `SimMovement` lets
     him, not carried on his velocity from the decision. The chase reads
     the same `station_reach`, so it moves the act too. That centre-back
     in `block` is going 2.3 m/s at the strike and 3.2 m/s through his
     reaction. With `one_contest`: a through ball on the list read 0.12
     against 0.24, 10 were played against 64, and 6 of the 8 that reached
     a touch arrived (the centre-back's own ball, when played, said 0.39);
     goals 11 to 4 in 100, shots from 18.2 m to 23.7 m. Alone: the lane
     drill Brier 0.120 to 0.114 over 300 drawn balls, the through-ball
     drill 0.303 to 0.302, `block` goals 9 to 4 and through balls played
     21 to 6. The price now says what the act does to that ball; the side
     has nothing else to break a settled block with. The through-ball
     drill's error is elsewhere: 225 of its 297 balls are priced near
     0.03 and a third of them arrive, a defender in the lane refused the
     touch because the ball's news reached him late (trial 17: #14 a
     metre from a rolling ball, `_ready_for`).
     A leg to `SimAerial.HEADER_FROM` in `station_reach`, as the contact
     rule reaches: `block` 0.250 to 0.255, the drill 0.286 to 0.289;
     taken out.
     In matches, `one_contest` and `lane_unseen` together
     (`_quality_probe.gd`, eight seeds of 30 minutes): the 1.0 side against
     0.6 shot 9.4 to 13.5 a 90 and scored 10 to 8; through balls 14/21 to
     15/19, lofted passes 22 to 49 played (64% to 86% ours); the 0.6 side
     passed 111 to 94 a 90 and shot 2.2 to 0.8. Between 1.0 sides, passes
     245 to 212 a 90 for both, shots 11.2 to 16.1, goals 9 to 6, controlled
     spells of five passes or more 31% to 24%. Fewer passes and more shots
     from both; not confirmed.
     The owner's eye on seed 1 at 1.0 v 0.6, both on
     (`runs/clips/through_unseen_seed1.mp4`): the through balls at t10011,
     t29920 and t30864 good; t27471 a little misplaced; two of the shots
     wrong, and the receiver at t1257.
     - **Long shots** (t6198 from 38 m with a cross on, t9455 from 34 m
       under pressure): priced 0.26 and 0.15. The price is the act's: over
       every `_attack.gd` row (60 trials) shots from 24-28 m scored 27%
       (priced 0.30) and from 28 m or further 18% (0.21), 73-77% on target
       and the keeper beaten by 40-48% of those. At 38 m the bend
       (`SimShotOptions.add_shot`, `best`) took 0.09 to 0.26: the keeper
       reads the bent ball short (`SimKeeper.beaten_chance`). The act at
       range is the fault, beyond `fit_far`.
     - **The receiver met a through ball at 15 m/s on his blind side**
       (t1257, #7 to #9, 31 m struck at 22 m/s): the chase took him to
       the ball's road 9 m short of its point, he slowed from 7.4 to 2.1
       m/s facing 65-85 degrees off it, and it went past 0.8 m from him
       outside `SimDuel.in_reach_arc`; their keeper took it.
       He was on a run in behind, which `SimReceiving.announce` leaves out
       (the run keeps its own timing), so the through ball was a loose
       ball to him.
   - **The receiver of a through ball** (`tools/_through_drill.gd` now
     prints, of the lost balls, those that went within 1.2 m of the runner
     first, and the ball's speed at its point against the pace asked:
     x1.01, quartiles x0.89-x1.18). 11 of 160 lost balls went past him, 9
     outside his reach arc: on his `receive` errand at 4-5 m/s with the
     ball coming from behind at 7-14 m/s near its point. He was there first
     -- the ball struck to his feet at the spot (`BEHIND_EARLY`) -- and still
     stepped `THROUGH` past the point, paced to be early, so it came into
     his back.
     - `SimReceiving.early_to_feet` (off): that ball met as a ball to feet.
       The drill: arrived 46% to 63%, the price unchanged under it (Brier
       0.303 to 0.446: it still prices the old act). Over `through-ball`,
       `block`, `4v3`, `3v2` and `pocket` (100 trials each) goals 14% to
       13%, through balls said 0.2-0.6 arrived 0.75 to 0.88.
     - `SimReceiving.behind_met` (off): the man on a run in behind meets
       the through ball as the receive does, from its strike only. In
       `through-ball` goals 23% to 35%, a man in behind 6 to 32 trials (26
       ending in a shot), shots from 24.4 m to 13.4 m and from 22 m or
       further 55 to 4. The five rows: goals 14% to 17%; through balls
       said 0.6+ arrived 0.93 to 0.85, Brier 0.152 to 0.170. Both: 16%.
     - Both, in matches (`_quality_probe.gd`, eight seeds of 30 minutes,
       against `bend_bodies_only` on): the 1.0 side against 0.6 completed
       22 of 26 through balls against 12 of 23, shot 8.6 to 9.8 a 90 and
       scored 7 to 8; the 0.6 side 2 to 1. Between 1.0 sides through balls
       13/23 to 14/23, shots 9.0 to 6.4 a 90 for both, goals 8 to 6.
     - The owner on the reel of seed 1 with both: mostly good; the first,
       t9765 (#8 to #9), reads as a missed receive, the ball ending up
       behind him. It is not a touch he missed: at t9841 the striker, on
       his run at 6 m/s with a defender on him (challenge 0.9), chose a
       first-time pass 12 m back to #7 (0.045) over taking it down (hold,
       -0.024), and #7 had it a second later. The through ball had been
       priced with 0.30 of his onward carry (`arrival_gain`); the hold,
       worth the best ball he could play next, has no carry in it. Valuing
       the hold for that carry (`hold_runs_on`) lifted it to 0.032 there,
       still under the lay-off, and moved no attack row (goals 18% and
       18%); taken out.
     - `behind_met` and `early_to_feet` on since 2026-10-20.
     - The owner, told so: it is the turn that looks wrong -- he stopped the
       ball, turned round and made the pass, and continued too far with a
       very wide turning circle. It is #8 before the through ball: at
       6.2 m/s he played the ball back behind himself (t9664), braked at
       8 m/s^2 to 2.4, and turned at a held 2.4 m/s round an arc; 1.68 s
       from his touch to the pass.
   - **The planted turn** (`SimPlayer.planted_turn`, off; `tools/_turn_bench.gd`
     sets one man at a pace and asks for a spot 5 m off at an angle). A
     reversal was held at the hairpin ceiling (`TURN_SWING`), about 2.1 m/s,
     over `TURN_PIVOT`, so it was run as an arc: from 5 m/s 1.30 m past the
     turning point, 1.52 m wide, back level with it at 1.08 s (the 5-0-5
     test's turn is 0.6-0.8 s). Planted -- past `PLANT_ANGLE` he brakes to
     `PLANT_SPEED` at `PLANT_BRAKE` times his running brake and turns on the
     spot -- 0.97 m, 0.81 m, 0.88 s; from 7 m/s 2.52 m, 2.14 m, 1.50 s to
     1.90 m, 1.13 m, 1.22 s. The cut of 90 degrees is untouched (1.75 m
     past at 5 m/s). The race predictor (`SimValueField.time_to_arrive`)
     reads no turn at all: to the spot from 5 m/s at 180 it says 1.67 s,
     the arc took 2.12 and the planted turn 1.92. In the match at t9660 #8
     passed 0.33 s sooner (1.35 s). `act-audit` and `pose-audit` hold
     (floating 4 to 18 frames of 20000, limit 1%); scenario checks: nothing
     moved (`take-on` fails with it off as well).
     The owner on a reel of eight turns near the ball (seed 1): it looks
     good. On since 2026-10-20; with the receive switches, scenario checks
     against the defaults before: nothing moved.
   - **The long shot, set** (`tools/_long_shot_drill.gd`, 300 trials,
     22-38 m, a 1.0 shooter alone against a 0.6 keeper): scored 46%, 27%,
     25% and 32% by four-metre band, priced 0.39-0.33, on target 75-89%
     and the keeper beaten by 30-56% of those. Struck without its curl
     (`--straight`) 13-29%. Two keeper switches moved it and are out,
     because the keeper is not yet a model to fit to: diving as late as a
     full dive allows (goals from 30-38 m 25-32% to 19-22%), and the save's
     pace term read against the flight he had to watch (a ball at his hands
     from 33-37 m was kept out 82-87%); together 11-15%.
   - **The bend priced on the bodies alone**
     (`SimShotOptions.bend_bodies_only`, off): the bend's keeper half read
     him where he stands at the decision, and a bent ball from 30-38 m was
     beaten 1.00 against 0.15 straight. On, the drill's price at 30-38 m
     0.33 to 0.17-0.18, Brier 0.237 to 0.176. The reel's 38 m shot (t6170)
     falls under the carry and the through ball. Over every `_attack.gd`
     row (60 trials): shots from 24 m or further 84 to 31, from inside 16 m
     97 to 119, goals 21% to 20%; `4v3` 18% to 30%, `1v1-clear` 28% to 15%
     (it carries on and is caught, lost 12% to 32%), `block` 7% to 8%.
     With `shot_from_act` off as well, football's fit with no keeper in it,
     the long shot reads 0.03-0.05 and past 30 m is not offered.
     In matches (`_quality_probe.gd`, eight seeds of 30 minutes): the 1.0
     side against 0.6 shot 9.4 to 8.6 a 90 and scored 10 to 7, the 0.6 side
     1 to 2; between 1.0 sides shots 11.2 to 9.0 a 90 for both, goals 9 to
     8; crosses 5 to 10 and 6 to 10 played. Seed 1 at 1.0 v 0.6 over 90
     minutes (`_moments.gd`): no shot from beyond 27 m, where the reel
     with `one_contest` and `lane_unseen` had two from 36-38 m.
   - **The through-ball drill was scoring offside balls as arrived.** Its
     runner was placed half a metre onside at up to 7 m/s, and over the
     0.4 s settle he crossed the line: at the decision he was beyond it in
     161 of 297 trials (the passer saw 95 of them), and the drill counted his
     touch as the ball arriving. Every drill figure above is inflated by it.
     Now he is set back by what his run gains on the line over the settle
     and a wind-up, and a ball flagged at the strike scores as `offside`, not
     arrived: 20 of 295 still are, every one of them onside at the decision
     and beyond the line at the strike (the price does not see the wind-up
     carry him off). On the defaults the drill reads Brier 0.376 against 0.240
     for the base rate, arrived 60%. Both drills now split the through ball by
     how the receiver meets it (`SimReceiving.announce`): to feet, on a run in
     behind, led.
   - **The through ball to feet, priced as one** (`SimPassModel.feet_priced`). With `early_to_feet` the runner there first checks back and takes
     it as a ball to feet, 10-15 m short of its point and often in front of
     the line; the price still read it as a run onto it. On the defaults the
     to-feet balls were 244 of the drill's 295, said 0.18 and arrived 61%
     (Brier 0.403); in five attack rows (`through-ball`, `block`, `4v3`,
     `3v2`, `pocket`, 100 trials each) 42 played, said 0.48 and all 42 arrived.
     On, it is priced as a ball to feet with the contest, his race
     (`_in_time`) and the lane each asked where he meets it (`meeting`), not
     at its point. The drill: Brier 0.376 to 0.252, to-feet 0.403 to 0.253.
     The attack rows: through balls 200 to 266 played, Brier 0.178 to 0.140,
     to-feet 42 to 118 played, Brier 0.276 to 0.132 (said 0.71, arrived 0.87;
     said 0.87, arrived 0.97). `block` goals 2% to 9%, lost 72% to 54%, a
     through ball on the list priced 0.18 to 0.45 and played 28 to 93 times;
     `4v3` 26% to 29%; the others held. Asked as a ball to feet but with the
     lane and the race still run to the point, the drill read 0.408; with the
     lane to the meeting, 0.250. The lane to the meeting for every ball to
     feet made the ordinary pass worse (other balls Brier 0.093 to 0.107,
     balls said 0.49 arrived 24%), so it is the through ball's alone.
     What is left is the race at the meeting. In the drill the top of the
     price is flat (said 0.68, arrived 69%), and the balls lost are taken by
     the centre-back marking the runner, a tick before it reaches him (trial
     132: priced at `space` 0.99, the runner 1.13 s to the meeting against
     the centre-back's 1.79 s; in the act the centre-back was there in about
     1.0 s). Two terms are in that gap: the aimed contest charges the marker
     `AIMED_STEP_IN` (0.55 s) though he is running along the road, and
     `time_to_arrive` has the runner, going 4.9 m/s forward, turn back to a
     point behind him at no cost (the turn the race predictor does not model,
     below). The runner in behind is not mispriced the way the backlog had
     it: in the attack rows his balls said 0.73 and arrived 0.85 (Brier
     0.142), with or without the switch.
     In matches (`_quality_probe.gd`, eight seeds of 30 minutes): the 1.0
     side against 0.6 completed 22 of 23 through balls against 14 of 17,
     shot 13.1 to 12.4 a 90 and scored 8 to 11; the 0.6 side 0 to 1.
     Between 1.0 sides through balls 20/24 to 27/40 for both, shots 7.2 to
     5.2 a 90 for both, goals 6 to 7. Struck to feet is rare in matches: one
     through ball in twelve on seed 1 over 90 minutes, five over seeds 1-3
     (`_moments.gd` now tags each through ball with its price and whether it
     was struck to feet). Their reel: `runs/clips/through_feet_priced.mp4`.
     The owner on it: looks good. On since 2026-10-20; scenario checks
     against the defaults before: nothing moved.
   - **The race predictor already prices the turn; it does not price the
     stop.** `tools/_turn_bench.gd` now also drives the man through the spot
     flat out, which is the race `SimValueField.time_to_arrive` times: from
     5 m/s straight on 0.72 s against a predicted 0.71, at 180 degrees 1.67
     against 1.67, at 135 1.52 against 1.68. The 1.92 s at 180 above is
     `steer_to` braking him to a stop on the spot, which costs 0.25-0.3 s at
     every angle, straight on included, and which the predictor does not
     read. Whether that matters for a man who must arrive set (a receiver)
     is not measured: in the through-ball drill the runner almost never
     stands on the price's meeting (11 of 244), the act re-solving it each
     tick.
   - **The ninety-degree cut** (`_turn_bench.gd`; `_moments.gd --cuts` lists
     every cut of 60-120 degrees near the ball). From 5 m/s he brakes to
     3.5 m/s and drives out owing 57 degrees, 1.75 m past the turning point
     and as wide; from 7 m/s 2.67 m, most of it braking distance. Holding
     the pace until 20 degrees were left: 1.58 and 2.64 m, and the reversal
     slower (1.92 to 2.00 s); braking on a planted foot past 70 degrees:
     1.61 and 2.24 m; both 1.43 and 2.17 m. The owner on a reel of eight
     cuts on seed 1 (`runs/clips/cuts_seed1.mp4`): fine, but for one where
     the pass was made with his back to the target. Both switches taken
     out. The bench gives the order at the turning point, an unplanned cut,
     where a real player needs a stride or two to plant.
   - **Strikes with the ball behind him.** That pass (seed 1, t6526) was a
     clearance by a centre-back whose hips had turned the short way to a
     look 194 degrees round, away from the ball he had just pushed, so he
     struck it with the ball 127 degrees off his facing. Hips turning the
     long way through his run (`turn_through_run`) made it worse over the
     match and is out. `./run.sh act-audit` now asks where the ball was at
     each footed touch: on seed 1, 16 of 153 ground passes and 16 of 140
     dribbles were played on a ball more than 110 degrees off his hips; on
     seed 2, 18 of 167 and 20 of 167. Every one of the passes came after a
     wind-up of 0.15-0.30 s that turned the hips onto the line while his
     plant spot behind the ball was 0.5-1.7 m away and from a standstill he
     covered almost none of it, so he faced the target with the ball at his
     heels. `SimExecution.plant_first` (off): a man level with the ball or
     past it on the line winds up until he has come round to the plant
     spot (`plant_wait`, at most 1.2 s), running for the whole of it, and
     every price of a strike reads the same wind-up. Passes on a ball
     behind him 16 to 6 on seed 1 and 18 to 9 on seed 2. But keep-ball (100
     trials) lost the ball much more: rondo kept 46% to 28%, 4v2 42% to
     23%, passes charged down roughly doubled, and passes said 0.93
     arrived 83% against 0.91 and 93% (Brier 0.100 to 0.169). Most of the
     extra losses are not the waited strikes: trial 10 of rondo, a 30 m
     pass priced 0.93 after a 0.17 s wind-up with a presser 1.35 m off
     closing at 3.8 m/s, charged down. The quick release with the ball
     behind him was what kept those balls; without it he passes later,
     under pressure the price reads as none.
     Narrowed to a ball more than 100 degrees off the strike's line from him
     (`PLANT_ARC`; a pass across the body is played as it is): passes on a
     ball behind him 16 to 2 on seed 1 and 18 to 2 on seed 2.
   - **The presser in the wind-up** (`SimPassModel.press_windup`). The
     lane gave every defender's start the wind-up's delay, and the presser
     already running at the ball was read only by `foot_cut`, at his
     position carried on his velocity, all or nothing. Now his race to the
     ball over the wind-up is one more way the lane is cut (`press_cut`): a
     logistic on the wind-up less his time to reach it, his recovery added,
     no reaction if he is closing. Keep-ball, 300 trials a drill
     (`--dump on` now writes the press on each pass): Brier 0.0956 to
     0.0920; a presser closing at 4 m/s or more said 0.80 and arrived 72%,
     with it 0.77 and 73%; kept 44/44/49/31% to 43/45/50/31% (rondo, 4v2,
     3v1, 3v2). A presser within 1.5 m was still read high (said 0.73,
     arrived 53%): those were lofted balls, whose rising stretch
     (`_rising_survival`) never read him. With it there as well: Brier
     0.0893, a presser within 1.5 m said 0.67 and arrived 66%, 1.5-2.5 m
     0.72 and 71%, closing at 4 m/s or more 0.75 and 74%; kept
     43/43/49/28%. The attack rows and the lane drill do not move (other
     balls 0.106 to 0.108); scenario checks: nothing moved.
     In matches (`_moments.gd --pressed`, four seeds of 90 minutes at 1.0 v
     1.0, the press read at the wind-up and a ball taken in it counted as
     not arriving): off, 63 such passes, said 0.91 and arrived 62%, said
     0.70 and 38%, 13 taken in the wind-up, Brier 0.309; on, 25 played,
     2 taken in the wind-up, Brier 0.289. Read at the strike instead, the
     same passes looked under-priced: the presser who had not got there yet
     is the one the strike still finds closing.
     `_quality_probe.gd`, eight seeds of 30 minutes: between 1.0 sides
     passes a spell 3.84 and 3.40 to 2.27 and 2.47, controlled spells of
     five passes or more 42% and 38% to 28% and 27%, spells 162 to 227,
     shots 5.2 to 11.7 a 90 for both, goals 7 to 11; the 1.0 side against
     0.6 shot 12.4 to 7.1 a 90 and scored 11 to 11, the 0.6 side passed
     110 to 92 a 90. Spells end lost more (66 to 88 between 1.0 sides):
     what the side does instead of the pass into the press is next.
     On since 2026-10-20 (the owner on a reel of eight such passes); scenario
     checks against the defaults before: nothing moved.
   - **`plant_first` with the press priced**, the lofted ball's too:
     keep-ball (300 trials a drill) kept 38/41/51/32% against 43/43/49/28%
     with the press alone, Brier 0.111 against 0.089 -- a waited pass is
     taken before it is struck more often than either price reads; the ball
     lost in the wind-up is not a pass, and keep-ball's kept share is the
     measure of it. Passes on a ball behind him 7 of 154 on seed 1 and 2 of
     172 on seed 2 (`act-audit`). In matches (before the lofted ball was
     priced) between 1.0 sides passes a spell 2.17 and 3.27, goals 7; the
     1.0 side against 0.6 shot 12.0 a 90 and scored 8. `_moments.gd
     --waits` lists every wind-up stretched for him to come round the ball:
     21 in 90 minutes of seed 1, 0.18-0.77 s of it. The owner on a reel of
     eight: good. On since 2026-10-20; scenario checks against the defaults
     before: `counter-press` won it back 50% to 0% at 8 trials, 25% to 15%
     at 40 (about one standard error); nothing else moved.
   - **What the side does instead of the pass into the press.** Not what it
     looked like: the hold and the carry under pressure are priced too low,
     not too high. Every decision scored on whether the side still has the
     ball at its next one (`_keepball.gd --acts on`, and in matches
     `tools/_act_price_probe.gd`): in keep-ball, under a presser within 4 m
     closing at 3 m/s or more, the hold said 0.79 and kept 98%, the carry
     0.65 and 92%, the ground pass 0.75 and 85%, the lofted pass 0.91 and
     73% (the lofted ball is high even unpressed: 0.93 and 78%). In matches
     with `press_windup` on, the pressed pass was replaced by carries (38 to
     113 in four matches) and setting touches (3 to 35), priced 0.65 and kept
     86-89%. The carry's price orders its balls (said 0.2-0.4 kept 75%,
     0.4-0.6 90%, 0.6-0.8 93%, 0.8+ 98%) but charges three times the loss:
     its two pressure terms, the race to the landing (`escape`) and the
     pressure and skill tax, each charge 0.15-0.2 and neither tells the kept
     from the lost (kept 90-94% across both), and they read the same man.
     Losses follow how near the presser is (within 1 m 22% lost, 1-3 m about
     10%, past 3 m 1%), which is the contact rule's own shape: inside
     `CHALLENGE_RADIUS` he commits to a challenge at about half a second's
     rate and wins it on the contest's weights, about four times in ten.
   - **The carry's man priced as the contact rule takes the ball**
     (`SimCarryOptions.carry_contest`; `SimDuel.take_chance`, on the
     weights `_resolve_contest` draws from, now `SimDuel.contest_weight` for
     both): his chance to commit within the touch's time and win, in place
     of the race and the two taxes. Keep-ball (300 trials a drill): a carry
     under pressure said 0.87 and kept 93%, by band 0.73 and 85%, 0.86 and
     93%, 0.94 and 95%; Brier 0.151 to 0.075 (base rate 0.069). Carries
     3046 to 5090, kept 38/41/51/32% to 34/47/41/30%. In matches (four
     seeds of 30 minutes, 1.0 v 1.0) a pressed carry said 0.84 and kept 86%,
     and the pressed pass said 0.75 and kept 93%. `_quality_probe.gd` (eight
     seeds of 30 minutes): the 1.0 side against 0.6 passed 128 to 99 a 90,
     2.82 to 1.80 passes a spell, scored 8 to 12; between 1.0 sides passes a
     spell 2.17 and 3.27 to 2.21 and 2.36, goals 7 and 7. A carry run under
     pressure (`_moments.gd --carries`, three matches) reaches a teammate 46%
     of the time with it off (21 of 46) and 42% on (41 of 98): each carry is
     priced right, but a pressed man who keeps carrying is still pressed at
     his next decision, which is the carry's worth, not its success. The
     owner on a reel of eight (`runs/clips/pressed_carries.mp4`): good. On
     since 2026-10-20. Scenario checks against the defaults before:
     `wall-pass` lost 12% to 75% at 8 trials; at 40, goals 10% to 2%, lost
     30% to 55%, the one-two played 20% to 8%, carries 84 to 168 and passes
     17 to 7 -- the carrier runs at the defender rather than bouncing it off
     the striker, and is still pressed when he decides again.
   - **What a carry is worth, and the one-two.** A carry's onward loss
     (`SimDecision.onward_loss`) read the receiver's clock and his best
     outlet at the carry's horizon: under pressure it charged 1.4% for his
     next decision, which lost the ball 10.6% (keep-ball, `--acts`, the next
     act of ours after a kept one). Holds (5.9% against 8.4%) and passes
     (4.3% against 5.7%) were near. `SimDecision.carry_onward` (off) asks it
     of the man on him at his next decision, where the carry leaves him and
     with the man following (`_carry_onward`, `SimDuel.take_chance` from
     there): it orders the next loss (charged 0.00 lost 7%, 0.04 12%, 0.08
     14%, 0.12 18%) but reads about 0.07 under, and moved no row.
     `SimCarryOptions.carry_race` (on since 2026-10-20, the owner on a reel
     of eight pressed carries: good; scenario checks against the defaults
     before: nothing moved): the race to the touch, which
     `carry_contest` dropped, back as what it is in the act -- a man there
     first contests the ball itself (`SimDuel.ball_share`). Keep-ball kept
     34/47/41/30% to 38/49/46/34%, `wall-pass` lost 55% to 42%; a pressed
     carry said 0.77 and kept 94% (0.87 and 93% without it). Both with
     `carry_onward`: 39/43/48/29%. In `wall-pass` the one-two is played 5-8%
     whatever the carry's price: the carry past the defender is worth 0.243
     at its horizon against the pass to the striker's 0.078 (success 0.71
     against 0.68). Conditioning the carry's reward on
     surviving the man over the whole run (`carry_horizon`: the take over a
     second is about 0.16) left it at 8%; taken out. It was played 20% only
     while the carry was under-priced; the return is valued, and what holds
     it back is below (the one-two, priced as what it does).
   - **The lofted pass is priced right in matches.** Keep-ball reads it high
     (0.93 kept 78% unpressed, 0.92 and 72% pressed), but over eight matches
     of 30 minutes (`_act_price_probe.gd`, both sides, all switches above
     at their defaults) it said 0.75 and kept 69% unpressed and 0.75 and 78%
     within 4 m at 1.0 v 1.0, 0.74 and 85%, 0.67 and 74% at 1.0 v 0.6, about
     25 balls a band: the drill's short lofted balls in a crowd, not the
     match's. What the same tables show instead is the ground pass priced
     low everywhere: at 1.0 v 1.0 said 0.84 and kept 94% unpressed, 0.73 and
     90% under a presser closing; at 1.0 v 0.6 0.78 and 92%, 0.69 and 81%.
     The hold reads 0.89-0.90 and keeps 99-100%, the through ball unpressed
     0.63-0.72 and 83-91%.
   - **The ground pass in matches, by part** (`_act_price_probe.gd --dump`,
     eight seeds of 30 minutes at 1.0 v 1.0 and 1.0 v 0.6, 769 passes): said
     0.77 and kept 90%. Of the charge on a ball to feet, `lane` carried 52%,
     `struck` 23%, `in_time` 20%, `space` 2%. With the other parts at 0.95 or
     more: `space` at 0.70-0.93 kept 36 of 36 (keep-ball 168 of 168),
     `struck` at 0.73-0.98 kept 103 of 103, `in_time` at 0.87-0.97 kept
     97-100%; `lane` ordered them (0.60 kept 83%, 0.87 91%, 0.93 96%).
     `SimPassModel.struck_reach` (on since 2026-10-21): a ball to feet a little off its line
     is one he steps across to -- he meets the struck road
     (`SimReceiving.forecast_path`) -- so its strike is charged only past his
     reach plus how far he moves across in its flight, not a standing man's
     `pass_tolerance`. `struck` is then 1.0 on 629 of 812 passes and where it
     is not it tells (0.87 kept 82%). `SimPassModel.feet_time_at_meet` (on since 2026-10-21):
     the receiver's race asked where he meets the ball, as `feet_priced` asks
     it of the through ball, the lane still run to the point (run to the
     meeting it made the ordinary pass worse); `in_time` then orders (0.66
     kept 73%, 0.87 85%, 0.94 90%). Both: keep-ball pass Brier 0.112 to
     0.099, kept 34/47/41/30% to 38/53/42/33%; in matches the ground pass
     unpressed 0.84 and 94% to 0.85 and 93%, under a presser 0.73 and 90% to
     0.75 and 88%; `_quality_probe.gd` the 1.0 side against 0.6 passed 99 to
     89 a 90 and scored 12 to 13, between 1.0 sides goals 7 to 9. The pass
     still reads 0.79 against 90% kept, with `lane`, `in_time` and `struck`
     each about right alone: they partly measure one difficulty, and their
     product counts it more than once.
   - **Long back passes, with `struck_reach` and `feet_time_at_meet`.** The
     owner on a reel of passes with both on (`runs/clips/pass_switches.mp4`):
     mostly good, but longer, riskier passes back once a build-up is
     established (clips 3 and 5) do not make sense -- lost, it is lost in a
     worse place, and kept it gives up the attack. Over sixteen matches of
     30 minutes (`_act_price_probe.gd --dump`, which now writes each pass's
     metres toward goal, gain, loss and score): ground passes of 20 m or more
     going back 40 to 81 with both on, kept 95% to 91%, said 0.84; forward
     20 m or more 162 to 179. The risk is priced -- a long back pass lost
     costs `loss` 0.039 against a long forward one's 0.007, and its arrival
     is if anything still priced low -- but keeping the ball anywhere earns
     the side its possession value, and nothing charges for giving up an
     attack already under way: expected threat is a map of the grass, so
     going 25 m back from a settled position in their half pays only the
     grass's difference, not the defence getting to reorganise. The two
     switches waited for that to be valued, below.
   - **The attack given up is the ground, measured** (`SimPossessionValue.given_back`,
     on since 2026-10-21). `tools/_attack_value_probe.gd` scores every decision against the
     shots the rest of its possession made (24 matches of 90 minutes, 1.0 v
     1.0, 12 423 decisions): 0.012 xG anywhere in one's own half, 0.022 in the
     last ten metres of it, 0.033 in the first ten of theirs, 0.050, 0.087,
     then flat at 0.18-0.19 from 30 m on. A ball 18 m or more back from 0-15 m
     into their half made 0.008 afterwards against 0.013 for the grass it
     went to and 0.038 where it was played from; from 15-35 m, 0.022 against
     0.026 and 0.079. Nothing about an attack under way is lost that the
     ground does not account for -- the defence's depth told nothing either
     -- but the ground is worth far more past halfway than the tilt's
     straight line says (the tilt has -15 m worth 0.74 of +5 m; measured
     0.36). The switch charges an option that takes the ball back the
     measured worth lost (`measured_worth`: 0.012 + 0.0139 e^(x/15 m),
     capped at 30 m, in `value_scale`'s units) less the tilt's own charge,
     kept case only; nothing forward. Uncapped it charged a 2.6 m cut-back in
     the box 0.14. With `struck_reach` and `feet_time_at_meet` on, eight
     seeds of 30 minutes at 1.0 v 1.0 and 1.0 v 0.6 (`_act_price_probe.gd
     --dump`): passes of 20 m or more back from their half 27 (all off) and
     43 (pass switches) to 14, 8-20 m back from their half 67 and 90 to 57,
     forward 15 m or more 181 and 190 to 175; ground passes kept 90% and said
     0.78 throughout. Charged as balls per metre of their half past a free
     10 m instead (`given_back` 2), the count barely moved (101 to 90 of 20 m
     or more back, anywhere): most start 0-15 m into their half.
     `_quality_probe.gd`, eight seeds of 30 minutes, pass switches on, then
     with it: between 1.0 sides shots 3.8 and 3.8 a 90 to 9.8 and 4.9, goals
     1.12 and 0.38 to 1.88 and 2.25, passes a spell 3.25 and 2.35 to 2.36
     and 2.75; the 1.0 side against 0.6 passed 110 to 124 a 90, shot 11.6 to
     12.4, scored 2.62 to 2.25, the 0.6 side 0.38 to 0. Keep-ball (300
     trials) kept 42/53/47/36% to 43/51/46/34%. `_moments.gd --long` (now
     with direction and where from) over seeds 1-2 at 90 minutes, all three
     on: one long ball back from their half in open play, under a presser
     closing at 6.6 m/s. Scenario checks against the defaults, all three on:
     nothing moved (`take-on`'s knock past and a clearing check fail on the
     defaults too). The owner on a reel of eight long passes with all three
     on (`runs/clips/attack_given_back.mp4`): good, the odd back passes gone.
     All three on since 2026-10-21; scenario checks against the defaults
     before: nothing moved. Not measured: the forward credit the same curve
     implies.
   - **The one-two, priced as what it does** (`tools/_wall_probe.gd`: the
     `wall-pass` row from its first decision, as chosen or with `--force` the
     ball into the striker, 200 trials). The return is valued
     (`SimExecution.one_two_gain` is the whole of that ball's gain, 0.06-0.08,
     against the carry's 0.03); the ball loses on success. Forced against 1.0
     defenders it reached the striker 98% of the time, the return behind the
     marker came 65%, shots 50% of trials against 14% for the side's own
     choice (99% a carry), xG 0.067 against 0.017, lost 23% against 48%;
     against 0.6, xG 0.153 against 0.079. It was priced 0.63: `in_time` 0.62
     in 9 trials in 12 and a 13-15% onward loss, and he lost it before
     playing it on 0 times in 400. Two switches, on since 2026-10-21:
     `SimPassModel.feet_time_either` -- with `feet_time_at_meet` the meeting
     comes in front of a man who could be there (`SimReceiving.meet_line`),
     and the striker read 0.12 s late to it; a stride late he takes it at its
     point, so the arrival is two outcomes, in time at the meeting or at the
     point if he wins it there (`control_at_pass`). `in_time` 0.62 to 0.99.
     The better of the two races alone instead made keep-ball's pass Brier
     0.104 to 0.119; as two outcomes 0.121 still, kept 43/51/45/34% to
     45/49/47/33%, more balls played at 0.6-0.8 (268 to 343, arrived 81% to
     67%). In matches (eight seeds of 30 minutes, both pairings) the ground
     pass Brier 0.094 to 0.083, played 907 to 1127, said 0.78 to 0.82, kept
     89% both. `SimDecision.one_two_outlet` -- a ball into the wall priced for
     its return leaves the wall that return as his way out (`_return_quality`),
     not the passer where he stands behind the man about to follow him:
     onward loss 0.15 to 0.065. In matches it moved nothing at all (sixteen
     matches bit for bit); keep-ball Brier 0.102. The drill, both on, 200
     trials: against 1.0 defenders the ball into the wall first 1% to 44%, xG
     0.017 to 0.048, lost 48% to 32%, the return behind the marker 1% to 27%;
     against 0.6, 20% to 70%, xG 0.079 to 0.137, lost 32% to 8%. Each alone
     does less (1.0: 4% and 18%). `./run.sh scenario` at 40 trials: the
     one-two 8% to 18%, shots 17% to 47%, goals 0 to 5%, lost 40% to 32%;
     `third-man` lost 28% to 42% (about 1.4 standard errors); checks against
     the defaults at 8 trials: only `third-man`, at 2.0. `_quality_probe.gd`,
     both on: the 1.0 side against 0.6 passed 124 to 136 a 90, shot 12.4 to
     12.8, scored 2.25 to 3.38, the 0.6 side 0 to 0.75; between 1.0 sides
     passes 110 and 115 to 123 and 129, shots 9.8 and 4.9 to 6.4 and 6.4,
     goals 1.88 and 2.25 to 1.88 and 2.25, spells 103 to 127. The lane still
     reads 0.77-0.86 on a ball that arrives 98% (3). Reel: the `wall-pass`
     view off then on, seeds 1-10 (`runs/clips/wall_pass_one_two.mp4`). The
     owner on it: much better, both fixes -- but the striker never gave it
     back, which is what a wall pass is. Scenario checks against the
     defaults before: `third-man` lost 25% to 75% at 8 trials (2.0 standard
     errors; 28% to 42% at 40), nothing else.
   - **The return into the run** (`SimPassOptions.return_into_run`).
     The wall's return was a ball to where the runner was: drawn (`_attack.gd
     --draw`), the passer is a few metres on with his man beside him and the
     striker plays it 3-6 m to his feet. A ground pass leads a man only as far
     as he gets in its flight, half a second on a short ball, and the through
     ball -- whose aim solves where ball and runner meet -- was refused short
     of the offside line, with its destination guessed. With the switch the
     pattern's runner (`SimPatterns.one_two_run`) is offered the through ball
     along the pattern's run, "in behind" read as behind his marker. The
     drill (`_wall_probe.gd --seconds 9`, 300 trials): the striker gave it
     back 36% to 50% against 1.0 defenders and 18% to 44% against 0.6; the
     return into the run reached the runner 186 times in 188 (priced 0.91),
     and he shot after about half. Shots 46% to 48% and 77% to 69% of trials,
     xG 0.060 to 0.065 and 0.138 to 0.123: against 0.6 the striker turning
     and shooting himself was a little better. In matches (`_moments.gd
     --one-twos`, seed 1, 90 minutes) the pattern fired about 36 times and the
     wall gave it back 2 times to 8; over seeds 1-3, 30 returns, 21 into the
     run, 28 reached him. `_quality_probe.gd`: through balls 21 to 36 for the
     1.0 side against 0.6 (completed 86%), its passes 136 to 112 a 90 and
     2.64 to 1.65 a spell, shots 12.8 to 16.5, goals 3.38 to 4.50; between 1.0
     sides through balls 15 and 18 to 20 and 34, shots 6.4 and 6.4 to 5.2 and
     6.8, goals the same. The return carries the pattern's bias (1.79 against
     the ground pass's 0.79 in the drill), so once the pattern fires the wall
     nearly always plays it. Scenario checks against the defaults: nothing
     moved. Reel: `runs/clips/one_two_returns.mp4`, eight returns from seeds
     1-3.
     The owner on it: some really nice, but in some (2, 5) the passer barely
     moves, so the return is a ball back while the striker had better --
     clip 2 he had nobody between him and goal and gave it back. Replayed
     (seed 1, t25369): the striker on a moving ball had the return "into the
     run" 5 m behind him (0.092), a touch -0.010, and no carry: on a moving
     ball none is offered, and the touch is worth only the list's options a
     moment later. The runner is sent at 95% of his top speed, but only once
     the ball is struck, and the wall plays it first time 0.6 s later. Now
     the return is never behind the wall, and the one-two's lift
     (`SimPatterns.pass_bias`) goes only to a ball not played back.
     `SimDecision.touch_then_carry`: on a moving ball the touch is
     worth the carries he will have once it is down (`_after_touch`). The
     drill (300 trials, 9 s; xG, shots, given back), against 1.0 then 0.6:
     the defaults 0.060, 46%, 36% and 0.138, 77%, 18%; the return 0.062, 48%,
     49% and 0.120, 69%, 44%; the touch 0.055, 41%, 29% and 0.148, 77%, 10%;
     both 0.057, 36%, 45% and 0.126, 66%, 38%, lost 39% to 44% and 15% to
     22%. In matches (`_moments.gd --one-twos`, seeds 1-3) the wall gave it
     back 13 times (all to feet) and with both 8 (5 into the run), and went
     himself 24 times to 29. The touch moves every first-time decision:
     `_quality_probe.gd` between 1.0 sides passes 123 and 129 a 90 to 103 and
     112 (both: 95 and 96), passes a spell 2.41 and 2.49 to 1.64 and 1.95
     (1.72 and 1.83), shots 6.4 and 6.4 to 6.4 and 7.1 (7.5 and 8.6); the 1.0
     side against 0.6 passed 136 to 105 (100), shot 12.8 to 13.9 (12.8),
     scored 3.38 to 3.38 (4.12). Keep-ball (300 trials): kept 4v2 51% to 46%,
     3v2 34% to 38%, pass Brier 0.104 to 0.094. Scenario checks against the
     defaults, both on: nothing moved. Reel:
     `runs/clips/one_two_v2.mp4`, five returns and three strikers going
     themselves, both on. The owner on it: really good. Both on since
     2026-10-21; scenario checks against the defaults before: nothing moved.
   - **The run past the wall** (`SimPatterns.run_past_wall`). The
     runner is not late: `_wall_probe.gd --timeline` has him sent 0.03 s
     after his strike, from 2.1 m/s; when the striker strikes, 0.8-1.2 s
     later, he is 3-5 m on at 6-7 m/s and 3-5 m behind the wall, which is
     the one-two. What was wrong is where he was sent: `ONE_TWO_AHEAD` from
     himself, while the lay-off can be 22 m forward. Over seeds 1-3
     (`_moments.gd --one-twos`, 90 minutes, which now prints the run's end,
     the runner at the return and the wall's first decision) 28 runs in 80
     ended behind the wall, where the return into the run is never played:
     2 were given back. With the switch the run ends at least
     `ONE_TWO_PAST_WALL` past the wall: returns 9 to 18 (13 his, 4 theirs),
     the wall keeping it 71 times to 68, the lay-off lost 9 times to 15.
     The drill does not move (its run already ends past the wall): 200
     trials, against 1.0 then 0.6, xG 0.057 and 0.131 to 0.053 and 0.138,
     given back 44% and 40% to 45% and 41%. Scenario checks against the
     defaults: nothing moved. Where the run is past the wall and the
     return is offered, the wall mostly takes a touch or plays someone else:
     the return, said 0.7-0.95, is usually credited a gain of 0.005-0.015.
     Reel: `runs/clips/one_two_past_wall.mp4`, eight returns, on. The owner
     on it: much better, passable as real football; in one or two (2, 5)
     the runner played it back to the wall after the return. Replayed: in 5
     (seed 2 t5203) a full-back's one-two with the holding midfielder in
     our half, and the ball back to him 9 m was one choice in three. In 2
     (seed 1 t12517) the run ends `ONE_TWO_PAST_WALL` past a striker on
     their back line, which is into it: the runner takes the return at 7.3
     m/s 39 m out with their centre-back 6 m in front and coming, every
     carry on is priced 0.00-0.16 and the hold 0.22, and the ball back to
     the striker 4 m away is the best he has. The run's end does not look
     for the gap in their line. On since
     2026-10-21; scenario checks against the defaults before: nothing moved.
   - **The run into the gap** (`SimPatterns.run_into_gap`). The run's
     end is probed across `ONE_TWO_GAP_REACH` either side of his line, at
     its depth, for the most room from their nearest outfield man, charged
     for bending off the line and kept wide of the wall
     (`_one_two_gap_z`). `_moments.gd --one-twos` now prints the room at
     the run's end and when he takes the return, and what he does next.
     Seeds 1-6, 90 minutes, off then on: fired 187 and 208; the run's end
     8 m clear of their nearest on average to 9.5, and within 4 m of a man
     22 times in 159 to none; returns 37 to 46, his 26 to 39. The room when
     the return reaches him hardly moves, 4.1 m to 4.5: the line shifts and
     his man goes with him in the second the run takes, and the end is
     chosen once, when it fires. What he did with it, of 26 and 39: back
     to the wall 8 and 10, on to another man 7 and 14, a mate had it next 2
     and 10, lost 8 and 4, a shot 1 and 1. The drill (200 trials) and the
     scenario checks against the defaults: nothing moved. Reel:
     `runs/clips/one_two_gap.mp4`, eight returns, on. The owner on it:
     looks great. On since 2026-10-21; scenario checks against the defaults
     before: nothing moved.
   - **Why the wall keeps it.** About 35 firings a match and the return
     played after 8 of them. `_moments.gd --one-twos` now says, at the
     wall's first decision, whether the return into the run was listed and
     which gate refused it (`SimDecisionTally.last_behind_gate`). Over
     seeds 1-6, of 176: listed 104, played about a third; "not in behind
     anybody" 69 -- he is still 3-10 m behind the wall and the meeting point
     is short of his marker, where a touch while the run develops is the
     football. Listed, the return loses on small margins: its gain is the
     map at the point (`xt_at` x `line_broken`), 0.005-0.02 in midfield,
     as are the balls it loses to, and both scores are mostly the value of
     having the ball. One man taken out of the game moves `line_broken` by
     a tenth of its range, on a map near zero there, so the one-two's
     whole point is credited nearly nothing. Not changed: it is the value
     of every pass, not of this move. Free, the wall also took it down:
     seed 2 t23793 the hold was the best pass now (0.098) x the take-down
     prior 2.52 x the look 2.00. Tried and taken out: both dropped
     for the wall of a live one-two on a ball arriving moved returns 46 to
     47 over seeds 1-6, the wall carrying 49 to 33 and passing elsewhere 65
     to 75 -- freed of the hold he plays another ball, not the return.
   - **The gap followed** (`SimPatterns.gap_follows`). The run's end
     is probed again every off-ball tick until the return is struck
     (`_follow_gap`), charged for bending off the end he is running to.
     Seeds 1-12, off then on: the room when the return reaches him 4.2 m
     to 4.9 and under 2 m 13 times to 6, but returns 87 to 78, his 75 to
     62, and lost after 15 of 75 to 23 of 62, mostly after he had carried
     it 1-8 touches with 4-9 m of room (about 2 standard errors); returns
     a firing 22.7% and 22.6%. Reel: `runs/clips/one_two_gap_follows.mp4`,
     five lost after and five that went on. The owner on it: the runs look
     really good, the losses mostly good defending and mistakes after the
     one-two was done. On since 2026-10-21; scenario checks against the
     defaults before: nothing moved.
   - **The run switches in matches** (`_quality_probe.gd`, eight seeds of
     30 minutes, the 1.0 side first; before both, `run_past_wall` alone,
     now). Against 0.6: completed 84.7%, 87.4%, 79.7%; shots a 90 12.8,
     15.0, 13.1; goals 4.12, 4.50, 3.00; spells lost 89 of 123, 98 of 140,
     105 of 139; the 0.6 side scored 0, 0.38, 0.75. Between 1.0 sides:
     completed 83.1% and 81.7%, 77.5% and 80.3%, 77.0% and 79.7%; goals
     1.50 and 1.88, 2.62 and 1.88, 1.12 and 0.75; spells lost 95 and 99,
     94 and 103, 114 and 116. The columns move as much among themselves
     as between them: eight half-hours do not separate them. Over 24
     seeds, before all three run switches and now: between 1.0 sides spells
     lost 77.0% and 78.6% to 79.8% and 82.5%, completed 81.0% and 80.1% to
     83.6% and 79.5%, goals 25 to 21; against 0.6 the 1.0 side lost 72.4%
     to 71.0%, completed 83.5% to 84.5%, scored 32 to 33, shot 13.4 to 14.4
     a 90, and the 0.6 side shot 2.0 to 4.0. Nothing past two standard
     errors; the ball lost a little more often between equal sides.
   - **Free kicks in the instruments.** `_moments.gd --carries` and
     `--pressed` captioned a carrier fouled as lost when his side later lost
     the free kick (seed 2 t23732), and `_act_price_probe.gd` dropped every
     restart. Both now end the act at a foul, kept for the side fouled. The
     carry numbers above, taken before, are a little pessimistic for it.
   - **Penetration: where the ball into the box breaks** (2026-10-22).
     Who ends a ball played into their box, in matches (six seeds of 30
     minutes, 1.0 v 0.6 and 1.0 v 1.0, 68 balls): the man it was for 51%,
     a mate 7%, a defender on the way in about a third, a defender at his
     feet 4%, their keeper 4%. The keeper is not what stops it. Few go in:
     about 7 a side a 90 at 1.0 v 0.6, 10 at 1.0 v 1.0.
     `tools/_box_chain_probe.gd` follows the chain. With the 1.0 side on
     the ball 20-55 m out, their back line stands 20-24 m from goal, so
     nobody of ours can be in the box onside (a mate there at 3-19% of
     decisions; within 3 m of their line or past it 28-53%). Getting in
     is beating that line. Inside 30 m the 1.0 side against 0.6 carries
     (43 of 80 decisions) and plays the ball into the box 6 times.
     In `block` (`tools/_attack.gd`, 100 trials) the ball into the box is
     on the list at 77% of decisions and played at 21%, 76% reaching him.
     Its opening ball is a through ball to the striker's feet at the
     box's edge (0.8, nearly every trial), which he takes on the chest
     with his back to goal and lays wide. After that the square ball
     across the box decides: priced 0.15-0.40 to arrive, gain 3.17, and
     it takes the whole softmax. The gain is the receiver's shot at the
     cap (0.92) times `SQUARE_CONVERT` times the appetite, about 5.7.
     - `SimPassOptions.shot_when_met` (off): the receiver's shot priced
       after the wind-up and the flight, as the carry toward a shot is,
       for the square ball, the driven ball and the pull-back. Off, it is
       priced as if struck now, with the defence where it stands.
       Bit-identical off. In `block` the square ball's xG falls from 0.92
       to 0.72 typically (gain 3.17 to 2.48) and still takes the softmax
       at 0.2. The 0.92s left are the keeper caught off his line (`beat`
       1.00 at 7 m out with the receiver 11.6 m out): a keeper finding,
       noted, not priced against. Rows (100 trials, off then on): against
       0.6 `block` goals 9% to 7%, `cross-pullback` 33% to 35%, `4v3`,
       `3v2`, `2v1` within a point; against 1.0 `block` 4% to 1%, the
       rest within two points. Not taken.
     - `SimOffBall.box_by_delivery` on today's engine (it was measured
       before stack L): the striker on a run in behind 34% of ticks
       against 5%, through balls played 34 to 59, a man in behind 5 in
       100 (10 in 100 off), goals 9% to 4% against 0.6 and 4% to 3%
       against 1.0. As before, the runs come and the ball does not get
       in behind.
     What decides the shape of the next step: with the appetite on, the
     square ball is played at any price, and with it off (`appetite_off`)
     the side keeps the ball longer and plays balls into the box no less
     often (165 in 956 decisions against 143 in 667).
     - **`appetite_off` on today's engine** (2026-10-22, the owner asked).
       Every `_attack.gd` row, 100 trials, on then off: goals 17% to 12%
       against 0.6 and 16% to 12% against 1.0; shots fewer, closer (1v1
       rows 18-20 m to 12-14 m) and priced higher, and good chances let
       go far more often (2v1 11 to 33, cross-pullback 19 to 37 against
       0.6). `1v1-chased` shot 81 to 14 against 0.6 and scored 26% to 4%.
       Scenario checks against the defaults: dropped `1v1-chased` gets
       the shot away 88% to 0%, `1v1-clear` on target 62% to 0% and
       shoots 62% to 12%, `1v1-onrushing` shoots 62% to 12%, `2v1` a shot
       at the end 75% to 12%. `branch` (137 moments, 274 pairs): parted
       in 16% of pairs, shots -0.022 (t -1.3), goals +0.011 (t 1.7),
       nothing at two standard errors. Not taken.
       Why, from one trace (`1v1-clear` trial 0, off): a shot from 16 m
       priced 0.37 loses to a 9 m carry at gain 0.648 and a 1.7 m carry
       at 0.828, which is the cap 0.92 times `CARRY_SHOT_CONVERT`: the
       shot at the carry's end reads near certain. He carries, is caught,
       and loses it. And holding the ball near their box is worth about
       0.18 (`POSSESSION_VALUE` x `value_scale` 4 x the tilt), which a
       shot has to beat. On, the shot carries the appetite as a bias (2.44
       at 24 m in the same trial, which goes another way from its first
       decision), so it beats the kept ball.
       Near the box the kept ball's price is the engine's own: the rest
       of a possession there makes about 0.18 (`_attack_value_probe.gd`,
       above). Where it is about four times what possessions make is
       midfield (0.104 at halfway against 0.012-0.033).
     - **The keeper where he will be** (`SimShotOptions.keeper_moves`,
       off). The 0.92 at the carry's end was `beat` 1.00: a shot struck
       later was priced against the keeper where he stood at the
       decision, so the carry round him or the ball across him read him
       beaten for certain. On, a delayed shot meets him at
       `SimKeeper.priced_stand`: his narrowed station (or the arc) for a
       ball at the shooter's point, reached at `NARROW_PACE` after his
       reaction. The keeper's own model is untouched. Bit-identical off.
     - **A missed shot is not a turnover in open play**
       (`SimDecision.shot_restart`, off). A shot's loss, their ball at
       the restart, carried our exposure (up to 2.5) and the stretch to
       the restart (up to 2.0), the costs of being countered: a 29 m shot
       priced 0.17 was charged 0.155 for missing, three times their ball
       at a goal kick (0.046). On, it is their ball at the restart.
       Bit-identical off.
     - Rows (100 trials, goals; against 0.6 then 1.0). Defaults 17%, 16%.
       `shot_restart` 17%, 15%: shots from further (3v2 18 to 24 m).
       `keeper_moves` 16%, 13%: `1v1-clear` 6% to 20% (priced 0.23,
       scored 0.23), `through-ball` 28% to 39%, but `cross-pullback` 33%
       to 15% and 41% to 7%, `1v1-chased` 26% to 12%. Both and
       `appetite_off` 15%, 12%: `1v1-clear` 28% (priced 0.40, scored
       0.40), `1v1-chased` 13%, `cross-pullback` 15% and 14%.
       The cut-back's shot is priced with no delay, so still against the
       frozen keeper; with `shot_when_met` as well `cross-pullback` is
       22% and 22% (all four on: 20% and 26%), and the winger now shoots
       himself into the bodies: 44-46% blocked, priced 0.34 and scoring
       0.21. The default's 33-41% was the cut-back priced against a
       keeper who does not move and an act whose keeper is beaten by it.
       Next: the block price for a shot from the angle
       (`SimDuel.block_survival`, `shot_blockers`) against what blocks it.
       None taken; the appetite stays.
   `tools/_storyboard.gd` draws a spell from above as a PNG contact sheet;
   `tools/_support_probe.gd` counts safe passes a decision;
   `tools/_pass_death_probe.gd` says where a lost ground ball died.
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

## The order, 2026-09-26

Most of the list comes from four causes, so they go first:

1. ~~The unseen defender braked~~ and ~~nothing read the score~~: done.
2. ~~Wide play is steered infield~~ (51): done. The map's forward is toward
   the goal, the carry is charged along the run, and a pass for a shot is out
   of the length prior. The winger reaches the line and cuts it back; crosses
   stay rare until the box is attacked (3).
3. ~~Too few men attack the box when a cross is coming~~ (29): done, and the
   cause was not the one named here. The off-ball layer re-plans every 12
   ticks already; what limited the box was the winger on the ball claiming one
   of the three points himself, and range caps measured from the ball (42 m)
   and a 26 m run cap that refused the far winger and the late midfielder.
   Two men now attack the box while the winger has it, up from one. Crosses
   stay rare, and that reads honest: carrying to the line and cutting back is
   priced above a cross to two men.
4. ~~Time is not priced~~: done for the shot. `expected_goals` takes a delay,
   and the shot after a carry or a setting touch is priced against the
   defence as it will be then. The volley is struck, not carried (goals 46%
   at n=24), the long-range row shoots from 17.5 m not 11.6. Left: the
   release rate (28), and the first-time finish off the cut-back (12%).
5. ~~Conceding corners~~ (50): put-outs and cross blocks, about 1.6 a team a
   match from about 0.3. ~~Pressing as a unit~~: the counter-press wins it back
   46% from about 30%. Under the harder press the `build-up` centre-back carries
   out rather than passing (still out 67-71%); its short-pass check is wanted.
6. **The switch** was generated all along (the passer's memory already sees
   the far side); it was aimed 19.5 m in front of a standing winger. Lofted
   balls now drop where he wins it (`SimPassModel.lofted_lead`): arrival 0.19 -> 0.39.
   It still loses: a 38 m ball lands in tolerance 47% of the time and the
   aerial term charges a header on a ball he would chest down -- the pass
   model's calibration, 24. The one-two is priced as one act
   (`SimExecution.one_two_gain`): the return counts the passer's run onto it
   (`arrival_gain`), and a ball played for the return is out of the length
   prior, as the cut-back is. The ground ball to a pattern's runner carries
   the pattern's nudge (`SimPatterns.pass_bias`), which only the lofted ball
   had. In `wall-pass` the striker now shows for it (`SimOffBall.plant`); left
   alone he set off on a box run on tick three. At clock 10 the ball into the
   wall is now 3%, 23% and 20% of the first three decisions (from 0%), and
   the bench still reads 8-10%: the carry beats the marker, and the wall is
   free, so he takes it down before returning it (the composed receive).

**What the order left: 24**, now built where balls are played (proposal 6).
The switch and the build-up end at the pass model's success.

## Open proposals

1. **33 — the runner ahead of the ball.** The chain now runs end to end: the
   run in behind is offered to 70% of committed runners, scores best rarely and
   is played rarely. What is left is rate — how often the run is made and picked
   — which is frequency tuning, not mechanism. The `box` run is made about fifty
   times a match and received 5%.
2. **51 — nothing takes the ball to the byline.** The cut-back and the cross from
   the line are built and wait on a ball that never arrives (the pull-back offered
   0 times in fifty match-minutes). `tools/_byline_probe.gd`: the value map prices
   the byline cell level with the infield one, and the facing tax (0.46-0.72 on
   any carry off the man's goal-facing) steers every carry infield. Open question:
   should a multi-touch carry pay first-touch facing on its whole direction, when
   locomotion already charges the turn as time?
3. **29 — a corner the attacking side attacks.** The delivery lands 5-13 m off
   the post aimed at and the nearest of ours is 5-9 m from it. Headed attempts
   are rare. The run and the cross are rarely live in the
   same tick in open play: the off-ball layer re-assigns intent only when a man on
   the ball is deciding, and the wide moment falls between.
4. **30 — the rest of positional play.** The link station is built; touches
   by third are now 21/51/28% (four matches, 2026-09-26), close to football. The owner wants fewer offsides, by eye,
   though the count sits inside its band.
5. **28 — touch rate** — no longer the problem stated. A man holds the ball
   1.2 s on average (2.5 s in an attack), a pass comes every five seconds of
   play, and passes are now too *few*: 98 a team a match against the owner's
   132-154 a team.
   Carries and passes are both calibrated (said 0.85, kept 90% in an open lane;
   passes above), so the balance is a value question, and a tuning one.
6. **24 — the pass model's calibration** — built where balls are played.
   Measured with `tools/_pass_explore_probe.gd --explore 0.35`, which plays a
   random pass off the list in a third of decisions, so the model is read on
   balls it would not have chosen, and follows each ball to its first touch,
   restart or keeper; `tools/_pass_explore_report.py` reads it. The played
   balls' calibration flatters: before, explored ground balls priced 0.02
   arrived 52% and lofted and through balls barely separated at all.
   Three causes, each the model pricing something the engine does not do:
   - **The man in the lane was never sent to it.** The chase stood a man on
     the ball's path and never counted his leg, so a defender half a metre
     off a pass had it come within reach 65% of the time. `SimChase.leg_point`
     (a pass in flight only) and `_add_lane_legs`.
   - **The lane priced the aimed line, not the struck ball**, and multiplied
     defenders as if the ball could pass each independently. Averaged over the
     strike's own error (`lane_survival`'s `sigma`), one line for everyone.
     Per defender the price now tracks what happens up to about 0.6; at 0.8
     and over it still reads about 0.2 high.
   - **The ball in the air and the ball into space were delivered if they
     landed within a tolerance** (seven metres at thirty). Priced over where
     they land, across the line and along it, with a miss over a line counted
     as their restart (`SimPassModel.landed`).
   Also: `DRIVEN_LANE` 0.55 -> 0.4, and a man recovering is late to the lane
   by what is left of it. Explored said/arrived, 25 matches: ground 0.48/0.54,
   0.63/0.70, 0.78/0.79, 0.93/0.91; lofted 0.18/0.45, 0.48/0.51, 0.77/0.69,
   0.91/0.78 (from 0.07/0.54 and 0.93/0.73); through, played, 0.48/0.41,
   0.62/0.68, 0.76/0.73. Per match, both teams, 25 matches: passes 179 -> 193,
   completion 73.8% -> 72.4%, shots 11.8 -> 9.6, goals 3.8 -> 2.8; through
   balls played 15.9 -> 13.3 and arriving 56% -> 46%, the lane defender
   doing his job. `./run.sh control` block C: a defender 6-9 m to the side
   now cuts across a 12 m ball into space for a sprinting receiver 25-28%
   (was about 12%) where the model says 5-8%; in matches the ball into space
   stays calibrated.
   Left:
   - **The bottom of a ball to feet is mostly the wrong man of ours.**
     Explored balls to feet priced 0.04 arrive 31% and 0.17 arrive 37%,
     but a tenth of those reach another of ours, the target a median 25-30 m
     from the ball: the model prices the target taking it. Against the target
     alone (`outcome` `target`, 25 matches at 0f8edc4) the bottom is mildly
     harsh (0.04/0.22, 0.17/0.25, 0.34/0.38) and the rest generous (0.48/0.40,
     0.63/0.54, 0.77/0.67, 0.92/0.81). Open: whether a ball the side keeps
     through another man is the pass the model should price. The lane is not
     the bottom: per defender, unconditioned, it reads 0.31-0.43 said against
     38-42% touched at every distance from the end, and the men 2-4 m short of
     it, where the meeting point overlaps the lane, 0.42 against 38% -- no
     double charge to remove. Per pass it is generous above 0.6 (0.71 said,
     48% untouched; 0.88, 64%). A ball into space was close already
     (0.49/0.48, 0.77/0.72, 0.90/0.76, `run_on` included). The probe's `e_*`
     columns are `space`'s pieces as the engine priced them.
   - **First-time balls** are priced with the aim error the strike has
     (`SimTouch.first_time_aim` in `pass_success`/`lofted_success`); played,
     0.71 said and 79% arrived to feet against 0.75/82% controlled. About half
     of balls to feet are first time.
   - **Crosses read high**: played, 0.47 said and 31% arrived (n 42 in 25
     matches); most are headed away by the first defender.
   - **A mis-struck ball is not chased down**: safe-rated balls to feet lost
     at the far end are the badly struck ones (1.7 m off line against 1.0),
     and the receiver ends a median 1.2 m from a ball in flight two seconds.
   - **The through ball misses its aim, not its runner.** `behind_aim` now
     solves the meeting over the wind-up and the flight, and it moved
     nothing measurable (25 plain matches, seeds 100-124, before and after:
     to the target 42% -> 37%, said 0.49 -> 0.48; when the ball is nearest
     its aim the runner is 5.1 -> 5.6 m from it, 2.7 -> 2.2 m short and 2.1
     -> 2.4 m across). The ball itself comes no nearer its aim than a median
     4.9-5.7 m, and leaves the boot 2.2-2.5 m off line there: the strike's
     error, or a ball touched before it gets there. Which, first. The lofted
     ball led more than 10 m (n 45) dropped 14.4 -> 11.3 m from its man and
     reached him 31% -> 20%; too few to read.
   - On 15% of ground passes the receiver is not his side's chaser for most of
     the flight, because another man is 1.4-2 s nearer the ball's path.
7. **27 — the direct plan plays the shorter ball.** `direct_bias` values forward,
   and forward is not long. Whether it should prefer length is a football question;
   `test_tactics`'s directional check is t-gated until it is decided. Its named
   mechanic (`LENGTH_COST_DIRECT`) failed.
8. **38 and 44 — traits beside the attributes.** Roles now have weaknesses:
   `SimRole._WEAKNESSES` draws a role's typical gaps below the off-role level,
   so at quality 0.55 a centre-back's pace centres at 0.39 against a winger's
   0.55, and a striker's tackling at 0.27 (`tools/_role_shape_probe.gd`). What
   is left is the owner's shape: traits, a separate layer that makes two men in
   one role differ. Open: does a trait attach to a candidate's score or its
   generation (a value knob cannot create an option); drawn or authored; can a
   viewer see one unprompted. Waits for 33 and 30.
   At the bottom of the band (quality 0.30) the draw sits at the man's own
   level rather than above it, so 4.2 men a squad fall under
   `WorldNickname`'s absolute calamity bar, from 2.4.
9. **43 — a goal kick is nine passes in his own half and a turnover.** Nowhere
    forward to put the ball: 30 and 33 seen from the keeper. Should follow them.
10. ~~**19 — paired-run contrast.**~~ Built as `./run.sh branch`: real
    moments copied whole (`SimClone`) and played on under both settings on a
    shared random stream, so the diff is the switch's; it reports how often
    and how soon the arms part (a knob that never parts them is dead).

### The shape's lag, 2026-09-26

`Holding the shape` reads 7-8 m of "not getting there" on every errand. Two
things make it up, neither the pace alone: the stations still move at 2.6-3.8
m/s against a 1.9 m/s holding jog, and a large share is men standing inside
their errand's deadband (3-4 m, by design). Pacing the man by his station's
own speed was tried and reverted: the station's point is recomputed in steps,
so its speed read off consecutive ticks was 6-7 m/s and sent men to a
near-sprint while the lag moved 8.1 -> 7.3 m. A fix needs the station's pace
over its recompute interval, and a view of whether the deadband is the look
wanted.

### Faults found and not fixed

- `SET_PASS_SUCCESS` is a flat 0.62 estimate, not the scored pass.
- `line_broken` corrects the through ball only; the lofted ball measured worse
  with it.

### Found by the checks, 2026-09-27

`scenario --checks` at 8 trials. Each is a `wanted`
check or an audit category; watch its bookmark before building on it.

- ~~The step-in never happens in `jockey`~~: the drill's lone centre-back was
  the last man, and the sprint cut read the closing gap, so a defender still
  coming in read as facing a sprint. Fixed; 8/8, and the check is held.
- **Scenario acts that never happen in 8 trials**: the volley struck first
  time (5), the circle keeping it for five passes (`rondo`; nothing tells the
  five they are in a rondo, and a pass comes every five seconds, 28),
  `build-up` keeping it with passes of 25 m or less, both curl rows, a header
  on the left corner (29).
- **Rare, 12-38%**: the long diagonal (`switch` 12%), a shot from range (12%),
  the one-two (`wall-pass` 8%), the ball round the outside to the overlap
  (12%), a first-time finish off the pull-back (12%), chipping or rounding
  the keeper (`1v1-onrushing` 12%; read 0 until the tally counted them played).
- **`3v2` loses the ball**: 80-85% of 40 trials `lost`, a shot in 2-10%, with
  or without the step-in. Three against two should end in a shot, and the
  shot is never on the list (0 of 21 decisions in the trials it missed).
  26 of its 34 losses are the carrier's dribble taken by a defender's own
  touch with no duel logged; `jockey` loses 25 of 27 the same way.
- **The second ball after a clearance** (scenario table, four seconds on):
  the defence that wins a corner or a cross has it back with the attack
  within four seconds in 8 of 28 (`corner-left`) and 12 of 31
  (`cross-deep`); kept out of its own third 4 times in each.
- **Where the chain breaks** (the readout under each check):
  - The crossing rows: the cross is on the list in 70-90% of decisions and
    loses at a success of 0.09-0.26 against about 0.8 for the ball played.
    The cross's price, not its generation (24).
  - `cross-pullback`: a first-time shot is never on the list (0 of 9).
  - `volley`: a shot is played in 9 decisions of 12, never off the drop; he
    controls it first.
  - `1v1-onrushing`: rounding the keeper reaches the list once in 8 trials;
    `_round_the_keeper` passes and the burst's room gates drop it. The tally
    counted the gate, not the list, until the canary caught it.
- **The crossing rows rarely cross**: `cross-early`, `-right`, `-left` 0%,
  `-loaded` 12%, `-deep` 38%; no runner meets a cross as it drops (29).
- **A throw-in in the final third is lost** (0/8): the next touch is theirs or
  the ball goes out. No backlog entry owns it.
- **The counter-press drill wins it back 1 time in 8**; the two nearest close
  (75%). In matches it wins it back 46%.
### Found by the act audit, 2026-09-27

`./run.sh act-audit --seed 3`, one match. Acts sent off the man's facing
(the tick before), and turns faster than his turn rate:

- ~~The foot clearance ignores the body~~: `SimTouch.clear_line` with a
  leg's reach (`FOOT_ARC`, 100 degrees), priced along the same line; the
  put-out only where the leg reaches. Outfield clearances past 120 degrees:
  seeds 3/7/11, 6/0/3 -> 0/0/0. A throw-in with nobody to find is now thrown
  (was logged as a kicked clearance at a boot's pace).
- **Headers other than the clear are not bounded**: to a man median 101
  degrees, 4 of 11 past 120; at goal 1 of 7 past 120.
- **A first-time strike can go straight behind him**: a shot 176 degrees off
  his facing (tick 25335, the only candidate on his list), a ground pass 178,
  a lofted pass 169. `facing_penalty` prices the body; nothing refuses it.
- **Touches snap the body**: a first touch turns him up to 30x his turn rate
  in a tick (by design, "the hips swing toward where the ball is set", but
  unbounded by time), a clearance 45x, a throw-in 35x.

### Reverted, to retry later

Left in the code with their numbers. `_worth_at`, `QUOTA` show 1→2 and
`CROSS_ON` were reverted on goal cost, measured in an engine missing 33 and 51:
retry after those. `CORRELATED`, `LENGTH_COST_DIRECT` and `line_broken` on the
lofted ball failed on mechanism and are closed.

## Fundamentals not yet planned, 2026-09-27

Found by probing the engine for football it has no model of. Ordered by how
much of the match they touch; each is a mechanism, not a tuning.

1. ~~A ball goes through a body it was not played by~~: `SimTouch.body_contact`
   bounces it off, a `deflection` touch; 17-28 a match through an outfielder
   -> 6-12 (the man on the floor, just-played, winding up or letting it drop
   are left out). Smoke (n=6): pass completion 69.9 -> 66.6%, goals per 90
   5.1 -> 4.3, corners 1.9 -> 1.8. The keeper's body: see the save
   model below. Handball waits on it. Was:
   **A ball goes through a body it was not played by.** Contact exists only
   for a man who chooses to play the ball (`SimDuel.resolve_contacts`: ready,
   facing it, not letting it drop). A moving ball below head height passed
   through an outfield body 17-28 times a match (seeds 3/7/11, 4-6% of
   touches: passes, loose balls, dribbles, clearances), and through the keeper
   4-10 times, shots struck straight at him among them
   (`tools/_ghost_probe.gd`). In football that is the deflection, the ricochet,
   the ball off a shin for a corner, the handball: much of the second ball and
   of the corner count (50), and a random input every shot and pass model is
   now tuned without.
2. ~~A sprint costs nothing the next sprint can feel~~: `SimPlayer.burst`, a
   short-term store beside the match's, set to the physiology (half spent in
   six seconds flat out, empty in twelve; full again in ninety at a walk;
   top speed to 0.88 and acceleration to 0.8 below 0.6 of it). It binds
   rarely at the engine's intensity: below the knee 1% of ticks and 2-3% of
   sprinting ticks on the balanced plan; 7-14% of sprinting ticks with both
   sides pressing (`tools/_burst_probe.gd`). Was:
   **A sprint costs nothing the next sprint can feel.** One stamina pool, and
   `fatigue_factor` is 1.0 above 0.4; a five-second sprint drains about 2.5%.
   A man repeats full-pace sprints until the match has worn him down, so a
   press, a recovery run and a counter never meet legs that have just
   sprinted. Wants a short-term (anaerobic) store beside the match one; it
   decides whether a high press is a choice with a cost (§5).
3. ~~No height~~: `SimPlayer.height`, from the record or drawn per role for a
   quick-match squad (from its own stream, so the squads are unchanged). It
   sets the body a ball runs into, head reach and the leap
   (`SimAerial.leap_reach`), which weighs an aerial contest by
   `exp(reach difference / 0.15 m)`, and a keeper's reach; the figure is drawn
   at it. `aerial`: a same-tick contest goes to the higher reach 72% of the
   time (`tools/_height_aerial_probe.gd`); most first headers are not
   contested on one tick, and those go to whoever gets there. Was:
   **No height.** Aerial duels read `jumping` and `heading`; keeper reach,
   the header won by a man a foot taller (PLAN §9.7) and the target man have
   no body behind them. An attribute, so it is cheapest before squads and
   saves carry data.
4. ~~Scanning is not an act~~: `SimPerception._consider_scan`, a look over
   alternate shoulders at 0.2-0.7 a second by `awareness` and the plan's
   patience, never with a ball about to arrive, a man on him on the ball, or
   a strike wound up; each look refreshes and stamps the arc behind him. The
   eyes' arc is now 100 degrees each way for everyone (it had widened to 126
   with awareness, standing in for the scan). Teammates a passer could not
   see: 30-33% -> 19% (seeds 3, 7); about 0.35 looks a man a second. The
   figure's head does not turn with it yet. Was:
   **Scanning is not an act.** What a man knows is refreshed at 4-8 Hz
   whatever he looks at, gated by the arc his hips face
   (`SimPerception.can_see`); nobody checks a shoulder before the ball
   arrives, and nobody is caught not having. The first-time ball forward and
   the receiver turned under pressure hang on it (28).
6. ~~The keeper's body~~: a ball at him (in his line, no higher than his
   hands over his head) is a save behind the ball -- held or spilled in front,
   no dive (`SimKeeper._body_save`); a dive that does not save it lands short
   of the ball's line (`MISS_SHORT`); a keeper who has not reacted, or is on
   the floor, is a body the ball hits (`SimTouch.body_contact`). Balls through
   a keeper, five matches: 11 -> 0 (`tools/_save_probe.gd`); goals 23 -> 19,
   saves 9 -> 15, six of them at the body.
5. ~~The back-pass law~~: `SimKeeper.is_back_pass`. A ball his own side
   kicked or threw to him is played with his feet; a back-pass that is his
   (meant for him, or rolling at his goal in his area) he goes to and never
   dives at -- the first cut left him diving at one while it rolled into the
   net. Five matches: no handled back-pass, 1-2 a match played with the
   foot, no goal off his own side's touch. Was:
   **The back-pass law.** The keeper's gather has no rule for a ball his own
   side kicked to him: one handled back-pass in three matches
   (`tools/_backpass_probe.gd`). Rare now; a high press makes it common.

7. ~~The bend is geometry nobody misreads~~: three parts built.
   - **The misread.** `SimTrajectory.seen` is the shared forecast with the
     sidespin (and a struck dip, `SimBall.dipping`) taken off: the ball as the
     eye reads it. A man reads a blend by `awareness` (`bend_read`, 0.35-0.8),
     and the read corrects as the ball bends because the forecast is re-read
     from the ball every tick. Movement, chasing, the keeper's claim, sweep and
     save, the drop and the wind-up read it; the referee and the snapshot read
     the truth. The keeper's save pays what the bend took on top of the margin
     (`SimKeeper._misread_cost`): the whole gap bent away from him, the part
     off his dive's line bent into it. `tools/_bend_read_probe.gd`: 0.1-0.25
     m of reach at 16-28 m for an ordinary technician.
   - **The bend chosen for the shot.** Laces, inside (`SHOT_BENT_PACE` 0.85)
     or outside (trivela), priced against the bodies and the keeper by the save
     model's own numbers (`SimKeeper.beaten_chance`, `save_odds`, `reach_at`),
     as a ratio to the straight ball. `pick_shot_aim` adds the foot's bend to
     the keeper's distance, so the finisher picks the corner it carries away
     from him. The probe's price tracks the ball: 28 m, priced 0.58 -> 0.69
     beaten, measured 0.44 -> 0.68 of on-target shots. The through ball takes
     the driven ball's bend (`SimPassOptions._bend`).
   - **The dip.** `SimTouch.shot` takes topspin; a free kick over a wall is
     struck with the foot's bend and `FK_DIP`. `fk-shot` at n=80: goals 16% ->
     26%, saved 24% -> 15%.
   - **The bend doubled, and drawn.** `MAGNUS_CURL_GAIN` 2 multiplies the
     sideways force sidespin gives (the owner's call, for a bend a viewer can
     see): a good technician's 25 m curler bows about 1.2 m. The 3D view
     draws a fading trail behind a ball struck through the air.
   - **`curl_bow` had the wrong side.** Every strike is solved to land on its
     aim, so a bent ball leaves the boot out one side and bends back: it bows
     away from the way it is pushed. `curl_bow` returned the push's side, so
     the bent lane and the bent shot's corridor were priced on the wrong side
     of the chord. Flipped; `test_ball` now checks solved flights. `curl-blocked`
     bends it 0% -> 12%, `curl-wrong` plays the outside of the boot 0% -> 25%.
   - **A bent lofted ball stays in play** (`SimTouch.in_play_curl`): at double
     the bend, half the corners swung over the byline in their first metres.
     The taker's bend is halved until the integrated flight stays in.
     Corners cleared, 40 trials: right 70% -> 58%, left 62% -> 52%.
   Scenario checks: nothing moved beyond chance; bend played 6 -> 46, trivela
   12 -> 74 (passes and shots together).
   Gate (6 matches, noisy), HEAD against all of it: goals per 90
   4.32 -> 3.70, shots a team 6.6 -> 9.5, on target 74% -> 61%, goals per
   shot 0.33 -> 0.20, pass completion 65.2% -> 66.9%, passes a team 92 -> 82.
   More shots and worse ones: the bend makes the long shot worth taking and
   most of them miss.
   Left:
   - **The trivela is offered more than the inside bend** (707 against 371 in
     the checks): its only price is `TRIVELA_CONTROL`, while
     `TRIVELA_SIGMA`'s wider aim is not in `expected_goals`.
     `SimStrikeModel.on_target` now prices the first-time and the volley's
     wider aim as a ratio; the trivela's could be the same, with
     `TRIVELA_CONTROL` retired on shots.
   - **The cross's swing is the foot's**, misread by everyone now, never
     chosen: an in- or outswinger priced by where it meets the keeper wants the
     cross's price first (24, 29).
   - **The dipping shot in open play**: the decision prices blocks on a flat
     line (`block_survival`), so it cannot see what a dip clears.
   - **The clipped ball that checks.** Benched: backspin alone trims a lofted
     ball's run-on by a fifth (18.5 -> 14.4 m at 20 m, 50 rad/s); clipped
     higher as well (1.4x the flight, 80 rad/s) it halves (16.7 -> 8.0 m at
     15 m). The solver lands both. Building it means pricing the run-on,
     which `LOFT_RUNON_SHARE` fixes as a share today (24).

Known absent and already listed elsewhere: advantage (PLAN §3.5 has it,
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
