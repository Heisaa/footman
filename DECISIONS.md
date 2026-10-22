# Decisions

Owner calls. Three sections: open `[DECIDE]` questions with the default in force,
amendments to `PLAN.md`, and where the implementation deviates from it on purpose.

The amendments are already applied to `PLAN.md` — this is the record of what
changed and why, not a second copy of the spec.

## Open questions

`PLAN.md` §12 marks these for the owner rather than silent resolution. Each has a
default so the build could continue, and none is baked in anywhere expensive.

| # | Question | Default in force | Where it lives |
|---|---|---|---|
| 1 | Squad size for the prototype phases | **Eleven-a-side throughout.** Six-a-side is supported (`--small`) and stays useful as a fast behaviour check, but the §11 bands are all specified for eleven | `SimRunner.Options.small_sided` |
| 2 | Whether your own players' attributes become fully known | **Converge to a narrow band, never to a number.** The single biggest lever against optimisation-brain | Phase 8 — not built |
| 3 | Run length: one season or up to three | **Up to three, escalating** | Phase 10 — not built |
| 4 | Whether the player can watch at 1x at all | **Both, punctuated by default.** The 1x path costs 1.5% of a frame, so there is no performance reason to withhold it | `presentation/match_view_2d.gd` |
| 5 | Injury model depth | **Not decided.** The sim tracks fatigue and a `recovery_ticks` knock-down, so either model can be built on what exists | Phase 9 |
| 6 | Whether tactical patterns are per-run unlocks or persistent progression | **Not decided.** `SimPattern` is data-driven and lives on the plan, so it can be granted from either layer | `sim/pattern.gd` |

## Amendments to the plan

**First and second: validate for speed, tune late.** The plan asked for two
hundred matches everywhere, which is five and a half hours serially, so nothing
was ever run. §11 became two layers — wide **sanity ranges** that catch structural
breakage, and the **tuning targets**, reported but advisory — and the batch sizes
were re-cut to smoke / gate / acceptance. Counts are normalised per 90 minutes, so
a short match is a legitimate measurement of a rate. §11.1.1, the **tuning
freeze**, was added: the tuning table becomes pass/fail at the end of Phase 8, not
before. Phase 4's exit criterion is the sanity ranges plus the measured cost.

**Third: rolling resistance, and wetness separated from grass length.** The owner
noticed a slow ball rolling too long. Dry resistance went to 1.0 m/s², and long
grass and wet grass were separated — they had shared one constant, so a wet pitch
*slowed* the ball. A greasy surface makes it run on; only the grass kills it. The
pass solver reads the same constant, so passing did not need re-tuning; what moved
is loose-ball behaviour.

**Fourth: entertainment is the target, realism is the texture.** The whole tuning
table is an entertainment target, and the sanity ranges are the floor that keeps
it recognisably football. Stated so that "that isn't what real football does"
stops being an argument on its own.

**Fifth: the register is the British football comic.** *Hot-Shot Hamish* and
*Mighty Mouse*, and eighties/nineties British football, as the register for
characters, naming, body language and copy (§9.7). It governs nothing in `sim/`:
a keeper carried into the net is an animation and a line in the log over a goal
the engine scored normally.

**Sixth: the match clock is compressed, so a full match is watchable.** A ninety
minute match at 1x took ninety minutes, so nobody watched one. Amended twice on
2026-08-14: the standard match is **nine minutes** (`clock_rate` 10), and that is
the default **everywhere** — sim, runner, batches, `diagnose`, the suite, the view
— because real-time games will never be run and the instruments should measure the
match the player gets. The urgency anchor stays at 30, so the standard match runs
the scoring fit at about 0.68 strength; the five fitted constants get refit at the
freeze. Measure at 10x only; `--urgency U` forces the fit on or off when the fit
itself is the question (owner, 2026-08-15, superseding real-time measurement).
`test_clock` guards the fit. Goldens are baselined at 10x.

**The pitch stays full size**, and that is the owner's call having looked at a
shrunk one: `--pitch-scale 0.65` took shots from 45 to 113 and total expected
goals only from 6.8 to 10.0. **Shrinking the pitch converts chance quality into
chance quantity and does not create expected goals.**

**Seventh: make it look like football, then tune.** The build started as "get a
simulation running, then tune it to realistic numbers". It is now "make it look
like football, ignore the numbers until it does, then tune" — the numbers are not
the goal at any point, but a description of whatever engine the behaviours
produce, fitted once at the end. The sanity ranges became a breakage detector
rather than a judgement on a change; a proposal is ordered by whether it makes the
match read as football, never by which way it moves goals per match.

