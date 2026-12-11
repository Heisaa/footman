class_name SimPlayer
extends RefCounted
## A player in the simulation. Not a scene-tree node, not a physics body: a
## kinematic point with a capsule used only for soft separation (PLAN.md §3.2).

## How far sideways a player will let a change of direction carry him, in metres,
## before he would rather shed the speed and turn tighter.
##
## This and `TURN_GRIP` between them replaced a floor on the speed carried
## through a hairpin, which could not be made to work at any value. The floor was
## a function of the angle *still to be turned*, and it therefore gave the pace
## back as the turn progressed: measured tick by tick, a man reversing braked from
## 6.8 m/s to 3.5 and then began accelerating again thirty-five degrees into the
## turn, because at that point the remaining angle had released forty per cent of
## his speed budget. He came out of a 180 faster than he went in, having drawn a
## circle three and a half metres across, and lowering the floor from 0.3 to 0.08
## barely moved it -- the floor was never what he was sitting on.
##
## The honest constraint is not an angle at all, it is the ground the turn costs.
## An arc of radius R through the angle he owes carries him R * (1 - cos theta)
## off his line, and grip fixes R at v^2 / g, so the speed that keeps that inside
## his budget is sqrt(g * L / (1 - cos theta)). It does the right thing at both
## ends without being asked: a twenty-degree correction is unrestricted, because
## the arc is nearly straight, while a full turn-round is capped near two metres a
## second however fast he arrived. And it does not release early -- at ninety
## degrees still to make, he is still held to about three -- so the shape that
## comes out is brake, pivot, go, rather than a circle run at pace.
const TURN_SWING := 1.0
## How much of a turn a player will finish before he starts driving out of it,
## in radians. Sixty degrees is about the point at which he can see where he is
## going and put his foot down.
const TURN_COMMIT := 1.05
## Below this speed a player is pivoting rather than turning, and none of the
## momentum rules above apply to him.
const TURN_PIVOT := 1.5
## Sideways acceleration a player can hold while turning, in m/s^2 -- what the
## studs will take before he is skating rather than turning.
##
## This is the constraint that makes braking matter, and without it the hairpin
## speed ceiling below could not bite however low it was set. Turning a velocity
## needs lateral acceleration of `v * omega`, so at seven metres a second the
## agility turn rate of about 2.6 rad/s was asking for 18 m/s^2 -- getting on for
## two g, sideways, from a man already running flat out. He could therefore spin
## his whole velocity vector round in half a second, which is quicker than the
## 8 m/s^2 of braking can shed the pace, so the turn finished while he was still
## travelling at speed and the path it drew was a circle three and a half metres
## across. Measured: reversing from 7 m/s swung him 3.65 m sideways and he came
## out of it faster than he went in, having never once slowed down.
##
## Capped, the order of events is the one a footballer uses. At pace he can
## barely turn at all, so the angle he still owes stays large, so the ceiling
## holds his target speed near zero and he brakes in something close to a
## straight line; as the speed comes off, `v * omega` buys a rapidly tightening
## turn, and the last ninety degrees happen almost on the spot. Plant, pivot, go.
const TURN_GRIP := 9.0
## Share of top speed a man can do without turning his hips, sideways and
## backwards alike -- and past which the body is slaved to the run. One
## constant says how fast he can shuffle and past what he must turn.
const STRAFE_SHARE := 0.5
## The slaving releases at this share of the threshold. Entry and release
## differ (INVARIANTS: `SimMovement.contest_pace`, `_press_side`) or a desired speed on
## the line flips the body every tick.
const STRAFE_RELEASE := 0.8
## Acceleration share at full reverse, linear in the angle between the drive
## and the body. Floored so a standing man can always start: the `TURN_COMMIT`
## deadlock, INVARIANTS.
const OFF_AXIS_ACCEL := 0.5
## Past this angle between the run and the hips, the gait is a shuffle rather
## than a stride: forty-five degrees, where a step across becomes a side-step.
const SHUFFLE_ANGLE := 0.79
## Hysteresis for locomotion anim states so boundary crossings and 10 Hz target
## refreshes do not chatter `anim` across adjacent gaits.
const SHUFFLE_ANGLE_EXIT := 0.65
const TURN_ANIM_ENTER := 0.35
const TURN_ANIM_EXIT := 0.18
const ANIM_MIN_DWELL := 0.15
## A turn of more than `PLANT_ANGLE` is planted, not run: he brakes to
## `PLANT_SPEED`, under `TURN_PIVOT`, on a planted foot that stops him
## `PLANT_BRAKE` times harder than braking in a run, and turns the rest on the
## spot.
const PLANT_ANGLE := 2.1
const PLANT_SPEED := 1.0
const PLANT_BRAKE := 1.5

var id := -1
var team := SimConsts.TEAM_HOME
## Formation slot this player occupies. Cached because the movement layer asks
## for it ten times a second per player.
var slot := 0
var shirt := 0
var player_name := ""
var role := SimRole.CM
var attrs := SimAttributes.new()
var is_keeper := false
## Seed for the procedural appearance (PLAN.md §9.1). The simulation never reads
## it; it travels with the player so presentation can rebuild the same face.
var appearance_seed := 0

# --- Kinematic state --------------------------------------------------------

var pos := Vector3.ZERO
var vel := Vector3.ZERO
## The body -- hips and shoulders, and the eyes with them -- in radians, as
## atan2(dir.z, dir.x). Slaved to the run unless `look_target` holds it.
var facing := 0.0
## Where the movement or decision layer wants the body pointed; INF means
## face the run. Held between recomputes like `move_target`, and cleared where
## a restart is a fact (`SimScenario.settle`, `SimSetPiece._snap_everyone`).
var look_target := Vector3.INF
## The look `SimMovement.watch_play` last wrote: his body on the play when no
## arm holds it. While `look_target` is this, it is the watch's to move.
var watch_look := Vector3.INF
## Whether the hips follow the velocity. Latched in `locomote`: slaved above
## `STRAFE_SHARE` of top speed or with no look to hold, released only below
## `STRAFE_SHARE * STRAFE_RELEASE`.
var body_slaved := true

