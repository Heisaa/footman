class_name SimBall
extends RefCounted
## The match ball: state plus a hand-written integrator.
##
## Godot's physics engine is deliberately not used (PLAN.md §2.1). A football
## needs a sphere over a plane with a correct sliding-to-rolling transition; a
## general rigid body solver costs determinism and speed and buys nothing.
##
## Spin is stored as an angular velocity vector (axis * rad/s). Sign convention
## follows the right hand rule in the sim's coordinate frame, so a ball rolling
## along +X without slipping has spin (0, 0, -v / r).

var pos := Vector3(0.0, SimConsts.BALL_RADIUS, 0.0)
var vel := Vector3.ZERO
var spin := Vector3.ZERO
## True when the ball is resting on the surface. It is cleared the moment
## anything gives the ball upward velocity.
var grounded := true
## Struck with topspin, and not yet down: the dip is the striker's, so the eye
## has not allowed for it (`SimTrajectory.seen`). The spin a bounce leaves on a
## ball is rolling spin, which every ball carries and nobody misreads, so the
## first contact with the grass ends it, and so does any new strike.
var dipping := false

# --- Provenance -------------------------------------------------------------
# There is no possession flag (PLAN.md §3.3). Possession is derived from the
# last touch plus contest range, so the ball only records who touched it.
var last_touch_player := -1
var last_touch_team := -1
var last_touch_tick := -1
var last_touch_kind := -1
## Where the ball was when it was last touched. For the books: a goal scored by
## a touch that was never an attempt is written up as a shot from here.
var last_touch_pos := Vector3.ZERO
## The player a pass was aimed at, if the last touch was a pass. -1 otherwise.
var intended_target := -1

## Experiment switch: the goals have a frame. There was none: the goal was a
## test of where the ball's middle crossed the line, so a ball whose middle
## was inside the post's inside face went in through half the post and one a
## hand outside it went out through the other half, and nothing ever came
## back off the woodwork (`tools/_ball_probe.gd --part frame`: 8 of 8 balls
## struck at a post through it untouched). With it a ball comes off the posts
## and the bar (`_meet_frame`), in the forecast as in the match, since both
## are this step. On since 2026-12-10; false is the engine before it.
static var goal_frame := true
## Experiment switch: the air slows a ball on the grass as it does one above
## it. `_ground_step` had the grass's friction and nothing else, so a ball
## lost its drag the moment it touched down: at 20 m/s it shed 4.8 m/s^2 a
## hand above the grass and 2.4 rolling on it, a ball rolled at 15 m/s ran
## 47 m, and every ground pass was struck, priced and met on that ball
## (`tools/_ball_probe.gd --part ground`). With it the drag of `_flight_step`
## acts on the grass too; the ground table follows because it is this step
## integrated, and what modelled a rolling ball by a constant now reads
## `SimBallistics.roll_curve`. On since 2026-12-10; false is the engine
## before it.
static var ground_drag := true
## False on a ball flown to find a launch, which is flown in free air: a
## solver asks what reaches a point, and a trial that clips a post on its way
## to the answer would steer it off the frame.
var meets_frame := true
## Set by the step that came off a frame, with where and which part; the match
## reads and clears it the same tick (`SimMatch._off_the_frame`).
var frame_struck := false
var frame_hit_at := Vector3.ZERO
var frame_hit_bar := false

# Per-step decay factors, cached against the integration step size.
var _cached_dt := -1.0
var _spin_decay_step := 1.0
var _yaw_decay_step := 1.0


func reset(at: Vector3 = Vector3(0.0, SimConsts.BALL_RADIUS, 0.0)) -> void:
	pos = at
	pos.y = maxf(pos.y, SimConsts.BALL_RADIUS)
	vel = Vector3.ZERO
	spin = Vector3.ZERO
	grounded = is_equal_approx(pos.y, SimConsts.BALL_RADIUS)
	dipping = false
	last_touch_player = -1
	last_touch_team = -1
	last_touch_tick = -1
	last_touch_kind = -1
	last_touch_pos = Vector3.ZERO
	intended_target = -1
	frame_struck = false


func copy_state_from(other: SimBall) -> void:
	pos = other.pos
	vel = other.vel
	spin = other.spin
	grounded = other.grounded
	dipping = other.dipping


