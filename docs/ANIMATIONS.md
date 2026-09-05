# Animation improvements

Working list, started 2026-09-05. Keep this file current across sessions.
An implementation is not visually accepted until the owner has watched it.

## Watching the changes

Run `./run.sh animation-study` for close-up, repeating animation samples at
quarter speed. `./run.sh animation-study --group 4` starts on a particular group.

| Key | Action |
|---|---|
| 1–9 | Select a group |
| N | Next group |
| R | Replay the current group |
| Space | Pause/resume |
| [ / ] | Slower/faster |
| , / . | Pause and step backward/forward one simulation tick |
| F / F11 | Toggle fullscreen |
| Escape | Close |

The groups show:

1. Acceleration, braking, backpedalling, a stationary turn and side steps.
2. Pass cushioning and moving dribble touches, on each foot.
3. Shielding with an opponent on either side, then tackles on each foot.
4. A header, a jump, landing compression, falling and getting up.
5. Low/high catches and volleys on each foot.
6. Left/right sharp cuts, then gentle running curves for comparison.
7. First driving steps in both directions, then jockey-to-chase transitions.
8. Underfoot contact and release on each foot, then chest absorption and a step after the drop.
9. A compact poke, a stretching lunge, then slides and seated recovery on each side.

These are controlled snapshots fed through the match's actual animation and
contact solvers. Each group loops after eight simulated seconds, with captions
at each sample change. They show the implemented poses; live football decisions
and collision outcomes still need review in a match. The original `./run.sh
study` remains the repeatable live pass example.

The samples live in `presentation/animation_study.gd`. The original five groups were sampled in the real view headlessly, including
group selection and stepping; the underlying match stayed at tick zero throughout.
Groups 8–9 were checked by compiling; visual review is pending.

## Order of work

1. Grounded locomotion, braking and turning (actions 1–5).
2. Dribbling and first touches (6–9).
3. Tackles, shielding and collisions (15–20).
4. Headers, landings, falls and getting up (13–14, 20–21).
5. Keeper actions and delivery variants (10–12, 22–25).

Idle movement and reactions (26) follow these five groups.

## Actions

| # | Action | Improvement | Status |
|---|---|---|---|
| 1 | Walking, jogging and sprinting | Anchor each supporting boot while the hips move over it. Keep the speed/leg-length cadence; make push-off and sprint flight clearer. | First pass; needs visual review |
| 2 | Starting and accelerating | Lower the body, lean into movement and push from a supporting leg. Short driving steps grow with speed. | Driving-step samples visually accepted; match review pending |
| 3 | Stopping | Brake with feet ahead of the hips, absorb momentum with bent knees and finish with a settling step. Scale to deceleration. | First pass; needs visual review |
| 4 | Turning and changing direction | Plant, lower the hips, rotate and push away. Distinguish a running curve, sharp cut and stationary pivot. | Cut/curve samples visually accepted; match review pending |
| 5 | Sideways movement, jockeying and backpedalling | Lower stance, lateral pushes and short uncrossed jockeying steps. Turn the hips when breaking into a chase. | Chase samples visually accepted; match review pending |
| 6 | Dribbling | Compact foot movement at each real touch, short under pressure and longer at speed. Blend the touching leg back into the stride. | First pass; needs visual review |
| 7 | Receiving a ground pass | Reach before arrival, withdraw the boot to cushion, and orient the hips and foot toward the intended first touch. Step after the ball. | Receiving samples visually accepted; match review pending |
| 8 | Stopping or holding the ball underfoot | Solve sole–ball and support-foot–turf contact. Transfer weight to the standing leg and release with a visible roll or push. | Sole/support contact and rolling release added; needs visual review |
| 9 | Chest control | Prepare before arrival, meet the ball, yield through torso and knees, then follow its drop and position for the next touch. | Yield and follow-drop step added; anticipation remains |
| 10 | Shots and driven kicks | Stronger hip rotation, folded backswing and late lower-leg extension. Match the boot surface to the strike and step through recovery. | Planned |
| 11 | Chips, crosses and lofted passes | Distinct scoop, lift and wrapping follow-through shapes matched to the actual delivery. | Planned |
| 12 | Volleys | Adjust to ball height and direction, counterbalance with the torso, solve boot contact and land convincingly. | Foot contact added; variants/recovery remain |
| 13 | Headers | Approach, bend and take off before contact; drive torso and forehead through the ball, then absorb the landing. | Timing/landing pass; take-off remains |
| 14 | Jumps and aerial contests | Separate standing, running and wall jumps. Explicit take-off, flight and landing; both contestants attend to the same ball and react to actual contact. | Landing pass; anticipation/contests remain |
| 15 | Standing tackles | Plant and reach for the actual ball. Separate compact pokes and stretching lunges; recover according to win, miss or being beaten. | Compact poke/lunge added; outcome variants remain |
| 16 | Sliding tackles | Drop onto a hip, extend the appropriate leg and trail the other. Maintain turf contact while slowing, then recover from that resting pose. | Mirrored hip slide and seated recovery added; needs visual review |
| 17 | Shot blocks | Separate foot blocks, turned-body blocks and spreading lunges. React where the ball actually hits. | Planned |
| 18 | Shielding | Widen stance, put the body between opponent and ball, lean toward pressure and choose the balancing arm from the opponent's side. | Arm/lean follow nearby opponent; stance remains |
| 19 | Shoulder challenges and collisions | Coordinate both players at the same contact moment/direction. Brace, compress, displace and recover according to the simulated outcome. | Planned |
| 20 | Stumbling and falling | Follow the disturbance and remaining momentum. Try a recovery step where appropriate; distinguish forward, sideways and backward falls. | Planned |
| 21 | Getting up | Replace the reversed fall with hands bracing, knee underneath, foot planting, hips rising and a step away. Start from front, side or back. | Staged prone get-up added; contact/variants remain |
| 22 | Keeper readiness and positioning | Crouch with hands available, take adjustment steps and set before saving. Turn into a run for larger movements. | Planned |
| 23 | Keeper dives | Push from a foot and reach toward the actual interception. Separate low collapses and high extensions; land through side/shoulder and gather or recover. | Planned |
| 24 | Keeper catches and punches | Reach before contact, absorb catches through elbows/torso and drive punches through. Separate scoops, chest catches and overhead catches. | Catch absorption/height and punch landing pass; hand contact remains |
| 25 | Throw-ins and keeper distribution | Keep hand–ball contact through preparation and correct release timing. Transfer weight and follow through; separate rolls, throws and punts. | Planned |
| 26 | Idle movement and reactions | Restrained weight shifts, purposeful attention to play, and celebrations/protests/exhaustion that blend with movement and stopping steps. | Planned |