# --- Condition --------------------------------------------------------------

var stamina := 1.0
## The legs' short-term store, beside the match's `stamina`: what a sprint
## spends and a jog gives back in seconds, not minutes. With one pool a man
## repeated full-pace sprints until the match had worn him down --
## `fatigue_factor` is 1.0 above 0.4, and a five-second sprint drained about
## 2.5% -- so a press, a recovery run and a counter never met legs that had
## just sprinted, and a high press had no cost to weigh. Drains above
## `BURST_FROM` of his top speed, emptying in `BURST_EMPTY_SECONDS` of flat
## out; refills below `BURST_REST_BELOW`, from empty in
## `BURST_REFILL_SECONDS`. Simulated seconds, not the match clock: a sprint is
## seconds of play at any `clock_rate`. `burst_factor` is what it costs.
var burst := 1.0
## The scan (`SimPerception._consider_scan`): when he may next look over his
## shoulder, which shoulder was last, and the last look's tick and direction
## (an angle, like `facing`) for anything that wants to draw it.
var next_scan_tick := 0
var scan_side := 1.0
var scan_tick := -1000
var scan_dir := 0.0
## Set to the store behind a sprint (phosphocreatine), not to a match number:
## half spent in about six seconds flat out, half back in about thirty and
## nearly all in two minutes -- linear here, so empty in twelve seconds and
## full again in ninety.
const BURST_FROM := 0.7
const BURST_EMPTY_SECONDS := 12.0
const BURST_REST_BELOW := 0.5
const BURST_REFILL_SECONDS := 90.0
## Above the knee the store costs nothing; below it top speed falls to
## `BURST_FLOOR_SPEED` and acceleration to `BURST_FLOOR_ACCEL` at empty --
## the five to ten per cent a repeated-sprint test loses. The first five
## seconds of a sprint from full are free.
const BURST_KNEE := 0.6
const BURST_FLOOR_SPEED := 0.88
const BURST_FLOOR_ACCEL := 0.8
## The match's clock rate, copied here by `SimMatch.setup`.
##
## Fatigue is the one physical quantity that is denominated in match time rather
## than in seconds. Everything else a player does — how fast he accelerates, how
## sharply he turns, how far the ball goes — is a fact about a body and must not
## know the clock is compressed. Tiredness is a fact about a *match*: "he has
## nothing left after eighty minutes" has to stay true when eighty minutes is
## two and a half minutes of football, or a compressed match has no fatigue arc
## at all and substitutions stop meaning anything. Drain, recovery and the
## per-action cost all scale together, so the stamina a given workload settles
## at is unchanged and only the time taken to get there compresses.
var clock_rate := 1.0
## Match sharpness and morale come from the world layer and scale output
## slightly. 1.0 is neutral.
var sharpness := 1.0
var morale := 0.5

# --- Per-tick intent, written by the movement and decision layers ------------

