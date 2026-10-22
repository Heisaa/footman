# Proposal: the receive

**Status: built, all four parts (`SimReceiving`, 2026-10-18); not yet judged
by eye.** Open questions 1 and 2 below are still the owner's; the measurements
are under *Built*. If it is kept, what is built moves to `PLAN.md` and this
file goes.

A pass is two men's act. In the engine it is one man's act followed by a
loose ball. That is the largest single reason the ball is not kept, and why
changes to support, lanes and the pass's price have not moved how long a side
keeps it (`docs/BACKLOG.md`, *Management* 3).

## What is wrong, measured

All from `tools/_reception_probe.gd` (five full matches, 0.6 v 0.6, about 780
ground passes to a man) unless named.

- **A third of ground passes to a man are lost** (32%). Under 10 m 80% are
  completed, 10-15 m 74%, 15-20 m 64%: about ten points under football at
  every length. At 1.0 v 1.0 it is 70%; both sides improve together.
- **The model is not the problem.** The man on the ball's estimate is
  calibrated on the ground ball (said 0.79, arrived 0.79; a lead of 6-9 m said
  0.64, arrived 0.56 -- `_pass_explore_probe`). He knows what he plays.
- **The ball's end belongs to the defence.** Of balls that got to their man
  untouched, 22% were not ours. In 81% of those he was 2.8-3.6 m off the ball's
  line when it was three metres away; the contact gates almost never refused
  him.
- **The receiver is running somewhere else when it is struck.** 16% of passes
  go to a man with 4.5 m/s or more of run to undo -- sprinting back on a mark,
  away on a drift -- and half of those are lost. Reversing from 6 m/s takes him
  over a second (the body is right to: `tools/_arrive_bench.gd`).
- **Offering yourself is the worst way to receive.** Passes to a man on an
  offer run are lost 47%, on a drift 39%, holding his station 21%, supporting
  the carrier 11%. The movement meant to make a man available makes the ball
  hardest to keep.
- **He does not come to it, and he is not set.** A man a pass is for moves at
  0.42-0.52 of his top speed during its flight and arrives as it does; a ball a
  metre or two off its aim, or a marker stepping across, then beats him.

## What the engine did before it

1. The passer decides on a candidate whose point is `SimPassModel.lead_point`:
   where the receiver's committed offer (`SimOffBall.destination_for`) says he
   is going, at the pace his intent is run at.
2. `SimExecution.wind_up` plants and queues the strike, 0.15-0.3 s. The
   candidate, with its target and point, is on `strike_act`. Nobody else knows.
3. `SimTouch` launches the ball and sets `ball.intended_target`.
4. Within 0-6 ticks (`OFF_BALL_DECISION_TICKS`, `SimChase.assign_chasers`)
   he becomes `CHASE_PRIMARY` and runs the loose-ball rule
   (`SimMovement._intercept_point`): the earliest grass on the forecast he
   could reach at full speed, paced to arrive just as the ball does
   (`gap / when * 1.15`), braking onto it (`steer_to`). Only a runner in
   behind is carried on along his run (`RUN_ON_THROUGH`). His offer errand,
   and the run the passer priced, stop.
5. `orient_receiver` opens his hips on the half-turn, which holds his body off
   his run and caps him at a shuffle while his desired pace is under half his
   top speed.
6. At the ball, `SimDuel.resolve_contacts`: alone in reach he plays it; with
   an opponent in reach too it is a contest of two men arriving at a loose
   ball, his **tackling** against the defender's, with the aggression and
   closing-speed terms that favour the man running in.

The pass model says something else at three of those steps. It prices the ball
as an *aimed* contest -- "the receiver knew where the ball was going before it
was struck and the defender is reacting to the flight" (`pass_success`) -- and
the duel does not. It prices the run the passer led, and the receiver drops it
at the strike. And it prices the receiver's arrival with his reaction from the
strike, which is right for a man who did not see it coming and wrong for one
who called for it.

## The proposal: the receive is an act, agreed before the strike

Four parts, each a mechanic with its own check, in the order they would be
built.

### 1. The pass is announced at the plant

