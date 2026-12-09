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

## The gaps, in the order they are worked

Each has what is seen, where to look first, suggested fixes and when it is
done. The fixes are candidates. Each is found in a drill, built behind a
switch and judged by the owner's eye (*How a stage is worked*, below).

### 1. No way out of pressure

**Seen.**

- Both drawn spells (7 and 11 passes) stayed within about 15 m of one
  touchline. Six or seven of theirs came across to it. Two to four of ours
  stood free on the far side and never got the ball. Both ended lost in the
  pile.
- Seed 5: a possession sequence holds 2.1 passes and lasts 2.6 s; 5 of 11
  regains are lost again inside 2.5 s; all 11 changes of hands are clean
  interceptions.
- The exits are rare. In `switch` the long diagonal is played in 5% of
  trials. `build-up` keeps it with short passes 25%, `hold-up` shields it
  38%, the rondo never keeps it five passes (`docs/BACKLOG.md`, *Found by
  the checks*). A free kick away from goal is never played back
  (`docs/STATUS.md`).

**Read.** A pressed side has three exits: the switch, back and round, and
holding it. None works, so the ball goes forward into the crowd and every
spell ends where it began. This is thought to be upstream of gap 2.

**The drill.** `tools/_flank_drill.gd`: both sides in the shape they hold
for a ball at our full-back's feet on the touchline at halfway, the nearest
of theirs 4 m off him and closing, 10 s. It prints the picture it set, how
each trial ended, where the chain to each way out broke, and every act's
price against kept. As set, four of theirs are within 25 m of the ball and
two of ours stand on the far side with nobody within 12 m of them.

Read on the defaults, 0.6 v 0.6, 120 trials (`runs/flank-baseline.log`):

- It ends out on the far side 8%, 20 m forward 13%, kept in there 7%, lost
  56%, out of play 18%.
- With the ball at his feet he carries 48% of the time and passes along the
  ground 40%. The ball back is played at 7% of decisions and the ball to the
  far side at 2%.
- Each act is priced about right and none is safe: a carry is kept 0.87 a
  touch (priced 0.87) and taken again and again; a ground pass forward or
  square is kept 0.77 (priced 0.83); the ball back is kept 0.92 (priced
  0.88).
- Ours on the far side: 39% standing, 63% on no errand, 32% on a box run
  with the ball at halfway.

**Where the chain breaks**, with passes the side would not choose played
too (`--exp SimDecision.debug_explore_pass=0.35 --rows`, 300 trials):

- *The long ball out is priced as lost and is kept half the time.* The ball
  to the far side is on the list at 97% of decisions, almost always lofted,
  priced 0.09 at its best. Its flight part reads 0.02 and the ball is kept
  0.48 (29 balls of about 46 m). Two things in the trace:
  - A lofted pass touches down 28% short of its aim and runs on
    (`SimTouch.LOFT_RUNON_SHARE`): a 47 m ball comes down 13 m short of its
    man, on the head of the man of theirs standing inside him.
  - The way down (`SimPassModel._drop_survival`) gives each of theirs who
    can be under the ball before it lands a share of it, his leap against
    our man's, multiplied over all of them, however long our man has been
    there. Two men who arrive half a second early against a man there 0.8 s
    early leave 0.15. The act sends one man up
    (`SimChase.second_ball_off`).
- *The ball back is priced under what it keeps when a man is near the
  passer.* Balls back priced 0.5-0.7 were kept 23 of 23, priced 0.2-0.5
  kept 0.80, priced under 0.2 kept 0.45. The part that says no is the lane
  (0.16-0.67). At the first decision the centre-half 10-14 m behind him
  reads 0.62-0.77 on the lane alone and takes 1-4% of the softmax. It is
  also worth under half a forward ball (a gain of 0.008 against 0.020).
- *The lane reads low balls too low and middling balls too high.* Ground
  passes forward or square priced under 0.2 were kept 0.30, priced 0.2-0.5
  kept 0.46, priced 0.70-0.85 kept 0.64.
- *The carry under a closing man.* Each touch is priced right and the man
  is closer at the next one (fix 4).

**Suggested fixes**, in this order.