var desired_vel := Vector3.ZERO
## Where the movement layer last decided this player should be, and how fast
## they are willing to get there. Recomputed on the off-ball cadence and held
## between recomputes.
var move_target := Vector3.ZERO
## How fast that target travels with his side's shape, and the tick it was
## set on: zero for every errand not held off it.
var move_target_vel := Vector3.ZERO
var move_target_tick := 0
var move_speed_cap := INF
## The pace he should still have when he gets there, m/s along his way to
## it: a man running onto a ball rolling away from him meets it at its pace
## (`SimMovement.run_onto`). Zero is a spot he settles on.
var move_arrive := 0.0
## How close counts as "there". Wider for shape-holding than for chasing.
var move_deadband := 0.4
## Set when the movement layer has this player timing a run in behind. Such a
## run has to be made precisely -- a striker who is four metres short of the
## shoulder is not making a run, they are standing still.
var making_run := false
## How far on each of the adjustments made to his station with the ball is, 0
## to 1, and the tick it was last asked, by `SimShape.Gate`.
var gate_on := PackedFloat32Array([0.0, 0.0, 0.0])
var gate_tick := PackedInt32Array([-100000, -100000, -100000])
## Which arm of `SimMovement.recompute_target` last decided where this player
## should be: a `SimMovement.Errand`. Written by the ladder itself as it goes,
## rather than worked out afterwards from the target, because a second function
## that infers the arm is a model of the first and drifts from it. Read by
## nothing in `sim/` -- it is there so the diagnostics can say which errand
## takes a side out of its shape.
var errand := 0
## Cached gradient-ascent offset and the tick it was computed on. The value
## field is a 5 Hz quantity (PLAN.md §2.5); recomputing it on the 10 Hz movement
## cadence was doing the work twice.
var value_offset := Vector3.ZERO
var value_offset_tick := -1000
var touch_cooldown := 0.0
## When his current spell on the ball began, and how many seconds of flight he
## had to read the incoming ball before it arrived. Stamped by `SimTouch.apply`
## at the first touch of a spell; `SimDecision.readiness` sums them into "has
## he had time to orient, decide, and set himself" (DECISIONS.md, "Waiting is a
## first-class option").
var spell_start_tick := -1
var spell_prep_seconds := 0.0
## Tick at which this player last won the ball back from the opposition. For a
## second or two afterwards his priority is to secure it rather than to advance
## it; `SimPossessionValue.regain_urgency` reads it and decays it.
var regain_tick := -100000
## The tick the ball came into his view, or -1 while it is behind him. Stamped
## by `SimDuel.resolve_contacts`, which lets him play a ball he did not see
## struck only a reaction after this.
var ball_seen_tick := -1
## Tick at which the ball was last taken off this player by an opponent. Read by
## the chase assignment: a man who has just been beaten is not the one who
## should be leading the press back.
var dispossessed_tick := -100000
## The block: a body thrown at a shot. Committed once by
## `SimDuel.commit_blocks`, on the shooter's plant when there is one and at
## the strike when there is not -- the lunge runs to `block_until`, the ball
## reaches his station at `block_tick`, `block_point` is where on its line he
## throws himself, `block_since` is the tick he was committed and
## `block_shooter` the man whose strike it is for, and `block_hit` is whether
## the one roll said he gets something on it.
var block_until := -1
var block_tick := -1
var block_point := Vector3.ZERO
var block_since := -1
var block_shooter := -1
var block_hit := false
## The committed move: a body off its feet. Entered through `commit_move` by
## the slide (`SimDuel.commit_blocks`), the dive (`SimKeeper._dive`), the leap
## for a header (`SimAerial._leap`) and the fall (`SimReferee.award_foul`).
## `locomote` reads it before any steering: in the air the body keeps the
## velocity it left the ground with, on the ground it slides one way and slows
## at `SLIDE_DECEL`, and nothing turns it until it is over. It is released
## into `recovery_ticks`, the floor. `docs/THE_FOOTBALL.md` 52.
var commit_ticks := 0
var commit_airborne := false
## The getting up: the last `rise_ticks` of `recovery_ticks` are him on his
## way to his feet (`SimKeeper._dive`), zero for a body that rises at once.
var rise_ticks := 0
## On his feet: approach the strike spot, then brake over the supporting leg.
var commit_planted := false
var plant_ticks := 0
var plant_target := Vector3.INF
## A short push out of a standing strike, using ordinary acceleration.
var follow_through_ticks := 0
var follow_through_vel := Vector3.ZERO
## Contact facts retained after the strike for the view's follow-through.
var anim_plant_tick := -1
var anim_contact := Vector3.INF
var anim_strike_line := Vector3.ZERO
var anim_sidefoot := false
## Where the keeper's dive meets the ball's line, for the view.
var anim_dive_at := Vector3.INF
## A keeper's misjudgement of where to stand: across the line from his goal
## to the ball and along it, in metres (`SimKeeper.honest_station`).
var station_error := Vector2.ZERO
## His last read of how deep to stand (`SimKeeper._best_depth`): the depth,
## the ball it was read for and the tick.
var station_depth := 0.0
var station_depth_ball := Vector3.INF
var station_depth_tick := -1000
## The last body contact, for the view: its tick and the direction from him
## to the man he met (a contest won or lost, a foul given or suffered).
var anim_bump_tick := -1000
var anim_bump_from := Vector3.ZERO
## `SimTouch.StrikeStyle` of the queued or last strike, for the view.
var anim_strike_style := 0
## Observations for animation only; every touch, including chest and hands.
var anim_touch_kind := -1
var anim_touch_tick := -1
var anim_touch_pos := Vector3.INF
var anim_touch_in := Vector3.ZERO
var anim_touch_out := Vector3.ZERO
## And turned by the run-up: the facing he strikes with and the turn per tick
## that gets him there over the wind-up (`SimStrikeModel.windup_turn`), INF for none.
var plant_face := INF
var plant_turn := 0.0
## The planted foot: the tick his queued strike goes (`-1` for none) and the
## act it will be, `{"c": candidate, "restart": bool, "seconds": float,
## "ticks": int}`. One state for every strike with a wind-up, open play and
## restart alike; `SimExecution.tick_windups` fires it, `SimDuel` reads it as
## the backlift and `SimKeeper` sets on it. `docs/THE_FOOTBALL.md` 53.
var strike_at := -1
var strike_act := {}
## The tick of his last footed strike and the wind-up he swung before it,
## for the view's kick phase and for the keeper who watched the backlift.
var struck_tick := -100000
var struck_windup := 0.0
## The share of the swing a challenge left unswung, for the one strike it
## rushed: `SimStrikeModel.aim_sigma` and `strike_scale` read it while
## `SimExecution.fire` holds it, and it is zero otherwise.
var rushed := 0.0
## The stride, 0 to 1 over a full cycle of two steps (`SimLegs`). Advanced
## only while `SimLegs.enabled`.
var gait := 0.0
## The tick until which a ball that went through his legs is not his (`SimLegs`).
var nutmeg_until := -1
## On the floor: sliding, or down after a slide, a dive or a fall. The soft
## separation (`SimMatch._separate_players`) does not push him -- the men
## standing over him step round -- because it did, and the owner watched a
## fouled man shoved about the turf face down until he got up.
var down := false
## What a body keeps of its speed when it lands.
const LAND_KEEP := 0.35
## How fast a sliding body slows, in m/s^2.
const SLIDE_DECEL := 5.0
## How long the fall takes, the lying still after it, and the getting up. The
## view's `FALL` and `GET_UP` arcs are the fall's and the get-up's lengths; the
## fall pose holds flat through the lying. A fall is committed at no speed: he
## goes down where he is and stays there until he is up. Without the beat on
## the floor he hit the grass and rose in the same movement, a bounce.
const FALL_SECONDS := 0.6
const FLOOR_SECONDS := 0.5
const GET_UP_SECONDS := 0.6
## Escorting a dying ball over the line (`SimDefending.escort_wanted`): his
## body is between the ball and the man who wants it, and he does not touch
## it. `SimDuel.resolve_contacts` leaves him out while it is set.
var escorting := false
## Standing in a wall at a free kick (`SimSetPiece._wall_spots`): a body that
## does not lunge and does not duck, and the block model reads it as such.
var in_wall := false
## Whether this player's last touch was a settling one -- he put the ball down in
## front of himself and is not going anywhere with it until he decides again.
##
## Written by `SimDecision` and read by `SimMovement`, because the two floors
## that ask a man on the ball for more than "fast enough to arrive" -- driving at
## the space in front of him, and escaping a challenge -- are both about a man
## going somewhere, and a man who has just settled it is not. Without this he
## sprints straight past a ball he has just stopped.
var settling := false
## Whether this player's last touch was a shielded hold -- body between the
## challenger and the ball. Written by `SimDecision`, read by `SimDuel`: the
## contest for a shielded ball is the shielder's to lose, in proportion to his
## strength, and a challenge that has to come through the body is likelier to
## be a foul.
var shielding := false
## Ticks until this player next re-evaluates off-ball movement. Staggered at
## kickoff so no single tick evaluates every player.
var next_decision_tick := 0
var marking_target := -1
## The tick he last had `marking_target` as its marker.
var mark_tick := -100000
var anim := SimConsts.Anim.IDLE
var anim_hold := 0.0
## Minimum time a locomotion anim stays latched before switching to another
## locomotion state; one-shots (`play_anim`) bypass and reset it.
var anim_dwell := 0.0
## What follows when the hold runs out, or -1 for the gait. A fall is
## followed by getting up; without this the man lay flat and stood up in a frame.
var anim_next := -1
var anim_next_hold := 0.0
## The foot the last footed touch was struck with; the view poses the kick on it.
var anim_foot := SimAttributes.FOOT_RIGHT