## Shared requirements

- Give actions preparation, contact and recovery timing, plus contact position
  and direction. Several current poses only start after the ball has left.
- Reuse the pass's leg contact solver where appropriate. Account for the actual
  model's proportions and limit reach rather than stretching limbs.
- Keep match outcomes and player movement authoritative in the simulation.
  Presentation contact must not drag the player or ball to fit a pose.
- Release planted feet before they become unreachable. Reset presentation
  history when seeking, rewinding or changing action.
- Show weight and intent clearly with the existing toy figures.

## Session log

### 2026-09-05 — first movement pass

Started priority 1 in `presentation/match_view_3d.gd`, building on the existing
uncommitted pass/contact work, then made a first pass in each of priorities 2–5.

Implemented:

- Supporting ankles stay at a world-space turf anchor, with a roll over the
  boot's toe at push-off. Sprint support is shorter to leave flight between
  steps. Excessive reach fades the constraint rather than stretching a leg.
- Smoothed acceleration changes torso lean and body height. Braking shortens
  the stride, brings the feet forward and bends the knees more.
- Stopped players gather their feet with a small, alternating settling step.
- Stationary turns get a stepping cadence; moving turns lower the body.
- Lateral movement gets a shorter stride and wider, lower stance, with inward
  hip swing limited. Backpedalling now reverses the fore/aft leg swing, and its
  cadence accounts for the shorter stride.
- Contact, acceleration, turn and gait history reset across replay jumps.
  Named actions release gait anchors, leaving the existing strike solver in
  charge of kicks.

Still to refine in priority 1: deliberate outside-foot selection for sharp
cuts, dedicated first driving steps, and transitions between jockeying and a
full chase. Watch normal match movement, quick stops and reversals, both travel
directions, and the transition into/out of the improved pass before tuning.

### 2026-09-05 — first passes in priorities 2–5

Added actual touch kind, tick, position and incoming/outgoing velocity to the
player's presentation observations and snapshot copies. These stay separate
from a queued kick's forecast. Repeated traps now restart from their own touch
tick even if the animation enum has not changed; headers, chest controls and
catches also receive their actual contact time/height.