**Eighth: build the attack until it overshoots, then build the defence**
(2026-08-15). Attacking behaviour has been going in against a defence missing
blocks, jockeying, cover, a box that resists and an offside trap. Balancing goals
in that state fits the attack to the absence of the defence — §11.1.1's argument
applied to a whole layer instead of a constant. So the attack is built out until
it clearly overshoots, the defensive pass follows, and the numbers meet
afterwards. `PLAN.md` §11.4 is the statement of it. The goals sanity ceiling is
**suspended for the duration** — 16 stands in for 8 as a breakage wire, and
`tools/validation.gd` keeps the settled value beside it so restoring it after the
defensive pass is one line. No tuning band was rewritten and nothing in `sim/`
changed. **The defensive pass opened 2026-09-02**; the owner closes it by eye.

### Eighth to eleventh: the figure, by reference image

Four art amendments, each made after the owner looked at the figure beside a
reference. The twelfth took the art rules out of `PLAN.md`, so these are lessons,
not law. Full text: `git show 931380d:DECISIONS.md`.

- **Eighth: smaller heads, and the register does not touch the art.** §9.7's
  comic register governs the writing and the feel, not the models: the ink
  outline, eighties collar, moustache and spectacles went on and came off again.
  Heights draw from a bell with tails and build follows height; the head scales on
  two axes; eyes and mouths are per-player, independent of the expression.
- **Ninth: the toy game and the Mii.** Hair is a shell pushed back off the skull,
  not a lump on it (a lump is a hat). Beards are gone: a blob on the jaw covers
  the mouth. The brows carry the expression. The face is hung off the eye row
  (`SimFaceAtlas.EYE_ROW`) so the eyes sit on the head's equator. Eyes about a
  quarter to a third of the head apart; pulling them in looks pinched.
- **Tenth: the toy-figure rank.** The kit trim came back — a V-neck, cuffs, sock
  hoops — because trim is how a kit is drawn, not period dressing. Hair is a shell
  plus pieces (curls, quiff, tufts, sideburns). A soft sheen on the figure only.
- **Eleventh: the vinyl reference, and the figure gets squat.** Legs 0.26 of
  height, torso 0.37, skull 0.31-0.35, wider shoulders; the three fractions sum to
  about the height. Crease shading (screen-space, unmeasured cost), the face lit
  like the head, moulded brows posed from `SimFaceAtlas.brow_pose`, eyes a quarter
  larger.

What looking found and reading the code did not:

- **A part placed at a fixed depth on a curved body floats** everywhere but the
  centre line: the face patch, the brows, the V-neck, the arms. Judge with
  `parade --turn 45 --still` and `--turn 90`, never head-on only.
- A body is an oval in plan (`TRUNK_DEPTH`) and tapers; a cylinder is plumbing.
  The shirt has to stop at about 0.37 of height or the trunk is one tube.
- Shorts are a rounded oblong in plan, built from the legs' own cylinders, or the
  legs break out of the seat on a turn.
- **Verify an edit landed before reporting it.** A string replace failed silently
  three times while other edits in the batch applied, and was reported done.

### Twelfth: the art rules come out, and the references are the specification

The owner asked for every direct rule about the look to be removed from
`PLAN.md` §9, leaving only the two in §9.5 that are not about the look — the sim
is authoritative, and legibility over realism — and §9.7's boundary. The reason
given: the art will change more than once during development, and a written rule
is a thing that has to be argued with each time.

The evidence was already in this file. Four amendments above this one are art
amendments, and every one of them was written down *after* the owner had looked
at a picture and said what was wrong with the figure beside it. The picture was
doing the work. The prose was a lagging copy, and a stale copy is worse than
none, because it argues back:

- §9.1 still said "unlit or two-band toon shading, no physically-based
  materials, roughness at maximum" long after the tenth amendment had asked for
  a soft sheen and the code had one.
- §9.1 still said "no ambient occlusion" after the eleventh amendment had
  reversed it in as many words — and the reversal was recorded and never built,
  so the document forbade the thing the project wanted and the code did neither.
- §9.3 specified six hundred to twelve hundred triangles against a built figure
  of three thousand.
- §9.3 described the head as three ellipsoids, which stopped being true when the
  figure was rebuilt out of rings.