# --- Availability -----------------------------------------------------------

var on_pitch := true
var sent_off := false
var yellow_cards := 0
## Ticks remaining before the player can act again (after a fall or a foul).
var recovery_ticks := 0

# --- Match accumulators (mirrored into telemetry) ---------------------------

var distance_run := 0.0
var touches := 0
var passes_attempted := 0
var passes_completed := 0
var shots := 0
var minutes_played := 0.0


func configure(p_id: int, p_team: int, p_role: int, p_attrs: SimAttributes, p_name: String = "") -> void:
	id = p_id
	team = p_team
	role = p_role
	attrs = p_attrs
	is_keeper = p_role == SimRole.GK
	player_name = p_name if p_name != "" else "P%d" % p_id
	refresh_caps()


## What the short-term store has left, as a share between its floor and 1.0:
## 1.0 above `BURST_KNEE`, 0.0 at empty.
func burst_left() -> float:
	return clampf(burst / BURST_KNEE, 0.0, 1.0)


## Output multiplier from fatigue: 1.0 above the knee, falling linearly to
## STAMINA_FLOOR_OUTPUT at zero stamina.
func fatigue_factor() -> float:
	if stamina >= SimConsts.STAMINA_FATIGUE_KNEE:
		return 1.0
	return lerpf(SimConsts.STAMINA_FLOOR_OUTPUT, 1.0, maxf(stamina, 0.0) / SimConsts.STAMINA_FATIGUE_KNEE)


## Derived caps, recomputed once per tick rather than on every one of the
## hundreds of arrival-time estimates that ask for them.
var _nominal_speed := 7.5
var _cap_speed := 7.5
var _cap_accel := 4.5
var _cap_decel := 8.1
## What a lost challenge takes out of a man's momentum, as a share of his own
## braking, for as long as `recovery_ticks` lasts.
##
## It was **twice** his maximum deceleration, and that is not a footballer losing
## a fifty-fifty, it is a footballer being stopped. Measured on `1v1-chased`: a
## carrier running at 3.0 m/s lost a duel, was braked to **0.0 m/s in three
## tenths of a second**, and then could not touch the ball for the 0.55-1.1 s
## cooldown `SimDuel` gives the loser -- so the ball that was still his rolled
## two metres away from a man standing still. That is "the ball runs away from
## the player" (owner, 2026-08-23), and it is not a one-on-one problem: every
## lost duel in the match does it.
##
## Off balance rather than stopped. He keeps running; what he has lost is the
## drive and the act, and the act is denied by `can_touch()` -- untouched here,
## and the anti-pinball guard `SimDuel` relies on is that cooldown rather than
## this braking. A man beaten by a feint still reads as beaten, because what
## makes him beaten is the direction he has committed to and `time_to_arrive`
## charges him for that whatever his speed.
const RECOVERY_BRAKE := 0.35

## Reaction delay before acting on new information. Constant for a match.
var reaction := 0.26
var _caps_countdown := 1


## Recomputes the per-tick derived caps. Called once per player per tick, and
## whenever attributes or condition change outside a match.
func refresh_caps() -> void:
	_nominal_speed = lerpf(SimConsts.SPEED_MIN, SimConsts.SPEED_MAX, attrs.pace)
	var f := fatigue_factor()
	var legs := burst_left()
	_cap_speed = _nominal_speed * f * sharpness * lerpf(BURST_FLOOR_SPEED, 1.0, legs)
	_cap_accel = lerpf(SimConsts.ACCEL_MIN, SimConsts.ACCEL_MAX, attrs.acceleration) * f \
		* lerpf(BURST_FLOOR_ACCEL, 1.0, legs)
	_cap_decel = lerpf(SimConsts.DECEL_MIN, SimConsts.DECEL_MAX, attrs.acceleration) * f
	reaction = lerpf(0.36, 0.16, attrs.awareness)


func nominal_max_speed() -> float:
	return _nominal_speed


func max_speed() -> float:
	return _cap_speed


## Acceleration off the mark. See `accel_at` for what is left of it at speed.
func max_accel() -> float:
	return _cap_accel


## Acceleration available at `speed`: the off-the-mark figure, falling
## linearly to nothing at top speed. `SimValueField.time_to_arrive` and
## `reach_in` solve this same law; change one and change the other.
func accel_at(speed: float) -> float:
	return _cap_accel * clampf(1.0 - speed / maxf(_cap_speed, 0.1), 0.0, 1.0)


func max_decel() -> float:
	return _cap_decel


## Turn rate falls off with speed. This single line is why fast players overrun
## the ball and why a sharp change of direction beats a quicker opponent
## (PLAN.md §3.2) -- do not simplify it away.
func turn_rate(speed: float) -> float:
	var base: float = SimConsts.TURN_BASE * lerpf(0.8, 1.25, attrs.agility)
	return base / (1.0 + speed * SimConsts.TURN_SPEED_FALLOFF)


func heading_dir() -> Vector3:
	return Vector3(cos(facing), 0.0, sin(facing))