## Applies a kick: replaces velocity outright (a struck ball's impulse dominates
## whatever it was doing) and sets spin.
func launch(new_vel: Vector3, new_spin: Vector3) -> void:
	vel = new_vel
	spin = new_spin
	dipping = false
	if vel.y > 0.0:
		grounded = false
		# Lift the ball clear of the surface so the impact resolver does not
		# immediately re-capture it on the same tick. Relative, because the
		# surface the ball is sitting on is not at a fixed height.
		pos.y += 1e-4


## Advances the ball by `dt` seconds. `dt` is always the fixed simulation step
## or the forecast step -- never a frame delta.
func integrate(dt: float, env: SimEnv) -> void:
	var before := pos
	_step(dt, env)
	if goal_frame and meets_frame and env.frame_x > 0.0:
		_meet_frame(before, dt, env)


func _step(dt: float, env: SimEnv) -> void:
	if dt != _cached_dt:
		# `pow` is not worth calling once per step when the step size never
		# changes: the match ball always integrates at 1/60 and the forecast
		# scratch always at 1/30.
		_cached_dt = dt
		var exponent := dt * float(SimConsts.TICK_HZ)
		_spin_decay_step = pow(SimConsts.SPIN_DECAY, exponent)
		_yaw_decay_step = pow(SimConsts.GROUND_YAW_SPIN_DECAY, exponent)
	if grounded and vel.y > 1e-4:
		grounded = false
	if grounded:
		vel.y = 0.0
		_ground_step(dt, env)
		pos += vel * dt
		# The ball follows the grass rather than a plane, so its height is read
		# back off the surface at wherever it has arrived.
		pos.y = SimConsts.BALL_RADIUS + env.surface_height(pos.x, pos.z)
	else:
		_flight_step(dt)
		if pos.y <= SimConsts.BALL_RADIUS + env.surface_height(pos.x, pos.z):
			_resolve_impact(dt, env)


# --- Flight -----------------------------------------------------------------


func _flight_step(dt: float) -> void:
	var speed := vel.length()
	var acc := Vector3(0.0, -SimConsts.GRAVITY, 0.0)
	if speed > 1e-6:
		# Quadratic drag: 1/2 rho Cd A v^2, opposing motion. Cd is a function of
		# speed, not a constant -- see SimConsts.DRAG_COEFF_SLOW.
		acc -= vel * (SimConsts.drag_k(speed) * speed)
	if speed > 1e-6 and spin.length_squared() > 1e-8:
		# Magnus. The direction is spin x velocity; the magnitude is a lift
		# coefficient that saturates in the spin factor, so a ball turning at its
		# own rolling rate is not thrown about (see SimConsts.MAGNUS_CL_MAX).
		var cross := spin.cross(vel)
		var cross_len := cross.length()
		if cross_len > 1e-6:
			# |omega x v| = |omega_perp| |v|, so S = |omega_perp| r / |v| is
			# cross_len * r / |v|^2.
			var s := cross_len * SimConsts.BALL_RADIUS / (speed * speed)
			var cl := SimConsts.MAGNUS_CL_MAX * s / (s + SimConsts.MAGNUS_S_HALF)
			var magnus := cross * (SimConsts.MAGNUS_K * cl * speed * speed / cross_len)
			# The bend: the part of it across the flight, sideways, that the
			# sidespin is responsible for, scaled by `MAGNUS_CURL_GAIN`.
			if spin.y != 0.0 and SimConsts.MAGNUS_CURL_GAIN != 1.0:
				var side := Vector3.UP.cross(vel)
				var side_len := side.length()
				if side_len > 1e-6:
					side /= side_len
					magnus += side * (magnus.dot(side) * (SimConsts.MAGNUS_CURL_GAIN - 1.0))
			acc += magnus
	vel += acc * dt
	pos += vel * dt
	spin *= _spin_decay_step


# --- The goal frame ---------------------------------------------------------


