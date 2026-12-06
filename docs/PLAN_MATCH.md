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
  is closer at the next one: the open item of `docs/BACKLOG.md`,
  Management 3.

**Suggested fixes**, in this order.

1. The long ball to a free man landed on him, not short of him: flighted
   to come down where he takes it out of the air, when nobody of theirs can
   be under it first. Then its way down priced by who goes up for it, as
   the act sends them. Act first: priced honestly as it flies now, a side
   would play a ball it keeps half the time.

   *The flight is built, off* (`SimTouch.loft_onto`). From 30 m a lofted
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

   The hung ball gets to a man who is free and is still not a ball the
   side chooses with theirs 12-14 m from him. What loses it, forced, 119:
   - 24% are cut out within a second of the strike: headed 1.7 m up,
     0.13 s after it, by the man closing the passer.
   - Of those that get up, its man is the nearer to where it lands in 65%
     and takes the first touch in 71% of those. When theirs take it he has
     come 13.6 m and heads it 2.2 m up with our man 0.8 m from the ball: a
     man set under it and a man arriving at a run are an even duel, and
     our man waits where it reaches the grass.
   - The strike's miss is the smaller part. A 0.6 passer lands a 40 m ball
     a median 8.0 m from its aim (a 1.0 passer 5.0 m); with the miss halved
     (`SimTouch.loft_onto_error=0.5`, probe-only) it lands 5.8 m rather
     than 10.7 m off and the trials are lost as often, 50%.
   - The price is not yet honest either way: hung balls priced over 0.5
     were kept 3 of 9, priced under 0.1 kept 0.43 (35).

   So the way down is next, in the act before the price: the man the ball
   is for meeting it where he can first take it when one of theirs is
   coming, and what a man arriving late can do against a man set under it.
2. The ball back's lane with a man near the passer, against what the act
   does (`tools/_lane_drill.gd`): the price of going back and round.
3. The far side showing for the ball when it is held on a flank, and no
   box run from there with the ball at halfway.
4. The carry under a closing man worth what it leaves him with.
5. The keeper as the way round (`SimKeeper.priced_feet`), read in the
   drill once 1-2 are in.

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
6. Change behind a switch, off and bit-identical by default.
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
