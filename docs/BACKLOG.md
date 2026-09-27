# Backlog

What is next for the football, in order. Numbers are stable and cited from code;
`docs/THE_FOOTBALL.md` indexes every number, built or open. The long entries
these came from, with every measurement, are `git show
931380d:docs/THE_FOOTBALL.md`.

Order within a pass: how wrong the match looks without it, cheapest first.

## The current pass: defence

Opened 2026-09-02 (`PLAN.md` §11.4). Goals are meant to fall as it lands.

Built: the block and the box defended, the keeper narrowing the angle, where a
parry goes (3), the escort, the wall, the deliberate foul, the offside trap, the
jockey, the step-in, cover, the committed move (52). A scenario re-watch of the
attack at n=160 was done the same day.

Left:

1. **The rest of 5.** A defender who closes a man taking a dropping ball
   down (`volley` row: he takes it down and carries three touches at twelve
   metres unchallenged).
2. **50, corners.** About 1.6 a team a match since the put-out and the cross
   block (sixteen halves). The clearing header now goes behind when his body
   faces his own goal, 3 of 67 in the crossing and corner scenarios
   (`tools/_cross_defence_probe.gd`); open-play crosses are about one a
   ten-minute match, so the count waits on the attack (29, 51).
   Clearances are shorter since (mean 12.8 -> 8.8 m upfield): the second
   ball is the next question.
3. **Close the pass.** The owner calls it by eye. Then restore the goals ceiling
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
   model's calibration, 24. The one-two is now priced as one act
   (`SimExecution.one_two_gain`), and `wall-pass` did not move (25%): the ball into the
   wall is priced at 0.06 with the marker 1.6 m off the lane four metres
   away. That lane cut is 24 again -- or the drill's geometry; check it first.

**What the order left: 24.** The switch, the one-two and the build-up all
end at the pass model's success. The ball into space is priced now; the lane
past a nearby marker still reads far below what arrives (proposal 6).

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
6. **24 — the pass model's calibration** — done for the ball in the air and
   the ground ball into space. The ball into space was over-confident because
   the ball does not wait: a receiver late to its point let it roll on to
   whoever was past it, and `control_at_pass`, a share between the sides, read
   a late man with nobody near as owning the grass. `SimPassModel.run_on` prices
   the arrival as his race to the point, or the neutral contest where the ball
   has rolled to. Twenty full matches (`tools/_ground_forensic_probe.gd`,
   `godot --headless --script` it with `--seeds`), said/arrived: ground
   0.81/0.77 -> 0.76/0.77, its top bucket 0.93/0.84 -> 0.92/0.88; into space
   0.84/0.735 -> 0.72/0.76, and now ordered by lateness (late 0.63/0.64, a
   second early 0.76/0.88). The through ball is left out, struck at the
   runner's pace to be run onto: 0.59/0.63 -> 0.62/0.64. Per match, both
   teams: goals 5.35 -> 5.55, shots 11.3 -> 12.1, passes 200 -> 192.
   Left: the ground pass rated risky, under 0.55 said about 0.42 and about 57%
   arrive. It is the lane (a defender near the line) and no factor separates
   arrived from lost there. `CORRELATED` failed on it, and so did letting a
   defender facing away turn into the lane (`_bearing_in_arc` in `SimPassModel.cut_chance`).
   Also seen and not fixed: to feet, about 9% of balls rated safe are lost at
   the arrival whatever the receiver's timing, mostly never within his reach;
   and on 15% of ground passes the receiver is not his side's chaser for most
   of the flight, because another man is 1.4-2 s nearer the ball's path.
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
10. **19 — paired-run contrast.** An instrument. Two runs diverge within seconds of
    the first different decision, so a diff measures a different match; the only
    honest output is the divergence tick (a knob that never diverges is dead).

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

- `SimPassModel.lead_point` caps the lead at the destination of a committed run,
  so a lofted ball over the top whose flight outlasts the run is under-led. Same
  fix as `SimPassModel.behind_aim`'s meeting-point loop; keep the cap for the ball to feet.
- `SET_PASS_SUCCESS` is a flat 0.62 estimate, not the scored pass.
- A first-time lofted ball is charged twice, in `off_balance` and in strike sigma.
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
  the one-two (`wall-pass` 38%), the ball round the outside to the overlap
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

Known absent and already listed elsewhere: advantage (PLAN §3.5 has it,
`SimReferee` does not), substitutions and injuries, morale.

## The animation pass

Every pose is procedural: one function per `SimConsts.Anim` state in
`presentation/match_view_3d.gd`, laid over the gait, with the leg contact
solver for boots on the ball and the turf. The `.glb` carries the sixteen
joints and no clips; Blender (`art/`) builds the figure, not the motion.
`./run.sh animation-study` loops eleven groups; `pose-audit` is clean on seed
1 (2026-09-27). Order within the pass: how often it is on screen, then how
wrong it looks.