func speed() -> float:
	return vel.length()


## Sets the intent for this tick: run toward `target` at up to `speed_cap`.
##
## `deadband` is the radius inside which the player is close enough and simply
## stops. Without it, players chase a target that moves every time the ball does
## and never stop running.
## `steer_to` toward a target that travels at `with`: he moves with it, and
## closes the gap on top. Inside the deadband he keeps its pace rather than
## stopping, which is a man moving with his shape and not after it.
func steer_with(target: Vector3, with: Vector3, speed_cap: float = INF, deadband: float = 0.4) -> void:
	steer_to(target, speed_cap, deadband)
	desired_vel += Vector3(with.x, 0.0, with.z)
	var top := max_speed()
	if desired_vel.length() > top:
		desired_vel = desired_vel.normalized() * top


## Speed ceiling whose minimum turning circle `v^2 / TURN_GRIP` passes through
## a target `(dx, dz)` at distance `dist` from current velocity `v`. Returns INF
## when stationary, slow, or nearly straight ahead.
static func turn_arc_speed(v: Vector3, dx: float, dz: float, dist: float) -> float:
	var cur_sq := v.x * v.x + v.z * v.z
	if cur_sq <= TURN_PIVOT * TURN_PIVOT or dist <= 1e-4:
		return INF
	var cur_s := sqrt(cur_sq)
	var dot := clampf((v.x * dx + v.z * dz) / (cur_s * dist), -1.0, 1.0)
	var sin_eff := 1.0 if dot <= 0.0 else sqrt(maxf(1.0 - dot * dot, 0.0))
	if sin_eff <= 0.05:
		return INF
	return sqrt(TURN_GRIP * dist / (2.0 * sin_eff))


## `arrive` is the pace he should still have at the target, along his way
## to it (`move_arrive`): he eases to that and not to a stop, and inside the
## deadband he keeps it.
func steer_to(target: Vector3, speed_cap: float = INF, deadband: float = 0.4, arrive: float = 0.0) -> void:
	var dx := target.x - pos.x
	var dz := target.z - pos.z
	var dist := sqrt(dx * dx + dz * dz)
	var cap: float = minf(speed_cap, max_speed())
	arrive = clampf(arrive, 0.0, cap)
	if dist < deadband:
		desired_vel = Vector3.ZERO
		var going := Vector3(vel.x, 0.0, vel.z)
		if arrive > 0.0 and going.length_squared() > 0.01:
			desired_vel = going.normalized() * arrive
		return
	# Approach at the pace he can still stop from, `sqrt(2 a d)` for the ground
	# left, so he settles onto a spot instead of overrunning it and coming
	# back. It was a fixed ease-off over the last 1.6 m, which the old brakes
	# could honour from a sprint and the real ones cannot: with braking cut to
	# 5.5-8 m/s^2 and that band kept, mean speed over a match rose from 2.09
	# to 2.63 m/s, all of it men running past their spots. The floor keeps him
	# walking the last stride rather than creeping.
	var room: float = maxf(dist - deadband, 0.0)
	var wanted: float = clampf(sqrt(arrive * arrive + 2.0 * max_decel() * room), maxf(cap * 0.15, arrive), cap)
	var arc_cap := turn_arc_speed(vel, dx, dz, dist)
	if arc_cap < wanted:
		wanted = maxf(arc_cap, cap * 0.15)
	var scale := wanted / dist
	desired_vel = Vector3(dx * scale, 0.0, dz * scale)


## Throws the body: `v` for `seconds`, in the air or along the ground, and
## then `down_seconds` on the floor. No steering reaches him until he is up.
## `planted` keeps the incoming velocity and approaches the caller's
## `plant_target`, braking for the last `plant_seconds`. The hips turn onto
## `plant_face`; there is no floor time or recovery afterwards.
func commit_move(v: Vector3, seconds: float, airborne: bool, down_seconds: float, planted := false,
		plant_seconds := 0.0) -> void:
	commit_ticks = maxi(int(ceil(seconds * float(SimConsts.TICK_HZ))), 1)
	commit_airborne = airborne
	commit_planted = planted
	rise_ticks = 0
	plant_ticks = mini(int(round(plant_seconds * float(SimConsts.TICK_HZ))), commit_ticks) if planted else 0
	plant_face = INF
	plant_turn = 0.0
	plant_target = Vector3.INF
	follow_through_ticks = 0
	down = not airborne and not planted
	if not planted:
		vel = Vector3(v.x, 0.0, v.z)
	desired_vel = Vector3.ZERO
	look_target = Vector3.INF
	body_slaved = true
	if planted:
		return
	# A slide goes feet first; a body in the air keeps the hips it left with.
	if not airborne and vel.length_squared() > 1e-4:
		facing = atan2(vel.z, vel.x)
	recovery_ticks = maxi(recovery_ticks, commit_ticks + int(round(down_seconds * float(SimConsts.TICK_HZ))))


## On his feet, whatever he had been thrown into: the slide, the fall and the
## floor time are over, and so is the pose that went with them. For a cut,
## where the time he was down has passed off screen (`SimSetPiece`).
func stand_up() -> void:
	if commit_ticks <= 0 and recovery_ticks <= 0 and not down:
		return
	commit_ticks = 0
	commit_airborne = false
	commit_planted = false
	plant_ticks = 0
	plant_face = INF
	plant_turn = 0.0
	follow_through_ticks = 0
	recovery_ticks = 0
	rise_ticks = 0
	down = false
	anim = SimConsts.Anim.IDLE
	anim_hold = 0.0
	anim_next = -1
	anim_dwell = 0.0