1. The long ball to a free man landed on him, not short of him: flighted
   to come down where he takes it out of the air, when nobody of theirs can
   be under it first. Then its way down priced by who goes up for it, as
   the act sends them. Act first: priced honestly as it flies now, a side
   would play a ball it keeps half the time.

   *The flight is built and on* (`SimTouch.loft_onto`, since 2026-12-06). From 30 m a lofted
   pass can be hung onto its man: down on the aim, 40 m in 2.55 s and 8 m
   up (`SimStrikeModel.onto_flight`), where the ball as it is lands at 29 m
   and skims on. Each long ball takes whichever flight its own price
   prefers (`SimPassOptions.add_passes`), and the price reads the flight
   the strike makes (`SimTouch.loft_down`, `loft_hang`,
   `SimStrikeModel.LONG_AIR_ONTO`). Read off against on:

   | | Off | On |
   |---|---|---|
   | `scenario --only switch` (far man free, 42 m), 60: the diagonal reaches the far side | 4 | 19 |
   | the same, lost | 29 | 32 |
   | Flank drill, the far ball forced at the first decision (`--force far`, 119): out | 23% | 39% |
   | the same, lost | 67% | 50% |
   | the same, first touch ours | 32% | 45% |
   | Flank drill unforced, 120: out | 8% | 10% |
   | the same, lost | 56% | 53% |
   | the same, the far ball's best price | 0.09 | 0.26 |
   | Flank drill, passes explored, long balls kept (58 and 60) | 0.50 | 0.38 |
   | Matches (`branch`, 296 pairs): the side on the ball loses it | 0.493 | 0.446 |

   The match row is 3.4 standard errors; the explored row is inside its
   noise. Scenario checks did not move.

   The hung ball gets to a man who is free and is still not a ball the
   side chooses with theirs 12-14 m from him. What loses it, forced, 119:
   - 24% are cut out within a second of the strike: headed 1.7 m up,
     0.13 s after it, by the man closing the passer.
   - Of those that get up, its man is the nearer to where it lands in 65%
     and takes the first touch in 71% of those. When theirs take it he has
     come 13.6 m and heads it 2.2 m up with our man 0.8 m from the ball.
     Both go to the same point, the first a standing head reaches, 1.3 m
     short of where it lands; our man is there 1.4 s early and theirs
     arrives with the ball.
   - The strike's miss is the smaller part. A 0.6 passer lands a 40 m ball
     a median 8.0 m from its aim (a 1.0 passer 5.0 m); with the miss halved
     (`SimTouch.loft_onto_error=0.5`, probe-only) it lands 5.8 m rather
     than 10.7 m off and the trials are lost as often, 50%.
   - The price is not yet honest either way: hung balls priced over 0.5
     were kept 3 of 9, priced under 0.1 kept 0.43 (35).

   Under the ball, forced, 240 (`--force far --onto`):
   - How free the landing is decides it. With the nearest of theirs under
     8 m from where it lands the side gets out 16%, at 12-16 m 42%, at 20 m
     or more 56%. The far men in this picture have one 12-14 m off, and he
     is always there by the time a 47 m ball comes down.
   - Theirs first at the far end (38 of 119): 24 because the ball came down
     out of our man's reach and nearer theirs, 10 a contest lost, 4 over
     his reach and in theirs. A contest between the sides at the first
     touch is one ball in seven and even (ours 0.52 of the weight, won
     51%).
   - What our man did with it mattered more: he headed 70 of the 95 he
     touched first, because one of theirs was within 4.5 m of the ball, and
     a headed ball got the side out 46% against 86% for one taken down.

   *Taken down by time, built and on* (`SimAerial.drop_by_time`, since
   2026-12-06). He lets the
   ball come down to his chest when none of theirs can be at it before it
   is there, however near they stand. Forced, 240, with the hung flight on:
   taken on the chest 21 -> 49, headed 70 -> 38 (37 of those with one of
   theirs inside 1.5 m); out 30% -> 37%, lost 55% -> 48%. In matches
   (`branch`) it parts 4% of 290 pairs and moves nothing by two standard
   errors; scenario checks did not move.

   *The second man closes, built and on* (`SimDefending.close_second`,
   since 2026-12-06). One of theirs who gets to the spot after the man the
   ball is for, and cannot be set there 0.3 s before it comes down, goes
   3 m goal-side of him and does not go up for it. Set under it in time he
   goes up as before, whoever was there first, and in front of his own
   goal he goes up regardless. The price of the way down knows it
   (`SimPassModel._drop_survival`). Forced, 240: out 37% -> 44%, lost 48%
   -> 42%; with the nearest of theirs 12 m or more from where it lands the
   side gets out 64-78% (42-56% before), under 12 m 29-35%. In matches
   (`branch`, 268 pairs) it parts 26% and moves nothing by two standard
   errors (kept 0.560 -> 0.541, 1.3); scenario checks did not move. The
   half second before the ball is the rule: decided on who is there first
   alone, men stood off duels they were set for, and in matches the side on
   the ball kept it less (0.560 -> 0.500).

   *The landing priced once* (`SimPassModel.hung_arrival`, on since
   2026-12-06). The arrival contest gave a hung ball's landing outright to
   any of theirs who could be there 0.55 s before it, and the way down
   charged the same man again for the header. The forced far ball's price
   0.21 -> 0.32, against 0.61 kept. In matches it parts 4% of 254 pairs
   and moves nothing by two standard errors.

   *The hung ball's price, audited part by part and on* (2026-12-06). Each
   followed long ball is dumped as a row, its price by part against what
   happened (`tools/_flank_drill.gd --rows`, `FAR` lines; 300-1200 trials).
   Forced with nobody on the passer (`--press 8`) it was priced 0.42 and
   kept 0.63. Three things were wrong, and one was missing:
   - *The men under the drop run from the strike*
     (`SimPassModel.drop_from_strike`). The price gave each of them the
     passer's wind-up as well, 0.45 s, and nobody moves for a lofted ball
     before it is struck: one of theirs 14-16 m from the drop read as under
     it in time, and with theirs 12-16 m from where it came down our man
     took 78% of first touches.
   - *Under it short of the man is the same ball* (in
     `SimPassModel._drop_survival`). A man clearly second was still charged
     the duel where the ball passed 2.6 m up, three metres short of the
     drop. As the act has it (`SimDefending.SECOND_SAME_SPOT`), it is his
     only where its man cannot be to meet it too.
   - *The way down is asked where the ball comes down*
     (`SimPassModel.drop_where_lands`, `_landed_down`): nine points over the
     strike's scatter, a quarter of the weight at the aim. Half the weight
     at the aim is right in open ground and wrong for an aim picked as the
     one good spot among bodies.
   - *Their keeper's claim* (`SimPassModel._keeper_claims`): a ball hung to
     come down in his area, and he there before it, is his. `hung_arrival`
     had taken away the only thing that priced him.

   Read after, real strikes: forced with nobody on the passer, priced 0.60
   and kept 0.63 (priced 0.55 kept 0.57, priced 0.65 kept 0.67); the same
   12 m infield 0.65 and 0.68. Struck with no error
   (`SimStrikeModel.noise_scale=0`) it is kept 0.46: on its aim it is always
   the duel, which the scatter mostly spares it.

   The long balls the side picks itself, 1200 unforced trials, before and
   after:

   | | Before | After |
   |---|---|---|
   | Picked, of 1200 trials | 200 | 147 |
   | Their price, and kept | 0.73, 0.39 | 0.68, 0.50 |
   | Those trials: out, lost | 31%, 39% | 39%, 31% |
   | Hung from halfway onto a run into the box (aim 14 m from goal) | 72: 0.66, 0.22 | 31: 0.53, 0.32 |
   | The switch (aim 45 m or more from goal) | 80: 0.85, 0.59 | 65: 0.79, 0.69 |
   | The whole drill: out, lost | 8%, 55% | 8%, 55% |

   In matches (`branch`, 246 pairs) passes tried and completed in six
   seconds 1.65 -> 1.75 and 1.50 -> 1.60 (3.2 and 3.3 standard errors), lost
   and kept unmoved; scenario checks did not move. `tests/test_match.gd`
   asks its bound on the most men within 10 m of the ball (under 15) of open
   play: a clearance skied in a full penalty area is not counted.

   *A head is asked the reaction a leg is, built and on*
   (`SimDuel.head_reacts`, since 2026-12-06). A ball over head height was
   any man's within a leap of it the tick it got there. Forced with a man
   closing the passer from 4 m, a quarter of the long balls were headed
   1.85 m up, 0.10 s after the strike, by him from 1-1.5 m in front of the
   boot, and in 61 of 75 from 0.5-1.1 m off the ball's line. Now he heads it
   once his reaction from the strike has run, as a leg reaches
   (`SimDuel._ready_for`); into his body it still comes off him
   (`SimTouch.body_contact`). The way up is priced the same two ways
   (`SimPassModel._rising_survival`): his body on the line, or his head
   where the ball takes his reaction to get to him.
   - Forced from 4 m, 300: balls that get up 74% -> 98%; first touch ours
     0.45 -> 0.57; priced 0.43 -> 0.54 against kept 0.61 -> 0.58; out 42% ->
     47%, lost 45% -> 39%. Nobody on the passer, and a man 2.5 m off him:
     unmoved.
   - Unforced, 1200: long balls picked 147 -> 171, the switch 65 -> 73 (out
     58% -> 64%); the whole drill out 8% -> 9%, lost 55%.
   - In matches (`branch`, 280 pairs) it parts 15%: the side on the ball
     keeps it 0.543 -> 0.589 (3.8 standard errors) and gains 9.4 -> 10.1 m
     (2.4). Scenario checks did not move.

   Still open on this ball:
   - From 2.5 m the man closing is on the boot (tackle or deflection, 42%),
     and the price reads the way up 0.10 where 58% get up: priced 0.04,
     kept 0.39. A ball cut out at the boot is ours again about half the
     time, and the price counts it lost.
   - Picked long balls are still dear: 0.70 said and 0.55 kept struck set,
     0.62 and 0.52 met first time (30 of each). The strike is priced as it
     plays now (below), so what is left is at the drop.

   *The strike, priced as it plays* (both on since 2026-12-07):
   - `SimStrikeModel.long_reads_aim`. The aim error a moment adds (a ball
     met first time, the press, his body across it) tilts the launch as well
     as turning it, and a ball in the air comes down where its angle sends
     it. The price read that error across the line only; its length was the
     calm strike's. On the bench (`./run.sh strike`, which now strikes the
     long ball hung and first time, with a fresh man) a first-time ball of
     30, 40 and 50 m rolled 8.3, 10.5 and 10.7 m long against 7.2, 8.2 and
     9.0 said; now 8.8, 9.9 and 10.6 (hung onto its man 7.5, 8.9 and 10.4
     against 7.0, 8.0, 8.8; now 7.8, 8.7, 9.6). It comes up 2 to 5 m short
     on average, which no sigma says. Paired, 240: first-time long balls priced 0.68 ->
     0.62, long balls picked in 28% -> 25% of trials (2.5 standard errors),
     endings unmoved.
   - `SimTouch.reach_as_offered`. The option was gated on a 55 m reach and
     the act clamped on 48 (through balls: 38 and 34), so a ball over seven
     eighths of what his body could reach was struck short of its price:
     balls asked over 48 m came down a mean 16 m short, 11 with it. One
     number now. Paired, 240: the play differs in 7% of trials, endings
     unmoved.
   - In matches (`branch`, 288 pairs, both): parted 18%, nothing past two
     standard errors (kept 0.549 -> 0.524 at 2.0, lost unmoved).

   *Why the drill has not moved.* The long ball is now priced about what
   it keeps, 0.6-0.7 for the switch, and a ball at 0.6 does not win the
   pick: at a price of 0.50 its score is -0.06 against +0.02 to +0.04 for a
   dribble priced 0.9, and it needs 0.85 or so to compete. Each step of
   staying is priced right on its own (dribble 0.88 against 0.86 kept) and
   the spell is lost 55% of the time. What is missing is what staying leaves
   him with, which is fixes 2 and 4, not this ball.