- **Ball control:** dribbles use a compact nudge sized by the outgoing pace
  relative to the player, blended into the running stride. The striking boot
  meets the actual contact. Traps present the inside of the boot to the arriving
  ball and withdraw in its direction, with the other foot supporting the body.
- **Player contact:** standing tackles target the actual ball contact and plant
  the other foot. Shielding mirrors its arm and lean toward the nearby opponent;
  a small deadband prevents swapping arms when he is directly behind.
- **Recovery:** a brace/kneel/rise sequence replaces the reversed fall. Headers,
  jumps and punches compress through the knees on landing; header/jump pose
  durations now match the ordinary 0.45 s animation hold.
- **Keeper/deliveries:** catches vary their reach and crouch by contact height,
  absorb through the elbows/knees and finish at the carrying pose. Removed the
  post-contact hop. Volleys now use a short boot-contact solve and support plant.

Existing uncommitted pass/simulation work was preserved. The added simulation
fields are observations only; this pass does not change decisions, movement or
ball outcomes, and does not require new golden recordings.

Validation: `./run.sh check`, `git diff --check`, and
`./run.sh test --only windup` (55 checks passed, including successive touches,
incoming/outgoing ball observations, non-foot contacts and replay-copy isolation).
Visual acceptance is pending for all five groups.

### 2026-09-05 — shoes stretching during playback

The leg solver multiplied global bases and reused their measured scale on each
frame. Small transform errors accumulated: an isolated repeated-contact test
exceeded 1% local scale drift at frame 1,255. The solver now writes normalized
local rotations with each joint's original scale, preserving model proportions.

Regression: `godot --headless --path . --script
res://tests/test_animation_contacts.gd --log-file /tmp/footman-animation-contacts.log`.
It runs 12,000 frames without a match, including a scaled figure and an ankle
with different scale on each axis. This presentation test stays separate from
the simulation-only test runner. Also checked with `./run.sh check`.

Next session:

1. Watch the first passes in a match, including both feet, repeat touches,
   transitions into/out of passes, and replay stepping. Record specific moments
   in this file or a bookmark.
2. Add preparation before first touches and headers. This requires a reliable
   intended contact/take-off observation before contact; do not infer a touch
   merely from proximity to the ball.
3. Continue the remaining rows in priority order. Paired collision reactions,
   directional falls, keeper dive/hand targets and delivery variants are still
   planned. The new catch pose does not yet solve hands to the ball, and the
   get-up sequence does not yet constrain hands/knees to the turf.


### 2026-09-05 — outside-foot cuts

Continued priority 1. Sharp changes in travel now select the outside boot for
stance, lower the body over a bent support knee and open the arms for balance.
The torso banks into the new direction and the ordinary stride supplies the
push-off. Existing turf anchors and reach limits still govern the support foot.
A sustained bend cannot repeatedly restart the plant; gentle curves and turns
of the facing alone retain the ordinary gait. Named actions cancel the cut,
and rewinding or seeking clears its timing.

Added animation-study group 6: cuts to each side and two gentle curves. Run
`./run.sh animation-study --group 6` to review them. This reacts to observed
acceleration; it does not anticipate a future cut or change simulated movement.
Dedicated first driving steps and jockey-to-chase transitions still remain in
priority 1. First-touch/header preparation still needs a reliable intended
contact observation, as described above.

Validation: `./run.sh check`, `git diff --check`, and the presentation-only
`tests/test_animation_cuts.gd` check. The latter feeds group 6 through the actual
acceleration and cut selection code, checking opposite outside boots, one plant
per sharp cut, no cuts on gentle curves, and cancellation on actions/rewind.
Visual acceptance is pending.


### 2026-09-05 — starts, chase transitions and receiving preparation

The owner accepted the sharp-cut study samples. Continued the next three
unfinished improvements in priority order:

- **First driving steps (2):** observe rest before starting a short support
  stride. The body lowers and leans into the first steps, the elbows drive,
  and the stride lengthens as the player rises. Cadence uses the same shortened
  stride as the pose. Actions and replay jumps cancel the start.
- **Jockey to chase (5):** the snapshot now exposes the simulation's existing
  body-slaving flag. When the held look releases, the pelvis leads toward the
  run at a bounded rate and the shoulders briefly retain attention on play.
  The gait follows the presented hips; turf anchors retain their reach limits.
- **Ground-pass preparation (7):** snapshots expose a near arrival forecast
  for the designated receiver, provided he is an assigned primary chaser and
  his current run brings a low, approaching ball within boot reach. The inside
  of the boot reaches before arrival, then the actual touch supplies cushioning.
  A deflection, own touch, receding ball or whistle removes the forecast.
  This is an intended receiving attempt, not a promise of a successful touch
  or a decision about the eventual first-touch direction/foot. Headers still
  need their own preparation observation.