So §9.1 is now one page saying where to look: `art/reference/`, the rank render,
the parade, and the two silhouette measuring tools. §9.3 and §9.4 are gone.
§9.2 (camera) stays as written: it is a system -- a panning position, the
elevation and the frame width solved each frame -- and not a statement about the
look. §9.6 (interface) was generalised rather than deleted, at the owner's
direction: it now says the interface is drawn in whatever look the figures
currently have, and keeps only the two lines in it that were never style -- large
hit targets, and no screen allowed to become a spreadsheet.

The §9 preamble stays too, relabelled. Sokpop, the Mii and Animal Crossing are
**inspiration and feel, and the company to keep**, not a description of what to
build; where a name there and a reference image disagree, the image wins.

**What this does not change.** The amendments above stay, as a record of what was
tried and what looking found — the moustache that read as two dots, the shorts
that were an inner tube, the hair that sat on the head like a hat. They are
lessons, not law, and none of them binds a new direction. §9.7's boundary stands
untouched: the comic register governs the writing and the feel and does not
govern the art.

### Thirteenth: the two tempos are caused, and the manager's knob comes later

The owner's first thought was to build the possession's phases (`docs/THE_FOOTBALL.md`
37) when the manager role decides tempo. Built now instead, without the knob,
on three arguments the owner accepted: the phase is caused by the ball -- a man
free between the lines, the final third, a break -- not chosen, so a manager
can only bias it once it exists; a tempo slider without the mechanism is the
dead knob 28 already measured (every prior saturated flat at ~169 passes); and
every eye-check from here to Phase 7 would otherwise be judged against a
one-tempo match. **What the manager gets later is a bias on `SimTactics.tempo`,
the centre the three phases spread around.** The spread itself is not a plan's
to set. Not tuned: the offsets and scales in `SimTempo` are first values.

### Fourteenth: no cap on interventions

§6.4 specified three tactical interventions per match plus one at half-time.
The owner removed the cap as premature: a fixed count was chosen before anyone
had played a match with the manager's hands on it. **Interventions still cost
something; what the cost is gets found by playtesting different costs.**
Accepting an assistant suggestion still costs the same as any other change.

## Design calls made during the build

**Waiting is a first-class option: an unpressured man is not rushed** (2026-08-14,
after the owner watched real football against the engine). Players need time to
orient, decide, then act, and keeping the ball a beat with no pressure on is
normal football. `scan_gain` is the dwell, `FREE_WAIT_COST` runs the wait discount
at a quarter rate for a free man, and `_apply_set_damp` is the beat. The guard all
three keep: a closed-down man still releases at once, and waiting stays a losing
game in itself.

**Width in build-up: hold the structure, and the far man is a real option**
(2026-08-14). The owner watched the defence and midfield collapse onto the
carrier, closing every lane. The direction is the reverse of five earlier failed
experiments, which pulled support *in*; this holds the shape *out*.
`BALL_PULL_Z_BUILD`, `BUILD_UP_WIDTH_MID`, a man showing into a blocked lane
stepping off it, and `SimDecision.switch_lift` guaranteeing the widest free man a shortlist
slot with the anti-hoof prior refunded for a genuine switch.

**Goals and draws are stated against a different reference from the rest of the
table.** They are set by what is fun to watch (§11.3); everything else is stated
against the sport. The band comments in `tools/validation.gd` say which is which.

**Animation is smooth, not stepped.** §10 Phase 6 asked for stepped animation and
the owner asked for smooth after watching it. `--step-fps 10` keeps the old look
available, because the two are a judgement the owner may want to make again.

**The run cycle lifts the knee and the foot.** The old one slid the feet forward
along the ground: hips swung, the knee bent a little on the wrong half of the
cycle, and nothing ever left the grass. Each leg now has an ankle pivot and the
cycle drives three joints against the hip's pendulum, with the body riding up
between footfalls and sinking over the planted foot.

**No squash and stretch.** The kick, the header's landing, the fall, the
throw, the celebration, the dive and the heave of an exhausted man all scaled
the whole figure, and the owner did not like the look. Every pose is joints and
position now; the figure keeps its shape.

**A kick is posed on the foot that struck it.** `SimStrikeModel.striking_foot` already
decided which foot every footed touch was played with; the snapshot now carries
it (`player_foot`) and the kick and the hold are mirrored onto it, so a
left-footer reads as one.