When `SimExecution.wind_up` plants for a pass, the man it is for learns it --
**if he can see the passer** (`SimPerception.saw_recently`, the same test the
reaction clock uses). Stored on the context (`receive_for[pid]`, with the
candidate's point, kind and the strike tick): match state, never a static.

- A man who can see the passer gets the wind-up as his warning: his reaction
  clock (`SimDuel.ball_news_age`) starts at the plant, not the strike. That is
  the 0.15-0.3 s the defence reacting to the flight does not have, and it is
  the asymmetry the pass model already prices.
- A man with his back to the passer learns it at the strike, as now. Scanning
  becomes worth something: `awareness` and `positioning` decide how often a
  man has the passer in view when it matters.
- A first-time pass has no wind-up; it is announced at the decision tick.

### 2. The receive errand replaces the loose-ball chase for the man it is for

A new errand, `RECEIVE`, for the intended receiver of a ground pass from the
announcement until his first touch. It does what a receiver does, in order:

- **Stop the wrong run.** Whatever his offer or mark was doing ends at the
  announcement, not the strike plus reaction. With the plant as his warning
  that is a quarter-second sooner; most of the 16% with a run to undo are a
  run that would have been undone in time.
- **Get on the line.** The target is a meeting point on the ball's real path
  (the shared forecast, read through `bend_read`) where he can arrive with a
  margin -- `RECEIVE_MARGIN`, about a quarter-second early -- rather than just
  in time. Early, he is set, and a ball a metre off its aim is a step, not a
  miss.
- **Come to it when he is marked.** With an opponent ball-side of him or
  closing, the meeting point moves toward the ball, along the line, by what
  the margin allows: he gets in front. Unmarked, he lets it come and opens up
  (`orient_receiver` as now).
- **Keep the run the ball was led along.** A ball led into space is met on the
  run, through the point (`RUN_ON_THROUGH`, generalised from the run in behind
  to every led ball). The passer aimed at the run; the receiver makes it.
- **Paced to the margin**, not to the arrival: `gap / (when - margin)`.

**One function, two callers.** The meeting point is solved by one function
that both `SimMovement` (to go there) and `SimPassModel.meeting` (to price it)
call. `docs/INVARIANTS.md`: a function whose name is a claim about another
function is unchecked until something runs both; here the claim and the act
become the same code.

### 3. The contest at the arrival is a receive, not a race

When the receiver and an opponent are both in reach of a ball aimed at him,
`SimDuel._resolve_contest` reads it as what it is:

- His skill is `first_touch`, the attribute the touch model already controls
  the ball with (`SimReceive`), not `tackling`. The defender's is `tackling`.
- No aggression multiplier for him; he is not challenging anybody.
- A set receiver (arrived inside his margin, slow) does not lose the closing-
  speed term to a man running in: the bonus is for meeting a loose ball at
  pace, not for nicking a pass off a man waiting for it.

This is the pass model's aimed contest, made true. Small on its own (about a
dozen contests in 780 passes), but the receive errand will put a set receiver
and a marker in reach together more often, and it must not then hand the ball
to the marker.

### 4. The passer aims at the receive

`lead_point` already reads the committed offer. With the receive, it reads the
same meeting function: the point is where the receive will meet the ball, not
where his drift will finish. And the passer reads whether the man is looking:
a man who cannot see him will receive on the strike's warning, which the price
already knows through `receiver.reaction`; the new term is only that the man
who *can* see him is priced with the plant's warning instead.

Then two things the off-ball layer does today stop fighting the passer:

- `BOX_EASE` holds a box runner six metres short of his point while the ball
  is on the ground, and `destination_for` hands the passer the full point. A
  ground ball into the box is aimed six to eight metres past where he is
  deliberately standing (balls to box runners: lost 61%). Under the receive,
  the announcement releases the ease the way a cross already does.
- `MEET_EASE` keeps a drift's last stride in hand until the strike; under the
  receive it is released at the plant, which is when the passer committed.

## What it must not do

- **Not make the receiver omniscient.** The announcement goes only to a man
  who can see the passer. Without that it is a telepathic pass.
- **Not be a behaviour switch.** It is a mechanic, not a tactic, so §5.1 does
  not bind it; but tactics read it only through values (a high-tempo plan's
  shorter wind-up gives less warning, which is already true).
- **Not soften the defence.** The defence's reaction is unchanged; it is the
  receiver who stops reacting late. If interceptions fall, that is the result,
  reported.
- **Not touch the run in behind** beyond sharing the function: its timing and
  offside handling are their own and were tuned with the owner.

## How it is checked

Before any of it: `./run.sh scenario --checks --save`, and the five-match
reception and fingerprint probes on the current code, so every step reads as a
move.