Watch `./run.sh animation-study --group 7` for starts and chase transitions,
and `./run.sh animation-study --group 2` for preparation and cushioning on both
feet. These three additions need visual review. The new snapshot fields are
observations only; simulation decisions and movement are unchanged.

Validation: `./run.sh check`, `git diff --check`, `./run.sh test --only windup`
(65 checks passed), and `tests/test_animation_cuts.gd` (zero failures, now also
covering start/cancellation and bounded chase orientation). Receiver checks
cover named intent, arrival direction, cancellation and replay-copy isolation.
No golden re-recording was needed.


### 2026-09-05 — sole control, chest absorption and tackle variants

The owner accepted the latest animation changes: first driving steps, chase
transitions and receiving preparation. Match review remains pending. Continued
four actions in priority order (8, 9, 15, 16):

- **Underfoot control (8):** the rig's measured sole meets the top of the drawn
  ball, with the other boot planted on the turf. The target follows the actual
  ball, tips the boot as it rolls away and releases to the grass as reach runs
  out. Removed the invented oscillating roll. Neither ball nor player travel
  changes to fit the contact.
- **Chest control (9):** contact starts with the chest presented; the torso and
  knees yield afterwards, then the head follows the drop and one leg gathers
  for the next touch. This improves the post-contact pose. Preparation still
  needs a reliable intended chest-contact observation; ball proximity alone
  does not trigger it.
- **Standing tackles (15):** contact distance selects a compact poke or a deeper
  bent-knee lunge, latched for the action. Both feet use the existing contact
  solver, and recovery blends back into the gait. Distinct miss/beaten reactions
  remain pending an observation of those attempts and outcomes.
- **Sliding tackles (16):** the selected leg extends, the other folds and trails,
  and the body lowers onto that hip. Mesh bounds keep the figure above the local
  turf while simulated travel supplies the slide. On release into locomotion or
  getting up, the player gathers from the same seated side before rising. Named
  interruptions cancel this recovery; replay jumps clear its history. Hand and
  hip surface contact are not individually constrained yet.

Review with `./run.sh animation-study --group 8` for sole/chest control and
`./run.sh animation-study --group 9` for pokes, lunges and slides. Keys 1–9 select
all groups; the new slide samples also supply recovery timing for backward
stepping. These four additions need visual review.

Validation: `./run.sh check` and `git diff --check`. Changes are in presentation,
study samples and documentation; no simulation behaviour or golden recordings
changed in this session.


### 2026-09-05 — lower underfoot contact

Reduced the drawn ball from 2.0× to 1.8× real size (44 cm to 39.6 cm diameter).
The holding sole may overlap its top by 3.5 cm, lowering the full-contact target
by 7.9 cm overall. This addresses the raised-knee pose on the oversized ball.
Simulation ball size and physics are unchanged. Review group 8 and ball
readability in the match; visual acceptance is pending.

Validation: `./run.sh check` and `git diff --check`.


### 2026-09-05 — lower the holding foot further

The owner still found the foot too high. Increased sole overlap from 3.5 cm to
10 cm, lowering the contact target another 6.5 cm. Reduced the starting pose's
thigh lift and kept its boot level, including in previews without a ball target.
The ball remains at 1.8× real size. Visual review is pending in group 8.

Validation: `./run.sh check` and `git diff --check`.


### 2026-09-05 — smaller ball and much lower holding pose

The owner requested a more drastic reduction. Reduced the drawn ball from
1.8× to 1.4× real size (39.6 cm to 30.8 cm diameter). The holding sole now targets
the ball's centre height, allowing deliberate overlap. On level turf this lowers
the full-contact sole target from 29.6 cm to 15.4 cm. Reduced the starting thigh
lift again and kept the boot level. Simulation size and physics are unchanged.
Review group 8 and the smaller ball in a match; visual acceptance is pending.

Validation: `./run.sh check` and `git diff --check`.


### 2026-09-05 — ball size adjusted to 1.6×

At the owner's request, increased the drawn ball from 1.4× to 1.6× real size
(35.2 cm diameter). The sole still targets the ball's centre, now 17.6 cm above
level turf. Earlier display sizes were 2.0×, then 1.8×, then 1.4×.

Validation: `./run.sh check` and `git diff --check`.
