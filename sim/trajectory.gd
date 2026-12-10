class_name SimTrajectory
extends RefCounted
## Shared forward prediction of the ball's flight.
##
## Computed once per tick by the match and read by every agent (PLAN.md §3.1).
## This is both a large saving -- 22 agents would otherwise each run their own
## integrator -- and a correctness property: all agents believe the same future,
## so two defenders never disagree about where the ball will land.

var points := PackedVector3Array()
var count := 0
## Index of the first sample on the turf, or -1 if the ball never reaches the
## ground inside the horizon.
var ground_index := -1
## Where and when the ball first lands, to the tick: the sample at
## `ground_index` is up to a tick past it, and a bouncing ball is a foot on
## by then. Only while `ground_index` is not -1.
var ground_point := Vector3.ZERO
var ground_time := 0.0
## Index of the first sample outside the field of play, or -1.
var out_index := -1
## The ball as it looks: the same forecast with its sidespin taken off, and
## its struck topspin (`SimBall.dipping`), which is the flight a man reads off
## the ball he can see. A curling or dipping ball does not tell the eye where
## it is going; its line now does, and the swerve and the dip still to come are
## what a footballer has to anticipate. Recomputed every tick from the ball as it
## is, so the read corrects itself as the ball bends -- a ball read wrong off
## the boot is read right as it arrives. Filled only while it differs from
## `points` (`seen_live`): a ball in flight with a bend worth the name.
var seen := PackedVector3Array()
var seen_live := false

var _scratch := SimBall.new()

## Experiment switch: the forecast steps as the ball does. A sample is
## `SimConsts.FORECAST_DT` of the ball's life and was integrated as one step of
## that length, where the match ball takes two of `SimConsts.DT`: the same
## code at another step is another ball, lower by 0.08 m for every second it
## is in the air (5 cm at half a second, 10 at one, 0.2-0.4 m by the end of
## the horizon), landing a tick early and 0.1-0.4 m short of where the ball
## does, and nobody who read it was reading the ball (`tools/_ball_probe.gd
## --part step`). With it each sample is two of the ball's own steps, and an
## undisturbed ball is on its forecast to the bit. On since 2026-12-10; false
## is the engine before it.
static var ball_step := true


## `ball` one forecast sample on: two of the match's steps (`ball_step`),
## else one of twice the length. For anything that keeps a forecast of its
## own beside the shared one (`SimKeeper._forecast`).
static func advance(ball: SimBall, env: SimEnv) -> void:
	if ball_step:
		ball.integrate(SimConsts.DT, env)
		ball.integrate(SimConsts.DT, env)
	else:
		ball.integrate(SimConsts.FORECAST_DT, env)


func _init() -> void:
	points.resize(SimConsts.FORECAST_STEPS)
	seen.resize(SimConsts.FORECAST_STEPS)
	count = SimConsts.FORECAST_STEPS


## Re-runs the forecast from the ball's current state. Called once per tick.
func recompute(ball: SimBall, env: SimEnv, pitch: SimPitch) -> void:
	seen_live = false
	_rolling_at_frame = false
	if _try_rolling_forecast(ball, env, pitch):
		return
	_scratch.copy_state_from(ball)
	ground_index = -1
	out_index = -1
	if _rolling_at_frame:
		# Stepped for the post's sake, and still a ball on the grass now, as
		# the rolling forecast has it.
		ground_index = 0
		ground_point = ball.pos
		ground_time = 0.0
	var was_airborne := not _scratch.grounded
	for i in SimConsts.FORECAST_STEPS:
		if ball_step:
			# The first of the sample's two steps. A ball that lands in it has
			# bounced clear by the sample, so the landing is read here too.
			_scratch.integrate(SimConsts.DT, env)
			if ground_index < 0 and was_airborne and _scratch.pos.y <= SimConsts.BALL_RADIUS \
					+ env.surface_height(_scratch.pos.x, _scratch.pos.z) + 1e-3:
				ground_index = i
				ground_point = _scratch.pos
				ground_time = float(i + 1) * SimConsts.FORECAST_DT - SimConsts.DT
			was_airborne = not _scratch.grounded
			_scratch.integrate(SimConsts.DT, env)
		else:
			_scratch.integrate(SimConsts.FORECAST_DT, env)
		points[i] = _scratch.pos
		# Against the turf where it lands, as the ball itself is
		# (`SimBall.integrate`): the surface is not flat, and against y = 0 a
		# ball on the crown never landed and one near a touchline landed early.
		if ground_index < 0 and was_airborne and _scratch.pos.y <= SimConsts.BALL_RADIUS \
				+ env.surface_height(_scratch.pos.x, _scratch.pos.z) + 1e-3:
			ground_index = i
			ground_point = _scratch.pos
			ground_time = float(i + 1) * SimConsts.FORECAST_DT
		if out_index < 0 and not pitch.in_bounds(_scratch.pos):
			out_index = i
		was_airborne = not _scratch.grounded
	# Spin only moves a ball in the air (`SimBall._flight_step`), so a ball on
	# the grass looks where it goes.
	if ball.grounded:
		return
	var top_axis := Vector3.UP.cross(SimConsts.horizontal(ball.vel).normalized())
	var top := ball.spin.dot(top_axis) if ball.dipping else 0.0
	if absf(ball.spin.y) < SEEN_YAW_MIN and top < SEEN_YAW_MIN:
		return
	_scratch.copy_state_from(ball)
	_scratch.spin.y = 0.0
	if top > 0.0:
		_scratch.spin -= top_axis * top
	for i in SimConsts.FORECAST_STEPS:
		advance(_scratch, env)
		seen[i] = _scratch.pos
	seen_live = true


