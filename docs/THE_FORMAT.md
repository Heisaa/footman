# The format

**Draft for discussion, 2026-10-22.** What a match of this game is, what it
takes from football and what is its own, where the engine stands, and a first
sketch of the match the owner wants.

## These numbers are a reference, not a target

Read them to see where the engine stands; never tune to them. A mechanic that
makes the football more like football is kept even when it moves a number
away from this page. The football comes first, and it is judged by eye; the
numbers are refit once, late, with the fewest knobs (`PLAN.md` §11,
`docs/PROPOSAL_HONEST_PRICES.md` step 6). A number far from this page is a
question to ask of the football, not a fault to correct on the number.

## The game

A match is nine minutes of football, 540 seconds at `clock_rate` 10, and it
always will be. It averages **3.5 goals, 1.5-2 a side**: fun, aggressive
football (owner). It is a game of its own that reads as football, not ninety
minutes of football compressed, so it is not measured against football per
ninety minutes. Every count on this page is per match of this game.

## What it takes from football, and what is its own

**Taken from football: how a chance behaves.** What a kind of chance is worth,
how often a shot from a place is blocked or hits the target, what a keeper
keeps out, how goals split between open play, set pieces and headers. These
do not depend on how long the match is, and they are where skill shows: a
good finisher scores more of the same chances, a good keeper saves more of
the same shots. Bend these and the skill goes with them.

**Its own: how many chances, and which.** How often a side gets into the box,
how many shots and big chances a match holds. These are whatever 3.5 goals
need. Aggressive football is more and better chances, not easier finishing.

## How a chance behaves in football

Premier League. **Checked** is a published league figure (sources below);
**estimate** is not published league-wide, and is inferred from team figures
or arithmetic.

| | Premier League | |
|---|---|---|
| Shots from inside the box | 68% (2024/25) | checked |
| Scored, inside the box / outside | 14.7% / 4.2% of shots (2024/25) | checked |
| Goals from inside the box | 88% | checked |
| Blocked | about a quarter of shots | estimate |
| On target, of shots not blocked | 45% (since 2003/04); 50% in 2023/24 | checked |
| Scored, of shots on target | about 30% | estimate |
| Big chance (Opta: one-on-one or very close) scored | about 40% | estimate |
| A good side's shots, xG each (no penalties) | 0.09-0.17, about 0.10 typical | estimate |
| Penalties scored | about 80% | checked |
| Goals from set pieces, penalties apart | 20-27% | checked |
| Goals from penalties | 7.5-10% | checked |
| Headed goals | 16-20% | checked |

What decides goals, in order of weight:

1. **How many good chances a side makes.** Football is decided by who gets
   the ball into the middle of the box. A shot inside the box scores three
   and a half times as often as one from outside.
2. **Where and how the chance comes**: distance, angle, pressure, first time,
   header, a man at full pace. This is what a price in expected goals reads.
3. **Set pieces**: about a third of goals with penalties.
4. **Finishing and keeping**, on top of the chance: over a season an elite
   finisher beats his expected goals by perhaps 10-20%.

Football scores more where there are transitions (the ball won high, the
counter, the open game, tired legs) and more space per man.

## The engine today

`tools/_goal_chain_probe.gd`, ten halves at 0.8 v 0.8 (five matches, 19
goals), at commit `ad34ad8`, per side per match. A spell is an unbroken run of
one side's touches.

| | Engine today |
|---|---|
| Goals | 1.9 |
| Ball in play | about 80% (read off the phase, roughly) |
| Spells | 47 |
| Spells reaching their box | 6.8 (15%) |
| Shots | 6.9 |
| Shots from inside the box | 72% |
| On target / blocked | 75% / 10% |
| Scored, of shots | 28% |
| Scored, of shots on target | 37% |
| Price per shot | 0.29, the engine's own, with the format's fit in it |
| Goals from inside the box | 95% |
| Headed shots | 22% |
| Goals from set pieces, penalties included | about 9% (`_goal_story_probe.gd`, 1.0 v 0.6) |

Read against the two halves above:

- **The goals are already in the band, from the wrong places.** The work is
  to keep about as many while moving where they come from.
- **How a chance behaves is bent.** Three in four shots on target and one in
  ten blocked: the format's straighter strike and weaker keeper, and bodies
  that rarely get in the way. This is where finishing and keeping lose their
  say.
- **How many chances is too few.** Every spell into the box ends in a shot
  (1.0 a spell), and only 15% of spells get there: getting in is the
  bottleneck (`docs/BACKLOG.md`, *Penetration*).
- **Set pieces barely score.**

## A first sketch of a match

Per side per match. A chance behaves as it does in football; the match holds
more of the best ones.

| | Engine today | Sketch |
|---|---|---|
| Goals | 1.9 | 1.5-2.0 |
| Shots | 6.9 | 8-10 |
| Spells reaching their box | 6.8 | 15-18 |
| Shots from inside the box | 72% | 75-80% |
| On target / blocked | 75% / 10% | about 35% / 25%, as in football |
| Big chances | | 3-3.5 |
| Goals from set pieces, penalties included | about 9% | 25-30% |

How it adds up, at nine shots a side:

- 3-3.5 big chances, scored about 40%: 1.2-1.4 goals.
- 5.5-6 other shots at about 0.07: about 0.4.
- About 1.75 a side, 3.5 a match; a quarter of them from set pieces.

Scored per shot comes out near 20%, against football's 11%, because a bigger
share of the shots are big chances, not because any shot is easier.

What it asks of the football, not of a knob:

- **Twice as many attacks into their box** as now, from transitions and runs
  that beat the back line, not from more shots from outside.
- **More big chances**: the aggressive game.
- **Shots that miss and get blocked** as in football.
- **Set pieces that score.**

Still open: where chance quality is measured. The engine's own price carries
the format's fit, so it reads high. A price at `--urgency 0` (the engine
without the fit) would be comparable with football's xG.

## Sources

- Premier League, 2023/24 records: conversion, accuracy excluding blocks.
  https://www.premierleague.com/news/4027257
- Opta Analyst, 2024/25 shot data: share from outside the box, conversion
  inside and outside, goals from outside.
  https://theanalyst.com/2025/03/premier-league-2024-25-shot-data
- Premier League, headed goals by season.
  https://www.premierleague.com/news/1657048
- Fantasy Football Scout, set-piece and penalty shares 2017/18-2024/25.
  https://www.fantasyfootballscout.co.uk/2025/10/18/just-how-important-are-set-pieces-in-fpl
- Opta Analyst, xG files 2025/26: team xG per shot.
  https://theanalyst.com/articles/the-xg-files-premier-league-stats-2025-26
- Anfield Index, Liverpool big chances 2023/24. https://anfieldindex.com/?p=60884
- The Power of Goals, blocked shots about a quarter of attempts (2012).
  http://thepowerofgoals.blogspot.com/2012/10/is-shot-blocking-talent.html