## Integrates locomotion for one step. Turn-rate limiting comes first, so a
## player cannot instantly reverse at speed.
func locomote(dt: float) -> void:
	# Stamina moves slowly, so the derived caps do not need recomputing sixty
	# times a second. Staggered by id so the cost is spread across ticks.
	_caps_countdown -= 1
	if _caps_countdown <= 0:
		_caps_countdown = 6
		refresh_caps()
	if commit_ticks > 0:
		# Off his feet: the move he committed to, and nothing he is asked.
		commit_ticks -= 1
		recovery_ticks = maxi(recovery_ticks - 1, 0)
		_tick_anim_hold()
		if not commit_airborne and not commit_planted:
			vel = vel.move_toward(Vector3.ZERO, SLIDE_DECEL * dt)
		elif commit_planted:
			_step_plant(dt)
			# The run-up turns the hips onto the line, the turn the price read.
			if plant_face != INF:
				var owed: float = angle_difference(facing, plant_face)
				facing = plant_face if absf(owed) <= absf(plant_turn) + 1e-6 else facing + plant_turn
		pos += vel * dt
		distance_run += vel.length() * dt
		# Locomotion runs before contacts. Keep the plant through the strike
		# tick itself; fire (or cancellation) is what releases a queued kick.
		if commit_ticks == 0 and commit_planted and strike_at >= 0:
			commit_ticks = 1
		if commit_ticks == 0:
			if commit_airborne:
				vel *= LAND_KEEP
			commit_planted = false
			plant_ticks = 0
			plant_face = INF
			plant_turn = 0.0
			# Landed on the floor if there is floor time left, on his feet if not.
			down = recovery_ticks > 0
		if touch_cooldown > 0.0:
			touch_cooldown = maxf(0.0, touch_cooldown - dt)
		return
	if follow_through_ticks > 0:
		follow_through_ticks -= 1
		desired_vel = follow_through_vel
	if recovery_ticks > 0:
		recovery_ticks -= 1
		# On the floor he slows as a slide does, not as a man on his feet
		# braking (`SimKeeper.get_up`): landed from a dive at that he skidded a
		# metre and a half on his side.
		var brake: float = SLIDE_DECEL if down and SimKeeper.get_up else max_decel() * RECOVERY_BRAKE
		vel = vel.move_toward(Vector3.ZERO, brake * dt)
		pos += vel * dt
		if recovery_ticks == 0:
			down = false
		_tick_anim_hold()
		if touch_cooldown > 0.0:
			touch_cooldown = maxf(0.0, touch_cooldown - dt)
		return

	# Hand-rolled 2D rotation. Vector3.rotated() builds a Basis, which is far
	# too much machinery for twenty-two players sixty times a second.
	var cur_speed := sqrt(vel.x * vel.x + vel.z * vel.z)
	var looking := not is_inf(look_target.x)
	if cur_speed < 0.02 and desired_vel.x == 0.0 and desired_vel.z == 0.0:
		# Standing still and asked to stay there. Half the squad is in this
		# state at any moment, so it is worth the early exit. The receiver
		# waiting for the ball is this man, and his body still turns.
		vel = Vector3.ZERO
		if looking:
			body_slaved = false
			_turn_body(0.0, dt)
		_update_stamina(dt, 0.0)
		_update_anim(0.0, false)
		if touch_cooldown > 0.0:
			touch_cooldown = maxf(0.0, touch_cooldown - dt)
		return
	var desired_speed := sqrt(desired_vel.x * desired_vel.x + desired_vel.z * desired_vel.z)
	# The body: slaved to the run, or held on the look. Latched, because a
	# desired speed on the threshold would otherwise flip it every tick, and
	# a chase is never slowed by a look -- the sprint takes the hips with it.
	if not looking or desired_speed > max_speed() * STRAFE_SHARE:
		body_slaved = true
	elif desired_speed < max_speed() * STRAFE_SHARE * STRAFE_RELEASE:
		body_slaved = false
	var want_x := 0.0
	var want_z := 0.0
	if desired_speed > 1e-4:
		want_x = desired_vel.x / desired_speed
		want_z = desired_vel.z / desired_speed
	var dir_x := 0.0
	var dir_z := 0.0
	if cur_speed > 0.05:
		dir_x = vel.x / cur_speed
		dir_z = vel.z / cur_speed
	elif body_slaved or desired_speed <= 1e-4:
		dir_x = cos(facing)
		dir_z = sin(facing)
	else:
		# A standing man with his hips held steps off in any direction: the
		# side-step is what a held body is for.
		dir_x = want_x
		dir_z = want_z
	if desired_speed <= 1e-4:
		want_x = dir_x
		want_z = dir_z

	# Signed angle from current heading to desired heading, about +Y.
	var cross := dir_x * want_z - dir_z * want_x
	var dot: float = clampf(dir_x * want_x + dir_z * want_z, -1.0, 1.0)
	var turn_needed := atan2(cross, dot)
	# What his body will do, and then what the ground will let him do with it.
	var max_turn: float = minf(turn_rate(cur_speed), TURN_GRIP / maxf(cur_speed, 0.35)) * dt
	var applied_turn: float = clampf(turn_needed, -max_turn, max_turn)
	var ca := cos(applied_turn)
	var sa := sin(applied_turn)
	var new_dir := Vector3(dir_x * ca - dir_z * sa, 0.0, dir_x * sa + dir_z * ca)

	# A player cannot hold top speed through a hairpin: the sharper the turn still
	# to be made, the lower the speed he can carry. Priced as the sideways ground
	# the turn would cost him at this pace -- see `TURN_SWING`.
	var swing := 1.0 - cos(turn_needed)
	var speed_ceiling := max_speed()
	if not body_slaved:
		speed_ceiling = minf(speed_ceiling, max_speed() * STRAFE_SHARE)
	if swing > 1e-3:
		speed_ceiling = minf(speed_ceiling, sqrt(TURN_GRIP * TURN_SWING / swing))
	var target_speed: float = minf(desired_speed, speed_ceiling)
	# And he does not drive out of a turn he has not finished yet. The ceiling
	# above is read off the angle still owed, so it lifts steadily as he comes
	# round, and left to itself he starts accelerating about a third of the way
	# through -- the remaining two thirds are then made at a rising speed, and
	# since grip fixes the radius at v^2/g, that is precisely how an arc widens
	# into a circle. He may still shed speed at any point; he simply may not add
	# it while he is pointing the wrong way.
	#
	# Only once he is actually travelling. A man at a standstill has no momentum
	# to fight and turns on the spot, and applying it to him deadlocks the
	# locomotion outright: he may not accelerate until he has turned, `vel` is
	# `new_dir * cur_speed` so a speed of zero cannot express a turn, and `facing`
	# is only written when he is moving -- so he stands still facing the wrong way
	# for the rest of the match. Measured with the guard missing, mean speed over
	# the whole match fell from 2.4 m/s to 0.6 and the touch count with it.
	if cur_speed > TURN_PIVOT and absf(turn_needed) > TURN_COMMIT:
		target_speed = minf(target_speed, cur_speed)
	var planted := absf(turn_needed) > PLANT_ANGLE and cur_speed > PLANT_SPEED
	if planted:
		target_speed = minf(target_speed, PLANT_SPEED)

	var run := atan2(new_dir.z, new_dir.x)
	if target_speed > cur_speed:
		var push := accel_at(cur_speed)
		if not body_slaved:
			# Driving off the hips costs him: a shuffle starts slower than a
			# stride, and a backpedal slower still.
			push *= lerpf(1.0, OFF_AXIS_ACCEL, absf(angle_difference(facing, run)) / PI)
		cur_speed = minf(target_speed, cur_speed + push * dt)
	else:
		cur_speed = maxf(target_speed, cur_speed - max_decel() * (PLANT_BRAKE if planted else 1.0) * dt)

	vel = new_dir * cur_speed
	pos += vel * dt
	pos.y = 0.0
	if body_slaved:
		if cur_speed > 0.05:
			# The velocity turned at most `max_turn`, which is inside the
			# body's own rate, so a body on the run stays on it exactly; a
			# body caught off it -- a look just released -- turns onto it at
			# the rate the hips have, rather than snapping.
			var most: float = turn_rate(cur_speed) * dt
			var owed: float = angle_difference(facing, run)
			if absf(owed) <= most:
				facing = run
			else:
				facing += clampf(owed, -most, most)
	else:
		_turn_body(cur_speed, dt)
	distance_run += cur_speed * dt

	_update_stamina(dt, cur_speed)
	var turn_thresh := TURN_ANIM_EXIT if anim == SimConsts.Anim.TURN else TURN_ANIM_ENTER
	_update_anim(cur_speed, absf(applied_turn) > max_turn * 0.9 and absf(turn_needed) > turn_thresh)

	if touch_cooldown > 0.0:
		touch_cooldown = maxf(0.0, touch_cooldown - dt)


