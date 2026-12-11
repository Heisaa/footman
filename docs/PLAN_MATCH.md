# The match plan

**Opened 2026-12-06, the owner's call. While it runs, `docs/BACKLOG.md` and
the phase order of `PLAN.md` §10 are paused.** *What is paused*, at the end,
says which of their entries this plan takes. The owner closes it by eye.

The acts are football and the match is not yet. A touch, a pass and a duel
each read right. A spell does not build, so a goal arrives without a story.
This plan is the order of work for that and nothing else.

## What it was read from

The docs, and five quick readings at commit `d3e4642`:

- `./run.sh diagnose --seed 5 --minutes 10`
- two spells drawn from above, `tools/_storyboard.gd --seed 5 --home 1.0
  --away 1.0 --spells 2 --pick random` (ticks 1957 and 3805)
- `./run.sh scenario --only switch --acts` (40 trials)
- `./run.sh replay --scenario switch --tick 1 --seed 1`

Nobody watched the 3D view for it. Every figure below is direction, from one
seed or from the doc named beside it. Re-measure before leaning on one. Each
"read" is a hypothesis until a trace says so.

## What is strong and stays

- The acts: nearly every row of `docs/THE_FOOTBALL.md` is built.
- The shape from above: two lines, a block that shifts, width held.
- The instruments: drills, traces, switches, bookmarks, reels.
- Goals a side are in the format's band.

## The gaps

**Order of work from 2026-12-11.** Keep the gap numbers so the readings
still have the same names. Batch 4 is closed. Take
batch 5 contact and strike faults that change an attacking choice as they
come up. The rest of the pose work can wait. Continue gap 2 through the
delivery and the second ball. Then test whether sides and players make
different choices in the same situations (5), ahead of set pieces (3) and
the keeper and finishing (4). Watch whole matches at 1x before moving
back to management.

Each has what is seen, where to look first, suggested fixes and when it is
done. The fixes are candidates. Each is found in a drill, built behind a
switch and judged by the owner's eye (*How a stage is worked*, below).

### 1. No way out of pressure *(closed 2026-12-09, baked in)*

**Seen at opening (`d3e4642`).** Both drawn spells stayed inside a 15 m flank band until lost in the crowd; seed 5 held 2.1 passes / 2.6 s per spell; `switch` played the diagonal in 5% of trials; the flank drill (`tools/_flank_drill.gd`, 120 trials) ended out on the far side 8%, forward 13%, kept 7%, lost 56%, dead 18%.

**What was built and baked in** (34 ON switches baked in and 2 dead OFF switches retired bit-identically against golden):

- *The long switch & aerial drop*: hung flight onto its man (`SimTouch`, `SimStrikeModel.onto_flight`, `LONG_AIR_ONTO`), receiver lets it drop to chest when nobody can beat him to it (`SimAerial`), clearly second defender closes goal-side instead of jumping (`SimDefending`), defenders under the drop run from the strike and are priced over the nine-point landing scatter plus keeper claims (`SimPassModel._landed_down`, `_drop_survival`, `_keeper_claims`), heads pay reaction like legs (`SimDuel`), aim error feeds launch-angle length scatter (`SimStrikeModel.with_aim_length`), and option/act reach use one limit.
- *Back, round, and the lane*: presser closing pace and contact-rule challenge (`SimPassModel.press_cut`), markers follow their man without reaction delay in the lane, defenders with a leg on the road pay no run (`station_reach`), lane bodies are carried on their steered trajectory rather than raw velocity (`SimPassModel.carried`), back line and keeper know each other's positions within 38 m without a look (`SimPerception`), and shadowed/pressed defenders drop off into open lanes (`SimOfferPoints.drop_point`).
- *Carries & selection under pressure*: a closing defender contests the carry touch over reaction + follow-through (`SimCarryOptions.met_at_touch`), carries pay their next-touch press (`SimDecision._carry_pressed`), softmax temperature uses only drawable options (`_sharpen_to_drawn`), and players running onto a knock arrive at its pace (`SimPlayer.move_arrive`).
- *Keeper as the way round*: in-possession support station steps off the line by depth, angles outside the near post, and steps out of cover shadows (`SimKeeper`); own-box `turnover_stretch` counts the keeper and caps turnover loss at 1.0 goal; own-half `shortlist` guarantees a visible keeper a slot and omits lofted back-passes; keepers register with `SimReceiving.announce`, control back-passes with feet/chest through `SimExecution`, and preserve Law 12 `back_pass` state across multi-touch control.
- *Pressure support & through-ball pricing*: `SHOW` urgency scales with `closed_on`, `lane_open` uses a velocity-led widening cone, possession flips wake off-ball errands out of defensive `MARK`, blocked `SPACE` re-points/switches (`SimOffBall`, `SimOfferPoints`, `SimMovement`), and through balls are priced as one contest per defender across the full road + tail (`SimPassModel`).
- *Foundation & readability*: physical turn-rate first touches (`SimReceive`), turning-circle speed cap (`SimPlayer`), standing hip-turn arrival cost (`SimValueField`), unified set vs first-time facing/reach (`SimStrikeModel`), unbounded far perception with clamped extrapolation and restart `look_round` (`SimPerception`, `SimSetPiece`), velocity-carried `first_touch_drift`, fresh `ball_seen_tick` + own-ball `in_reach_arc` (`SimDuel`), standing stumble height (`SimTouch`), cooldown tick during recovery (`SimPlayer`), clear kickoff pass lanes (`SimSetPiece`), and locomotion animation hysteresis (`SimPlayer`).

**Closing reading.**

- `tools/_flank_drill.gd` (120 trials at halfway): `out 38-40%`, `forward 5-7%`, `kept 8-13%`, `lost 35-40%`, `dead 5-7%` (baseline `8% / 13% / 7% / 56% / 18%`); at `x = -25`: `out 10% -> 43%`, back-pass to GK `0 -> 39`, `lost 20% -> 17%`.
- `build-up` (40 trials): `lost 8% -> 2%`, reaches middle third `92% -> 98%`.
- Matches: zero `>= 0.85` exits `38% -> 24%` (`tools/_support_probe.gd`), controlled spells `q 1.0` `3.62 -> 3.82` passes / `q 0.6` `2.74 -> 6.00` passes (`tools/_quality_probe.gd`); 4x30 min Match Tape smoke run: `0.0%` trapped flank spells, `0.70/90` teammate self-interference (0 on kickoffs), `0.00/90` flock snaps; `act-audit` 0 reach/turn-rate/speed violations; 15 s `pose-audit` 0 categories over limit (`0.00%` anim flicker).
- Left behind a switch for Gap 2: `SimOffBall.box_by_delivery` (`false`). Closed by the owner's call (2026-12-09) to move to Gap 2.

### Before gap 2 goes on: faults under it *(opened 2026-12-09)*

Gap 2 paused on 2026-12-09 while faults under it were fixed. A value tuned
on top of one is fitted to the fault. Work on the overlap resumed on
2026-12-11. Read the older drills again before tuning.

**Batch 1, plain bugs: done.** Eleven switches, all on, bit-identical to
`3988c55` with all off (the three golden seeds and five 12-minute matches);
`tests/golden.json` re-recorded with them on. Mechanism tests:
`tests/test_errands.gd`, `tests/test_restarts.gd`, and cases added to
`test_windup`, `test_box_handshake` and `test_ball`.

| Switch | What it fixes | Off, then on |
|---|---|---|
| `SimOfferPoints.windup_seen` | A lofted switch's wind-up never started the box runs: the reader looked for the act on `strike_act`, and it is under `strike_act["c"]` | never seen, then seen at the plant |
| `SimOfferPoints.claim_by_arrival` | Men worth the same at a box point were ranked by squad number | a free man 3 m or more nearer on 5% of claims, then none |
| `SimOfferPoints.second_at_drop` | The second-ball man ran to the forecast's last sample, 7-13 m from the drop (`SimTrajectory.ground_index` now reads the turf, not y = 0) | the landing read 1.5-7 m off at the median, then 0.1-0.2 m |
| `SimMovement.run_ends_with_ball` | `making_run` was never cleared out of possession: forwards defended at 0.8 of top speed on a 2 m deadband | 5-9% of defending samples, then none |
| `SimMovement.recover_inside` | From square behind, the chaser went inside for a carrier running +x and outside for one running -x | |
| `SimReferee.restart_exempt` | Offside was given from throw-ins and goal kicks | |
| `SimDuel.held_cancels` | A man planted to strike stood frozen while the keeper held the ball | 2.8 s, then freed the next tick |
| `SimDefending.press_lane_holds` | The second and third pressers left their lanes when the first arrived | off the lanes 19-33% of the time with their man on the ball, then 0-2% |
| `SimDefending.press_sides_apart` | Two support pressers were sent to one spot | 38% of the time there were two, then 4% |
| `SimChase.down_waits` | A man on the floor could be his side's only chaser | longest 82 ticks, then 13 |
| `SimSetPiece.cut_stands_up` | The restart cut moved a fouled man while he lay on the floor | |