| Step | Instrument | What should move |
|---|---|---|
| 1 announce | `_reception_probe` | receiver's pace in the first 0.3 s after the strike; the "run to undo" share lost |
| 2 receive | `_reception_probe`, `_receive_trace_probe` | balls that got to him and were not ours (22%); off his line at level (2.8-3.6 m) |
| 2 receive | `_pass_explore_probe` | calibration: `meeting` and `in_time` re-read, since the act they price changed |
| 3 contest | `_reception_probe` contests | who wins with both in reach |
| 4 passer | `_reception_probe` by intent | offer and box runs (47%, 61% lost) |
| all | `_plan_fingerprint_probe` | passes a spell (1.2-1.4), spells ended by a lost pass (50-57%), and whether the patient plan now keeps it longer than the press |
| all | `scenario --checks --against`, `act-audit`, `pose-audit` | nothing else moved; the body still does what it is told |

And the owner's eye on the one question no instrument answers: whether a
receiver looks like a footballer -- checking, opening up, stepping across --
or like a man being pulled onto a line. Bookmarks from `_reception_probe` of
receptions before and after.

## Built

Ten matches at 0.6 v 0.6, seeds 1-10 (`_reception_probe`,
`tools/_reception_report.py`), and ten press v block at 0.8
(`_plan_fingerprint_probe`), after each part:

| | before | 1 announce | 2 receive | 3 contest | 4 passer |
|---|---|---|---|---|---|
| ground passes to a man lost | 35.0% | 30.7% | 27.6% | 27.5% | 25.8% |
| cut out before him | 15.7% | 13.1% | 12.8% | 12.6% | 12.1% |
| reached him, not ours | 23.9% | 21.1% | 17.9% | 17.8% | 16.2% |
| contests at the arrival, his won/lost | 12/5 | 13/11 | 11/17 | 13/15 | 7/6 |
| lost: no offer made | 31% | 25% | 20% | 20% | 19% |
| lost: drift into space | 38% | 29% | 28% | 28% | 26% |
| lost: box run | 55% | 57% | 56% | 54% | 56% |
| lost: show | 11% | 27% | 19% | 17% | 4% |
| passes a spell, press / block | 1.17 / 1.26 | 1.09 / 1.14 | 1.18 / 1.19 | 1.18 / 1.16 | 1.18 / 1.29 |

The pace in the first 0.3 s after the strike barely moved (0.38 to 0.40 of
top) because the man who saw the plant is already on his way by then. Ball
to box runners did not move. The patient plan's passes a spell rose a little
past the press's (1.29 against 1.18); ten matches cannot show it.

How the parts were built where the text above left a choice:

- The announcement is at `SimExecution.execute`, which is the plant tick; a
  first-time ball is announced at the strike. Ground passes only, not to a man
  running in behind (his run is untouched), not restarts.
- The receive meets the ball where he can be `MARGIN` (0.25 s) early, at its
  point when nobody threatens it, short of the first grass a defender can get
  a leg to when someone does (the first cut, which looked only at the point,
  lost more balls than the chase it replaced), and toward the ball by
  `_come` when a man could be on him where he lets it come.
- `pass_success` charges the man who cannot see the plant the wind-up on top
  of his reaction, in `meeting`, `in_time` and `run_on`; `lead_point` leads a
  man who can see it as far as he can be `MARGIN` before the ball arrives.

**Question 2, measured.** `SimReceiving.DEFENCE_READ` is the share of the
wind-up after which a defender who sees the passer starts his reaction clock
(the lane prices it). Ground passes to a man lost:

| defence reads | lost | cut out before him | reached him, not ours |
|---|---|---|---|
| the strike (built) | 25.8% | 12.1% | 16.2% |
| half-way through the wind-up | 28.4% | 12.6% | 18.7% |
| the plant | 28.8% | 13.0% | 18.7% |
| the plant, his marker only | 28.6% | 12.8% | 18.8% |

Per-seed spread is about 1.2 points on each mean. Any read gives the defence
back about three points, about what part 4 bought, and when it reads hardly
matters: the man who matters is the receiver's marker. Left at the strike.

## Open questions for the owner

1. **How much warning does a receiver get?** The plant is the proposal. The
   decision tick would be more (a footballer reads the passer's head and hips
   before the plant) and risks the telepathic pass.
2. **Should the defence read the plant too?** The block already does for a
   shot. A man marking the receiver who sees the passer shape to play it could
   start early as well. Symmetric is more honest and gives back some of what
   the receiver gains.
3. **Build all four, or stop after two and look?** Parts 1 and 2 are the
   mechanic; 3 and 4 remove conflicts it would otherwise hit. Watching after 2
   would show whether the receive reads as football before the rest is
   tuned around it.
