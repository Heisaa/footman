# The instruments

What each one can see, and how to read it without being fooled. The §11 bands
cannot say why something looked wrong; these can. A block that cannot be tied
to something visible is measuring for its own sake.

`./run.sh diagnose --seed 7 --minutes 10` is about fifteen seconds; counts are
normalised per 90. Do not pass `--reduced` when measuring decision cadence: that
tier strides the layer being measured.

## The drill lab: start here for anything about how well a side plays

Whole matches are the wrong first instrument for a mechanism. A change is
diluted across thousands of interacting decisions, and bugs a man can see in
one second -- a receiver jogging beside a ball he cannot reach, a man running
past his own touch, a free pass priced as a gamble -- survive months of match
statistics. Set a small situation, run it many times, score it in seconds,
read single trials, then go back to a match only to confirm.

The method, in order:

1. **Name the behaviour as an outcome in a set situation.** "A 1.0 side keeps
   the ball against 0.6 in a 3v1"; "a pass priced 0.9 arrives nine times in
   ten". Skill is defined by these, not by a match figure.
2. **Score it in a drill**, 100 trials in about a minute:
   - `tools/_keepball.gd` -- rondo, 4v2, 3v1, 3v2; kept to the clock or not,
     and how each loss went (our last act > their winning one).
   - `tools/_attack.gd` -- the final third (2v1 to 4v3, the 1v1s, shot-edge,
     pocket, through-ball, cut-back, and `block`, six of ours against a
     settled back four): how each move ended, the shot's price
     against what it scored, how far out it was struck, and two tables over
     every row: shots by range with the price's parts against the act's
     (bodies, on target, keeper beaten), and every pass's price against
     arrival, the through ball split as the drill below splits it.
     `--trace N --row NAME`, `--draw N`.
   - `tools/_through_drill.gd` -- a passer, a runner on the shoulder of two
     centre-backs, their keeper, the geometry drawn per trial: the through
     ball the engine offers, price and parts against who touched it first
     (a ball flagged offside at the strike is not arrived), split by how the
     receiver meets it: to feet, on a run in behind, led. `--json` dumps each
     ball for residuals by part and feature; `--trace N` on a ball to feet
     prints the price's meeting and each man's time to it.
   - `tools/_long_shot_drill.gd` -- a shooter alone from 22-38 m, their
     keeper: the shot the engine offers, its price and parts (on, beat, the
     bend) against on target, the keeper beaten and goals, by range.
     `--straight` strikes it without its curl, `--why` replays the price's
     keeper, `--rows` each shot.
   - `tools/_act_price_probe.gd` -- matches, every decision of a side priced
     against whether it still has the ball at its next one, by act and the
     press on him: the one outcome every act's price can be read against.
     `_keepball.gd --acts on` is the same in the drills.
   - `tools/_attack_value_probe.gd` -- matches, every decision with where
     the ball was, both back lines, the press and how far back the act
     takes it, against the shots the rest of its possession made: what
     having the ball somewhere is worth, measured. Each row also has how
     crowded the ball was (theirs within 10, 15 and 25 m, ours within 15,
     theirs on its side of the pitch), the seconds its man had free, and
     how long the possession went on.
   - `tools/_box_chain_probe.gd` -- matches, every decision on the ball by
     its distance from their goal: how far out their back line stands, a
     mate on its shoulder or in the box, the best ball into the box listed
     and played. Where penetration breaks.
   - `tools/_turn_bench.gd` -- one man at a pace asked for a spot 5 m off at
     0-180 degrees: how far past the turn he runs, how wide it swings him,
     when he is back level, steered onto the spot and driven through it,
     against the race predictor's time (which is the driven one). No match.
   - `tools/_lane_drill.gd` -- passer, receiver, one defender: the price of
     the ball against who touched it. `--random N` scores the price by Brier
     over drawn geometry; `--replays K` measures the noise no price can see
     (the floor to aim at); `--rows` dumps each ball with the situation as
     the passer chose it, for residuals by feature.
   - `tools/header_drill.sh [--trials 40] [--rows a,b] [--exp ...]` --
     every header in the twelve scenarios that put a ball in the air, against
     the body that played it: how many a row has, what each was for, where
     the ball was from his feet and his head behind it, where it came from
     against his facing, its pace in and out and the turn between, how fast
     his head had to move to send it (`SimAerial.head_speed_for`), the push
     against his forehead, how far it lands and whose the next touch was;
     then the headed shots, on target and in. *Was it a duel*: at each
     header the opponent who could have had his head on it soonest, how far
     off and how late, whether it was won in a duel and whether he out-leapt
     the man who headed it; and every duel in the air, who won it, whether
     the stronger man in the air did (`SimDuel.air_weight`), fouls and
     penalties, and what came next. `--list` names each trial with a duel in
     the air as a reel's `scenario:NAME:SEED` item. Four processes, ~3 min at
     40 trials (`tools/_header_drill.gd` is one of them; `--list` wants it
     run alone, as its lines go to its own output). Read a change against
     the engine before it with `--exp`, the two side by side.
   - `tools/_golden_exp.gd -- --exp "Class.var=v"`: the three golden
     digests with switches set, against the recorded ones, so a switch
     turned off can be shown to take the engine back bit for bit (~12 s).
   - `tools/_facing_probe.gd [-- --seeds 1,2 --minutes 10 --exp ...]`:
     where men off the ball point their bodies in open play: how often the
     ball is behind them (outside `SimPerception.EYES_HALF`) and how often
     they are open to it, by pace, side and errand; how long a spell with it
     behind lasts; and the ticks with the most men walking or jogging with
     their backs to it, to watch (~15 s a seed).
   - `tools/_box_rest_probe.gd [-- --seeds 1,2 --minutes 30 --exp ...]
     [--list]`: at each moment a side gets the ball wide in the final
     third, its attackers near goal, how many are on a box run or resting
     after a run (and from which), and how many are in the box two seconds
     on (~1 min a seed). A switch's effect on those moments is read paired
     by copying the match half a second before (`SimClone`), as `branch`
     does; the commit that lifted the rest for the box run has the code.
   - `tools/_show_slot_probe.gd [-- --seeds 1,2 --minutes 30 --exp ...]
     [--list]`: every tick a side has a man on the ball, whether its show
     was made for him (`offer_for`), for a man who has since passed, or
     there is none; new men on the ball with the old show still out; how
     often the ball came to the man showing; by his ways out
     (`SimOffBall.ways_out`), how many shows his side has out, and ticks
     with two out; runs made of each kind. `--list`: passes of 15 m or
     more and whose the show was half a second on. `--list-need`: where two
     or more are out, and where a man with ways enough has nobody (~1 min a
     seed).
   - `tools/_offside_probe.gd [-- --seeds 1,2 --minutes 30 --exp ...]
     [--list]`: every tick in play, the men off the ball of the side on it
     standing offside by the true line, by what they are doing (an offer,
     the shoulder, holding their place): the share, metres past, how often
     still going forward, spell lengths, how far they misread the line and
     where their target is. `--list`: spells of two seconds or more (~1 min
     a seed).
   - `tools/_offside_rate.gd [-- --seeds 1,2 --minutes 30 --exp ...]`:
     offsides given per possession and per attack reaching the final third,
     so a compressed match reads against real football's about two in a
     hundred possessions (~1 min a seed).
   - `tools/_figure_size.gd [-- --n 200] [--names]`: how much room a drawn
     man takes, off the built figures: his head's reach out from his feet
     to the side, the front and the back, the skull alone, the trunk and the
     whole figure, against `SimConsts.PLAYER_SEPARATION` (~20 s).
     `tools/_crowd_gap_probe.gd [-- --rows a,b --trials 8]`: how close two
     men end a tick in a crowded scenario, against that spacing.
   - `tools/strike_drill.sh [--trials 24] [--rows a,b] [--matches 3,7,11,13
     --minutes 20] [--exp ...] [--worst 6]` -- every footed strike (ground
     pass, through ball, lofted pass, cross, shot, clearance; the keepers'
     aside) in the 23 scenarios that ask the most of a boot, or in matches,
     against the leg that struck it, set balls and first-time ones apart:
     its pace in and out and the turn between, how fast his boot had to move
     to send it (`SimStrikeModel.boot_speed_for`) against the fastest his
     leg swings (`boot_speed`), how many asked more, where the push came
     from against his hips, and the worst by seed and tick. Four processes,
     ~75 s at 8 trials a row; four matches of 20 minutes ~30 s
     (`tools/_strike_drill.gd` is one of them).
   - `tools/_run_at_drill.gd` -- the `jockey` row's start, a carrier at a
     run with a centre-back `--gap` metres down it and his partner covering
     (`--mix` cycles the gap and the man's offset, `--lone` takes the
     partner off): how each trial ended, and every carry's price and parts
     against kept, by where the man stood from the ball's road, by price
     and by how near he was; the touch as priced against how far the ball
     ran and how long it was out of his reach. `--force at` plays the carry
     at the man whatever its price and `--force any` a carry drawn at
     random, for the price off the carries the side would not choose.
     `tools/run_at_drill.sh` runs it over four cores and pools the rows
     (~25 s at 160 trials); `tools/_run_at_report.py A-*.log --against
     B-*.log` sets two saved runs beside each other, trial by trial.
     `--trace N` prints a trial's decisions with every option priced and
     the ball, the carrier and the defender every tenth of a second.
   - `tools/_receive_drill.gd` -- both sides in shape, a ball into a
     midfielder with the nearest of theirs `--press` metres off (`--closing`
     m/s): what he does with a ball still arriving, by the press on him
     (played first time, taken down, the softmax's share for taking it
     down), seconds kept and passes a trial, every pass's price against
     whose man next decides on the ball, and the take-down's, and every
     act at his feet the same way with the best pass beside it. `--rows`
     dumps each (`LIST` adds every pass on a pressed man's list with its
     lane parts, `foot_cut` and `press_cut`), `--trace N` prints the scored
     list at each decision. With `--exp SimDecision.debug_explore_pass=0.35`
     it plays passes the side would not choose, for their price.
   - `tools/_flank_drill.gd` -- both sides in shape, our full-back on the
     touchline with the ball and the nearest of theirs `--press` metres off
     him (`--closing` m/s): whether the side gets out of pressure and by
     which way (out on the far side, forward, kept in there, lost, out of
     play), the picture as it was set, and at every decision in there the
     chain to each way out -- the ball to the far side and the ball back
     on the list, priced, their share, played -- with what ours on the far
     side were doing and every act's price against kept. `--trace N`
     prints the list at each decision and, for a lofted ball to the far
     side, its way up and way down with each of theirs counted under it;
     `--draw N`; `--rows` dumps `PASS` and `DEC` lines; takes the same
     `debug_explore_pass` (`docs/PLAN_MATCH.md`, gap 1). The way round:
     every `DEC` row has `round`, the best ball to a man of ours level or
     behind and across (there, seen, listed, priced, its share, picked);
     `--list` with `--trace N` prints the whole list with each score as it
     was made (kept x worth, lost x cost, the time its man has) and each
     man round with his station, his off-ball scores and the lane to him;
     `--force round` plays that ball wherever it is priced 0.8 or more.
     `--tempo T` and `--directness D` set ours' plan for the drill.
     A traced ground pass prints its lane as priced, driven or rolled, and
     for each of theirs with a margin his best station part by part; a
     `PASS` row has the wind-up and speed it was priced with (`kinds`)
     against the ones it was struck with (`wind`, `speed`). `--force far`
     makes the first decision the longest lofted ball across
     (`SimDecision.debug_force`; `--onto` hung onto its man whatever its
     price prefers, `--exp SimTouch.loft_onto=false` for the low flight)
     and reads that ball alone: where it
     lands untouched against the point asked, who was nearer, who touched
     it first and how high, how each kind of first touch ended, the
     contests between the sides and their weights, how theirs came to be
     first, how free the landing was, those cut out within a second of the
     strike, and with `--trace N` its man and the nearest of theirs every
     half second of the flight with the point each is running to. Without
     `--force` the first long ball to the far side the side picks itself
     is followed the same way, with its price and how many were struck
     first time. `--trace N` or `--draw N` with no `--trials` plays that
     trial alone (2 s) and prints every touch. With `--rows` each followed
     ball is a `FAR` line: its price and parts, the way up by what takes it
     and the way down as solved, who it was for and on what errand, where
     it came down against its aim, its man and the nearest of theirs, who
     touched it first and where he stood against its line, and how the
     trial ended, and each trial a `TRIAL` line (how it ended, and their
     last touch or the whistle). A `DEC` line is one decision at his feet:
     who, the nearest of theirs and the pace he closes at, the pick's
     price, its onward loss (`pressed`: a carry's press read a touch early),
     its score against the best pass's, and a carry's parts (`met`: the man
     running onto the touch, `met_share`: his share of that contest). The
     next `DEC` of the trial says whether ours kept it. A `DUEL` line is a
     contest for the ball: who won, whether it was a challenge on the man,
     our share of the weight. A `PASS` line carries the press on the
     passer, the strike's error priced and struck, the lane by what takes
     it (leg, foot, body, press) and, lost, who cut it out and where he
     stood against the ball's line. `--trace N` prints a ground pass every
     tenth of a second -- the ball along and off its line, its man, each of
     theirs within 7 m -- and, for the pass picked, every defender's
     margin on each struck line and, on the aimed line, where the run he is
     steering has carried him when he can first go for it
     (`SimPassModel.carried`) against where the steps after it show him. A
     traced knock past a man prints, every
     tenth of a second until the next touch, the ball along its line
     against the travel and time it was priced on, the carrier's pace and
     how far he is from it, and each of theirs within 8 m; its `DEC` parts
     carry `knock_met` and `knock_share` (the man it goes past) and
     `lane_him` (the lane with that man counted, which the price leaves
     out). `--first T` starts at
     trial T, so batches run side by side (four of 300 in 3.5 min).
     `tools/drill_pair.sh --a "Class.var=v" [--b ...] [drill arguments]`
     plays the same trials under two settings and reads them as pairs: a
     trial is its seed, so the two differ only where the switch bites, and
     120 trials (45 s) say what 500-1500 read side by side do. It prints
     what moved with its standard error, the long ball's price by part, and
     the trials whose ending changed, to read alone with `--trace N`.
   - `tools/_loft_bench.gd` -- one lofted pass at each length on an empty
     pitch: launch, peak, where and how fast it lands. `--onto` for the
     hung flight; `--strikes N --passing S` for the strike's scatter along
     and across its line.
3. **Read single trials before changing anything.** `--trace N` prints the
   touches, every decision with its candidates, and the receiver's gates;
   `--draw N` writes the trial as a contact sheet (`tools/board.gd`);
   `_lane_drill.gd --why` prints the race per ball. Most findings came from
   one trace, not a table.
4. **Audit the price against the act, part by part.** The decision layer
   prices each option with the models that resolve it (`docs/INVARIANTS.md`);
   when a ball priced 0.8 arrives 97% of the time, find which part said
   "maybe" (`SimDecision.cand_parts`: space, in time, lane, control, struck)
   and why. A sure ball must read as sure before a good side can be made to
   trust it.
5. **Change behind a switch.** A `static var` on the class, so the change is
   read against the engine before it: bit-identical when off (compare
   `SimTelemetry.digest` on two seeds before and after). A mechanic that
   makes sense goes on in the same piece of work, with `record-golden`; it
   does not wait off behind its switch. A change that moves shared arithmetic -- a field's sum split
   into a function, a `Vector3` difference where doubles were -- can differ
   in the last bit on a path the golden's three minutes never reach: compare
   whole matches as well (`tools/_goal_chain_probe.gd --seeds 1-10`, its
   `live` by seed, ~1 min over five workers). Flip it from the command line with `--exp Class.var=value,...`
   (`tools/experiments.gd`), which `diagnose`, `replay`, `view3d` and the
   probes take. Record each switch's reading in the active plan
   (`docs/PLAN_MATCH.md`, or `docs/BACKLOG.md` when unpaused), worked or not.
   Once a stage closes or a switch is settled, bake it in (verifying
   `test_golden` stays bit-identical) and delete failed OFF switches rather than
   leaving dead branches in `sim/`.
6. **Confirm in matches last**, at the default clock: `tools/_quality_probe.gd`
   (passes a *controlled* spell, completion by kind, how spells end) over eight
   seeds of 30 minutes, then a clip for the owner's eye. A reel of the
   moments that bear on the question beats the first minute of a match:
   `tools/_moments.gd --seed N --minutes 90 --bookmarks --exp ...` lists
   every through ball and shot (with `--turns`, every turn near the ball
   instead; with `--cuts`, every cut of 60-120 degrees; with `--pressed`,
   every pass wound up with a presser closing, its price and fate; with
   `--waits`, every wind-up stretched to come round the ball; with
   `--carries`, every carry under a closing presser and how the run ended)
   by tick and bookmarks each under
   `bookmarks/reel/` (90 minutes, the view's length, or the ticks drift);
   `tools/reel.sh OUT.mp4 "EXP" "seedN-tT|caption" ...` records each from
   five seconds before its tick at real speed, without the debug panels,
   captions it and joins them. A section can also be one trial of a set
   situation, `"scenario:NAME:SEED|caption|EXP2"`, whole and cut where the
   trial ends; `./run.sh scenario --only NAME --each` lists the trials with
   their seeds, how each ended and what the attacking side played, and
   `--trace N` alone prints one trial's events without running the table.
   `VIEW_ARGS="--layers 3 --runs show"` draws those runs on the pitch as
   broad arrows, the shirt numbers above the men, for a reel about runs.
   `tools/_reel_arms.gd -- --seed N --marks T,... --exp Class.var=v
   [--lead 2] [--after 4]` prints what a before-and-after section's two
   arms played: every pass, with the options its maker weighed and their
   weights, and every show begun, whom for and where. Arms part on the
   first dice roll after the switch, so a pass that differs between them
   is often the draw, not the switch: the weights say which.

What made the engine hard to move is that its terms were each calibrated
alone against match figures and disagree with each other: the hold, the pass
and the carry are priced by different rules, and several parts of the price
are each a little pessimistic, so a sure ball reads 0.8. Prefer one shared
model over a new term on one option: every term added to one option's price
has so far unbalanced it against the others.

## Checks that need no eye

- **`./run.sh test`**: the suite over every core, each case dealt longest first
  by the time it took last (`runs/test_times/`); a case that is many checks
  splits into pieces (`SimTestCase.pieces`: the scenarios four ways,
  determinism two). `--only NAME` or `--serial` runs in one process.

- **`./run.sh scenario --checks`** (~50 s sharded, ~2.5 min serial): every scenario and drill, 8 fixed
  trials, and the mechanism each should contain (`sim/scenario_checks.gd`). A
  held check fails only when its mechanism never happened in any trial; exit 1
  if one did. `wanted` checks are football the engine does not reliably do yet:
  printed with their share, never failed. When a mechanic lands, flip its check
  to held. `tests/test_scenarios.gd` runs the same in the suite.

  Under a check that did not fire in every trial, **where its chain broke**,
  over the trials it missed. For an act the decision layer chooses
  (`Check.acts`, `rares`): how often it was on the side's list and played, and
  the success it lost at against the ball played -- never listed and listed
  but beaten want opposite fixes. The count is per kind, not per target: a
  ground pass on the list is not the one-two's return ball. For a mechanism
  outside the decision layer (`Check.why`, `gates`; the step-in so far), the
  gate that refused it, by share of ticks and by the **furthest gate reached**
  per trial. Read the furthest gate: the tick shares are mostly the approach.
  A new mechanism check should name its gates from the function that applies
  them (`SimDefending.step_in_refusal`), so the readout cannot drift from it.

  **Before and after a change**: `--save runs/before.json` on the old code,
  `--against runs/before.json` on the new. Prints only the checks and row
  outcomes that moved by two standard errors of the difference or more, and
  exits 1 if a held check dropped that far -- the floor `--checks` alone does
  not have (a held check fails there only at zero). At 8 trials, 100% to 50% is
  2.3; raise `--trials` to see smaller moves. **Only a change to the code with the same
  squads is a clean comparison**: anything drawn before the situation is set
  (a squad generator's draw, say) makes every trial a different sample, and
  about one row in twenty then moves two standard errors by chance; the
  output says how many.

  **How a row lost the ball**: the table (and `--checks`, for a row lost in
  half its trials or more) names the first event that took it off the side,
  with the side's last touch before it: a duel (challenged, or a race to it),
  a pass lost by kind, their keeper, out for their restart, offside, our
  foul, or "taken with their <touch>" -- a ball ours last touched played by
  them with no contest logged, usually a carrier's knock taken off his toe.

  **What the defence did with it**: the crossing, set-piece and box rows
  (`SimScenarios.PLAY_ON`) play on four seconds after a trial the defence won
  and the table says what came of it: kept out of its third, kept in it, back
  to them, loose, out for whose restart, or a goal. The verdict and the checks
  are settled before, so nothing else moves.

  `--checks` ends with **Instruments**: every rare act's played/offered over
  all trials, `SUSPECT` where one was offered and never played or played more
  than offered, and every check that fired in no trial of its row. A tally
  that never counts reads exactly like football that never happens; count an
  offer where the candidate joins the list, never at a gate before it.
- **`./run.sh pose-audit [--seed N] [--scenario NAME]`** (~35 s for 60 s of
  play; `POSE_SECONDS`): the 3D view headless, every figure every frame. Boots
  through the grass, a planted foot that moves, floating (a man going up for
  a header is not), upside down, non-finite joints, a footed strike with no
  boot near the ball, a header with the head off it, and two heads (skull and
  hair, `SimMatchView3D.head_ball`) more than 3 cm into each other, with a
  table of the pose pairs they met in. Measured off the drawn
  meshes, not the pose code's own numbers. Writes a bookmark for the worst moment
  of each failing category. Held categories fail it; **wanted** ones are
  printed with their share and worst moments and never fail (flip one to held
  in `SimPoseAudit.CATEGORIES` when its mechanic lands): the part that played
  the ball within 25 cm of it at every other touch (the boot at a dribble or
  a first touch, the trunk and thighs, the hands, any part at a block or a
  deflection; the head at a header is held), and anything on the grass moving along it faster
  than 0.3 m/s without being lifted (a sole judged on its stillest grounded
  point so a pivot is not a slide, a hand, a body down outside a slide or a
  dive). The foot at the ball is left out for half a second round a touch.
  Two tables follow: **Contact**, the gap in centimetres by part, and
  **Sliding**, metres slid a man a minute. Also prints an advisory **Readability & camera**
  block: ball off-screen or near edge, camera whip-pan (`> 60 deg/s`), intended
  pass receiver off-screen at the strike, and discrete pose-state flicker (`4+`
  switches in `0.5 s`).
- **`./run.sh harvest [--seeds 1,2,3]`** (~17 s a match), then
  **`./run.sh scenario --harvest runs/harvest.json`**: the moments 1.5 s
  before each cross and shot the matches played, saved with everyone where
  they stood (`tools/harvest.gd`) and replayed on fresh seeds. Per kind, how
  often the act comes again, and the moments where it came least. A
  hand-built row is a guess at the situation, and a wrong guess reads like a
  missing mechanism (`jockey`); these are the situations the engine reaches.
  Runs in progress, marking and the clock are not saved.
- **`./run.sh branch --b Class.var=value [--a ...] [--seeds 1,2,3,4,5]
  [--minutes 10] [--every 2] [--continuations 2] [--horizon 6]`** (~1 min at
  `--minutes 5`): a switch's effect on the moments matches really reach,
  without the match around them changing too (`tools/branch.gd`). Every
  `--every` seconds of play with a side on the ball, the match is copied whole
  (`SimClone`) and played on under A and B, each continuation on a fresh
  random stream both arms share, so the switch is the only difference. Paired
  differences per moment for the side on the ball -- lost, kept, metres
  gained, passes, shots, chance quality, goals, shots against -- with standard
  errors across moments, and how often and how soon the arms parted. **Read
  the parted line first**: arms that never part mean a dead switch or one
  these moments never reach, and a switch to its own value must never part
  (the null check). Goals and shots against go through the keeper.
  `--at 1:24289,7:3410` (seconds once saved): a bookmark's moment instead,
  twenty continuations, the first on the match's own random stream -- the
  switch's effect on that one situation, the real one rather than a scenario
  built to look like it. Pass the bookmark's `--home`/`--away`/`--clock-rate`.
- **`./run.sh act-audit [--seed N] [--minutes M] [--scenario NAME]
  [--bookmarks]`** (~95 s a match, ~25 s with `--minutes 20`): every act
  against the body that played it (`tools/act_audit.gd`).
  Reach from the ball at the touch, per kind, flagged past the kind's own
  reach; the angle between where the ball went and where he faced, per kind
  and per header intent, flagged past 120 degrees (a header is judged by its
  push instead, below: one flicked on goes behind him off his forehead); the launch pace of a
  footed ball sent more than 70 degrees off his facing, per kind (across the
  hips only a push, `SimStrikeModel.swing_reach`); where the ball was
  against his facing at a footed touch, flagged outside the reach arc; the body turning faster
  than his turn rate, split by what caused it; and top speed. Then the
  body the engine has no model of, against yardsticks that are the audit's
  own: **the part that played it**, where his head or chest had to be for a
  header or a ball taken down, behind the ball along the push it got, and a
  header's push against the way he faced (the head's lean, its speed and
  what it gives a ball are the sim's own, `SimAerial`, and so are what a
  boot gives one and the fastest each man's leg swings,
  `SimStrikeModel.boot_speed`);
  **the part's speed**, what the boot, head or chest had to move at against
  his body to turn the ball in into the ball out (the change in the ball's
  velocity read back through what the part gives a ball, `GIVES`; negative
  is a cushion); **spin**, balls whipped at 15 rad/s or more against the
  hips and the run-up they left (a whipped ball leaves toward the side it
  bends to against the swing; "square" left within 10 degrees of his hips
  or the other way); **over a planted foot**, the body's travel from the
  last step landing to the strike; **on the floor**, how far a body went
  from down to up and whether it gained pace there; and **moved without his
  legs**, ground in a tick that neither velocity accounts for, which is the
  separation or a placement. The worst case
  of each, bookmarked for `view3d`. The replay names men by shirt, and so
  does this.
- **`diagnose` ends with "Moments to watch"** (`tools/clip_finder.gd`): a loose
  ball nobody goes for, the pitch crowded round the ball, a ball running away
  from its carrier, a station outrunning a sprinter, two teammates on one spot,
  a player dithering near the ball, a side snapping together like a flock, an
  off-ball statue near play, a teammate blocking his own side's ball, and
  keeper uncanny moments (frozen in the 6-yard box or parrying straight back
  into the danger zone). `--bookmarks` writes the worst of each for
  `view3d --from-bookmark`.
- **Match Tapes (`./run.sh record`, `tape-report`, `tape-view`)**: simulate
  once and query many ways without writing extra GDScript probes or touching
  golden hashes (`tools/tape.gd`).
  - `./run.sh record --seeds 1-8 --out runs/tapes/NAME [--minutes M] [--workers K]`
    writes one self-contained `.tape.json` per match carrying enriched events
    (`attack_dir`, canonical `spell_id`, `decision_id`, dual `quality` and
    urgency-0 `xg_base`, goal-plane `frame_miss_m`), on-ball decision lists,
    5 Hz tracking frames (positions, velocities, facings, anims, errands,
    off-ball intents, stations, move targets, belief errors), and lightweight
    act/belief audits.
  - `./run.sh tape-report DIR [--save FILE] [--against FILE] [--dfl-export DIR] [--top-plays N]`
    (`tools/tape_report.py`) pools tapes into a 5-pillar Match Health Scorecard
    (normalised per 90): physical/belief/uncanny sanity, flow/progression/shape
    vs DFL (corridor width, trapped-flank share, switches, line-breaking passes
    and carries, exit triangles, pinball streaks, inter-line gaps, speed bands),
    chances/variety/run-pass timing handshake, entertainment/rhythm (dead
    stretches, tempo contrast, near-misses), and per-act calibration (Brier/ECE)
    plus plan/role identity. `--dfl-export` writes DFL-compatible `.pkl` caches
    so `tools/reference/dfl_*.py` scripts run directly on sim tapes.
  - `./run.sh tape-view TAPE.JSON [-o OUT.HTML]` (`tools/tape_viewer.py`) builds
    a single-file HTML5 2D tactical scrubber across the whole 105x68 pitch with
    7 toggleable layers (closing the live 3D overlay's off-ball blind spot) and
    clickable pins for goals, shots, switches, and uncanny moments.

A flagged moment is a place to look, not a verdict. Check a new detector's
worst case in the picture before trusting its count: the first cut of the
loose-ball detector flagged shots rolling out for goal kicks.

## The chain

A constant reaches a goal down six links, each of which can break on its own.
**Read them in order**: a link broken early makes everything below it noise. The
first three cost nothing.

| | the link | what says it broke | how it breaks |
|---|---|---|---|
| 0 | the code runs at all | a counter on each arm of the branch | an early `return`, a float read as a bool |
| 1 | the constant reaches the input that reads it | `--ablate`, `value` | a range the engine never enters |
| 2 | the term's output varies | `--ablate`, `on score` | applied, same for every option |
| 3 | it changes which option wins | `--ablate`, `flips`, `moves p` | dominated by something bigger |
| 4 | the option is generated at all, and played | `Chains`, links 1-4 | a gate upstream of every value knob |
| 5 | the act leads somewhere | `Chains`, `then …`; `What became of the ball` | the football stops a stage earlier |
| 6 | the act caused it, rather than sat beside it | `The coin the softmax tossed` | it correlated |

**Link 0 is not a measurement.** Code that never executes reads as healthy in
every block, because a run to a point is a run to a point. `Which idea he had`
and `Holding the shape` count each arm from inside the branch that takes it, so
an arm that stops firing disappears.

**Link 4 is where complaints usually die. A value knob cannot create an option
that was never generated.** Raising `LOFTED_BIAS` moved crosses played by sixty
points and crosses offered by −1.7. So an instrument's population is wider than
the mechanic it measures: one that adopts every gate the mechanic has can never
report it refusing to fire.

**The movement twin**, for a positioning rule:

| | the link | what says it broke |
|---|---|---|
| 1 | the arm fires | `Holding the shape`, `share` |
| 2 | the point it names can be occupied | `station m/s`, `target m/s`, `switched` |
| 3 | he is standing on it | `pulled`, `behind` |

**What the chain cannot say.** That a term is *right* — a term can pass links 1-3
and be worth nothing because the balls it liked did not arrive more often. And
that it reads the right attribute — only reading the call sites finds that.

`./run.sh chains --against runs/before.json` asks links 4-6 about a change. **Read
the conversion column, not the counts**: more possessions moves every count. Use
several seeds; two runs of one seed diverge within seconds of the first
different decision. `./run.sh branch` is the paired form: the same moments
played on under both settings.

## Reading without being fooled

- **Ask what a gate tally's denominator excludes.** An instrument opened on
  committed runs cannot see the gate that refuses uncommitted ones.
- **A model checked only on the balls it chose is checked where it is least
  wrong.** Selection keeps the balls it under-prices off the pitch, so the
  played calibration can read fine while balls it prices at 0.02 arrive half
  the time. Force some of the others (`_pass_explore_probe.gd --explore`).
- **Never-listed and always-losing are different faults.** `offered` is whether
  it was a scored candidate; `best w` its largest softmax share.
- **A missing row is not a row at zero.** Blocks print no zeros. Read the whole
  output, not a `grep`.
- **When a counter and the trace disagree, believe the trace.**
- **A factor with no spread is a constant, whatever it is named.** A mean against
  a mean says a model is out by a factor; `which factor knew` compares each
  factor on the balls that arrived against the ones that did not. A factor that
  does not separate them decided nothing.
- **`gain` is not comparable across kinds** (a shot's is 1.0 by construction).
  Compare within a column, on `success`.
- **`Holding the shape`: read the target's speed before the man's lag.** A
  target moving faster than a footballer runs has no occupant.
- **Use the `over 8 m/s` column for anything that happens at a moment**; a mean
  cannot see a once-a-turnover jump.
- **`pulls in` ranks the arms** (share times gap, and the arms sum).
- **`--ablate`: read `in`, `on score`, `flips`, in that order.** `in` 0%: not
  wired. `on score` ~0: shifts every option alike. `flips` 0% with a real
  `on score`: something bigger wins, a judgement not a bug. Run tactical terms on
  a non-default plan too; a prior that only varies away from balanced reads
  inert on the default one.
- **`The coin the softmax tossed` is the one unconfounded comparison.** A near-tie
  is settled by `ctx.rng` alone. Read `p` first: if the two sides are not near
  even, the row is worth nothing. Wants a full-length match.
- **Two ways reading the log went wrong.** Outcomes cannot be paired with
  attempts by order, since not every attempt resolves; join on `poss`. And ends
  swap at half-time: anything reading a position out of the log must know which
  way the team was attacking, and a trace reader rounds the swap index **up**
  from the period event's tick.
- **`Chains` stages are shares of the population, not nested**, so `of above`
  can pass 100%, and that is a finding.
- **A per-match tally at n=1 is noise about a rate; a chain at n=20 is the
  measurement.**
- **Measure at `clock_rate` 10 only.** `--urgency U` isolates the scoring fit.

## Benches — no match, instant

- **`./run.sh strike`**: strikes the real ball with the real perturbation and
  says where it lands, against what the decision layer believes. The only check
  that the model of the ball matches the ball. Run it after touching `SimStrikeModel.perturb`,
  `aim_sigma`, `weight_sigma` or the lofted solver. Read the axes separately; the
  `bias` column is the long axis signed. The last rows are the long ball as
  matches strike it: `hung` onto its man (read where it first comes down), and
  `1st`, met first time off a firm pass square across him. The striker is
  fresh for every strike. `--exp Class.var=value` reads a switch.
- **`./run.sh behind`**: the through-ball geometry, set. Can the man reach it?
- **`./run.sh box`**: the one-on-one, which a match produces too rarely to measure.
- **`./run.sh control`**: `control_at_pass` against what the engine did with the
  same ball.
- **`tools/_pass_explore_probe.gd`** (`godot --headless --script`, `--seeds`
  `--explore 0.35`; about 30 s a full match, one process per core): the pass
  model against the ball, on balls it would not have chosen. In a share of
  decisions it plays a random pass off the list, and follows every ball to its
  first touch, restart or keeper -- the engine's own resolution never sees a
  ball that goes out or is gathered. `tools/_pass_explore_report.py` prints
  the calibration by kind for played and explored balls; its head says what
  else the CSVs hold. `--explore 0` is a plain match with the same rows.
- **`tools/_plan_fingerprint_probe.gd`** (`--seeds A-B [--a press --b block]
  [--q Q]`, about 30 s a full match, one process per core): what a plan looks
  like from the stand. Both plans in the **same match**, ends swapped on
  alternate seeds, so the paired difference is the plan and nothing the match
  did to both sides. Per side: where the back line stands and how long the
  side is, pressure on their man on the ball (keeper excluded) by third, where
  the ball is won, PPDA, pass length and direction **by the third it was played
  from** (a side that wins it deep plays longer from there whatever its plan
  says), how each spell ended, the engine's own best pass on the ball by third,
  and the cover shadow: who stands in the lanes and how far a step would open
  them. `tools/_plan_fingerprint_report.py FILES` prints each measure's paired
  difference, its standard error and t. `./run.sh tactics` plays each plan
  against a balanced side and pools by match, and sees much less.
- **`tools/_reception_probe.gd`** (`--seeds 21,22 [--q Q]`, about 30 s a
  match): every ground pass to a man, from his side -- cut out before it got
  to him, or got to him and was not ours, and then whether he was ever on its
  line, at what pace, how much of his own run he had to undo, who was marking
  him, and which contact gate refused him. Its summary is the loss budget;
  `tools/_reception_report.py LOGS` reads the rows of several runs together
  (completion by length and by intent, run to undo, the first 0.3 s).
  `--q Q`, `--plans press,block` (swapped on even seeds), `--errand off` (no
  receive errand, `SimReceiving.errand_on`). Each row carries `said`, the
  price the passer planted it at (-1 first-time), and `plant_view`, whether
  the man it was for had the passer in his eyes at the plant.
  `tools/_nopass_map.gd SEED [COUNT] [Q]` draws moments with no pass at 0.8
  from above, each teammate's best pass and its factors under it;
  `tools/_pace_bench.gd` prints a ground pass's launch, arrival and flight by
  length.
  `tools/_receive_trace_probe.gd SEED TICK RECEIVER [TICKS [Q [PLANS]]]` follows one receiver tick
  by tick, gates, pace and steering; `tools/_arrive_bench.gd` holds
  `SimValueField.time_to_arrive` against the body that makes the run;
  `tools/_chargedown_probe.gd SEED TICK PASSER` follows one pass from the
  decision to the first opposing touch, with every opponent near its line at
  the decision and at the strike.
- **`tools/_ball_probe.gd`** (`--part step|solve|ground|frame`, `--exp`,
  seconds, no match): the ball against what claims to know it. The forecast
  beside a ball flown at the match's step; solved launches flown and
  measured where they were aimed; what a rolling ball sheds by pace, how far
  it runs and what a ground pass is struck at; and balls struck every 4 cm
  across a post and up the bar, each marked goal, out or in play, in
  capitals when it came off the frame.
- **`tools/_jockey_probe.gd`** (`--trials`, `--trial N`, `--exp`, ~20 s at
  40 trials): the `jockey` row trial by trial. Where the carrier goes, how
  near the defender gets and on what errand, which gate refuses the step-in;
  and a `PICK` line for every act the carrier's side picked, with the nearest
  man of theirs along its road and beside it, its price and how it ended, so
  a carry's price can be held against what the same carries came to.
  `--trial N` prints his first eight decisions with every option priced part
  by part.
- **`tools/_run_at_probe.gd`** (`--seeds`, `--minutes`, `--list`, `--exp`,
  ~15 s a ten-minute match): carries at a man, in matches. Every decision of
  a man on the ball at a run: whether one of theirs is in his lane, whether
  the touch along his run sends the ball as far as that man, and what he
  picked.
- **`tools/station_steps.sh`** (`--seeds 18`, `--minutes`, `--exp`,
  `--name`, `--against NAME`, ~45 s): where a man's point steps and what
  stepped it, over 18 matches side by side (`tools/_station_probe.gd` on
  each). The formation's own point over 8 m/s, as "a station outruns a
  sprinter" counts it, by what moved it (the shape's ball on its leash, the
  man's phase, the keeper). The point a man is sent to, four metres or more
  between two recomputes, by the errand before and after and by the part
  that moved furthest. The shoulder run, the link station and the support
  step each as the engine's own function returns it: how much it adds, and
  how often what it adds changes by 1.5 m or more in a recompute, by the
  condition that changed. A support presser's point, in a lane or fallen
  back. A man without the ball: how far the point he was last sent to is
  from his station, how far his man is from it and he is himself, his
  changes of man by what became of the last one (out of his zone, a
  teammate's, another preferred), and how long a marker gone on another
  errand is away before he is back on his man. The probe's `--list N`
  prints steps one by one, and `--bookmarks N` writes the moments nearest
  the ball where a marker lets a man go who has left his zone, for
  `view3d --from-bookmark` and `tools/reel.sh`.
- **`tools/_touchline_probe.gd`** (`--seeds`, `--minutes`, `--exp`, ~15 s
  for eight matches side by side): how near the touchline the men of a flank
  stand, once a second with a side on the ball, by role, by whose ball it
  is and by where the ball is across the pitch: metres in from the line and
  the share inside five and two and a half metres of it, for the man and
  for his station, and what he was doing when he was inside five.
  `--bookmarks N` marks the spells in which the plan's margin
  (`SimTactics.touchline_margin`) holds a wide man in the most.
- **`tools/_lost_how_probe.gd`** (`--seeds`, `--minutes`, `--exp`, ~12 s a
  ten-minute match): the spells `diagnose` files as "lost otherwise" or
  "picked off loose", by the losing side's last touch and the other side's
  next. `--runaway` lists instead the carries behind "the ball runs away
  from its carrier": a knock or a carry, how far the ball got, and whose
  touch came next.
- **`tools/_*_probe.gd`** (`godot --headless --script`): one-off probes, each
  documented at its head. `_pressure_probe` reads the man on the ball;
  `--force-push` plays the knock whenever it is listed.

## Scenarios — set the situation, run it forward, watch it

`./run.sh scenario` runs each named situation many times and prints shares;
`view3d --scenario NAME` shows the identical start on screen. **The numbers and
the eye look at the same football.** Definitions are `sim/scenarios.gd`; every
row carries an `expect` line saying what should happen, and its checks.

The drills (`rondo`, `2v1`, `3v2`, `overlap`, `wall-pass`, `third-man`,
`counter-press`, `jockey`, `late-chase`) take everyone not in the drill off the
pitch, except the keepers. `counter-press` starts with the ball theirs
(`SimScenario.defending`): `none` is won back.

- Outcome columns, shared by every row: `goal saved off blocked lost none`.
  `build-up` and `goal-kick` read backwards (`none` is good) and stop early on
  success.
- `touch`, `gap s`, `away`, `back` say whether the football was real: a carry
  that works keeps `away` under about 1.5 m. `cross` and `drop m` split a ball
  nobody put in from a ball nobody attacked; `drop m` in the twenties is a
  restart bug.
- `--acts` says what was played, and separates **an act never a candidate from
  one chosen and failing**. `replay --scenario NAME --tick 1` shows the candidate
  list. `--trace N` gives trial N's events in order.
- **Standard error on a share near a half is about `50/sqrt(n)` points.** A row
  that moved by less has not moved.
- Each trial is a different seed and squad: a scenario is a property of the
  rules, not of one striker. Neighbouring rows differ in one thing (the cross
  family varies depth and bodies), so a pair answers a question.
- **A scenario that places the bodies badly produces a bug report about the
  scenario.** Check the placement before the engine.

## The live overlay

`./run.sh view3d --debug`, or `F1` in any match. One subject, the man on the
ball: his choice, what it beat, the three numbers in each score, and his last
eight decisions. Layers `1`-`8`: options, pressure, runs, chasing, value,
belief, trails, names. `M` pauses and asks what looked wrong; enter writes a
bookmark (`bookmarks/seedN-tT.md`, the note at the top) with the command that
reproduces it, and a `.json` beside it with everything the match was built
from and the switches moved (`ToolBookmark`), so `replay --from-bookmark
NAME`, `branch --at NAME` and `view3d --from-bookmark NAME` reopen that match
exactly. Escape writes nothing. `,` `.` step; `<` `>` jump half a second; `enter`
plays on; `N` next match; `R` again.

It sees nothing off-ball, and `--debug` drops to real time because the compressed
clock is unreadable. The sink never touches `ctx.rng` and `sim/` never reads it;
`determinism --debug` checks that. The panel bottom right is what the frames
and the ticks cost, and how far ahead of the picture the match's thread is.

**A moment as one image.** `./run.sh sheet --from-bookmark NAME` (~10 s):
twelve frames from 1.5 s before the mark, 0.25 s apart, in a 3-column grid,
each labelled with its offset and tick, shirt numbers on and panels off,
closer than the broadcast frame (`runs/sheets/`). `--seed N --mark T` works
without a bookmark; `SHEET_FRAMES`, `--sheet-before`, `--sheet-every`,
`--sheet-cols`, `--frame-width`. For judging by eye what a number cannot say.

**Saved states.** `replay`, a bookmark opened in `view3d` and `enter`'s rewind
start from the newest state saved at or before where they are going
(`ToolCheckpoints`, `runs/checkpoints/`), and save one every 30 s of football
they play past: a late moment costs seconds the second time it is opened (a
replay at t10257, 12.7 s to 3.7 s). A folder per build, options and `--exp`
switches, so a state is only read by what wrote it. `--no-checkpoints` plays
from the kick-off.

## Batches

A batch measures a machine missing parts, costs minutes, and is void when the
next mechanic lands. Only the sanity ranges mean anything yet; the §11 bands turn
pass/fail at the tuning freeze (`--strict`). Quote the sample size with every
band result. `--keep` leaves shards; `./run.sh aggregate` and `compare` re-judge
them without simulating. **Do not edit `run.sh` while a batch runs**: bash reads
it incrementally and the run dies.