Read with all eleven off against all on: `scenario --checks`, 2 of 345 rows
moved two standard errors (`pocket` lost 88% to 38%, `take-on` ends in
nothing 12% to 62%) and no held check dropped; `diagnose`'s moments over 18
seeds of ten minutes, a station outrunning a sprinter 399 to 250 and two
teammates on one spot 6 to 2; dithers near the ball over 24 seeds of thirty
minutes, 60 and 67; `act-audit --seed 3`, no speed or turn-rate breaks.
Not read in matches by the owner's eye.

Left by batch 1, for batch 4: a support presser's target still jumps 4 m or
more when the ball is passed (6-30 times a minute by plan). Measured under
batch 4.

**Batch 2, the body against the ball: done.** Nine switches, all on,
bit-identical to `349a1fa` with all off (six 30-minute matches);
`tests/golden.json` re-recorded with them on. Mechanism tests:
`tests/test_body_ball.gd`.

| Switch | What it fixes | Off, then on |
|---|---|---|
| `SimDecision.closing_uncontrolled` | A ball that was not his was "under control" below 5 m/s over the grass, whatever his own run: a set strike was wound up on a ball he was running onto, and it ran through him | with the two below: a wound-up strike on a ball more than 110 degrees off the struck hips, 17 in four matches, then none in six |
| `SimExecution.turn_keeps_ball` | The wind-up turned the hips all the way onto the line wherever the ball was: a lay-off across the body, or a run-up that did not reach its spot, ended with the ball behind him | |
| `SimExecution.strike_in_reach` | `tick_windups` struck any ball within 1.44 m, whichever way the hips pointed | about four strikes a match are lost at the strike tick instead (of about 150 wind-ups) |
| `SimReceiving.stays_set` | In the last quarter second of a pass to feet the meeting point fell to the loose-ball rule, a sample 10-15 m down the road: he turned and ran from a ball at his feet | with the two below: a pass rolling untouched through the man it was for, 16 of 527 aimed passes over four matches' first five minutes, then 2 of 574 |
| `SimMovement.opens_side_on` | The receiver of a pass straight up the pitch got no look (the bisector of ball and goal is nothing), and his hips went with his last step | |
| `SimDuel.receiver_at_feet` | A ball led onto a runner from behind his hips was outside his reach arc until it had rolled through him | |
| `SimDuel.mate_keeps_ball` | A teammate in reach played the ball off a carrier's feet while the carrier's touch cooled down | 18 in four matches, then 2 (both a touch that had got away) |
| `SimShotOptions.pace_on_turn` | The shot's pace was priced on the hips as they stood and struck on the hips after the wind-up's turn | a man 80-165 degrees off the goal: priced 5-10 m/s, struck 19-24; then priced 20-22 |
| `SimTouch.throw_from_hands` | A throw-in was a lofted kick: charged for the hips and the weaker foot, launched upward, and hurried there in 0.45-1.25 s | off the hands at 17.6 m/s for 14 m and over and 10.7 under 9 m, then 15.3 and 8.9; at the first touch 14.5 and 9.9, then 11.9 and 8.5 |

Read with all nine off against all on. `scenario --checks`: 1 of 345 rows
moved two standard errors (`switch`, a long diagonal to the far side, 25% to
75%), and the one held check that failed, the 2v1's pass to the free man,
holds in 1 trial of 8. `act-audit` over five matches: ground passes struck at
a ball outside the reach arc 33 of 753, then 6 of 887; ticks over the turn
rate ending a wind-up 3, then none; first touches on a ball behind the hips
4, then 11, which is the pass taken at the feet. `diagnose`'s moments over 18
seeds of ten minutes: everyone round the ball 11 to 0, the ball running away
from its carrier 14 to 6, dithers near the ball 32 to 19, a teammate blocking
his own ball 5 and 8; a station outrunning a sprinter 263 to 458, which no
one switch accounts for (362-463 with any one of them off): what it counts
is under batch 4. Shots in those 18 samples 4, then 10; spells of possession
133 and 134. Not read in matches by the owner's eye.

Left by batch 2:

- The hips stop short of the priced line where the turn would lose the ball,
  and the price still reads the whole turn. Over 15 degrees short in about
  one strike a match; one in six matches was far short (a lay-off with the
  ball already at the edge of his reach on the side he turns from).
- A strike sent across his own body: about one a match, as before. They are
  balls 0.4 m from him pushed across his feet, and strikes a challenge
  rushed, which go on the hips he has.
- A shot from an unturned body is now on the list with a 0.4-0.7 s wind-up,
  and several are rushed inside it and leave at 1-9 m/s.