## Turns the body toward `look_target` at the hips' rate for this pace.
func _turn_body(cur_speed: float, dt: float) -> void:
	var dx := look_target.x - pos.x
	var dz := look_target.z - pos.z
	if dx * dx + dz * dz < 0.01:
		return
	var most: float = turn_rate(cur_speed) * dt
	facing += clampf(angle_difference(facing, atan2(dz, dx)), -most, most)


## The last steps keep their incoming momentum. Arrival speed is limited by
## the ground left to brake in; an unreachable spot stays unreachable.
func _step_plant(dt: float) -> void:
	var wanted := Vector3.ZERO
	if plant_target.is_finite() and commit_ticks >= plant_ticks:
		var disp := SimConsts.horizontal(plant_target - pos)
		var distance := disp.length()
		if distance > 0.01:
			var remaining := maxf(float(commit_ticks - plant_ticks) * dt, dt)
			var pace := minf(max_speed(), distance / remaining)
			pace = minf(pace, sqrt(2.0 * max_decel() * distance))
			wanted = disp / distance * pace
	var speed := vel.length()
	var braking := wanted.dot(vel) < speed * speed
	var rate := max_decel() if braking else accel_at(speed)
	vel = vel.move_toward(wanted, rate * dt)


func _update_stamina(dt: float, cur_speed: float) -> void:
	var ratio: float = cur_speed / maxf(nominal_max_speed(), 1e-3)
	if ratio > BURST_FROM:
		burst = maxf(0.0, burst - dt / BURST_EMPTY_SECONDS * (ratio - BURST_FROM) / (1.0 - BURST_FROM))
	elif ratio < BURST_REST_BELOW:
		burst = minf(1.0, burst + dt / BURST_REFILL_SECONDS)
	# Endurance scales the drain; a high work rate means a player chooses to run
	# more, which the movement layer expresses, not this function.
	var endurance: float = lerpf(1.4, 0.7, attrs.stamina)
	# Match time, not wall time: see `clock_rate` above.
	var elapsed := dt * clock_rate
	if ratio < 0.15:
		stamina = minf(1.0, stamina + SimConsts.STAMINA_RECOVERY * elapsed / maxf(endurance, 0.1))
	else:
		stamina -= (SimConsts.STAMINA_SPRINT_DRAIN * ratio * ratio + SimConsts.STAMINA_BASE_DRAIN) * elapsed * endurance
		stamina = maxf(0.0, stamina)


## Charges the per-action stamina cost of a touch, a tackle or a jump.
##
## Scaled by the clock rate for the same reason the drain is: a compressed match
## contains proportionally fewer actions, so an unscaled cost would leave a side
## as fresh at full time as it was at kick-off.
func spend_action(cost_scale: float = 1.0) -> void:
	var cost := SimConsts.STAMINA_ACTION_COST * cost_scale * clock_rate * lerpf(1.4, 0.7, attrs.stamina)
	stamina = maxf(0.0, stamina - cost)


## Runs the one-shot's clock down, and starts the follow-on when it is out.
## True while one is playing. Ticked on the floor and in the air too: it was
## not, so a fall's hold began when the man was already up, and the owner
## watched him run off drawn flat on the grass, turning as he went.
func _tick_anim_hold() -> bool:
	if anim_hold > 0.0:
		anim_hold -= SimConsts.DT
		return true
	if anim_next >= 0:
		anim = anim_next
		anim_hold = anim_next_hold
		anim_dwell = 0.0
		anim_next = -1
		return true
	return false