**Four acts that read wrong, fixed.** A fouled man now gets up (`GET_UP` was
posed and never played; `SimPlayer.play_anim` takes a follow-on). A parry no
longer names a kick over the keeper's dive. A punched cross is a `PUNCH`, not a
kick. A tackle from a jog is a standing lunge (`TACKLE`), and only a tackle at a
run is a slide -- the sim does not model the difference, so `SimTouch.SLIDE_SPEED`
tells the view by the pace he arrived at.

**The rest of the missing states.** A man who loses a challenge stumbles
(`STUMBLE`) or, in the air, jumps and misses (`JUMP`, which the wall plays too
when the free kick is struck). The fouler appeals (`PROTEST`, after his slide if
he was in one). A first touch is a foot raised to cushion the ball (`TRAP`), a
ball struck above the knee is a volley (`VOLLEY`), and a shielding carrier has
his arm out behind him, layered over the gait off the snapshot's
`player_shielding` rather than as a state, so his feet keep doing what the sim
says. The sim decides none of these off the pose; they are read out of what it
already knew.

**The fall is a committed move, and a man on the floor is not pushed.** The
fouled man was `recovery_ticks` on his own, braked at a third of his running
brakes and shoved clear of the fouler standing on him by the soft separation
every tick, and the owner watched him slide about the turf face down. He now
enters `SimPlayer.commit_move` like the slide and the dive, at no speed, and
`SimPlayer.down` holds separation off him until he is up -- after the fall and
the getting up at least. The one-shot's clock now runs while he is down, too:
it did not, so the fall pose began its hold when he was already up and he ran
off drawn flat. `docs/INVARIANTS.md`.

**One camera, and it pans** (§9.2 amended again, 2026-09-02). The two
penalty-area cameras are gone at the owner's direction: even the rare cut was
more than wanted. The halfway camera takes the whole match, and its elevation
comes down from 35° to 27°, and the zoom only half-compensates for range, so
the far touchline is no longer pulled in to full size.

## Deviations from the plan

**The ball has a drag crisis, which §3.1 said to ignore.** A football's boundary
layer goes turbulent around 12-15 m/s and the coefficient falls from about 0.45 to
about 0.2. A single number in the middle gets both ends wrong in the direction that
reads worst: it over-drags the shot and under-drags the floated ball.

**Stamina drain is scaled by the stamina attribute, not work rate**, which §3.2
specifies. Reading work rate as *how much a player chooses to run* and stamina as
*how well he copes* makes both do something. A one-line change if the intent was
literal.

**Set pieces snap players into position for kickoffs and penalties only.**
Everywhere else they jog in simulated time, which is what §3.5 describes.

**Chasers approach a carrier at an angle**, which §4.3 leaves implicit — and the
implicit answer, a straight line, is a tailgate. `SimMovement._recovery_point` aims
*beside* the ball, never in front of the carrier, and carries a pace allowance
because the way round is longer than the way through. The consequence is that a
carry can be ended by a defender who started behind, which is what §3.3 wanted.

**Body orientation costs accuracy on every touch that is aimed**, not only the
pass — the dribble touch and the first touch too, because the reason a pass is
harder is not a fact about passing. The shot, header, clearance and poke are left
out on purpose. Two properties are load-bearing: the penalty is charged through
`aim_sigma`, so the decision layer pays for it and a player *chooses* the option he
can see; and a man standing still pays a fixed share (`FACING_STATIC_SHARE`),
because the engine has no notion of taking a moment to turn.

**Phase ordering was compressed at the module level.** Keeper, referee and set
pieces were written earlier than §10 places them, because the match loop cannot run
without them. The *validation* order was kept.

**The compressed match is fitted to a scoreline; the real-time match is not.**
Owner's call, taken against the default ordering in `CLAUDE.md`: a match is nine
minutes of football, 540 seconds, and always will be, and it averages about 3.5
goals, 1.5-2 a side — fun, aggressive football. It is a game of its own that reads
as football, not ninety minutes compressed, so it is not measured against football
per ninety (`docs/THE_FORMAT.md`). So the compression carries the fit —
`SimMatchConfig.urgency` and the five constants that read it tune the *format*,
not the football, and they are no-ops at `clock_rate` 1. What it costs, stated
plainly: the compressed match converts about a quarter of its shots and puts four
fifths on target, against football's tenth and third. The fit is the format, and the
default clock is what is measured (`docs/STATUS.md`, "what every figure here is
worth").