- The throw's target is still chosen from open-play kick prices
  (`SimSetPiece._priced_kick`). `SimTouch.THROW_HANDS` (0.5, the share of a
  kick's aim and weight error a throw carries) is a number by judgement.
- A first touch charges nothing for a ball taken behind the hips.

**Batch 3, the ball: done.** Four switches,
all on, bit-identical to `2e8edf3` with all off (ten 30-minute matches);
`tests/golden.json` re-recorded with them on. Mechanism tests:
`tests/test_goal_frame.gd` and cases added to `test_ball`. The probe is
`tools/_ball_probe.gd`, and the set situation `off-the-post`.

| Switch | What it fixes | Off, then on |
|---|---|---|
| `SimTrajectory.ball_step` | The forecast (the shared one and the keeper's own) flew the ball at 1/30 s and the match flies it at 1/60: the same code at another step is another ball | off the ball by 0.05 m at half a second, 0.10 m at a second and 0.38 m at worst, its landing a tick early and 0.1-0.36 m away; then on the ball to the bit, and the landing on its tick |
| `SimBallistics.ball_step` | The solvers flew their trial launches at 1/30 s | a struck ball crossed its distance 4-19 cm above the height asked for, then within 0.3 cm (5 cm under heavy curl); a lofted ball landed 0.08-0.68 m long, then 0.23 m short to 0.17 m long, which is the solver's own 2% tolerance |
| `SimBall.ground_drag` | A ball on the grass had no air drag: it shed 2.4 m/s2 at every pace, less than the same ball in the air above 11 m/s. Every model of a rolling ball (the knock, the carry, the dummy, the first touch's drift, the rolling forecast) now reads the ball rolled once, `SimBallistics.roll_curve`, where it had `v2 / 2a` | rolling at 4, 12 and 20 m/s it sheds 2.4, then 2.8, 5.2 and 7.2; rolled at 6, 10, 15 and 20 m/s it ran 7.5, 21, 47 and 83 m, then 6.4, 14.5, 26 and 40 m; an 8 m ground pass is struck at 10.1 m/s, then 11.4, and a 30 m one at 21.1, then 21.6 |
| `SimBall.goal_frame` | There was no goal frame: a ball at a post went through it. The frame is in the ball's own step, so the forecast has it; solvers and prices fly in free air. A goal is judged where the ball passed the back of the frame. `Ev.WOODWORK`, and a shot's fate "off the post" or "off the bar" | of balls struck every 4 cm across a post and up the bar, none came off it; then all 53 whose path meets it, in off the inside, back into play, or behind |

The frame is the one the view draws (`SimConsts.GOAL_FRAME_RADIUS`, 0.16 m,
its inside faces on the regulation mouth), and the view now draws it from
the sim's numbers.

Read with all four off against all on:

- `scenario --checks`, 352 rows: 3 moved two standard errors, apart from
  `off-the-post`'s own. `take-on` is lost in 25%, then 88% (42%, then 62%
  over forty trials); `cross-deep` ends in nothing in 12%, then 62%; the
  long diagonal in `switch` is played in 75%, then 25%.
- `jockey`'s two held checks failed with them on, and it was the row. Its
  centre-back started nine metres off, the carry straight at him is priced
  at nothing from there, and the carrier went square and away in both
  readings (over ten metres wide in 31 trials of 40, then 34); the checks
  held when the chase happened to catch him (23 of 40, then 14). The prices
  at his first decisions are the same with the air on the ball or off it.
  The centre-back now starts inside the jockey's range (4.5 m): he jockeys
  in 40 of 40 either way and steps in in 19, then 22
  (`tools/_jockey_probe.gd`).
- `diagnose`'s moments over 18 seeds of ten minutes: a station outrunning a
  sprinter 458 to 421, dithers near the ball 19 to 15, the ball running
  away from its carrier 6 and 8, a teammate blocking his own ball 8 and 11,
  everyone round the ball 0 and 4 (one match, in midfield), a keeper
  uncanny moment 0 and 2 (a parry spilled to an opponent; a keeper still
  with a loose ball 3 m off in his six-yard box). Shots 10, then 15; goals
  2, then 3; one shot came off the bar.
- `act-audit` over two matches: no speed or turn-rate breaks either way;
  dribbles on a ball behind the hips 16 of 178, then 23 of 235.
- A tick of the match costs about a sixth more for the forecast's steps
  (2.38 ms, then 2.76, with `ball_step` alone; not timed with all four).
- The suite: one check in `test_value_field` fails, the same at `2e8edf3`.
  It also found a fault in `SimClone` that the
  new matches reached: a dictionary held in two places was copied as two,
  so a clone taken with a shot in the air logged that shot without its
  fate. Fixed, with a case in `test_clone`.
- Not read in matches by the owner's eye; the reel is
  `runs/reels/goal_frame.mp4`.

Left by batch 3:

- `SimEnv.roll_decel` (`ROLL_DECEL_DRY`, 2.4) was raised by eye while the
  air was missing from a rolling ball. With the air on it a ball stops
  shorter than that eye chose. The owner's number.
- `GOAL_FRAME_RESTITUTION` (0.7) is by judgement, and the frame takes no
  spin from the ball and gives none.
- Players run through the posts.
- A lofted ball still lands up to 0.4 m from its point: the solver stops at
  2% of the distance.
- The rolling forecast does not see the slope of the grass, 1-8 cm over its
  horizon.
- A bent ground pass read 0.7 m short to 0.3 m long of its point in the
  probe. Not run down.
- A lone carrier did not run at a defender, and now does. A carry's touch
  is the one his pace asks for only where the ball stays his, and the one
  under his foot where a man stands down its road
  (`SimCarryOptions.touch_still_his`); and the man who meets a ball out of
  its carrier's reach takes it outright in the price, as he does on the
  pitch (`SimCarryOptions.met_takes_alone`). Before, the one carry straight
  at a man sent the ball as far as him and was priced at nothing, and a
  carry past the man on him was priced 0.67 and kept in 8 of 48. In the
  run-at drill (`tools/run_at_drill.sh --mix`, 160 trials) the side shoots
  in 39 trials where it shot in 11 and loses the ball in 29 where it lost
  it in 50; its carries are priced 0.87 and kept 0.98.
- **Left open there:** a big touch past a man in its road is still priced
  0.79 and kept in 14 of 26, and forced at a man inside two metres a carry
  is priced about 0.55 and kept about 0.3. Putting the man back in the lane
  and reading him on the run he is steering both scored worse. From nine
  metres the carrier still goes wide before he goes forward.
- A chased carrier is caught less with the air on the ball: with the
  centre-back six metres off he lost it in 10 trials of 40, then 3, and was
  stepped in on in 35, then 23. Not run down past that.

**Batch 4, closed by the owner's eye.** A header is almost never a
contest (done, below); nothing points an off-ball body
at the play (done, below); the box run's cooldown bars the box as the cross
comes (done, below); the one show slot goes stale (done, below); one show
a side whatever the ball needs (done, below); a man off the ball stands
offside for seconds (done, below). The owner approved the clips of the
rebound and the offside trap on 2026-12-11.

*The runners keep going through a rebound.* A block, parry, poke or
deflection still counts as a touch. When it changes sides, the old runs
have up to 0.6 seconds to continue and nobody starts showing for the player
the ball came off. A deliberate touch settles it at once. A second ricochet
buys no more time. The ordinary chase still takes priority.
With `SimOffBall.runs_through_rebound` off the deflection on seed 5 at
tick 2102 ended all three box runs. With it on all three continue.
To isolate that moment use `./run.sh view3d --seed 5 --mark 2102 --home 0.6 --away 0.6 --clock-rate 10 --layers 3 --runs box --exp SimDefending.shared_trap=false,SimPatterns.early_overlap=false`.

*The back line steps from one call.* With `SimDefending.shared_trap` each
free defender steps toward the same depth, four metres up from the line
at the call, at most to halfway. He keeps his width. A ball played through
releases him to recover. In `offside-trap` the call came in 6 of 12 trials
before and 5 after. The actual second-last defender advanced a metre during
the step in 1 trial before and 3 after. On seed 4011 the line was 32.6 m
from halfway at the call and 29.3 m from it 1.2 seconds later.
`tests/test_continuity.gd` covers both changes and the overlap. All three
golden seeds match `e47bf8a` with the three switches off. The baselines
were re-recorded with them on.

*A man off the ball watches it: done, closed by the owner's eye.* His hips
went where his last step went unless an arm held them (the receiver, the
jockey, the shield, the escort), so an outfield man off the ball had it
behind him, outside the eyes' arc, a quarter of the time, 31% standing
still; and what his body faces is what he sees, the strike he reacts to
included. Now, where no arm holds him and he is not going to the ball or on
it, he faces it standing, and moving, his hips stay on his run while the
ball is no further round than his shoulder and turn off it just enough past
that (`SimMovement.watch_play`, `WATCH_ARC`). Past half his top speed the
sprint takes the hips, as before. Seed 1, ten minutes: the ball behind him
26% -> 12%, standing 31% -> 0%, walking 28% -> 4%, jogging 28% -> 15%; the
longest spell 8.6 s -> 3.9 s (`tools/_facing_probe.gd`). The price is the
side-step: about one moving step in eight is sideways or back, where one in
a hundred was, and the drawn feet slide more (201 -> 226 m a man a minute).
`tests/test_watch_play.gd`.

*The rest after a run no longer bars the box run with the cross on: done,
closed by the owner's eye.* A man who has made a run sits out the
next for a rest by its kind (`SimOffBall.REST_SECONDS`, `offer_ready`), and
the rest barred every run: at the moments a side got the ball wide in the
final third, a third of its attackers within 32 m of goal were resting,
half of those after a box run or a run in behind. The rest stops a man
starting runs he has not the legs for, and his legs already pay for a
sprint (`SimPlayer.burst`); the box run with the cross on is about the
moment. Now a resting man may take that one run while the cross is coming
(`SimOffBall.assign`), and no other. It moves less than the bar
suggested: the match copied half a second before the ball went wide and
played on both ways, 18 moments in four 30-minute matches, more of the
resting men in the box two seconds on in 4, fewer in 1, the same in 13 (18
against 15 of 30); the box run's quota and the shape bring most of them
anyway. Scenario checks unmoved (they start rested).
`tools/_box_rest_probe.gd`, `tests/test_box_handshake.gd`.

*The show is for the man on the ball: done, closed by the owner's eye.* A side has one show (`SimOffBall.QUOTA`), a man coming short to the
carrier, sent to a point fixed where the carrier was, for three seconds. It
outlasted the carrier's spell: the ball passed on found it still out for
the man who had passed, 13 m from the ball, and the new man had none of his
own until the window ran out; and a show begun while a pass travelled was
for the passer, the side arranging round the last man to touch it. Now the
side arranges round the man a pass on its way is for, where he will take it
(`SimOffBall.ball_man`), each run records whom it was made for
(`offer_for`), and a show ends when the ball goes to someone else
(`expire`): the new show sets off before the ball arrives, and a side
never has two out at once. Four 30-minute matches, the
ticks a side has a man on the ball: its show for him 19% -> 71%, for a man
who has passed 46% -> 2.6%, none 35% -> 26%; new men on the ball with the
show still out for the last one 52% -> 14% (`tools/_show_slot_probe.gd`).
Shows made nearly doubled (213 -> 379) and the ball came to the man showing
in 25 and 19 of them. Keep-ball, 80 trials, kept to the clock: rondo 41 ->
42%, 4v2 41 -> 41%, 3v1 45 -> 54%, 3v2 38 -> 36%. Scenario checks: 5 of
352 moved by two standard errors where about 16 would by chance, none
failed. `tests/test_show_moves_on.gd`.

*As many come short as the ball needs: done, closed by the owner's eye.*
One show a side, whatever the man on the ball had: three free men round him
and one still came, shut in by two and one came. Now how many come follows
his ways out, the teammates he could find now with a pass nobody is near
(`SimOffBall.ways_out`, priced as `SimDecision.outlet_quality` prices a way
out): two with one or none, three when he is shut in as well, one with two,
nobody with three or more, and a show under way stands down once he is
seen to have them (`shows_for`, `expire`). A new man on the ball is taken
to have none until he is seen to have more, and more must last 0.6 s to be
believed (`read_ways`). A second or third comes from level with the ball or
behind it, and not the way another is coming (`extra_show_fits`), so the
runs forward are not taken from; resting after a run, a man behind the ball
may still come short when the need is strong. Who answers is a skill
(`show_need_for`): awareness reads the ways closing a beat early, work rate
answers, and positioning turns the point up to 45 degrees off straight for
an open lane and room off his teammates (`SimOfferPoints.show_point`); a man
the need is strong in comes from 6 to 26 m where he would from 13 to 22.
No extra show and no lift with the cross coming, where the men in the box
are the attack. Four 30-minute matches: a man on the ball with no way out
had nobody coming 17-32% -> 0-15% of the time and two or more 1-42% ->
55-71%; with three ways or more, nobody 23-46%; shows a match about 95 ->
215-246, the ball reaching the man showing 3-7 -> 7-18 times. Keep-ball:
rondo 42 -> 65%, 4v2 43 -> 61% (completion 82 -> 92%), 3v1 52 -> 56-59%,
3v2 33-36 -> 38-40%. The price, 40 trials: with the ball played back in
front of a line that steps up, the side on it loses it 40 -> 72% and the
line steps up 52 -> 35%; the rondo's pass longer than the circle 68 -> 45%. `tests/test_shows_by_need.gd`.

*A man off the ball stays onside: done, closed by the owner's eye.* The runs
in behind, into the box and wide checked back onside (`SimOffBall.point_for`);
nothing else did. A man drifting into space was 5-6 m past the line, more
than half the time still going forward, and a man whose place in the shape
was past it walked back at the shape's pace and stopped inside his
tolerance still offside: 8-10% of the time a man was off the ball with his
side on it, spells of 3-4 s at the median and 10-18 s at the 90th
(`tools/_offside_probe.gd`). Now, while one of his has the ball, a man off it
goes no further than a stride short of the line as he believes it (the
second-last defender, or the ball if it is further on), unless the pass is
for him; past it, he gets back at a jog and all the way
(`SimMovement._stay_onside`). With the ball in the air nobody is held: a
cross is attacked from where the men were when it was struck. Three
matches: offside 7.9% -> 1.3-2.9% of the time, spells about 1 s at the
median and 2-6 s at the 90th. Offsides given do not move (24 matches each
way: 13 -> 12, 2.5 in a hundred possessions, real football about 2): a
whistle is where a man was as the ball was played, and the runs timed that
already. Scenario checks: 7 of 352 moved by two standard errors, about 16
by chance, none failed; at 40 trials the cross from the left is lost 42 ->
65%, at two standard errors. `tests/test_stays_onside.gd`.

*Hard gates stepping stations: done, closed by the owner's eye.* The
shoulder run, the link station and the support step each came on and went
off at a line, and a man's point moved up to nine metres in one recompute:
42 times a minute between the three, 24 of them four metres or more. Each
now comes on and goes off with its point moving at a sprint, 8 m/s, its
conditions what they were (`SimShape.gate`, `SimShape.GATE_PACE`): 7 a
minute, 2 of them four metres or more. How much each adds is what it added. Read
with `tools/station_steps.sh`.

About half the steps the lines took had another by the same man inside four
seconds, a man sent and called back; those are gone. The other half held,
and for those the pace matters. Over a second and a half whatever its
length, first, a link of three metres came on at 2 m/s and the man was late:
played on from the same moments (`./run.sh branch`, 304 pairs of six
seconds) the side on the ball lost it in 41% of them, and in 37% with the
lines; each of the three had a share, the link the clearest. At a sprint it
loses it in 37%, and shoots and gains ground as it did.

Found on the way and left:

- "A station outruns a sprinter" was never these three: it reads the
  formation's own point, which none of them moves. Over 18 ten-minute
  matches it is a side changing between its two shapes with the shape's
  ball let out on its leash (each alone is under a sprint; a full-back's two
  stations are 30-37 m apart), the leash alone, and, one time in seven, the
  keeper, who is now left out of it.
- A man holding his shape with the ball is still sent four metres or more
  from one recompute to the next 110 times a minute, by the drift and the
  ascent; without it 80 times, by the mark. The whole target also changes
  at once when the ball changes hands (`SimMovement.recompute_target`
  branches on `possession_team`).
- A support presser's point steps when their man lets the ball go, from his
  lane to the point goal-side of the ball: 4 to 5 times a minute, 7 m. It
  follows the ball in flight under one time a minute.

*A marker's zone: done, closed by the owner's eye.* A man without
the ball marks the most dangerous of theirs within 22 m of a point, and the
point was wherever he was last sent. Marking draws that toward his man, so
the zone went with the man it had picked: near the ball he had no zone at
all, and after a press or his own side's attack it was wherever that had
left him. The zone is now round his station, and the man he has he keeps
four metres past its edge (`SimMovement.mark_zone_station`). His man was
beyond his zone on one marking recompute in ten and is on one in sixty; he
is over ten metres from his own station on one in ten where it was one in
seven.

Found on the way and changed: a man was free the tick his marker went on
another errand. A marker left his man for a chase or a press 53 times a
minute and was back on the same man inside a second 19 of them, and each
time a neighbour could be sent to the man and called back. He is now his
marker's for a second after (`SimMovement.mark_claim_holds`). With both, a
marker changes to another man 47 times a minute where it was 81; he picks
one up 30 times and lets one go 29, where it was 27 and 21. Read with
`tools/station_steps.sh`.

Played on from the same moments (`./run.sh branch`, 282 pairs of six
seconds) nothing moved by two standard errors: the side on the ball lost
it in 34% of them and in 30% with the old rules, and shot as often. Of 352
scenario checks one row moved, `shot-edge`: a shot in 7% of 40 trials where
it was 18%.

Left: what is left of a marker's changes of man is a nearer teammate taking
him or a more dangerous man arriving, and each still moves his point eight
or nine metres at once.

*How wide a side stands is the plan's: done, closed by the owner's eye.*
Seen by the owner: the outer midfielder glued to the touchline, a side
a bit too wide as it comes. Nothing bounded a station across the pitch, the
outlet a wide man holds was four metres in from the line whatever the plan,
and the drift and the ascent took him to it: with the ball on his flank a
winger stood inside five metres of the line on 40% of samples, and on 9%
with it in the middle. A man not on a run now stands
`SimTactics.touchline_margin` in at the nearest, by the plan's `width`: two
metres for a wide plan, six for a neutral one, ten for a narrow one
(`SimShape.touchline_margin`). A full-back building out of his own half
still takes the line, and a run, a pattern and the man on the ball are not
bound. A winger is inside five metres of it on 15% of samples with the ball
on his flank and on 1% with it in the middle (`tools/_touchline_probe.gd`).
With the ball wide the side on it is as wide as a real one, 47, 48 and 46 m
by third against 46, 48 and 43, where it was 51, 51 and 48; with the ball
central nothing moved (`tools/shape_pool.sh`, twelve matches).

*A ball in the air is a duel: done, closed by the owner's eye.* A header is
played the tick the ball comes into a man's reach, and a duel had been two
men within a head's reach of it on that one tick, so the first man along its
way had it alone. The first head on it now opens the duel, and a man of the
other side who could have his head on the same ball a moment later, where it
is or further along its way, is up with him by how late he is: every time at
nought, half the time at a sixth of a second, one in eight at half a second
(`SimAerial.duel_join`, `SimDuel._add_late_in_the_air`). He goes up by the
rules a man in reach does, and teammates do not fight each other for it. The
weights decide it (`SimDuel.air_weight`); a late winner has put the first man
off it and heads it when it comes to him. The cross's price reads the same
law and the same weights (`SimPassModel._cross_duel_survival`). About two
headers in five are now a duel, against one in eleven.
`tests/test_aerial_duel.gd`; `tools/header_drill.sh` reads it.

Left: the winner of a duel heads it as cleanly as an unchallenged man (a
header with a man on him is no worse yet), a late winner the ball does not
reach has not touched it, and a lofted pass that is not a cross still prices
a late defender as a whole duel.

**Batch 5, the body against the ball and the grass: opened 2026-12-10.**
The owner's pass over animation and contact. Nothing on the grass moves
along it without being lifted; a ball is bent only by a body shaped to bend
it, and the shape shows before the ball leaves; a touch is a touch, the
part on the ball and the ball leaving as that part could send it.

Half of it is the sim's, and that half is why it is here: what a head, a
chest or a boot can reach and do to a ball is under every price gaps 2 and
3 are tuned on. The other half is the view's (`PLAN.md` phase 6) and
follows each sim fix, since the view draws what the sim publishes; the
owner closes it from a reel. The headers go first, ahead of what is left of
batch 4: "a header is almost never a contest" stands on how far a header
reaches.

*The instruments: done.* Both audits read every item below, so the pass is
counted before it is watched (`docs/DIAGNOSTICS.md`, *Checks that need no
eye*).

- `./run.sh act-audit`, the sim's man: where his head or his chest had to
  be for a header or a ball taken down; how fast the boot, the head or the
  chest had to move against his own body to turn the ball that came into
  the ball that left; a whipped ball against the hips and the run-up it
  left; the body's travel over a planted foot; how far a body went along
  the floor; and ground a man covered that his velocity does not account
  for. The head's lean, its speed and what it gives a ball are the sim's
  own since the headers went in (`SimAerial`); the rest of its yardsticks
  (`GIVES`, `PART_SPEED`, `SQUARE_DEG`) are the audit's, by judgement.
  `tests/test_act_audit.gd`.
- `tools/header_drill.sh`: every header in the twelve rows that put a ball
  in the air, against the body that played it and by what it was for.
- `./run.sh pose-audit`, the drawn figure: the nearest the part that played
  it came to the drawn ball at every touch, where it was the boot at a
  footed strike only; a sole or a hand on the grass moving along it, in any
  pose; and a body down on the turf that moves. The new rows are *wanted*:
  printed with their share and worst moments and never failed, to be held
  as each lands.

Opening reading, direction only: one match on seed 3 for the sim's man;
seeds 3, 7 and 11, a minute each, for the figure.

| | The sim's man | The drawn figure |
|---|---|---|
| A header | his head had to be 1.1 m from his feet, past the 0.6 m a lean gives in 7 of 8 | the head outside 25 cm of the ball in 6 of 9, 73 cm at worst; in `cross-open` 11 of 11, 90 cm at the median |
| A ball taken down | his chest 0.6 m from his feet, past 0.45 m in 14 of 24, and the ball over his shoulder in 16 of 24 | trunk and thighs outside 25 cm in 6 of 10 |
| A dribble, a first touch | within the foot's 0.9 m | the boot outside 25 cm in 11 of 64 |
| A footed strike | | the boot within 25 cm in 78 of 79 |
| The pace of a header | at goal the head had to move at 7 m/s against a neck's 6; in `volley` one came in at 21 m/s and left at 22, turned 138 degrees | |
| The pace of a cross | 1 of 4 left at 35 m/s, a boot at 30 against a full swing's 24 (3 of 6 in `cross-open`, 4 of 10 in `corner-left`) | |
| Spin | 121 of 199 ground passes carry 15 rad/s or more, the driven ball's shape (`SimTouch.PASS_CURL`): 71 of them left square to his hips or away from the bend, 53 were struck first time, 62 at a stretch | nothing in the pose shows a whip |
| Feet | over a planted foot the body travels 0.17 m, 0.59 at most | a sole on the grass is moving along it in 57-65% of the frames it is on it, about 200 m a man a minute: the swinging boot dips under the turf and is lifted onto it (`_floor_feet`), so it rides the grass. A foot the gait has planted holds (0 of 99,264) |
| A body on the floor | a slide goes 2 m at the median and 5.2 m at most; nothing gains pace lying down | a few frames a minute: a thigh on the grass in a lunging kick while he travels at 3-6 m/s |
| Shoved | the separation moves running men 20 m a minute between the two sides, 13 cm in a tick at worst, and standing men 1.1 m a minute | |

What is worked, the sim's first:

1. *Contact by body part.* A touch needs the head, the chest or the boot
   to reach where the ball is, not a radius of his centre, and the part and
   the point are published for the view to put there. **The head is built
   (item 2).** Open: the chest (the foot's 0.9 m today, and its band stops
   at the shoulder), and publishing the part and the point. Left on the
   head: the reach is read on the ball, not on where the head has to be
   for the push he chose, and in a quarter of headers it has to be up to
   11 cm past a lean (`act-audit`, "header: head from his feet").
2. *Headers.* **Built 2026-12-10 and on; the owner watched it the same day
   and found the header much better.** Three rules in `SimAerial`, their
   switches retired.
   - *The ball is at his head* (`HEAD_RANGE`). A header is his within a
     lean of his feet, 0.8 m where it was 1.4. Men had been waiting where
     the ball would reach their chest and heading it on the way past; they
     are sent to where it comes into their head's reach instead.
   - *It comes off his forehead* (`off_the_forehead`). Whatever the header is
     for, the push he gives the ball is within the neck's 80 degrees of the
     way he faces, the error in it included. A ball from behind his ear is
     glanced on; a man who cannot get his head to it does not contest it.
     He watches his own side's high ball in, as he did theirs.
   - *Its pace is his neck's* (`header_pace`). His head thrown at the ball
     that came, on top of his own run: turned across him it keeps its
     pace, sent back the way it came it loses most of it. At goal it is
     thrown; cleared or nodded to a man it is placed. The header on the
     end of a cross is priced for a man standing under it, which is how
     they are met.

   The header drill, 24 trials of each row, the engine before against the
   engine now:

   | | Before | Now |
   |---|---|---|
   | Headers | 140 | 123 |
   | His head from his feet, the median | 1.13 m | 0.52 m |
   | The pace his head had to move at, the 95th | 9.9 m/s | 4.9 m/s |
   | Pushes past the neck's arc | 57 | none (8 read at 80-82 degrees, the glance's edge) |
   | At goal: headers, on target, goals | 43, 30, 23 | 41, 33, 22 |
   | At goal: pace out, the median and the 90th | 16.9, 21.3 m/s | 14.4, 20.6 m/s |
   | Cleared, and the clearing side's next touch | 53, 37% | 38, 57% |
   | To a man | 43 | 32 |
   | Glanced on | | 12 |

   No held scenario check fails. `cross-left` and `cross-right`, "a runner
   meets it as it drops": never in 8 before, 4 of 8 now. `cross-byline`
   cuts it back in 28% of 40 against 45%: a cross survives the heads under
   it more often. The drawn head came nearer the ball by this alone,
   outside 25 cm in 6 of 10 in `cross-open` and 0.63 m at worst (11 of 11
   and 1.20 m); item 11 has the rest.

   A header at goal leaves at 14.4 m/s at the median, 16.9 before, and as
   many go in. The owner found 12.8 too slow in August and said nothing
   of the pace this time; `SimAerial.HEAD_SPEED_LOW` and `HEAD_SPEED_HIGH`
   are the neck if it reads slow in a match.
3. *What a touch can do to a ball: the pace is done, closed by the owner's
   eye ("way more realistic"); the turn goes with items 5 and 6.* No ball
   leaves a boot faster than the leg behind it sends it (`SimStrikeModel`,
   *The leg on the ball*).

   - *The leg.* A boot swung at his leg's speed gives a still ball his
     hardest shot's pace (`SimStrikeModel.top_pace`, 23 to 27 m/s by his
     power; `boot_speed`, `BOOT_GIVES`). A ball coming onto the boot leaves
     faster and one running away slower, and his own run is on top
     (`boot_speed_for`, the header's law with a boot for a head). Every
     footed strike is held to it after its error is drawn (`struck`), so a
     mishit can cost pace and never add it.
   - *The flight.* A lofted ball is struck as hard as the flight asked of it
     needs, and the flights were set by the distance alone: a cross of 40 m
     needed 32 m/s and a far-post corner 45. A flight is now no shorter
     than his leg can strike over that ground (`strikable_flight`, read from
     a table of flown balls, `SimBallistics.loft_flight`), so a long cross
     is a higher, slower ball; the option is priced with the flight it will
     be struck at, and a ball past the furthest his pace carries is not on
     his list. A corner goes to the near post when its taker's leg does not
     reach the far one.

   The strike drill (`tools/strike_drill.sh`), 23 rows by 8 trials, the
   engine before against the engine now:

   | | Before | Now |
   |---|---|---|
   | Strikes that asked more than the man's leg | 50 of 426 | none past the drill's reading error, of 483 |
   | A set cross: pace out, the median and the fastest | 28.0, 45.8 m/s | 24.3, 26.5 m/s |
   | Set crosses asking more than his leg | 39 of 56 | none of 44 |
   | The fastest ball of any kind | 45.8 m/s, a corner | 30.3 m/s, a clearance met first time |
   | Four matches of 20 minutes: strikes over the leg | 15 of 206 | none of 215 |
   | The same matches: crosses played | 9 | 2 |

   The cost is crosses. Twelve crossing and restart rows at 24 trials,
   before against now: `cross-right` crosses in 46% against 88%,
   `cross-early` in 25% against 67% with a runner under it in 4% against
   33%, `cross-loaded` in 50% against 79%; the cut-back rows and the
   corners have not moved by more than chance, and over every scenario
   check no held one fails and nothing else moved. The slower cross is priced
   to reach its man less often (0.24 against 0.31 in `cross-right`) and
   the winger keeps the ball instead. Making a cross worth playing at the
   pace a leg has is gap 2's work, not a reason to strike it harder.

   The turn is not bounded here. By this law a first-time ball turned
   across him costs the leg little, since the ball keeps its pace across
   the push: of 146 first-time ground passes none asked more than 18.6 m/s
   of a leg that has 20.9. What bounds a turn is where the push comes from
   against his hips, which is items 5 and 6, and `SimTouch.REDIRECT_ARC`
   stays a price until then. The leg is his whole leg whatever the strike:
   a stretch, the weaker foot or a wrapped ball are not slower yet.
4. *Spin needs the body.* The bend scales with the angle the run-up and the
   hips make to the line, on the side the bend wants. None from a stretch,
   and none on a first-time ball off the wrong side. Today the sign is the
   foot's and the size is technique's (`SimStrikeModel.curl_for`,
   `SimTouch.pass_shape_curl`).
5. *Pace across the hips.* Only a push, for a lofted ball, a cross and a
   clearance as it is for a ground pass (`SimStrikeModel.swing_reach`).
6. *A ball behind the hips.* Not played without the turn, or played as an
   act the view can draw: the back-heel, the drag-back.
7. *A planted body stays.* The separation does not shove a standing or a
   planted man over the grass without a step.
8. *A body on the floor.* It stops as the grass stops it, a slide and a
   fall each by their own.
9. *Solid things.* Men run through the posts and through each other's edge;
   the ball against a man on the floor and against the net is not read.
   **The drawn heads are done, closed by the owner's eye.** The sim keeps
   men 0.7 m apart at the feet, which two of these heads fit standing
   straight; leaning, they met head through head. Two heads that cross now
   stand up out of their lean until they touch, or the one whose lean is
   the point keeps it and the other leans away
   (`SimMatchView3D._heads_give_way`, read off each figure's own head).
   The pose audit's "heads meet" row is held.

Then the view's:

10. *The swinging foot clears the grass*, and every pose holds the foot it
    stands on: the strike's plant, the turn, the shuffle, the get-up, the
    keeper's set. **The run's jolt is gone, closed by the owner's eye**: the
    body sank to keep a planted leg on its spot and was let go of it in a
    frame at every toe-off, and the bob came to a point over the planted
    foot; the sink now eases back on a spring and the bob's bottom is
    rounded (`SimMatchView3D._sink_to_reach`, `GAIT_BOB_ROUND`).
11. *The part on the ball*: the head at a header, the chest at a ball taken
    down, the boot at a dribble and a first touch, the hands at a catch and
    a parry. **The head is built and on (`SimMatchView3D.head_on_ball`),
    closed by the owner's eye.** He had been drawn arched back over his hips
    as the ball arrived, wherever it was. Now his head is thrown at the
    ball over the last tenth of a second of the leap and is on it at the
    contact: leaned onto a ball out in front or to a side, and back off one
    that is on top of him, the drawn head being three times the sim's. The
    leap is from standing height, not from a ready man's bent knees. And
    the view is told the tick the ball comes into his reach
    (`SimMatch._write_aerial_forecast`): it had been told a tick or two
    late, so he was still winding up at the contact, and only the one man
    chasing the ball was told at all, where at a corner the header is
    seldom his. The pose audit's header row is held: no header of 13 in
    `cross-open` and `corner-left` is drawn off the ball, 3 cm from it at
    the median and 16 at worst (7 of 10 and 61 cm with the switch off). Its
    "floating" no longer counts a man going up for a header. **And as high
    as the sim heads it, closed by the owner's eye**: a ball over a half
    metre leap is met by as much more leap as the lean needs, up to 0.8 m
    (`SimMatchView3D.leap_to`); the contact frame is drawn as posed, not
    faded from the frame before (`_fade`); and the head goes at the ball
    in the last tenth of a second instead of looking up at it. Open: the
    chest, the boot at a touch, the hands.
12. *The strike is telegraphed*: the run-up's angle, the lean and the
    follow-through show the bend before the ball leaves.
13. *The slide*: a hip and a hand on the turf, the boot on the ball or the
    man.

**Done when.** The owner closes it. Repeat the affected gap 2 drills as
each contact changes.

### 2. Two ways into the box

**2026-12-11 · The owner approved the overlap clip.** With
`SimPatterns.early_overlap`, the full-back can go as the passer plants to
send it wide, during the flight or while the winger is held up. The winger
can play him in outside his man without having to beat the whole back line.
The usual questions of reach, risk and offside still apply. A back-pass
remains an option. Only the outside ball gets the pattern's extra weight.

The old drill remembered the last runner of any pattern. Its earlier
“round outside” figures below include unrelated passes and are unreliable.
In `./run.sh scenario --only overlap,offside-trap --trials 12 --quality 0.6 --acts`
with all three new switches off and then on, the overlap started in 7 then
12 trials. The winger aimed ahead and outside for that runner in 0 then 2,
and the full-back met that pass in 0 then 1. On seed 4001 he plays it back
up the line first time. A cross at the end of the move is still open.

In a ten-minute run on seed 5 at quality 0.6 the full-back starts at tick 2664, the wide
pass leaves at 2681 and the winger sends him through at 2836. The defence
gets a touch and he wins it back. The pattern correctly records a miss.
Next, look at who is ready for the delivery as the full-back gets there
and whether the winger can see a second route inside.

**Seen.**

- Only the through ball and the carry are played. Never in 8 trials: a
  cross and a runner meeting it, the first-time finish off the pull-back,
  the ball round the outside to the overlap, the chip, the one-two in
  `wall-pass` (`docs/BACKLOG.md`, *Found by the checks*).
- 15% of spells reach their box; the format's sketch wants about double
  (`docs/THE_FORMAT.md`).
- Worked moves are under a tenth of goals and scrambles about a third; a
  move averages one pass (`docs/BACKLOG.md`, Management 4).
- Seed 5: touches by third 35/61/4, none in the box in ten minutes.

**Where to look first**, all from `docs/BACKLOG.md`.

- *The byline* (51): the value map prices the byline cell level with the
  infield one, and the facing tax (0.46-0.72) steers carries infield.
- *The cross* (24, 29): on the list at half of decisions at 0.02-0.11 and
  never played; one that is played is headed away by the first defender.
  The run and the cross are rarely live in the same tick, because off-ball
  intent is re-assigned only when a man on the ball is deciding.
- *Their line* (*Penetration*): it stands 20-24 m out, so nobody of ours is
  onside in the box. Getting in is beating that line.

**Suggested fixes.**

1. Read the "never" rows again after gap 1, before building anything. A
   switch leaves the far winger one against one with his full-back, which
   is where the byline and the cross start.
2. The byline: a carry of several touches pays its turn as time, which
   locomotion already charges, not the first touch's facing tax on its
   whole direction; and the byline is worth the cut-back from it
   (`SimPassOptions.shot_when_met`).
3. The run and the ball live together: box runs re-assigned when the ball
   is agreed wide, as `SimReceiving` already tells a receiver at the plant,
   not only at a decision.
4. Runs from deep into the box, timed on the ball going wide, to beat a
   line that stands 20 m out.
5. The cross priced against its act once runners arrive (`tools/_attack.gd`,
   the crossing rows).

**Done when.** The "never" rows hold in some trials, and the owner's reel of
goals shows more than through balls and scrambles. Read, not held:
`tools/_goal_story_probe.gd`, spells reaching their box
(`tools/_goal_chain_probe.gd`).

**Readings.**

- `SimPassOptions.cross_priced` (`true`, bit-identical to golden `ddbd5a6` when `false`, and all 3 golden seeds unchanged when `true`; unit tests in `tests/test_cross.gd`):
  - *What changed*: `_add_crosses_priced` keeps `whipped`, `fitted`, and `hung` flights alive (skipping teammates already claiming another box post, leading `_meet_point` through wind-up, ranking `(aim, mate, flight)` by actual `SimDecision.score_of`, and pricing header xG on arrival via `SimAerial.header_xg_best`); `SimPassModel.lofted_success` routes crosses through `onto = true`, 9-point `_landed_down` + `_keeper_claims`, and real climb at `CROSS_ARRIVE = 1.9 m` (`_rising_survival` adds `SimDuel.block_chance` and a header's reach, `SimAerial.HEAD_RANGE`, `_drop_survival` models simultaneous arrival as one multi-body aerial contest instead of a waiting-early auto-loss); `SimAerial._head` uses `header_xg` (zero foot wind-up, off the forehead); `SimMovement.orient_receiver` opens box/primary attackers toward goal under our own aerial balls; `SimExecution` adds wrap-around `CROSS_PLANT_ARC` (130°) when facing the box and passes real cross `(vx, vy)` to `commit_blocks`; `SimPossessionValue.turnover_stretch` evaluates cross counterpress recovery at `t = flight`.
  - *Drills* (`q = 0.60`, n = 16, vs Gap 1 close `ddbd5a6`):
    - `cross-early`: crosses `4% -> 75%`, runner meets `0% -> 31%`, shots `0% -> 12%` (6% goal), drop `3.2 m`, lost `46% -> 50%`.
    - `cross-right`: crosses `12% -> 62%`, runner meets `0% -> 25%`, shots `0% -> 6%`, drop `5.9 -> 2.7 m`, lost `42% -> 44%`.
    - `cross-left`: crosses `6% -> 62%`, runner meets `0% -> 31%`, drop `7.8 -> 4.4 m`, lost `25% -> 44%`.
    - `cross-loaded`: crosses `0% -> 50%`, arriving man meets `0% -> 31%`, shots `0% -> 18%` (12% saved, 6% off), drop `3.1 m`, lost `31% -> 31%`; forced cross matrix (n = 24): picked delivery `fl = 1.39 s`, priced `0.291` vs actual `ours 46%`, `gk 0%`, `shot 21%`, `goal 12.5%` (3/24).
    - `cross-deep`: crosses `12% -> 38%`, runner meets `6% -> 19%`, shots `6% -> 12%` (6% goal), blocked crosses `3 -> 1`, lost `50% -> 69%`.
    - `cross-byline`: crosses `0% -> 31%`, reaches byline `100%`, cuts back `69%`, goal `0% -> 6%`, lost `81% -> 69%`.
    - `cross-pullback`: pulls back `56% -> 56%`, struck first time `6% -> 12%`, shots `6% -> 12%` (6% goal), lost `62% -> 62%`.
    - `cross-open`: met in one touch `100%`, scores `75% -> 62%` (12% refused past 120° facing-away arc), drop `1.3 -> 1.1 m`.
    - `overlap`: overlaps `62%`, ball round outside `31%`, crosses `0% -> 12%`, shots `0% -> 6%`, lost `44% -> 31%`.
  - *Matches* (`tools/_goal_chain_probe.gd`, 4x15 min, `q = 0.60`): `box_spells` `2 -> 5` (4.5% -> 10.6% of spells), `headers` `0 -> 2`, `header_goals` `0 -> 1`, total shot price `0.854 -> 0.908`, `shots` `4 -> 2` (`box_shots` `2 -> 2`). `act-audit --seed 1 --minutes 10`: 0 reach/turn-rate/speed violations.
- `SimPassOptions.byline_priced` (`true`, bit-identical to `e2337ed` golden when `false`; `tests/golden.json` re-recorded for seeds 202 and 303 when `true`; unit tests in `tests/test_byline.gd`):
  - *What changed*: `_add_pullback_priced` evaluates cut-back spots (`11.0 m` and `13.5 m`, central and near-channel) plus open shooting-pocket teammates behind the ball (`depth 6.5–20.5 m`, `|z| <= 0.65 * penalty_half_width`), tries regular and driven pace, uses wrap-around `SimExecution.pullback_plant_arc` (`150°` when hips face inside, also wired into `_lays_off`), floors `gain` at `xt * focus`, ranks by actual `SimDecision.score_of`, and upgrades an identical ground pass in place (`keep_parts(idx)` / `keep_factors(idx)`); `SimShotOptions.expected_goals` passes `windup` (not `windup + delay`) to `SimDuel.block_chance` on first-time future strikes while keeping `standing_block` carried over `delay`; `SimCarryOptions` passes stride-capped `minf(wanted, stride_room)` to `in_play_odds` (removing the phantom out-of-bounds tax 14 m from the byline) and prices forward cross/byline-cutback delivery value in `_carry_delivery_gain_priced` (zero on retreats).
  - *Drills* (`q = 0.60`, n = 16, vs Step 1 `e2337ed`):
    - `cross-pullback`: pulls back `56% -> 75%`, struck first time `12% -> 44%`, total shots `12% -> 44%` (12% goal, 6% saved, 25% off), lost `50% -> 44%`, `cut back` rare act `3/50 -> 9/46`, `box s` `1.92 -> 2.36`.
    - `cross-byline`: reaches byline `100%`, cuts back `69% -> 62%` (`cut back` rare act `0/27 -> 2/37`), total shots `6% -> 25%` (`12%` goal, `6%` saved, `6%` blocked; `shot m 9.3 m`), lost `69% -> 50%` (`pass lost ground_pass` `8 -> 3`), `box s` `2.26 -> 2.41`.
    - `tools/_byline_probe.gd`: at 44 m (8.5 m from byline) diagonal drive into the box rises from `#6 (0.0216)` to `#1 (0.1390, play 1.00)`; at 48 m (4.5 m from byline) byline drives lead `#1/#2` with pull-back `#6 (0.0677)`.
    - `take-on`: knocks past `25% -> 19%`, lost `50% -> 44%`.
    - `cross-loaded`: crosses `50% -> 38%`, met `31% -> 25%`, shots `18% -> 12%`, lost `31% -> 38%` (more carries toward the byline).
    - `cross-right`: crosses `62% -> 38%`, met `25% -> 12%`, goal `0% -> 6%` (5.0 m), lost `44% -> 44%`.
    - `overlap`: overlaps `62%`, round outside `31%`, crosses `12% -> 19%`, shots `6% -> 6%`, lost `31% -> 38%`.
  - *Matches* (`tools/_goal_chain_probe.gd`, 4x15 min, `q = 0.60`, vs `byline_priced = false`): `spells` `51 -> 69`, `box_spells` `3 -> 4`, `box_shots` `1 -> 2`, total shot price `0.541 -> 0.775`, `goals` `1 -> 0`. `act-audit --seed 1 --minutes 10`: 0 reach, 0 footed direction, 0 turn-rate, 0 speed violations.
- `SimOffBall.box_handshake` (`true`, bit-identical to `05a6b65` golden when `false`; `tests/golden.json` re-recorded for all 3 seeds when `true`; unit tests in `tests/test_box_handshake.gd`):
  - *What changed*: central non-wide `BOX` runs are priced via delivery race/lane (`box_by_delivery` behavior) instead of free header value so attackers do not burn 7 s `REST_SECONDS[BOX]` cooldowns before the ball goes wide; `SimOfferPoints.wide_pass_target` detects wide final-third passes at plant/flight (`SimReceiving.active`), lofted switch wind-ups (`strike_at >= 0`), and in-flight lofted switches (`LOFTED_PASS`) so `cross_coming` fires while the ball is travelling wide rather than after the winger traps it; `SimOffBall.update` wakes off-cadence on `cross_coming` rising edges (or fresh wide passes while `BOX` is below quota) and `SimMovement.update` wakes newly committed `BOX` runners on the same tick; `_box_claims` and `assign` exclude the incoming wide receiver and target the wide pass's destination flank while allowing attacking/CM far wingers (not full-backs) to abandon `WIDE` for `BOX`; Law 11 (`line = maxf(line, ctx.ball.pos.x * dir)`) keeps runners behind a deep byline ball onside in `box_point`, `_box_claims`, and `point_for`; `SimPassOptions.shortlist` guarantees a slot for visible `BOX` runners alongside `BEHIND` when `MAX_PASS_TARGETS` binds.
  - *Drills* (`q = 0.60`, vs Step 2 `05a6b65`):
    - `tools/_attack.gd --rows block` (n = 16): `lost` `88% -> 62%`, `goal` `0% -> 6%` (1 shot, 7.8 m), `ST` `box` score `0.1189 -> 0.0388`, `run in behind` `0% -> 3%` of ticks, `W: wide` `35 -> 53`.
    - `cross-right` (n = 32 A/B): `shots` `6% -> 16%`, `lost` `41% -> 31%`, `cross` `31% -> 38%`, `runner meets` `13% -> 16%` (n = 16 final: `lost 25%`, `cross 31%`, `meets 12%`, `shots 6%`).
    - `cross-byline` (n = 32 A/B): `goal` `9% -> 13%`, `shots` `16% -> 28%`, `cuts back` `72% -> 84%` (n = 16 final: `reaches byline 100%`, `cuts back 62%`, `shots 31%` — 12% goal, 6% saved, 6% off, 6% block — `cross 38%`, `lost 56%`).
    - `overlap` (n = 32 A/B): `cross` `19% -> 25%`, `round outside` `16% -> 16%`, `lost` `50% -> 50%`, `shots` `6% -> 3%` (n = 16 final: `overlaps 69%`, `round outside 19%`, `cross 38%`, `drop 3.0 m`, `shots 6%`, `lost 62%`).
    - `cross-loaded` (n = 32 A/B): `cross` `38% -> 44%`, `goal` `3% -> 3%`, `shots` `13% -> 6%`, `lost` `31% -> 41%` (n = 16 final: `cross 50%`, `meets 12%`, `goal 6%`, `lost 38%`).
    - `cross-pullback` (n = 32 A/B): `goal` `6% -> 6%`, `shots` `34% -> 31%`, `pulls back` `84% -> 84%`, `lost` `44% -> 44%`.
    - `cross-early` (n = 32 A/B): `cross` `59% -> 63%`, `meets` `13% -> 13%`, `shots` `13% -> 9%`, `lost` `50% -> 56%`; `switch` (n = 32 A/B): `long diagonal` `31% -> 31%`, `shots` `0% -> 3%`, `lost` `50% -> 53%`.
  - *Matches* (4x15 min, `q = 0.60`, vs `box_handshake = false`):
    - BOX handshake audit: `BOX` runs made `42` (29% wide / 71% central) -> `34` (79% wide / 21% central); `BOX` overlap pass decision `62% -> 82%`; avg `BOX` runners during wide carrier ticks `1.23 -> 1.65` (wide carrier ticks `811 -> 1102`); crosses attempted `5 -> 7`; fresh wide entries show zero `BOX`-resting attackers.
    - `tools/_goal_chain_probe.gd`: `spells` `69 -> 51` (longer spells), `box_spells` `4 -> 8` (`5.8% -> 15.7%` of spells), `shots` `2 -> 5` (`box_shots` `2 -> 4`), `goals` `0 -> 1`, total shot price `0.775 -> 1.671`. `act-audit --seed 1 --minutes 10`: 0 reach, 0 footed direction, 0 non-windup turn-rate, 0 speed violations.

### 3. Set pieces barely score

**Seen.** About 9% of goals against a sketch of 25-30%
(`docs/THE_FORMAT.md`). Corners are 1.0-1.6 a side. A corner lands 5-13 m
from the post aimed at with the nearest of ours 5-9 m from it, and ours head
it on 12-38% of trials (`docs/BACKLOG.md`, 29). A throw-in in the final
third goes back out for their throw 7 times in 8.

**Suggested fixes.**

1. The count follows gap 2: crosses and byline play are what get put
   behind.
2. The corner itself: delivered where the runs arrive, the runs timed to
   the drop (`tools/_corner_probe.gd`, `tools/_restart_sheet.gd`).
3. The wide free kick delivered into the box.
4. The throw-in in the final third kept.

**Done when.** The owner's reel of corners shows a ball attacked.

### 4. The chance in doubt

**Seen.** `docs/THE_FORMAT.md`'s table has 75% of shots on target, 10%
blocked and 28% scored, but it was taken before
`SimMatchConfig.strike_fit` went off (on target 56% to 44% over ten matches,
its note). What is left of the format's fit is the keeper: about x0.8 on his
save and x0.83 on his reach inside 16 m, fading out by 30 m. Seed 5's ten
minutes held no shot and no save.

**Suggested fixes.**

1. Measure first: on target, blocked and saved per shot
   (`tools/_goal_chain_probe.gd`; minutes, so the owner's run).
2. Bodies in the way: the shot from an angle against the bodies
   (`SimDuel.block_survival`, `SimShotOptions.shot_blockers`), the next
   step honest prices had named.
3. The refit, the owner's (`docs/PROPOSAL_HONEST_PRICES.md`, step 6): with
   gaps 1-3 making more chances, carry the format on how many chances a
   match holds and take the fit off the keeper, as `docs/THE_FORMAT.md`
   argues. Saves and near misses come back, and a keeper's attributes show.
4. For the owner to decide: replay a save or a near miss as a goal is
   replayed (`MatchGoalReplay`).

**Done when.** The owner calls the refit.

### 5. Sides play the same football

**Seen.** The plans separate on shape, where the ball is won and forward
play, and not on pass length or passes a spell (`docs/STATUS.md`, Phase 5).
The better side is more accurate and plays the same football
(`docs/BACKLOG.md`, *Watching*). `world/` draws traits and `sim/` reads none
(38, 44).

Not the scoreline. A 1.0 side against a 0.6 side is not a fixture the game
has (a division runs about 0.1-0.6, `./run.sh world --league`), and the
spread of quality is set once the football is good
(`docs/PROPOSAL_HONEST_PRICES.md`).

**Suggested fixes.**

1. Read the plans again after gap 1 (`tools/_plan_fingerprint_probe.gd`).
   Once a side can keep the ball, patient and direct have something to
   differ on.
2. Traits as a player's priors on the acts this plan builds, one trait to
   an act, so a trait shows as something done and not as accuracy: the
   target man and the long ball out, the winger who goes outside and the
   byline, the passer who switches play. A prior belongs to a plan or a
   player (`docs/PROPOSAL_HONEST_PRICES.md`, *The rule*).

**Done when.** The owner tells two men in one role apart in a reel without
being told which is which.

### 6. The match has no arc: not in this plan

Substitutions, injuries, morale and advantage are absent. So are highlights
and the director (`PLAN.md` §6.3) and attribution (Phase 7). They come back
with the paused plan, after the owner has judged gaps 1 and 2. Listed so
the absence is recognised.

## How a stage is worked

The drill lab's order (`docs/DIAGNOSTICS.md`):

1. Name the behaviour as an outcome in a set situation.
2. Score it in a drill.
3. Read single trials (`--trace`, `--draw`) before changing anything.
4. Find where the chain broke. A value knob cannot create an option that
   was never generated: `scenario --acts` says whether an act is never on
   the list or is listed and not chosen.
5. Audit the price against the act, part by part.
6. Change behind a switch, bit-identical when off; when it makes sense,
   turn it on in the same piece of work.
7. Confirm in matches last, then a reel for the owner.

The standing rules hold. Nothing is gated or softened to protect a number; a
moved number is reported as a result. After a behaviour change,
`./run.sh record-golden`. Each switch's reading is recorded here under its
gap, worked or not.

The baseline every stage is set against, taken at commit `d3e4642`:
`runs/match-plan-baseline.json` (`./run.sh scenario --checks --against` it)
and `runs/flank-baseline.log`. `runs/` is not in git; on another machine,
take them again at that commit.

## What is paused

Taken into this plan from `docs/BACKLOG.md`, so nothing is done twice:

| Entry | Gap |
|---|---|
| 7, the switch | 1 |
| 43, the goal kick with nowhere to go | 1 |
| Management 3, *Penetration* | 2 |
| 33, the runner ahead of the ball | 2 |
| 51, the byline | 2 |
| 24's crosses; 29, the cross | 2 |
| 29, the corner; 50, corners | 3 |
| Honest prices: the blockers' price, step 6 | 4 |
| Management 2, the plan changes the ball played | 5 |
| 38 and 44, traits | 5 |

Waiting as written: closing the defensive pass, pass density, the rest of
the open proposals, the animation pass, honest prices' other open items, the
season, and Phases 6-10.