## Sidespin (or struck topspin) below this, in rad/s, moves a ball less than
## anyone could misread:
## the shape every shot carries (`SimStrikeModel.SHOT_CURL`) sits under it.
const SEEN_YAW_MIN := 4.0
## How much of the bend still to come a man reads into the flight, by
## `awareness`: 0 reads the ball off its line now, 1 knows exactly where it
## goes. Nobody is at either end. Starting values, unturned.
const BEND_READ_POOR := 0.35
const BEND_READ_GOOD := 0.8


## The share of the swerve still to come that `p` anticipates.
static func bend_read(p: SimPlayer) -> float:
	return lerpf(BEND_READ_POOR, BEND_READ_GOOD, clampf(p.attrs.awareness, 0.0, 1.0))


## Sample `i` as a man who reads `read` of the bend believes it: the true
## forecast when there is no bend to misread.
func at(i: int, read: float) -> Vector3:
	if not seen_live or read >= 1.0:
		return points[i]
	return seen[i].lerp(points[i], read)


## A ball rolling without slipping travels in a straight line and slows by a
## law of its pace alone, so its future is read off rather than stepped: off
## the ball rolled once (`SimBallistics.roll_curve`), or with the air off it
## (`SimBall.ground_drag`) a constant deceleration's closed form. This covers a
## large share of the match and saves the forecast's integration steps every
## tick. It does not see the slope of the grass under the ball, which over
## the horizon is worth a hand or less (`tools/_ball_probe.gd --part ground`).
var _rolling_at_frame := false


func _try_rolling_forecast(ball: SimBall, env: SimEnv, pitch: SimPitch) -> bool:
	if not ball.grounded:
		return false
	var vx := ball.vel.x
	var vz := ball.vel.z
	var speed := sqrt(vx * vx + vz * vz)
	# Only when the spin already matches the velocity: anything else is
	# sliding, and sliding needs the real integrator.
	var slip_x := vx + SimConsts.BALL_RADIUS * ball.spin.z
	var slip_z := vz - SimConsts.BALL_RADIUS * ball.spin.x
	if slip_x * slip_x + slip_z * slip_z > SimConsts.SLIP_EPSILON * SimConsts.SLIP_EPSILON:
		return false

	ground_index = 0
	ground_point = ball.pos
	ground_time = 0.0
	out_index = -1
	var dir_x := 0.0
	var dir_z := 0.0
	if speed > 1e-5:
		dir_x = vx / speed
		dir_z = vz / speed
	var decel: float = maxf(env.roll_decel, 0.01)
	var stop_time := speed / decel
	# With the air on it (`SimBall.ground_drag`) it has no closed form, and
	# is read off the ball rolled once (`SimBallistics.roll_curve`).
	var curve: SimBallistics.RollCurve = SimBallistics.roll_curve(env) if SimBall.ground_drag else null
	var u := curve.at(speed) if curve != null else 0.0
	if SimBall.goal_frame and env.frame_x > 0.0:
		# A straight line knows nothing of a post. A ball rolling to within a
		# stride of a goal's frame is left to the integrator, which does.
		var reach: float = curve.run(u, horizon()) if curve != null else speed * minf(horizon(), stop_time)
		var end_x := ball.pos.x + dir_x * reach
		var end_z := ball.pos.z + dir_z * reach
		if maxf(absf(ball.pos.x), absf(end_x)) > env.frame_x - 1.0 \
				and minf(absf(ball.pos.z), absf(end_z)) < env.frame_half_width + 1.0:
			_rolling_at_frame = true
			return false
	for i in count:
		var t := float(i + 1) * SimConsts.FORECAST_DT
		var travelled := 0.0
		if curve != null:
			travelled = curve.run(u, t)
		elif t >= stop_time:
			travelled = speed * stop_time - 0.5 * decel * stop_time * stop_time
		else:
			travelled = speed * t - 0.5 * decel * t * t
		var p := Vector3(ball.pos.x + dir_x * travelled, SimConsts.BALL_RADIUS, ball.pos.z + dir_z * travelled)
		points[i] = p
		if out_index < 0 and not pitch.in_bounds(p):
			out_index = i
	return true


func time_of_index(i: int) -> float:
	return float(i + 1) * SimConsts.FORECAST_DT


func horizon() -> float:
	return float(count) * SimConsts.FORECAST_DT


## Predicted position `t` seconds from now, linearly interpolated between
## samples. Clamps to the end of the horizon.
func position_at(t: float, read := 1.0) -> Vector3:
	if count == 0:
		return Vector3.ZERO
	var f := t / SimConsts.FORECAST_DT - 1.0
	if f <= 0.0:
		return at(0, read)
	var i := int(floor(f))
	if i >= count - 1:
		return at(count - 1, read)
	return at(i, read).lerp(at(i + 1, read), f - float(i))


## Time at which the ball first touches the ground, or -1 if it does not inside
## the horizon.
func first_ground_time() -> float:
	return -1.0 if ground_index < 0 else ground_time


func first_ground_point() -> Vector3:
	return points[count - 1] if ground_index < 0 else ground_point


## First sample index at which the ball is within `range_m` of `from` and low
## enough to play, or -1. Used for interception and keeper reach tests.
func first_reachable_index(from: Vector3, range_m: float, max_height: float, read := 1.0) -> int:
	for i in count:
		var p := at(i, read)
		if p.y > max_height:
			continue
		var dx := p.x - from.x
		var dz := p.z - from.z
		if dx * dx + dz * dz <= range_m * range_m:
			return i
	return -1
