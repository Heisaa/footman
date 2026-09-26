# Status

Where the build is. Update when a phase or pass changes. It keeps no
measurements: they go stale with the next mechanic, so re-measure if a quantity
matters.

## Phases (`PLAN.md` §10)

| Phase | State |
|---|---|
| 0-4 Physics, decisions, perception, off-ball, keeper, referee, set pieces | done |
| 5 Tactics, named patterns | done |
| 6 The look | in progress — figure, 3D view, one panning camera, crowd, animation pass. Not yet judged against its exit, "watchable and charming at 1x", which is the owner's call |
| 7 Whiteboard and attribution | not started |
| 8 Accessibility systems | not started |
| 9 Metagame | data layer only — `world/`: names, epithets, traits, a belief table the screens read instead of the truth. `sim/` reads none of it, height and traits included; `SimSquadGen` still generates its own squads for tests and batches |
| 10 Run structure | not started |

## Current work

- **Football: the defensive pass**, opened 2026-09-02 (`PLAN.md` §11.4). Most
  of it is built; what is left is `docs/BACKLOG.md`.
- **Presentation: the animation pass**, from 2026-09-03. `./run.sh
  animation-study` loops the groups in `presentation/animation_study.gd`. Not
  started: paired collisions, directional falls, keeper readiness and dives,
  delivery variants, shot blocks, idle movement. Contact prep for headers and
  chest control needs an intended-contact observation from the sim first.

## Known rough

Figures are from early September, at `clock_rate` 10. Treat them as direction,
not current value.

- **Two fast tests failed as of 2026-09-02** and predate that day's work:
  `test_value_field` (peak threat 0.126 against a floor of 0.15) and
  `test_distances` (a moving man's 20 m and 40 m lofted passes finish 27.3 m and
  46.0 m out against ceilings of 26 and 46). Unchecked since.
- **Corners** run about 0.3 a team a match, under the 0.5 sanity floor — the one
  broken sanity range. It waits on the defence (BACKLOG 50).
- **The goals ceiling is suspended** at 16 until the defensive pass closes
  (`GOALS_CEILING_SETTLED`, 8, in `tools/validation.gd`).
- **The match is sparse**: about a tenth of football's per-match totals. The
  density question in `docs/BACKLOG.md` is the owner's.
- **Conversion is high**: roughly a third of shots score against football's
  tenth. Part is the compressed match's scoring fit, which is the format; part
  is a defence still being built.
- **The middle third holds about 70% of touches**, the final third about 17%.
- **The side stands about 9 m off its own shape** and spreads over 7 of 15 grid
  cells where a side spread properly uses 8 or 9 (`diagnose`, `The clump`,
  `Holding the shape`).
- **Headed attempts are a fifth of football's** (BACKLOG 29).
- **Squad quality shows in ball control, not in chance creation.** Whether the
  better side looks better is the owner's to check:
  `match_view_3d.QUALITY_LADDER` walks 0.6 v 0.6, 1.0 v 1.0 and 1.0 v 0.6.

## Checks without the eye

`./run.sh scenario --checks`, `./run.sh pose-audit` and `diagnose`'s "Moments
to watch" (`docs/DIAGNOSTICS.md`). What they found is in `docs/BACKLOG.md`.
Held scenario checks all pass, and the pose audit passes on seeds 3, 7 and 11.

## Waiting on the owner's eye

- Phase 6's exit.
- Every animation change, in a match rather than the study.
- The figure (`./run.sh parade --seed N`): whether a leg at 0.26 of height reads
  as a stride from the match camera, and whether kit trim should be ink — 
  `contrast_for` gives a light shirt black collar, cuffs and hoops, which reads
  as the outline the eighth amendment removed. The owner's references trim in
  white.
- Crease shading's frame cost is unmeasured: `./run.sh perf --profile`, switch
  `SimCharacterBuilder.add_crease_shading`.
- Scenario rows after the block: `shot-edge` carries into two centre-backs
  instead of shooting; `volley` takes it down and carries; `1v1-angle` ends
  `lost` about 78%. Is the feint readable as a feint?

## What every figure here is worth

**Measure at `clock_rate` 10, and nowhere else.** The nine-minute match is the
match the player gets, so it is what the numbers are tuned to. The scoring fit
runs at about 0.68 strength there and is the format, not inflation. **Do not run
`--clock-rate 1`**: a figure from it describes a match nobody plays. Use
`--urgency U` when the fit itself is the question.

The clock rate changes scoring and almost nothing else: a cross offered 11.7%
against 11.7% of chains, a through ball 53.5% against 59.1%, the ball out of
play 1.4% against 1.6% (n=20 against n=10 at real time).
