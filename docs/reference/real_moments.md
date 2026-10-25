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

Played in the engine from the moment, the ball the professional played:

| Length | On the ground: arrived / price / engine's side next | In the air: arrived / price / engine's side next |
|---|---|---|
| Under 10 m | 89% / 0.69 / 75% | |
| 10-20 m | 97% / 0.77 / 85% | 83% / 0.33 / 60% |
| 20-30 m | 98% / 0.82 / 91% | 78% / 0.21 / 35% |
| 30-45 m | 100% / 0.75 / 81% | 90% / 0.41 / 50% |

(In the air under 24 m the ball is only on the list with
`SimPassOptions.short_loft`, which this row used.)

What the engine picks in the same moments: the ground pass 61%, a carry 23%,
the setting touch 9%, a ball in the air 4%; forward 40% against the
professional's 50%. In the final third it goes forward 18% against 45%, and
carries or sets 53% of the time.

**Reads wrong:**

- **The ball in the air.** The engine lists the clipped ball only past 24 m
  (`SimDecision.LOFTED_FROM`), and half the real ones are under 19 m. Played,
  the engine loses the professionals' balls in the air about twice as often
  as they were lost: men three to seven metres in front of the passer take it
  on the chest or the head as it climbs, and the man pressing him blocks it
  at the boot. Its price is honest about that act and a little under it.
  Offering the short one (`short_loft`) has the engine choose it and lose it
  (`switch` lost 42% -> 62%), so it stays off until the act is fixed, which is
  drill work (`docs/DIAGNOSTICS.md`, *The drill lab*). A longer, higher flight
  like a real ball's was tried and lost more, not less.
- **The final third.** The professional's ball forward is on the list 61% of
  the time there, the lowest of the thirds, and the engine carries or sets
  instead.

The ground pass reads like football: on the list three times in four, priced
just under what the engine's act delivers, and the act keeps most of what
the professionals kept.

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