## The step from `before` to here, stopped at the first of a goal's two posts,
## its bar or the two corners where they join that it reaches, and sent on
## from there off it. Swept, because a shot covers 0.45 m a tick and the ball
## and a post together are 0.34 across: tested where it ends up, most would
## be through. The frame is round, so the ball leaves along the line from the
## axis through its middle with `GOAL_FRAME_RESTITUTION` of the pace it came
## in at along that line, and keeps the rest and its spin.
func _meet_frame(before: Vector3, dt: float, env: SimEnv) -> void:
	var r := SimConsts.GOAL_FRAME_RADIUS
	var reach := SimConsts.BALL_RADIUS + r
	var ax := (env.frame_x - r) * (1.0 if pos.x >= 0.0 else -1.0)
	var x0 := before.x - ax
	var x1 := pos.x - ax
	# Nowhere near, which is nearly every step of a match: the whole of it
	# short of the frame or behind it, wide of both posts, or over the bar.
	if (x0 > reach and x1 > reach) or (x0 < -reach and x1 < -reach):
		return
	var az := env.frame_half_width + r
	if minf(absf(before.z), absf(pos.z)) > az + reach:
		return
	var ay := env.frame_height + r
	if minf(before.y, pos.y) > ay + reach:
		return
	var step := pos - before
	var first := 2.0
	var off := Vector3.ZERO
	var bar := false
	for k in 2:
		var pz := az if k == 0 else -az
		# A post: a circle on the grass, as high as the bar's middle.
		var p := Vector3(x0, 0.0, before.z - pz)
		var d := Vector3(step.x, 0.0, step.z)
		var s := _reaches(p, d, reach)
		if s < first and before.y + step.y * s <= ay:
			first = s
			off = p + d * s
			bar = false
		# The corner the post and the bar make, round like the two of them.
		p = before - Vector3(ax, ay, pz)
		s = _reaches(p, step, reach)
		if s < first:
			first = s
			off = p + step * s
			bar = true
	# The bar: a circle seen from the side, from one post's middle to the other's.
	var pb := Vector3(x0, before.y - ay, 0.0)
	var db := Vector3(step.x, step.y, 0.0)
	var sb := _reaches(pb, db, reach)
	if sb < first and absf(before.z + step.z * sb) <= az:
		first = sb
		off = pb + db * sb
		bar = true
	if first > 1.0 or off.length_squared() < 1e-12:
		return
	var normal := off.normalized()
	var into := vel.dot(normal)
	if into >= 0.0:
		return
	vel -= normal * ((1.0 + SimConsts.GOAL_FRAME_RESTITUTION) * into)
	var at := before + step * first
	pos = at + vel * (dt * (1.0 - first))
	if grounded:
		pos.y = SimConsts.BALL_RADIUS + env.surface_height(pos.x, pos.z)
	dipping = false
	frame_struck = true
	frame_hit_at = at
	frame_hit_bar = bar


## How far along the step `d` a point starting `p` from a centre first comes
## within `reach` of it, as a share of the step; 2 if it does not. A point
## already inside is there at the start if it is still going in, and is let go
## if it is on its way out.
static func _reaches(p: Vector3, d: Vector3, reach: float) -> float:
	var c := p.length_squared() - reach * reach
	var b := p.dot(d)
	if c <= 0.0:
		return 0.0 if b < 0.0 else 2.0
	var a := d.length_squared()
	if a < 1e-12 or b >= 0.0:
		return 2.0
	var disc := b * b - a * c
	if disc < 0.0:
		return 2.0
	var s := (-b - sqrt(disc)) / a
	return s if s <= 1.0 else 2.0


# --- Ground contact ---------------------------------------------------------


func _resolve_impact(dt: float, env: SimEnv) -> void:
	dipping = false
	pos.y = SimConsts.BALL_RADIUS + env.surface_height(pos.x, pos.z)
	# The ball bounces off the grass it actually hit, not off a horizontal plane.
	# A degree or two of tilt is what stops every bounce coming up the same way.
	var slope := env.surface_slope(pos.x, pos.z)
	var normal := Vector3(-slope.x, 1.0, -slope.z).normalized()
	var vn := vel.dot(normal)
	if vn < -SimConsts.BOUNCE_SNAP_VY:
		# A real bounce. The normal impulse sets a ceiling on how much tangential
		# impulse friction can deliver, which is why a fast flat ball skids on
		# and a dropping ball grips.
		var normal_impulse := SimConsts.BALL_MASS * (1.0 + env.restitution) * absf(vn)
		vel -= normal * ((1.0 + env.restitution) * vn)
		_apply_tangential_impulse(env.slide_friction * normal_impulse)
		grounded = false
	else:
		vel.y = 0.0
		grounded = true
		_ground_step(dt, env)


## Contact-point velocity relative to the (stationary) surface, horizontal only.
## Zero means rolling without slipping.
func _slip_velocity() -> Vector3:
	# u = v - r * (omega x n), with n = up.
	return Vector3(
		vel.x + SimConsts.BALL_RADIUS * spin.z,
		0.0,
		vel.z - SimConsts.BALL_RADIUS * spin.x
	)