2. The ball back's lane with a man near the passer, against what the act
   does: the price of going back and round. *Built and on*, two switches
   (since 2026-12-06), read at the drill's first decision (the man closing
   from 3.5 m):
   - `SimPassModel.press_carried`. The man closing the passer comes at the
     pace he closes at and his challenge is the contact rules' own
     (`SimDuel.take_chance`). He was priced sprinting through the passer
     from where he stood: the ball back 14 m read 0.69 and was kept 0.95;
     the act closes at 3-3.5 m/s to about 1.1 m and took 0.01 of them
     before the strike against 0.06-0.10 priced. Now 0.91 against 0.96.
   - `SimPassModel.marker_follows`. The man marking the man a ball to feet
     is for pays no reaction in its lane: he goes with his man as he comes
     to the ball. The ball infield 22 m read 0.86 and was kept 0.72, forward
     23 m 0.76 and 0.50; now 0.77 against 0.69 and 0.49 against 0.50.
   - The ball back is the first pick in 37% of trials (was 8%). The drill
     itself, 240 trials played both ways: out 11% -> 14%, lost 54% -> 60%
     (1.4 standard errors): the ball back is the best first pick (out 28%)
     and what follows it loses it (below). In matches (`branch`, 290 pairs)
     nothing moved, and ground passes are priced 0.86 against 0.93 arrived
     either way (`tools/_calib_probe.gd`, 10 seeds of 10 minutes).
   - `SimOffBall.drop_off`, with `SimPerception.line_known` (since
     2026-12-07): the square ball along the back, there to be played. A
     centre-back, full-back or holding midfielder level with the ball or
     behind it, a short pass from it, who would be met as a ball to his
     station arrived, drops off it to the nearest point that leaves him
     half a second on the ball with the line from it open
     (`SimOfferPoints.drop_point`, the off-ball kind `drop`). And the back
     line and its keeper know where each other stand within 38 m without a
     look. At the centre-back's first decision after the ball back the
     square ball to his partner was open (priced 0.8 or more) in 16% of
     trials: the partner unseen in 21%, shut by their far winger running
     onto him in 36%. Now open in 62% and unseen in none. Paired, 240: out
     23% -> 25%, lost 42% -> 42%, neither moved: open, it is played 13% of
     the time (below).
   - `SimPassModel.reach_stands` (since 2026-12-07). A man with a leg's
     reach already on a station of the ball's road has no run to make to
     it. He was charged the run to the spot itself, so 0.9 m off it paid
     for 0.9 m and 1.1 m off it for 0.1 m. Paired, 240: ground passes'
     Brier 0.102 -> 0.091 (said 0.87, kept 0.89), passes a trial 3.2 -> 2.9
     (2.4 standard errors), first picks to carry 10% -> 25% of trials, the
     endings inside two standard errors (lost 42% -> 46%, 1.2).
   - The three, elsewhere. In matches (`branch`, 276 pairs) passes
     completed in six seconds 1.79 -> 1.69 (2.2 standard errors), lost and
     kept unmoved; `reach_stands` alone 1.75 -> 1.69 (2.8): the chase sends
     a man into a lane on the same reach (`SimChase._add_lane_legs`).
     Scenario checks: 1 of 345 rows moved (`cross-loaded` lost 2 of 8 -> 7
     of 8).