### Built and needing work

1. **The head never looks at the ball.** It faces the hips except during a
   scan, so twenty-two men stand watching nothing. The one change that
   touches every frame.
2. **The jog looks tiptoed** (owner, 2026-09-27, from the group 11 clip).
   Likely the ankle push and lift (`GAIT_ANKLE_PUSH`, `GAIT_ANKLE_LIFT`) or
   the bob at jogging pace; unmeasured.
3. **The kick is one shape** (`_pose_kick`), scaled by force: shot, cross,
   clearance, lofted pass and chip swing the same leg. Missing: the laces
   over the ball for a drive, the wrap across the body for a cross, the
   scoop under it for a chip, the boot surface matched to the strike.
4. **Header and jump start at the top of the leap** (`_pose_header`,
   `_pose_jump`): contact is the first frame, so the figure is lifted to the
   apex in one frame and falls from there. Needs a take-off before contact,
   which needs an intended-header observation from the sim, like
   `player_receive_*` for the ground ball. A header also nods forward
   whichever way the ball went off his head, and a standing nod, a flick-on
   and a diving header are one pose.
5. **The fall is always forward onto his face** (`_pose_fall`), and the
   get-up is always from the front. A trip, a shove from the side and a man
   hauled back all fall the same way. `STUMBLE` follows his own travel
   because the sim gives no contact direction; a fall needs one.
6. **The tackle does not show its outcome** (`_pose_tackle`): won, missed and
   beaten look the same. The slide keeps no hand or hip on the turf.
7. **The keeper's dive** (`_pose_dive`) rolls the whole figure a fixed 1.35
   rad about the feet with a sine hop. No push off the near foot, no hands
   to the ball's point, no low collapse against a high stretch, no landing or
   get-up, and a save and a miss look alike. The catch (`_pose_catch`) sets
   arm angles by height and does not put the hands on the ball.
8. **The punch is always the right fist** (`_pose_punch`).
9. **The keeper's throw is the throw-in** (`THROW`): two hands over the head.
   Distribution wants an overarm throw on one arm and a roll.
10. **Celebrate and dejected are one pose each, in step**: every man on the
   side starts it the same tick, so the team hops in unison.
11. **Protest's head wobbles**: `_pose_protest` swings the neck's roll, the
    same mistake the hold's fake scan made. A shake is the yaw.
12. **The keeper's hold sways his head on a clock** (`_pose_keeper_hold`):
    the sim does not scan for a keeper, so the view makes it up.
13. **The volley** (`_pose_volley`) raises the leg to a fixed height whatever
    the ball's, and writes the joints outright, so it snaps in from the run.
14. **The chest has no preparation**: it starts at contact, for the same
    reason as the header.
15. **Touches snap the body and some balls go behind him** -- the act audit's
    entries above. Presentation draws what the sim publishes; the fix is
    there, and a back-heel is not a pose until the sim chooses one.

### Not built

In rough order of how much of the match they would change:

1. **Attention**: the head on the ball, turned by the neck within its range,
   the chest past it; a scan breaks it and comes back (1 above).
2. **Fatigue in the gait.** §9.5 wants tiredness in the body; stamina only
   reaches the face (`face_for_anim`) and the hands-on-knees `EXHAUSTED`.
   A tired run is heavier and more upright, the arms lower.
3. **A standing man.** Weight shifts, a ready stance before a ball comes, hands
   on hips at a stoppage. Standing now is a statue.
4. **The keeper set**: crouched, hands out, weight forward, settled before
   the shot, and the side-shuffle along his line. He uses the outfield gait.
5. **Shot blocks**: the turned back, the leg thrown out, the spread lunge
   (`Touch.BLOCK`, `BLOCK_LUNGE` exist; there is no pose for them).
6. **The paired challenge**: two men shoulder to shoulder, braced at the
   same tick, and the one who loses it knocked off his line.
7. **Keeper parry and tip-over** (`Touch.KEEPER_PARRY`): the hand to the
   ball and the ball away off it.
8. **Calls and gestures**: an arm up for the ball, a point to the space, the
   offside-trap arm, the keeper organising his wall. Legibility (§9.5).
9. **Reactions**: hands on head after a miss, an appeal for a foul or
   offside, applause of a pass, a keeper's shout at his defence.
10. **Set pieces**: the corner taker's arm raised, the wall covering up, the
    throw-in picked up and walked to, the run-up placed behind a free kick.
11. **Getting up from a keeper's dive, from the back and the side.**
12. **Control variants**: thigh control of a dropping ball; the outside of
    the foot and the drag-back in the dribble.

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
