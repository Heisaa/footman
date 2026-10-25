# Real moments in the engine

Real passes and shots, with every man where he stood, put on the engine's
pitch and asked what the man on the ball would be offered and would choose,
what the engine prices the real ball at, and, played, what the engine's act
does with it. The format takes from football how an act behaves
(`docs/THE_FORMAT.md`), so this is where a real act is set straight beside
the engine's. Read for whether the engine sees and plays football, never as
agreement to fit: a pick that differs from the professional's can be the
format's own game.

## Passes

DFL open-play passes, 2,808 from seven matches, all twenty-two men and their
velocities 0.4 s before the strike (`python3 tools/reference/dfl_moments.py
runs/realdata/dflcache runs/realdata/moments_lead2.json --lead 2`), in a
balanced 0.8 side: `tools/_real_moments.gd FILE --rows [--play]`, pooled by
`tools/reference/real_moments_report.py`. His ball is "on the list" when a
candidate goes to the same man the way he struck it, along the ground or in
the air.

| | Along the ground | In the air |
|---|---|---|
| His ball on the list | 76% | 21% |
| The engine's share for it, when listed | 0.17 | 0.01 |
| Its price, on average / arrived in reality | 0.76 / 96% | 0.26 / 80% |

(The real arrivals are of balls a professional chose, so they read high.)

What the engine picks in the same moments: the ground pass 61%, a carry 23%,
the setting touch 9%, a ball in the air 4%; forward 40% against the
professional's 50%. In the final third it goes forward 18% against 45%, and
carries or sets 53% of the time.

`--play` also strikes the professional's ball from the moment and plays on.
It is not a fair test of the act: every man is placed facing the ball and
has just looked round (`SimPerception.look_round`), so the engine's
defenders are all ready where real ones were often turned or moving. Played
so, a defender within 0.75 m of the line partway along cut out 61% of the
balls against real football's 18%; in the engine's own matches about 23%
(below). Read the list and the price from these moments, and the act
from matches.

## Passes in the engine's own matches

`tools/_ball_flight_probe.gd`, eight matches of `--world 4`, beside every DFL
open-play pass (`tools/reference/lane_curve.py MOMENTS --engine LOGS` for
the lane).

Ground passes kept, by the nearest opponent off the ball's line at the
strike (a tenth to nine tenths of the way along):

| Off the line | Real | Engine |
|---|---|---|
| Under 0.75 m | 80% | 77% |
| 0.75-1.5 m | 86% | 76% |
| 1.5-2.5 m | 87% | 87% |
| 2.5-4 m | 90% | 87% |
| Over 4 m | 97% | 85% |

The lane reads like football. What does not is the clean one: with nobody
within 4 m of the line the engine still loses one ball in seven. In those,
a man from outside the lane, forecast at the strike to get a leg on the
ball's road (`SimReceiving._threat`'s own question, right to within 0.07 s),
runs across in front of the man it was for. The price saw it: those balls
were priced a median 0.83, and the engine's passes priced 0.8-0.9 are kept
83% of the time. Professionals do not play that ball; the engine does,
which is its appetite, not its price.

**One touch.** Half the engine's ground passes are struck first time (592
of 1,141), against about a fifth of real ones (StatsBomb: a pass within
0.6 s of the receipt with no carry, 21%, kept 91% against 94% for the
rest). The engine keeps 80% of its first-time balls and 89% of the others.
Both are priced honestly on average (first time 0.84 against 0.80 kept, a
ball taken down 0.79 against 0.82), but when it plays one first time,
taking it down was on the list and given a median 2% of the weight.

Balls in the air, kept at the next touch (real ends are approximate):

| Length | Real | Engine |
|---|---|---|
| 15-25 m | 64% | 66% |
| 25-35 m | 66% | 62% |
| 35-50 m | 89% | 62% (24) |