## Applies a horizontal friction impulse opposing slip, capped at `max_impulse`.
## For a uniform sphere the impulse that exactly kills slip is 2/7 * m * |u|.
func _apply_tangential_impulse(max_impulse: float) -> void:
	var slip := _slip_velocity()
	var slip_speed := slip.length()
	if slip_speed < 1e-7:
		return
	var needed := SimConsts.SPHERE_SLIP_FACTOR * SimConsts.BALL_MASS * slip_speed
	var magnitude := minf(needed, max_impulse)
	var impulse := slip * (-magnitude / slip_speed)
	vel += impulse / SimConsts.BALL_MASS
	# dOmega = I^-1 * (r_contact x J), r_contact = -r * up, I = 2/5 m r^2.
	var lever := Vector3(0.0, -SimConsts.BALL_RADIUS, 0.0)
	spin += lever.cross(impulse) * (2.5 / (SimConsts.BALL_MASS * SimConsts.BALL_RADIUS * SimConsts.BALL_RADIUS))


func _ground_step(dt: float, env: SimEnv) -> void:
	# Gravity along the grass. A rolling sphere takes 5/7 of it; the rest spins
	# the ball up, and `_snap_to_rolling` keeps that bookkeeping honest. Only a
	# ball with pace on it is pushed, because rolling resistance holds a still
	# ball on a slope this gentle and the alternative is a ball that never
	# settles.
	if SimConsts.horizontal_length(vel) > SimConsts.SURFACE_SLOPE_MIN_SPEED:
		var slope := env.surface_slope(pos.x, pos.z)
		var push := SimConsts.SPHERE_ROLL_SLOPE * SimConsts.GRAVITY * dt
		vel.x -= slope.x * push
		vel.z -= slope.z * push
	# Read before the air takes its share: the air slows the ball and not its
	# spin, and a rolling ball read after it is a ball that has just started
	# to slip, every tick, which the grass then pushes on from behind.
	var slip_speed := _slip_velocity().length()
	if ground_drag:
		# The air, as in `_flight_step`: it does not stop at the grass. A ball
		# that is rolling stays rolling under it (`_snap_to_rolling` below).
		var pace := SimConsts.horizontal_length(vel)
		if pace > 1e-6:
			var keep := maxf(0.0, 1.0 - SimConsts.drag_k(pace) * pace * dt)
			vel.x *= keep
			vel.z *= keep
	if slip_speed > SimConsts.SLIP_EPSILON:
		# Sliding: friction decelerates the ball and spins it up. This is why a
		# backspun pass checks up and a topspun one runs on.
		var friction_accel := env.slide_friction * SimConsts.GRAVITY
		var slip_reduction := SimConsts.SPHERE_SLIP_RATE * friction_accel * dt
		if slip_reduction >= slip_speed:
			# Slip would be exhausted inside this step: land exactly on rolling.
			_apply_tangential_impulse(INF)
			_snap_to_rolling()
		else:
			_apply_tangential_impulse(SimConsts.BALL_MASS * friction_accel * dt)
	else:
		_snap_to_rolling()
		var speed := SimConsts.horizontal_length(vel)
		if speed > 1e-5:
			var new_speed := maxf(0.0, speed - env.roll_decel * dt)
			vel.x *= new_speed / speed
			vel.z *= new_speed / speed
		else:
			vel.x = 0.0
			vel.z = 0.0
		_snap_to_rolling()
	# Spin about the vertical axis does nothing for rolling but scrubs off on grass.
	spin.y *= _yaw_decay_step


## Forces the spin that corresponds to rolling without slipping at the current
## velocity, leaving spin about the vertical axis alone.
func _snap_to_rolling() -> void:
	var inv_r := 1.0 / SimConsts.BALL_RADIUS
	spin.x = vel.z * inv_r
	spin.z = -vel.x * inv_r


# --- Queries ----------------------------------------------------------------


func speed() -> float:
	return vel.length()


func ground_speed() -> float:
	return SimConsts.horizontal_length(vel)


func ground_pos() -> Vector3:
	return Vector3(pos.x, 0.0, pos.z)


func height() -> float:
	return pos.y


## True if a standing player could play this ball with a foot.
func at_foot_height() -> bool:
	return pos.y <= SimConsts.FOOT_REACH_HEIGHT


## True if the ball has fully crossed the plane of a goal line, side lines aside.
func over_goal_line(pitch: SimPitch) -> bool:
	return absf(pos.x) > pitch.half_length + SimConsts.BALL_RADIUS


func over_touch_line(pitch: SimPitch) -> bool:
	return absf(pos.z) > pitch.half_width + SimConsts.BALL_RADIUS
