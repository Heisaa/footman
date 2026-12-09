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


func _init() -> void:
	points.resize(SimConsts.FORECAST_STEPS)
	seen.resize(SimConsts.FORECAST_STEPS)
	count = SimConsts.FORECAST_STEPS


## Re-runs the forecast from the ball's current state. Called once per tick.
func recompute(ball: SimBall, env: SimEnv, pitch: SimPitch) -> void:
	seen_live = false
	if _try_rolling_forecast(ball, env, pitch):
		return
	_scratch.copy_state_from(ball)
	ground_index = -1
	out_index = -1
	var was_airborne := not _scratch.grounded
	for i in SimConsts.FORECAST_STEPS:
		_scratch.integrate(SimConsts.FORECAST_DT, env)
		points[i] = _scratch.pos
		# Against the turf where it lands, as the ball itself is
		# (`SimBall.integrate`): the surface is not flat, and against y = 0 a
		# ball on the crown never landed and one near a touchline landed early.
		if ground_index < 0 and was_airborne and _scratch.pos.y <= SimConsts.BALL_RADIUS \
				+ env.surface_height(_scratch.pos.x, _scratch.pos.z) + 1e-3:
			ground_index = i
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
		_scratch.integrate(SimConsts.FORECAST_DT, env)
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


## A ball rolling without slipping travels in a straight line under a constant
## deceleration, so its future has a closed form. This covers a large share of
## the match and saves seventy-five integration steps every tick.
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
	out_index = -1
	var dir_x := 0.0
	var dir_z := 0.0
	if speed > 1e-5:
		dir_x = vx / speed
		dir_z = vz / speed
	var decel: float = maxf(env.roll_decel, 0.01)
	var stop_time := speed / decel
	for i in count:
		var t := float(i + 1) * SimConsts.FORECAST_DT
		var travelled := 0.0
		if t >= stop_time:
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
	return -1.0 if ground_index < 0 else time_of_index(ground_index)


func first_ground_point() -> Vector3:
	return points[count - 1] if ground_index < 0 else points[ground_index]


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