The clipped ball under 24 m is not on the engine's list
(`SimDecision.LOFTED_FROM`), and half the real balls in the air are under
19 m. Offered (`SimPassOptions.short_loft`) the engine chooses it and loses
it: `switch` lost 42% -> 62% of 40, lofted passes lost 4 -> 11.

**Reads wrong:**

- **The clean lane lost** and **the first-time ball** above: both shorten a
  spell, and the short spell is what makes the ball change hands every four
  seconds (`styles.md`) and the men run (`physical.md`). Both prices are
  honest, so what is left is the format's appetite for the quick, risky
  ball -- the owner's balance, and not to be closed by aiming at these
  numbers.
- **The long ball in the air**, past 35 m, kept 62% against 89%.
- **The final third.** The professional's ball forward is on the list 61% of
  the time there, the lowest of the thirds, and the engine carries or sets
  instead.

The ground pass's speed reads like football at every length: off the boot
14.6 against 14.2 m/s at 10-15 m, 17.0 against 17.4 at 15-20, and on
average to the man 11.8 against 11.6 and 13.9 against 14.0
(`tools/reference/dfl_ball_flight.py`).

## Shots

StatsBomb open-play footed shots, 3,869 with their freeze frames (`python3
tools/reference/sb_shots.py runs/realdata/sb runs/realdata/shots.json`): the
shooter set over the ball, every man in the frame where he stood, the rest
far off. `tools/_real_shots.gd FILE --urgency U --rows`, pooled by
`tools/reference/real_shots_report.py`.

| From goal | StatsBomb xG | Scored | Engine's price, urgency 0 | Engine's price, the match's (0.68) |
|---|---|---|---|---|
| Under 8 m | 0.37 | 0.34 | 0.38 | 0.41 |
| 8-12 m | 0.17 | 0.20 | 0.15 | 0.20 |
| 12-16 m | 0.10 | 0.11 | 0.05 | 0.10 |
| 16-20 m | 0.054 | 0.043 | 0.018 | 0.041 |
| 20-25 m | 0.031 | 0.040 | 0.018 | 0.029 |
| 25-35 m | 0.017 | 0.009 | 0.023 | 0.028 |

Without the format's fit the engine prices a shot inside 12 m as football
does and one from 12-20 m at a half to a third of football's. The fit brings
every band to football's. So the fit is mostly making up the shot from the
edge of the box, which is worth knowing at the refit (`docs/PROPOSAL_
HONEST_PRICES.md`, step 6).

`--play` strikes them, but it is not a fair test of the act: the frame is
the instant of the strike, and the engine's shooter winds up from a standstill
from there while the men round him close and challenge.

## How a ball in the air flies

From leaving the grass to first coming back under 0.3 m, per ball. Real is
DFL's tracked ball height on completed open-play passes logged high
(`python3 tools/reference/dfl_ball_flight.py runs/realdata/dfl
runs/realdata/dflcache`); engine is `tools/_ball_flight_probe.gd`, eight
matches, every lofted pass.

| Where it came down | Real: up, highest | Engine |
|---|---|---|
| 10-15 m | 1.40 s, 1.9 m | 0.95 s, 1.4 m |
| 15-20 m | 1.52 s, 3.5 m | 1.33 s, 2.5 m |
| 20-25 m | 2.00 s, 3.0 m | 1.57 s, 3.3 m |
| 25-30 m | 1.48 s, 2.8 m | 1.77 s, 4.1 m |
| 30-40 m | 2.68 s, 4.7 m | 2.20 s, 6.2 m |

The engine's lofted pass is up 0.2-0.5 s less than a real ball at most
lengths; under 20 m it also climbs lower, and past 20 m as high or higher. Real heights from optical tracking are
uncertain, and few: 9-23 balls a band.

`tools/_loft_bench.gd` strikes one lofted pass at each length on an empty
pitch. It found the solver taking a ball's second bounce for its landing on
a rise in the pitch, and the lofted pass coming down 30% short of where it
was solved to (`SimBallistics.bounce_lands`).