static func _is_locomotion_anim(a: int) -> bool:
	return a == SimConsts.Anim.IDLE or a == SimConsts.Anim.JOG \
		or a == SimConsts.Anim.RUN or a == SimConsts.Anim.SPRINT \
		or a == SimConsts.Anim.TURN or a == SimConsts.Anim.SHUFFLE \
		or a == SimConsts.Anim.EXHAUSTED


func _update_anim(cur_speed: float, turning: bool) -> void:
	if _tick_anim_hold():
		return
	if anim_dwell > 0.0:
		anim_dwell = maxf(0.0, anim_dwell - SimConsts.DT)
	var nominal := nominal_max_speed()
	var exhausted_now := (stamina < 0.22 and cur_speed < 1.35) if anim == SimConsts.Anim.EXHAUSTED \
		else (stamina < 0.18 and cur_speed < 1.0)
	var turn_speed_cut := nominal * (0.34 if anim == SimConsts.Anim.TURN else 0.4)
	var idle_cut := 0.55 if anim == SimConsts.Anim.IDLE else 0.4
	var shuffle_cut := SHUFFLE_ANGLE_EXIT if anim == SimConsts.Anim.SHUFFLE else SHUFFLE_ANGLE
	var jog_cut := nominal * (0.49 if anim == SimConsts.Anim.JOG else (0.41 if anim == SimConsts.Anim.RUN else 0.45))
	var run_cut := nominal * (0.84 if anim == SimConsts.Anim.RUN else (0.76 if anim == SimConsts.Anim.SPRINT else 0.8))
	var wanted: int
	if exhausted_now:
		wanted = SimConsts.Anim.EXHAUSTED
	elif turning and cur_speed > turn_speed_cut:
		wanted = SimConsts.Anim.TURN
	elif cur_speed < idle_cut:
		wanted = SimConsts.Anim.IDLE
	elif absf(angle_difference(facing, atan2(vel.z, vel.x))) > shuffle_cut:
		wanted = SimConsts.Anim.SHUFFLE
	elif cur_speed < jog_cut:
		wanted = SimConsts.Anim.JOG
	elif cur_speed < run_cut:
		wanted = SimConsts.Anim.RUN
	else:
		wanted = SimConsts.Anim.SPRINT
	if wanted == anim:
		return
	if _is_locomotion_anim(anim) and anim_dwell > 0.0:
		return
	anim = wanted
	anim_dwell = ANIM_MIN_DWELL


## Plays a one-shot animation for `hold` seconds, then `then` for `then_hold`
## if given; the sim never reads it back.
func play_anim(which: int, hold: float = 0.25, then: int = -1, then_hold: float = 0.0) -> void:
	anim = which
	anim_hold = hold
	anim_dwell = 0.0
	anim_next = then
	anim_next_hold = then_hold


## Plays `which` now, or after the one already playing if there is one: a
## fouler mid-slide finishes the slide before he appeals.
func queue_anim(which: int, hold: float) -> void:
	if anim_hold > 0.0:
		anim_next = which
		anim_next_hold = hold
	else:
		play_anim(which, hold)


func touch_cooldown_length() -> float:
	return lerpf(SimConsts.TOUCH_COOLDOWN_BASE, SimConsts.TOUCH_COOLDOWN_MIN, attrs.technique)


func can_touch() -> bool:
	return touch_cooldown <= 0.0 and recovery_ticks <= 0 and on_pitch


## Horizontal distance from this player to a point.
func dist_to(p: Vector3) -> float:
	var dx := pos.x - p.x
	var dz := pos.z - p.z
	return sqrt(dx * dx + dz * dz)


func dist_sq_to(p: Vector3) -> float:
	var dx := pos.x - p.x
	var dz := pos.z - p.z
	return dx * dx + dz * dz


## How tall he stands, in metres. Set from the record (`WorldPlayer.height`)
## or drawn by `SimSquadGen`; the figure is drawn at it. What it does on the
## pitch: the body a ball runs into (`body_height`), the ball he can head and
## how high he leaps for it (`head_reach`), the aerial duel
## (`SimAerial.duel_skill`) and a keeper's reach (`reach_scale`). Before it the
## giant was a giant in his attributes and nowhere else.
var height := HEIGHT_MEAN
const HEIGHT_MEAN := 1.79
const HEIGHT_SPREAD := 0.065
const HEIGHT_MIN := 1.56
const HEIGHT_MAX := 2.04
## Keepers and centre-halves are picked for height in the first place.
const HEIGHT_TALL_ROLES := 0.05


## The body a ball can run into (`SimTouch.body_contact`).
func body_height() -> float:
	return height


## The highest ball he can head standing: `SimConsts.HEAD_REACH_HEIGHT` for a
## man of average height, his own height's difference on top of it.
func head_reach() -> float:
	return SimConsts.HEAD_REACH_HEIGHT + (height - HEIGHT_MEAN)


## His reach against the average man's, for a keeper's dive and stretch: arm
## span goes with height.
func reach_scale() -> float:
	return height / HEIGHT_MEAN


## A height for a man of `role`, the way `WorldGen` draws one.
static func draw_height(rng: SimRng, role: int) -> float:
	var mean := HEIGHT_MEAN
	if role == SimRole.GK or role == SimRole.CB:
		mean += HEIGHT_TALL_ROLES
	return clampf(rng.gauss_clamped(mean, HEIGHT_SPREAD, 2.2), HEIGHT_MIN, HEIGHT_MAX)


## Highest ball this player can reach, standing. Jumping is resolved separately
## in the header contest.
func reach_height() -> float:
	return lerpf(SimConsts.FOOT_REACH_HEIGHT, SimConsts.HEAD_REACH_HEIGHT, 0.0)