3. The far side showing for the ball when it is held on a flank, and no
   box run from there with the ball at halfway. Read once, 2026-12-06, and
   it is not what frees the far man. His station is already 23-25 m from
   the middle, 5-7 m inside the touchline, so taking the line
   (`SimOfferPoints.wide_point`, which a man over 40 m from the ball is not
   offered) moves him little. Without the box runs
   (`SimOffBall.box_by_delivery`: far-side men on `box` 35% -> 6%) the
   nearest of theirs is 13.8 m off him against 12.4 and the drill reads out
   7% against 10%. What decides the long ball is that a man 12-14 m off
   arrives under it; clearly second, he now closes the man instead
   (`SimDefending.close_second`, fix 1).
4. The carry under a closing man worth what it leaves him with. *Built and
   on*, two switches, read on the drill's `DEC` rows (every decision at his
   feet: the pick's price, its onward loss, the nearest of theirs, the best
   pass, and whether ours had the ball at the next decision).
   - `SimCarryOptions.touch_met` (since 2026-12-06). A man running onto the
     ball as the touch is played contests it: the contact rules ask him no
     reaction for a ball still in its carrier's reach. The price ran him
     to where the touch lands, after his reaction. A carry with a man within
     1.2 m of the ball said 0.85 and was kept 0.66, taken inside a tenth of a
     second by a man closing at 3.6 m/s (kept, he was closing at 1.8). The
     term reads his path over his reaction against the ball's way out, with
     the reach the rules give him, and the contest on the rules' weights
     (`met_at_touch`, `met_share`); its edge is fitted to the contests the
     rules gave the same 480 touches (said 0.31, 0.65, 0.92 against 0.30,
     0.67, 0.86 contested). The same carries now say 0.73 against 0.67.
     Paired, 240: lost 60% -> 54% (2.7 standard errors), kept in there 5% ->
     7% (2.3), passes a trial 2.4 -> 2.6 (2.4). In keep-ball, unfitted, the
     carries it reads above 0.5 had said 0.76 and were kept 0.28.
   - `SimDecision.carry_pressed` (since 2026-12-07). A carry's onward loss
     is the men closing on him being on him before he can get the next ball
     away from where the touch leaves him: the press its next pass will be
     charged (`SimPassModel.press_cut`), read a touch early. It was charged
     the receiver's clock and outlet, which read his way out with the man
     closing on him left where he stood: 0.02 priced, 0.20 of carries lost
     before he played it on, and the pass he had went from 0.79 to 0.58 in
     the one touch. Now 0.21 priced. Paired, 240: touches carried 570 ->
     285; from a first pick to carry, lost while carrying 41% -> 30%; the
     drill out 15% -> 16%, lost 54% -> 55%, neither moved.
   - Both, elsewhere. Keep-ball (60 trials a drill, with fix 2's two): kept
     to the clock rondo 20% -> 35%, 4v2 28% -> 32%, 3v1 35% -> 43%, 3v2 15%
     -> 25%. In matches (`branch`, 284 pairs) passes completed in six
     seconds 1.57 -> 1.68 (2.1 standard errors), lost and kept unmoved.
     Scenario checks: 4 of 345 rows moved two standard errors, fewer than
     chance.

   - `SimDecision.spread_of_drawn` (since 2026-12-07). The pick's
     temperature is the spread of the scores on the list, and a ball under
     the floor is never drawn: a hopeless ball on the list was still setting
     how freely he picked among the rest. The temperature is now the spread
     of what can be drawn. Paired, 240: out 16% -> 24% (2.7 standard errors),
     kept in there 5% -> 14% (3.3), lost 55% -> 41% (3.3), passes a trial
     2.7 -> 3.4 (3.8). In matches (`branch`, 290 pairs) nothing past two
     standard errors (lost -0.034, 1.4). Keep-ball 4v2 32% -> 42% (60
     trials), 3v2 unmoved. Scenario checks: none of 345 moved; the take-on's
     knock past his man went 5% -> 2% of 40 trials.
   - `SimMovement.run_onto` (since 2026-12-07). A man running onto a ball
     rolling away from him gets to it at its pace (`SimPlayer.move_arrive`).
     He eased to a stop at the point he would meet it, as a man settling on
     a spot does, and the point moved on as he slowed: a full-back who
     knocked the ball 8 m past his man reached 7.3 m/s and braked to 4.6
     over the last 2 m behind a ball rolling at 4, and one of theirs
     covering from 7 m got to it with him. Not for a ball coming to him, one
     he is settling, or one at one of theirs' feet. Paired, 240: knocks kept
     0.58 -> 0.66, a first pick to carry lost 70% -> 57%, the drill out 27%
     -> 30% (1.2 standard errors), lost 46% -> 43% (0.9). The act audit over
     nine matches: 50 touches past their reach against 51.
   - `SimCarryOptions.met_after` (since 2026-12-07). The man a knock is
     played past has his leg for it for 0.3 s after his reaction
     (`met_at_touch`). He was read to the end of his reaction and then only
     as the race to where the ball ends, and the lane does not count him: a
     knock past a man 2.2-2.6 m off and closing at 6 m/s goes by him just as
     his reaction ends, read 0.02 met and was taken as it passed him 26% of
     the time (105 knocks). Now, in 480 trials: 137 knocks say 0.78 and are
     kept 0.81, taken as they pass him 12%; with the man 2.2-2.6 m off 0.79
     said and 0.79 kept (0.80 and 0.65).
   - The two, paired, 240: out 27% -> 31% (1.6 standard errors), lost 46% ->
     42% (1.4), passes a trial 2.9 -> 3.2 (3.3); knocks kept 0.58 -> 0.76 at
     0.78 said; a first pick to carry lost 70% -> 52%, out 5% -> 15%.
     Elsewhere: in matches (`branch`, 282 pairs) nothing past two standard
     errors (shots 0.085 -> 0.099, 1.2). Scenario checks: 2 of 345 rows
     moved, both `1v1-onrushing` at 8 trials (shoots 75% -> 25%). It is
     `run_onto`: a carrier gets to his own touch a tenth of a second sooner
     and a third faster, and every ball after it is another draw. At 40
     trials that row's shots read 61% -> 44% (1.5 standard errors), `race`
     lost 35% -> 28%, `take-on` lost 38% -> 30%, `through-ball` level.
   - `SimPassModel.lane_steered` (since 2026-12-07). The man in a lane is
     carried through the wind-up and his reaction on the run he is steering
     (`carried`): at his target as `SimMovement.update` steers him, his body
     following as `SimPlayer.locomote` has it. He was carried on the
     velocity he had at the pick. A man chasing the ball runs at it, so he
     closes on the lane's own start, and at the pick he is often still on
     the line he had before he turned for it: a presser 6-11 m up the ball's
     road and 1-2.5 m off it, running along it, was read 2.7 m off it when
     he could first go for it (0.6 s late, charged nothing) and was 1.4 m
     off it with the ball going by. A quarter of the ground passes lost were
     taken within 7 m of the boot, half of them priced 0.9 and over. A man
     settling on his spot stops on it, where his velocity carried him past.
     Paired, 240: out 31% -> 40% (2.6 standard errors), lost 42% -> 35%
     (1.5), kept in there 10% -> 6% (1.5). Ground passes said 0.88 and were
     kept 0.90, and say 0.90 and are kept 0.93 (Brier 0.092 -> 0.065); those
     priced 0.95 and over were kept 0.94 and are kept 0.96. A ten-minute
     match takes 5% longer to play.
     Elsewhere: in matches (`branch`, 284 pairs) nothing past two standard
     errors (kept 0.57 -> 0.60, 1.1). Scenario checks: 6 of 345 rows moved,
     in three situations, each a ball into a crowd played less often and
     lost less. At 40 trials: `through-ball` plays its ball 75% -> 38% of
     trials and finds the runner 42% -> 20%, lost 60% -> 50% (of the fifteen
     through balls it no longer plays nine were lost); `cross-pullback`
     pulls it back 85% -> 60%, lost 52% -> 30% (ground passes lost 8 -> 2);
     `wall-pass` plays the one-two 75% -> 50%, lost 35% -> 30%, and carries
     instead. A through ball played still says 0.85 and finds its man about
     half the time, as before.
     Read and not it: the strike's weight error in the lane, each man raced
     against the ball at five struck weights. The balls it was built for
     were the presser's above, 0.6 s late where an underhit ball gives him
     0.07 s. With the carry right, paired, 240: out 40% -> 42% (0.5 standard
     errors), lost level, ground Brier 0.065 -> 0.063. Not in. And the same
     carry for the man a knock is played past (`met_at_touch`): 8 trials of
     240 differ. Not in.

   *Where the drill stands, 240 trials:* out 40%, forward 7%, kept in
   there 6%, lost 35%, out of play 11%: the ball gets out more often than it
   is lost. By first pick: the ball back 70% of trials (out 51%, lost 30%), a
   carry 20% (out 16%, lost 41%), a touch to take it down 5% (lost 73%), a
   ball infield or forward 4% (lost 70%). Ground passes say 0.90 and are kept
   0.94, knocks past a man 0.78 and 0.67 (60 of them).
   What is left, in the order the trials show it:
   - *The carry up the line gets nowhere.* A fifth of first picks, out 16%,
     lost 41%. He goes up the touchline with their two after him, four to
     nine decisions at nine in ten each. It is the same thing as round
     below: what the place is worth, not the price of an act. The knock
     past his man is the act to read again: 0.78 said and 0.67 kept here,
     0.76 on the same trials before the lane's carry (1.2 standard errors
     apart) and 0.81 over 480; with the man 2.2-2.6 m off, 0.79 and 0.62 (42).
   - *Round is open and not played.* After the ball back the square ball to
     the far centre-back is open at 70% of the centre-back's first decisions
     and played at 14% of those: it scores 0.035 against 0.043 for his pick.
     The ball's worth is read by depth (`SimPossessionValue.worth_at`) and
     the time its man has up to 1.2 s (`pressed_share`), so a ball into
     midfield or a carry forward outscores a ball square to a free man.
     What he picks: a pass forward or infield 37 (lost 43%), a carry 35
     (lost 29%), round 11 (out 55%), the long ball 10 (out 80%). Forced
     wherever it is open (`--force round`) the drill reads out 33%, lost 35%
     against 22% and 42%. A 1.0 side does not go round either (the open
     square ball 1 time in 20), so it is the worth and not the skill.
     Read and not it, each against what possessions went on to make in
     matches (`tools/_attack_value_probe.gd`, 64 matches of 30 minutes,
     11,816 decisions, as a share of the mean at the ball's depth):
     - The phase: at halfway the side stays in probe.
     - The crowd round the ball: 0.95, 1.01, 0.91, 1.20, 0.94 with none
       or one, 2, 3, 4 and 5 or more of theirs within 15 m. Whether it is
       still ours 5 s on does fall, 1.23 to 0.88.
     - The time its man has, past 1.2 s: 1.07 at 1.2-1.6 s and 1.03 at
       1.6-2.2 s against 1.00 at 0.8-1.2 s. Still ours 5 s on rises
       throughout, 0.74 under 0.8 s to 1.58 over 2.2 s.
     - The side of the pitch. Behind +15 m, a ball 8 m or more from the
       middle with six or more of their outfielders on its side made 0.73
       (5,098 decisions), with five or fewer 1.35 (952), and within 6 m of
       the middle 1.36 (2,173). Built as a share of the ball's worth and
       played in the drill, paired, 240: first balls infield or forward 21%
       -> 28% of trials (the middle is inside the press), a long ball
       followed 28% -> 17% (3.0 standard errors), out 27% -> 22% (1.4), the
       open square ball played 13% -> 19%. Not in.
     What the reads say together: in goals a ball into the press costs a
     side nothing it can measure, because possessions are short (two times
     in three the last decision of one comes within five seconds), and what
     the drill counts is keeping it. Going round is worth what a kept possession goes
     on to make, and that is not a price of the ball where it stands.
     - A second step: a ball to a man worth the better of where it ends
       and his best next ball (the line to each of his teammates, what the
       ball is worth there). Built and played paired, 240: the open square
       ball played 13% -> 9%, out 31% -> 33% (1.0 standard error). The plan
       takes a fifth off a second (`SimTactics.discount_at`), so a ball two
       passes away is worth less than the grass it stands on. Without that
       second discount every pass rises and the carries go (32% -> 10% of
       decisions, first balls infield 21% -> 48%), the square ball 14%, out
       and lost unmoved. Not in.
     - A patient plan (`--tempo 0.2 --directness 0.2`): out 22%, lost 47%,
       a fifth of decisions a hold, the square ball 16%.
     - What a lost ball costs. It is charged their worth there times the
       high line's up to 2.5 (`turnover_exposure`), about 0.2 in the drill;
       in the 64 matches the other side's next possession made 0.03, 0.06,
       0.05 and 0.05 shots after a lost pass with the line under 25, to 33,
       to 41 and over 41 m up. Charged without the line's multiplier,
       paired, 240: out 31% -> 22% (2.6 standard errors), lost 42% -> 47%,
       first balls infield 21% -> 43%. The drill wants the charge.
     - The 64 matches again, with errors counted by possession: by side,
       crowd and time no two groups are two standard errors apart (the
       loaded flank against the open one behind halfway 0.011 against 0.026
       in shot quality, errors 0.005 and 0.008). No worth by where their men
       stand can be read off this many matches.
     What beats the square ball is a ball as safe (0.95) back up the same
     side to a man 20 m further up: the worth is the depth, and the far
     side's men stand level with the ball. Round is not the way out either:
     forced wherever it is open it reads out 33%, lost 35%. The long ball
     across is: a trial with one is out 64%, lost 20%.
   - *Where the ball is lost,* 85 lost trials of 240, by the price of the
     last decision at his feet: under 0.6, 10; 0.6-0.8, 24; 0.8-0.9, 20;
     0.9-0.95, 18; 0.95 and over, 13. A fifth of decisions are balls picked
     under 0.8 and they are 40% of the losses. Balls priced 0.95 and over
     are two decisions in five; ground passes among them say 0.98 and are
     kept 0.96.
   - *The touch to take it down* is worth the options as they stand, with
     the man closing left where he is, as the carry was
     (`SimDecision.hold_expected`): a midfielder took a touch with a man 5 m
     off, and had one pass at 0.37 when it was down.
   - *The long ball struck set*: 0.71 said, 0.69 kept (42 of them); first
     time 0.74 and 0.68 (37).
   - *The through ball first time* says 0.89 and is kept 0.71 (17 of them);
     struck set 0.59 and 0.56 (16).
5. The keeper as the way round (`SimKeeper.way_round`, 2026-12-09, ON;
   bit-identical to `7c81ff3` golden when OFF). Built on top of
   `SimKeeper.priced_feet`, fixing four stacked causes that kept keepers out
   of open-play recycling and trapped them on first-time kicks when they did
   get the ball:
   - *Support station* (`sim/keeper.gd`): in possession (`defend = false`),
     `_support_station` steps out by ball depth (`4.5 + 0.24 * ball_up`, cap
     `24 m`, matching DFL tracking ~10 / ~18 / ~26 m by third, always
     goal-side of the ball and deepest opponent), angles outside the near
     post (`ball.z * 0.22`, clamped `±6.5 m`), and steps laterally (`±4 m`,
     hysteresis `+0.15`) out of a pressing cover shadow when `lane_open < 0.75`.
     Defending `priced_stand` keeps `defend = true`.
   - *Pricing & listing* (`sim/decision.gd`, `sim/decision/possession_value.gd`,
     `sim/decision/pass_options.gd`): counts the keeper in `turnover_stretch`
     inside his own penalty area (dropping own-box back-pass stretch `1.75 ->
     1.07`), bounds `score_of` turnover loss to `<= 1.0` goal (fixing
     `worth_of * exposure * stretch` up to `3.76` goals inside the box),
     uses measured `maxf` + `<= 1.0` cap in `hold_score` for keepers,
     guarantees a visible own-half keeper a `shortlist` slot (`shortlist_cap`
     drops `4/33 -> 0`), and omits `LOFTED_PASS` to own keeper (Law 12 forbids
     catching them, and keeper lofts were priced at `0.99` while losing nearly
     half and inflating `patient`'s long-ball share in `test_tactics`).
   - *Receiving & feet control* (`sim/keeper.gd`, `sim/movement/receiving.gd`,
     `sim/set_piece.gd`): enables `SimReceiving.announce` for keepers so they
     meet incoming ground back-passes on the upfield half-turn, expands
     `decide_with_ball` to `FEET_ACTS` (adding `HOLD` / `SET` and filtering
     `SimDecision._after_touch` in `_priced_kick`) through `SimExecution.execute`
     (proper `first_touch`, `settle`, planted wind-up, and `SimReceiving.announce`),
     handles aerial back-passes at chest/head height (`SimReceive.chest` /
     `SimAerial.play`) rather than letting them pass through, and preserves
     Law 12 `back_pass` state in `ctx.keeper_state` across multi-touch control
     until passed/cleared or touched by an opponent.
   - *Drill & match readings*:
     - Back-pass drill (40 trials, pressed FB at `x = -20`): reached GK
       `36/40 -> 40/40`, far-side outlet listed `31% -> 70%`, far-side picked
       `8% -> 45%`, outcomes `out 20% -> 62%`, `lost 42% -> 20%`, `dead 25% -> 10%`.
     - `tools/_flank_drill.gd` at `x = -25` (60 trials): `out 10% -> 43%`,
       forward `20%`, round `1 -> 19`, back-pass softmax share
       `0.002 -> 0.384` (played `0 -> 39`; back ground passes 0.95 said /
       0.88 kept), carries `65% -> 37%`, `lost 20% -> 17%`; at `x = 0` (120
       trials): `out 38%, forward 5%, kept 13%` (up from 8%), `lost 40%`,
       `dead 5%` (down from 7%; round `23`, long `22`; back ground passes
       0.92 / 0.95, far ground passes 0.86 / 0.85, zero blown back lofts).
     - `build-up` scenario (40 trials): `lost 8% -> 2%`, reaches middle third
       `92% -> 98%`, ground passes `0.6 -> 1.1`/trial, dribbles `0.5 -> 0.3`/trial.
     - Matches: across 14x10 min (0.6 v 0.6, both teams, ~750 decisions),
       zero `>= 0.85` exits `35.0% -> 33.7%` (own third `22.9% -> 18.2%`,
       fresh 6 seeds `37.5% -> 27.2%`); `tools/_quality_probe.gd` (4x15 min,
       1.0 v 0.6): GK passes `16/16 (100%)` (11/11 ground, 5/5 loft),
       controlled spells `q 1.0`: `3.62 -> 3.82` passes (`7.8 -> 8.5 s`),
       `q 0.6`: `2.74 -> 6.00` passes (`5.3 -> 11.9 s`, 5+ passes
       `22.2% -> 52.9%`); 0 illegal direct or multi-touch handled back-passes,
       0 own goals, and 0 `act-audit` reach/turn-rate/speed violations.
6. *Foundation & structural match audit* (2026-12-08).
   - *Foundation fixes* (all ON, bit-identical to prior golden when OFF):
     - `SimReceive.turn_at_rate` (`sim/touch/receive.gd`): `first_touch` aims
       `look_target` instead of snapping `facing` in one tick. `act-audit`
       (seed 1, 10 min) turn-rate violations: 15 ticks (14 `first_touch`,
       p50 10.8x / max 23.0x) -> 0.
     - `SimPlayer.turn_arc_cap` (`sim/player.gd`, mirrored in
       `SimPassModel._steer`): caps speed by the turning-circle radius
       (`sqrt(TURN_GRIP * dist / (2 * sin))`) in `steer_to`. Fixes unbraked
       orbiting in `tools/_turn_bench.gd` (`7 m/s, 45 deg` through: never
       reached -> 0.93 s vs 0.96 s predicted; `7 m/s, 90 deg`: 3.55 s ->
       1.57 s vs 1.48 s).
     - `SimValueField.turn_from_stand` (`sim/value_field.gd`): adds the
       standing/slow hip-turn time (`< TURN_PIVOT`, target > 90 deg behind)
       to `time_to_arrive_from`. Standing 180 deg error drops from +0.20 /
       +0.17 s (3 m / 8 m) to +0.03 / 0.00 s.
     - `SimStrikeModel.turn_to_strike` (`sim/touch/strike_model.gd`,
       `sim/decision/execution.gd`, `sim/decision/pass_options.gd`,
       `sim/decision/pass_model.gd`):
       unifies facing/reach for set vs first-time strikes. Set balls extend
       `plant_wait` by hip-turn time into `SWING_ARC`/`PUSH_ARC` and feed
       that turn time into `strike_range` (and `behind_aim`'s `clamp_to_reach`)
       so 15-19 m outlets behind the
       hips stay offered and pay real wind-up; first-time strikes taper
       reach from `PUSH_REACH` (14 m at 95 deg) to `BACK_REACH` (5 m at
       135 deg) and disallow driven passes past `PUSH_ARC`. `act-audit`
       ground passes > 70 deg across hips: 12/35 -> 6/32 (max 9.1 m/s
       layoffs); > 120 deg: 4/35 -> 1/32; through balls > 70 deg: 1 -> 2
       (max 9.8 m/s).
     - `SimPerception.far_beliefs` (`sim/perception.gd`, `sim/set_piece.gd`):
       removes the 38 m refresh cutoff in `update`/`_look`, caps velocity
       extrapolation at `EXTRAP_MAX` (1.5 s) and clamps to pitch, and calls
       `look_round` after mid-match `_snap_everyone` (kickoffs/halftime/
       penalties). Across 2x10 min matches: visible 38-55 m teammates with
       > 5 m error 53.7% -> 2.7% (> 15 m: 18.4% -> 0.0%, max 103.1 ->
       10.3 m); `scan_gain` saturation 18.3% -> 0.4% (`with_far` 708 -> 0);
       ghost > 38 m opponents inside `TIME_FREE_RANGE` 645 -> 0;
       `believed_offside_line` > 5 m error 11.8% -> 0.39%.
     - `SimReceive.drift_with_vel` (`sim/touch/receive.gd`): includes
       `player.vel * lerpf(0.3, 0.85, quality)` in `first_touch_drift` to
       match `first_touch`.
     - `SimDuel.fresh_ball_seen` & `SimDuel.own_reach_arc` (`sim/duel.gd`):
       resets `ball_seen_tick` on each new touch (stale unseen-strike hits
       27.1% -> 0.0%), and enforces `in_reach_arc` on own overrun balls
       outside `AT_FEET` (0.35 m; `act-audit` behind-hip dribbles -> 0).
     - `SimTouch.standing_stumble_height` (`sim/touch.gd`) &
       `SimPlayer.cooldown_in_recovery` (`sim/player.gd`): uses `p.down`
       rather than `recovery_ticks` for `DOWN_HEIGHT` in `body_contact`,
       and counts down `touch_cooldown` during committed/recovery ticks.
   - *Match & drill readings after foundation fixes* (four 10 min matches
     at 0.6 v 0.6, 224 decisions): ground passes 0.87 said / 0.85 kept
     (94), holds 0.95 / 0.98 (49, down from 71 once `scan_gain` stopped
     saturating), carries 0.89 / 0.96 (45), lofts 0.59 / 0.53 (19),
     through balls 0.87 / 0.60 (5).
   - *Structural fixes* (2026-12-09, ON, bit-identical to `f5eec2e` golden when
     all switches OFF):
     - `SimOffBall.pressure_support` (`sim/off_ball.gd`,
       `sim/off_ball/offer_points.gd`, `sim/movement.gd`): drives `SHOW`
       urgency off `ctx.closed_on(carrier)` (lifting `lane_power` under closing
       and skipping check-away when heavily closed), switches `lane_open` to a
       velocity-led widening cone (`1.4 + 0.16 * along`, cap `5.0 m`), wakes
       off-ball assignment and clears stale defensive errands on possession
       flip, lets blocked `SPACE` re-point or switch to `SHOW`/`WIDE`, adds
       lateral probes in `space_point`/`show_point`, and triggers `drop_point`
       on a shadowed lane. Across 6x10 min matches (0.6 v 0.6): pressed
       decisions with a `>= 0.85` exit 48% -> 57%, losses 49 -> 35 (no-exit
       31 -> 21, regain `<= 2.5 s` 10 -> 5), team width held (43.7 -> 42.8 m,
       nearby mates 5.29 -> 5.20). A separate `STATION` cover-shadow step-out
       (`open_passing_lane`) collapsed width (44.6 -> 39.9 m) and raised losses
       (30 -> 34), so it was dropped.
     - `SimPassModel.one_contest` (`sim/decision/pass_model.gd`, on): prices
       through balls as one contest per defender across the whole road and
       target point (`tail = 0`), closing the 6 m `LANE_TAIL` blind spot left
       once `control_at_pass` moved to `lane_tau` (0.06 s) with `AIMED_STEP_IN`
       (0.55 s). Across 8x10 min matches (0.6 v 0.6): through balls 0.84 said /
       0.54 kept (Brier 0.340, 11 lost) -> 0.73 / 0.62 (Brier 0.235, 6 lost;
       first-time 0.73 / 0.67, Brier 0.191); `through-ball` scenario (40
       trials) runner found 25% -> 32%, played 48% -> 52%.
   - *Combined readings* (all 12 foundation + structural switches ON):
     `tools/_support_probe.gd` (4x10 min, 0.6 v 0.6): decisions with zero
     `>= 0.85` exits 38% -> 24%, zero `>= 0.70` exits 26% -> 13%;
     `tools/_flank_drill.gd` (120 trials): out 39%, forward 6%, kept 8%, lost
     40%, dead 7% (back ground passes 0.93 / 0.95, far ground passes 0.86 /
     0.82, through balls 0.62 / 0.54, dribbles 0.91 / 0.96, holds 0.94 / 0.94);
     `act-audit` (seed 1, 10 min): 0 reach, 0 turn-rate, 0 speed violations.

**Done when.** In the drill the ball gets out more often than it is lost,
and the owner's reel of switches and recycled spells reads right. Read in
matches, not held: passes a controlled spell (`tools/_quality_probe.gd`),
regains lost again inside 2.5 s, the storyboard's bubble.

### 2. Two ways into the box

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
