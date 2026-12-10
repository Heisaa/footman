class_name TestBall
extends SimTestCase
## The Phase 1 exit criteria for the ball (PLAN.md §10).
##
## A chipped ball with sidespin must visibly bend, and a backspin pass must
## check up on the bounce. Both fall out of the integrator rather than being
## authored, so these tests are really checking that the physics is right.


func run() -> void:
	_projectile_range_is_plausible()
	_bounce_loses_energy()
	_rolling_ball_decelerates_gently()
	_struck_ball_reaches_rolling()
	_backspin_checks_up()
	_topspin_runs_on()
	_sidespin_bends_a_cross()
	_solve_direct_lands_a_bent_ball()
	_ground_solve_lands_a_curled_driven_pass()
	_bow_prediction_matches_a_simulated_flight()
	_ball_never_sinks()
	_forecast_agrees_with_the_integrator()
	_the_forecast_names_the_landing_on_the_turf_it_lands_on()
	_a_bend_is_misread_and_corrects_as_it_comes()
	_a_dip_clears_a_wall_and_is_misread()
	_ground_predictors_are_the_integrator()
	_the_air_slows_a_ball_on_the_grass()
	_the_roll_curve_is_the_ball()
	_a_knock_opens_the_gap_it_is_struck_for()
	_the_forecast_is_the_ball()
	_a_solved_launch_is_flown_at_the_balls_step()


func _projectile_range_is_plausible() -> void:
	var env := dry_env()
	# 25 m/s at 30 degrees. In a vacuum this would carry 55 m; drag should pull
	# it back to somewhere in the high thirties or forties.
	var vel := Vector3(25.0 * cos(deg_to_rad(30.0)), 25.0 * sin(deg_to_rad(30.0)), 0.0)
	var b := launch_ball(vel)
	var start := b.pos
	# Carry is where it first lands, not where it stops. `grounded` only comes
	# back on once the bounces have died out, so breaking on it measured the
	# flight plus every hop after it -- and moved when the bounce did.
	for i in 400:
		var falling := b.vel.y < 0.0
		b.integrate(SimConsts.DT, env)
		# The impact is resolved inside the step that meets the grass, so the
		# landing shows up as the tick where a falling ball starts rising.
		if b.grounded or (falling and b.vel.y > 0.0):
			break
	check_between(b.pos.x - start.x, 33.0, 52.0, "a 25 m/s drive at 30 degrees should carry 35-50 m")


func _bounce_loses_energy() -> void:
	var env := dry_env()
	var b := SimBall.new()
	b.reset(Vector3(0.0, 3.0, 0.0))
	b.grounded = false
	# Fall, bounce, and measure the apex of the bounce.
	var bounced := false
	var apex := 0.0
	for i in 400:
		b.integrate(SimConsts.DT, env)
		if not bounced and b.vel.y > 0.0:
			bounced = true
		if bounced:
			apex = maxf(apex, b.pos.y)
			if b.vel.y < 0.0 and b.pos.y < apex - 0.05:
				break
	# Restitution is on velocity, so height scales with its square: 3 m at 0.6
	# comes back to about 1.08 m, less the drag on the way.
	check_between(apex, 0.7, 1.15, "a 3 m drop should bounce to roughly a metre")


func _rolling_ball_decelerates_gently() -> void:
	var env := dry_env()
	var b := SimBall.new()
	b.reset()
	# Give it exactly the spin of a rolling ball so there is no sliding phase.
	b.vel = Vector3(6.0, 0.0, 0.0)
	b.spin = Vector3(0.0, 0.0, -6.0 / SimConsts.BALL_RADIUS)
	advance(b, env, 1.5)
	# What a rolling ball sheds is the grass's rolling resistance and the
	# air's drag, read off the curve that is the ball rolled once
	# (`SimBallistics.roll_curve`) rather than written out: when the constant
	# last moved, this assertion was the only thing still holding the old one.
	var curve := SimBallistics.roll_curve(env)
	check_near(b.ground_speed(), curve.pace(curve.at(6.0), 1.5), 0.1,
		"a rolling ball sheds what the rolling law says")
	check_less(b.ground_speed(), 6.0 - env.roll_decel * 1.5 + 1e-3, "which is never less than the grass alone takes")
	var slip := b.vel.x + SimConsts.BALL_RADIUS * b.spin.z
	check_near(slip, 0.0, 1e-3, "and it is still rolling: the air slows the ball and its spin with it")


func _struck_ball_reaches_rolling() -> void:
	var env := dry_env()
	# The slide alone, with the air off it (`SimBall.ground_drag`), which has
	# its own case below: the two-sevenths is the sphere's and the grass's.
	var with_air := SimBall.ground_drag
	SimBall.ground_drag = false
	var b := SimBall.new()
	b.reset()
	# Struck flat with no spin: it must slide, spin up, and settle into rolling.
	b.vel = Vector3(14.0, 0.0, 0.0)
	b.spin = Vector3.ZERO
	advance(b, env, 1.5)
	SimBall.ground_drag = with_air
	var slip := b.vel.x + SimConsts.BALL_RADIUS * b.spin.z
	check_near(slip, 0.0, 0.05, "a struck ball must settle into rolling without slipping")
	# It should have lost about two sevenths of its speed to the sliding phase.
	check_between(b.ground_speed(), 8.5, 10.5, "sliding costs roughly 2/7 of the launch speed")
	# And with the air on it, it still settles.
	b.reset()
	b.vel = Vector3(14.0, 0.0, 0.0)
	b.spin = Vector3.ZERO
	advance(b, env, 1.5)
	check_near(b.vel.x + SimConsts.BALL_RADIUS * b.spin.z, 0.0, 0.05, "and settles the same with the air on it")


func _backspin_checks_up() -> void:
	var env := dry_env()
	var plain := SimBall.new()
	plain.reset()
	plain.vel = Vector3(12.0, 0.0, 0.0)
	advance(plain, env, 3.0)

	var back := SimBall.new()
	back.reset()
	back.vel = Vector3(12.0, 0.0, 0.0)
	# Backspin: the axis opposite to the rolling direction.
	back.spin = Vector3(0.0, 0.0, 12.0 / SimConsts.BALL_RADIUS * 0.6)
	advance(back, env, 3.0)

	check_less(back.pos.x, plain.pos.x - 1.0, "a backspun ball must check up short of a plain one")


func _topspin_runs_on() -> void:
	var env := dry_env()
	var plain := SimBall.new()
	plain.reset()
	plain.vel = Vector3(12.0, 0.0, 0.0)
	advance(plain, env, 3.0)

	var top := SimBall.new()
	top.reset()
	top.vel = Vector3(12.0, 0.0, 0.0)
	top.spin = Vector3(0.0, 0.0, -12.0 / SimConsts.BALL_RADIUS * 1.6)
	advance(top, env, 3.0)

	check_greater(top.pos.x, plain.pos.x + 0.4, "a topspun ball must run on past a plain one")


func _sidespin_bends_a_cross() -> void:
	# PLAN.md §3.1: the Magnus coefficient is tuned so that about 6 rad/s of
	# sidespin bends a 30 m cross by roughly 2 m -- before the bend's own gain,
	# `MAGNUS_CURL_GAIN`, which multiplies it.
	var env := dry_env()
	var straight := launch_ball(Vector3(18.0, 7.0, 0.0))
	var curled := launch_ball(Vector3(18.0, 7.0, 0.0), Vector3(0.0, 6.0, 0.0))
	var deflection := 0.0
	for i in 300:
		straight.integrate(SimConsts.DT, env)
		curled.integrate(SimConsts.DT, env)
		if curled.grounded or straight.grounded:
			break
		deflection = absf(curled.pos.z - straight.pos.z)
	var gain := SimConsts.MAGNUS_CURL_GAIN
	check_between(deflection, 1.0 * gain, 3.5 * gain,
		"6 rad/s of sidespin should bend a 30 m ball by about 2 m, times the curl gain")
	check_greater(absf(curled.pos.z), 0.5, "the curled ball must actually go sideways")


func _solve_direct_lands_a_bent_ball() -> void:
	# `solve_direct`'s yaw correction: a ball with real sidespin on it must bend
	# on the way and still cross the target on line. Structure, not a tuned
	# figure -- it went sideways, and it arrived.
	var env := dry_env()
	var solver := SimBallistics.new()
	var from := Vector3(0.0, SimConsts.BALL_RADIUS, 0.0)
	var to := Vector3(20.0, 1.2, 0.0)
	var spin := Vector3.UP * 45.0
	var vel := solver.solve_direct(from, to, 24.0, env, spin)
	var b := launch_ball(vel, spin, from)
	var bow := 0.0
	var crossed := false
	for i in 400:
		b.integrate(SimConsts.DT, env)
		if b.pos.x >= to.x:
			crossed = true
			break
		bow = maxf(bow, absf(b.pos.z))
		if b.grounded:
			break
	check(crossed, "a 24 m/s bent drive must reach a target 20 m out")
	check_less(absf(b.pos.z - to.z), 1.0, "the bent ball must still cross the target on line")
	check_greater(bow, 0.2, "the flight must actually leave the chord on the way")


func _ground_solve_lands_a_curled_driven_pass() -> void:
	# `ground_launch` with the spin in hand: a driven ball with sidespin must
	# drift off its chord in the hops and still decay to its arrival pace on
	# the line it was aimed down. Same structure as the bent shot's test.
	var env := dry_env()
	var solver := SimBallistics.new()
	var curl := 25.0
	var launch := solver.ground_launch(22.0, 7.0, env, curl)
	var speed: float = launch["speed"]
	var loft: float = launch["loft"]
	var backspin: float = launch["backspin"]
	var yaw: float = launch["yaw"]
	check_greater(loft, 0.0, "a 22 m ball arriving at 7 m/s must be driven")
	var dir := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, yaw)
	var vel := dir * speed
	vel.y = loft
	var spin := -Vector3.UP.cross(dir) * (speed / SimConsts.BALL_RADIUS * backspin) \
		+ Vector3.UP * curl
	var b := launch_ball(vel, spin, Vector3(0.0, SimConsts.BALL_RADIUS, 0.0))
	var excursion := 0.0
	var t := 0.0
	while t < 6.0:
		b.integrate(SimConsts.DT, env)
		t += SimConsts.DT
		excursion = maxf(excursion, absf(b.pos.z))
		if b.vel.length() <= 7.0:
			break
	check_near(b.pos.x, 22.0, 2.0, "the curled drive must still decay to pace near its distance")
	check_less(absf(b.pos.z), 0.8, "the curled drive must come back onto its line")
	check_greater(excursion, 0.1, "the hops must actually leave the chord on the way")

	# And the *meant* bend, which is a lifted ball: the cross's spin, clipped
	# up (`BEND_LIFT`), must bend visibly more than the flat drive and still
	# come back onto its line.
	var l2 := solver.ground_launch(22.0, 7.0, env, 36.0, SimBallistics.BEND_LIFT)
	var s2: float = l2["speed"]
	var y2: float = l2["yaw"]
	var dir2 := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, y2)
	var vel2 := dir2 * s2
	vel2.y = float(l2["loft"]) + SimBallistics.BEND_LIFT
	var spin2 := -Vector3.UP.cross(dir2) * (s2 / SimConsts.BALL_RADIUS * float(l2["backspin"])) \
		+ Vector3.UP * 36.0
	var b2 := launch_ball(vel2, spin2, Vector3(0.0, SimConsts.BALL_RADIUS, 0.0))
	var excursion2 := 0.0
	var t2 := 0.0
	while t2 < 6.0:
		b2.integrate(SimConsts.DT, env)
		t2 += SimConsts.DT
		excursion2 = maxf(excursion2, absf(b2.pos.z))
		if b2.vel.length() <= 7.0:
			break
	check_less(absf(b2.pos.z), 1.0, "the lifted bend must come back onto its line")
	check_greater(excursion2, 0.3, "the lifted bend must be a visible one")
	check_greater(excursion2, excursion, "the lift is what buys the bend")


func _bow_prediction_matches_a_simulated_flight() -> void:
	# `curl_bow` against the integrator, on the ball the engine strikes: solved
	# to land on its aim with the spin in hand. Mid-journey, the path sits off
	# its chord by the bow, on the side opposite the push -- it is launched out
	# one side and bends back. Loose on purpose: same side, half to double.
	var env := dry_env()
	var solver := SimBallistics.new()
	var from := Vector3(0.0, SimConsts.BALL_RADIUS, 0.0)
	# Along +x the striker's left is -z, so a bow of `b` toward the left is z = -b.

	# In clean air: a lofted ball.
	var to := Vector3(30.0, SimConsts.BALL_RADIUS + 0.1, 0.0)
	var spin := Vector3.UP * 30.0
	var b := launch_ball(solver.solve_lofted(from, to, 1.9, env, spin), spin, from)
	var mid := _z_at(b, env, to.x * 0.5)
	var said := SimBallistics.curl_bow(30.0, to.x / 1.9, to.x)
	check_less(said, 0.0, "positive curl, pushing left, bows a solved ball to the right of its chord")
	check_greater(mid, 0.0, "the solved flight bows to the striker's right, +z")
	check_between(mid / maxf(-said, 0.001), 0.5, 2.0,
		"the airborne bow prediction must sit within half to double the flight")

	# And in the driven pass's hops, solved by `ground_launch` as the touch does.
	for row in [[25.0, 0.0, SimBallistics.DRIVEN_BOW_SHARE, "driven"],
			[36.0, SimBallistics.BEND_LIFT, SimBallistics.BEND_BOW_SHARE, "lifted"]]:
		var curl: float = row[0]
		var lift: float = row[1]
		var launch := solver.ground_launch(22.0, 7.0, env, curl, lift)
		var speed: float = launch["speed"]
		var vel := Vector3.RIGHT.rotated(Vector3.UP, float(launch["yaw"])) * speed
		vel.y = float(launch["loft"]) + lift
		var roll := speed / SimConsts.BALL_RADIUS * float(launch["backspin"])
		var ball := launch_ball(vel, -Vector3.UP.cross(Vector3.RIGHT) * roll + Vector3.UP * curl, from)
		var drift := _z_at(ball, env, 11.0)
		var said_hops := SimBallistics.curl_bow(curl, speed, 22.0, float(row[2]))
		check_greater(drift, 0.0, "the %s ball bows to the right of its chord too" % row[3])
		check_between(drift / maxf(-said_hops, 0.001), 0.5, 2.0,
			"the %s bow prediction must sit within half to double the hops" % row[3])


## Where a ball is sideways when it has come `x` metres along.
static func _z_at(b: SimBall, env: SimEnv, x: float) -> float:
	for i in 600:
		b.integrate(SimConsts.DT, env)
		if b.pos.x >= x:
			return b.pos.z
	return b.pos.z


func _ball_never_sinks() -> void:
	var env := dry_env()
	var rng := SimRng.new(4)
	# Measured against the grass rather than against y = BALL_RADIUS: the pitch
	# is cambered, so the turf itself is up to twenty centimetres lower out by
	# the touchline than it is on the centre spot.
	var deepest := 999.0
	for trial in 40:
		var b := launch_ball(
			Vector3(rng.range_float(-25.0, 25.0), rng.range_float(0.0, 18.0), rng.range_float(-25.0, 25.0)),
			Vector3(rng.range_float(-40.0, 40.0), rng.range_float(-30.0, 30.0), rng.range_float(-40.0, 40.0))
		)
		for i in 600:
			b.integrate(SimConsts.DT, env)
			var turf := SimConsts.BALL_RADIUS + env.surface_height(b.pos.x, b.pos.z)
			deepest = minf(deepest, b.pos.y - turf)
	check_near(deepest, 0.0, 0.01, "the ball must never end up below the turf")


func _forecast_agrees_with_the_integrator() -> void:
	# Every agent believes the forecast, so it has to be close to the truth.
	var env := dry_env()
	var pitch := SimPitch.regulation()
	var traj := SimTrajectory.new()
	var b := launch_ball(Vector3(16.0, 8.0, 3.0), Vector3(0.0, 4.0, 0.0))
	traj.recompute(b, env, pitch)
	var predicted := traj.position_at(1.0)
	advance(b, env, 1.0)
	check_less(predicted.distance_to(b.pos), 0.9, "the shared forecast must track the real integrator")


func _the_forecast_names_the_landing_on_the_turf_it_lands_on() -> void:
	# `SimTrajectory.ground_index`: the first sample on the grass, and the
	# grass is cambered. Tested against y = 0 it named no landing on the crown
	# of the pitch and an early one out by a touchline.
	var env := dry_env()
	var pitch := SimPitch.regulation()
	var traj := SimTrajectory.new()
	var missed := 0
	var worst := 0.0
	var balls := 0
	for z in [0.0, 14.0, 28.0]:
		# Along the pitch, so the landings fall on rises and dips alike.
		for k in 16:
			var x := -34.0 + 3.0 * float(k)
			var from := Vector3(x, SimConsts.BALL_RADIUS + env.surface_height(x, z), z)
			var b := launch_ball(Vector3(13.0, 9.0, 0.0), Vector3.ZERO, from)
			traj.recompute(b, env, pitch)
			balls += 1
			if traj.ground_index < 0:
				missed += 1
				continue
			# The ball itself, stepped until it first touches the turf.
			var landed := Vector3.INF
			for i in SimConsts.TICK_HZ * 3:
				b.integrate(SimConsts.DT, env)
				if b.pos.y <= SimConsts.BALL_RADIUS + env.surface_height(b.pos.x, b.pos.z) + 1e-3:
					landed = b.pos
					break
			worst = maxf(worst, SimConsts.horizontal_length(traj.points[traj.ground_index] - landed))
	check_equal(missed, 0, "every ball that comes down inside the horizon has a landing (of %d)" % balls)
	check_less(worst, 0.6, "and it is where the ball first lands")


func _a_bend_is_misread_and_corrects_as_it_comes() -> void:
	# `SimTrajectory.seen`: the ball as a man reads it off its line. A curled
	# ball's read lands off the true one on the side it is bending away from,
	# a straight ball is read exactly, and the same ball read again later in
	# its flight is read closer -- the bend shows itself as it happens.
	var env := dry_env()
	var pitch := SimPitch.regulation()
	var traj := SimTrajectory.new()
	var b := launch_ball(Vector3(20.0, 6.0, 0.0), Vector3(0.0, 40.0, 0.0))
	traj.recompute(b, env, pitch)
	check(traj.seen_live, "a curled ball in flight must have a read that differs")
	var i := 30
	var early := traj.at(i, 0.0).distance_to(traj.points[i])
	check_greater(early, 0.3, "read straight, a whipped ball's bend is missed by a real distance")
	# Positive yaw bends toward `UP.cross(vel)`, -z here; the read has not bent.
	check_less(traj.points[i].z, traj.at(i, 0.0).z, "the misread is on the side the ball bends away from")
	check_near(traj.at(i, 1.0).distance_to(traj.points[i]), 0.0, 1e-5, "a full read is the truth")
	check_less(traj.at(i, 0.5).distance_to(traj.points[i]), early, "a better read misses by less")
	# The same moment in the flight, read from half a second later.
	var t := traj.time_of_index(i)
	var truth := traj.position_at(t)
	advance(b, env, 0.5)
	traj.recompute(b, env, pitch)
	var late := traj.position_at(t - 0.5, 0.0).distance_to(truth)
	check_less(late, early * 0.6, "read later, the bend already shown is no longer misread")
	var plain := launch_ball(Vector3(20.0, 6.0, 0.0))
	traj.recompute(plain, env, pitch)
	check(not traj.seen_live, "a ball with no bend is read as it goes")


func _a_dip_clears_a_wall_and_is_misread() -> void:
	# `SimStrikeModel.FK_DIP`: topspin pulls the flight down, so the solve
	# launches the same pace higher to reach the same point -- up at a wall's
	# heads 9.15 m out -- and it still arrives under the bar. And the eye,
	# which does not allow for struck topspin (`SimBall.dipping`), reads it
	# carrying higher than it does.
	var env := dry_env()
	var solver := SimBallistics.new()
	var from := Vector3(0.0, SimConsts.BALL_RADIUS, 0.0)
	var to := Vector3(20.0, 2.0, 0.0)
	var dip := Vector3.UP.cross(Vector3.RIGHT) * SimStrikeModel.FK_DIP * 0.7
	var heights := []
	for spin in [Vector3.ZERO, dip]:
		var b := launch_ball(solver.solve_direct(from, to, 22.0, env, spin), spin, from)
		var at_wall := 0.0
		var at_goal := -1.0
		for i in 200:
			var was := b.pos.x
			b.integrate(SimConsts.DT, env)
			if was < 9.15 and b.pos.x >= 9.15:
				at_wall = b.pos.y
			if was < to.x and b.pos.x >= to.x:
				at_goal = b.pos.y
				break
		heights.append([at_wall, at_goal])
	check_greater(heights[1][0], heights[0][0] + 0.3, "a dipped strike is higher at the wall than a straight one to the same point")
	check_near(heights[1][1], to.y, 0.4, "and still comes down on its aim")
	var pitch := SimPitch.regulation()
	var traj := SimTrajectory.new()
	var b := launch_ball(solver.solve_direct(from, to, 22.0, env, dip), dip, from)
	b.dipping = true
	traj.recompute(b, env, pitch)
	check(traj.seen_live, "a dipping ball is read off its flight")
	check_greater(traj.at(20, 0.0).y, traj.points[20].y + 0.1, "read without the dip, it carries higher than it does")
	b.dipping = false
	traj.recompute(b, env, pitch)
	check(not traj.seen_live, "topspin the eye is used to is not misread")


func _ground_predictors_are_the_integrator() -> void:
	# The decision layer prices every ground pass off `ground_pass_speed` and
	# `ground_travel_time`, and the touch strikes what `ground_pass_speed`
	# says. So the ball that is priced has to be the ball that is struck: the
	# same launch, integrated at the match step, arrives when and as fast as
	# the table said. Held to the grid, not to a tuned figure.
	var env := dry_env()
	env.surface_amplitude = 0.0
	env.camber = 0.0
	var solver := SimBallistics.new()
	for pair in [[8.0, 6.0], [15.0, 4.0], [20.0, 8.0], [30.0, 10.0], [40.0, 12.0]]:
		var distance: float = pair[0]
		var pace: float = pair[1]
		var speed := solver.ground_pass_speed(distance, pace, env)
		var loft := SimBallistics.drive_loft(speed)
		var b := launch_ball(Vector3(speed, loft, 0.0),
			Vector3(0.0, 0.0, speed / SimConsts.BALL_RADIUS * SimBallistics.drive_backspin(loft)))
		var t := 0.0
		while b.pos.x < distance and t < 10.0:
			b.integrate(SimConsts.DT, env)
			t += SimConsts.DT
		var label := "%.0f m at %.0f m/s" % [distance, pace]
		check_near(b.vel.length(), pace, 0.25, "the struck ball must arrive at the pace it was solved for, " + label)
		check_near(t, solver.ground_travel_time(distance, speed, env), 0.03,
			"the priced journey must be the ball's, " + label)
		check_near(b.vel.length(), solver.ground_pace_after(speed, distance, env), 0.25,
			"the pace read back must be the ball's, " + label)
		while not (b.grounded and b.ground_speed() < 1e-3) and t < 20.0:
			b.integrate(SimConsts.DT, env)
			t += SimConsts.DT
		check_near(b.pos.x, solver.ground_pass_range(speed, env), 0.5,
			"the run to a stop must be the ball's, " + label)


func _the_air_slows_a_ball_on_the_grass() -> void:
	# `SimBall.ground_drag`: the drag of `_flight_step` acts on a ball on the
	# grass too. In one step a rolling ball sheds the rolling resistance and
	# the drag a ball at that pace sheds in the air, and a sliding one sheds
	# the same drag on top of its friction.
	var env := dry_env()
	env.surface_amplitude = 0.0
	env.camber = 0.0
	for v in [4.0, 10.0, 20.0]:
		var air: float = SimConsts.drag_k(v) * v * v
		var rolling := SimBall.new()
		rolling.reset()
		rolling.vel = Vector3(v, 0.0, 0.0)
		rolling.spin = Vector3(0.0, 0.0, -v / SimConsts.BALL_RADIUS)
		rolling.integrate(SimConsts.DT, env)
		check_near((v - rolling.vel.x) / SimConsts.DT, env.roll_decel + air, 0.02 * (env.roll_decel + air),
			"a ball rolling at %.0f m/s sheds the grass's share and the air's" % v)
		var sheds := []
		for on in [false, true]:
			var was := SimBall.ground_drag
			SimBall.ground_drag = on
			var sliding := SimBall.new()
			sliding.reset()
			sliding.vel = Vector3(v, 0.0, 0.0)
			sliding.integrate(SimConsts.DT, env)
			SimBall.ground_drag = was
			sheds.append((v - sliding.vel.x) / SimConsts.DT)
		check_near(sheds[1] - sheds[0], air, 0.03 * air + 0.01, "and one sliding at %.0f m/s sheds the air's on top of its friction" % v)


func _the_roll_curve_is_the_ball() -> void:
	# `SimBallistics.roll_curve` is what every model of a rolling ball reads
	# (the knock, the carry, the rolling forecast). It claims to be the ball,
	# so the ball is rolled beside it: how far, how long, and where it is on
	# the way.
	var env := dry_env()
	env.surface_amplitude = 0.0
	env.camber = 0.0
	var curve := SimBallistics.roll_curve(env)
	for v in [3.0, 7.5, 12.0, 21.0]:
		var b := SimBall.new()
		b.reset()
		b.vel = Vector3(v, 0.0, 0.0)
		b.spin = Vector3(0.0, 0.0, -v / SimConsts.BALL_RADIUS)
		var u := curve.at(v)
		var t := 0.0
		var worst := 0.0
		while b.ground_speed() > 1e-4 and t < 30.0:
			b.integrate(SimConsts.DT, env)
			t += SimConsts.DT
			worst = maxf(worst, absf(b.pos.x - curve.run(u, t)))
		check_less(worst, 0.03, "the curve has a ball rolled at %.1f m/s where the ball is, all the way" % v)
		check_near(curve.range_from(u), b.pos.x, 0.03, "and stopping where it stops")
		check_near(curve.time_from(u), t, 2.5 * SimConsts.DT, "when it stops")
		check_near(curve.pace_to_stop_in(b.pos.x), v, 0.02, "and the pace that stops in that distance is the one it was rolled at")


func _a_knock_opens_the_gap_it_is_struck_for() -> void:
	# `RollCurve.launch_for_gap`, which the dribble touch strikes by
	# (`SimTouch.knock_delta`): a ball rolled at that pace beside a man who
	# holds his own gets exactly that far ahead of him and no further. With
	# the air on the ball a knock from a sprint wants more on it than the
	# same gap from a walk, which a constant could not say.
	var env := dry_env()
	env.surface_amplitude = 0.0
	env.camber = 0.0
	var curve := SimBallistics.roll_curve(env)
	var over := []
	for along in [0.0, 4.0, 8.5]:
		var want := 3.0
		var launch := curve.launch_for_gap(want, along)
		var b := SimBall.new()
		b.reset()
		b.vel = Vector3(launch, 0.0, 0.0)
		b.spin = Vector3(0.0, 0.0, -launch / SimConsts.BALL_RADIUS)
		var most := 0.0
		var t := 0.0
		while t < 12.0:
			b.integrate(SimConsts.DT, env)
			t += SimConsts.DT
			most = maxf(most, b.pos.x - along * t)
		check_near(most, want, 0.04, "a knock for 3 m on a man at %.1f m/s opens 3 m" % along)
		check_near(curve.gap(launch, along), want, 0.01, "and the gap read back is the gap asked for")
		over.append(launch - along)
	check_greater(over[2], over[1] + 0.3, "the faster he runs, the more over his own pace the same gap wants")


func _the_forecast_is_the_ball() -> void:
	# `SimTrajectory.ball_step`: a forecast sample is two of the ball's own
	# steps, so a ball nobody touches is on its forecast to the bit -- in the
	# air, over its bounces and along the grass -- and the landing it names
	# is the ball's, to the tick.
	var env := dry_env()
	var pitch := SimPitch.regulation()
	var traj := SimTrajectory.new()
	for launch in [[Vector3(16.0, 9.0, 3.0), Vector3(0.0, 12.0, 20.0)], [Vector3(24.0, 4.0, -2.0), Vector3.ZERO],
			[Vector3(17.0, 2.0, 0.0), Vector3(0.0, 0.0, 70.0)]]:
		var b := launch_ball(launch[0], launch[1], Vector3(-20.0, SimConsts.BALL_RADIUS, 5.0))
		traj.recompute(b, env, pitch)
		var worst := 0.0
		var landed := -1.0
		var landed_at := Vector3.ZERO
		var airborne := true
		for tick in SimConsts.FORECAST_STEPS * 2:
			b.integrate(SimConsts.DT, env)
			if landed < 0.0 and airborne and b.pos.y <= SimConsts.BALL_RADIUS + env.surface_height(b.pos.x, b.pos.z) + 1e-3:
				landed = float(tick + 1) * SimConsts.DT
				landed_at = b.pos
			airborne = not b.grounded
			if tick % 2 == 1:
				worst = maxf(worst, traj.points[tick / 2].distance_to(b.pos))
		check_less(worst, 1e-4, "an untouched ball is on its forecast at every sample")
		check_near(traj.first_ground_time(), landed, 1e-4, "the landing the forecast names is on the ball's tick")
		check_less(traj.first_ground_point().distance_to(landed_at), 1e-4, "and where the ball lands")


func _a_solved_launch_is_flown_at_the_balls_step() -> void:
	# `SimBallistics.ball_step`: the solvers fly their trial launches at the
	# match's step, so the launch they return does in the match what it did
	# in the solve. A struck ball crosses its distance at the height asked
	# for; solved at twice the step it crossed 4-19 cm over it.
	var env := dry_env()
	var solver := SimBallistics.new()
	for row in [[10.0, 20.0, 0.4], [18.0, 24.0, 2.1], [26.0, 27.0, 1.2], [24.0, 21.0, 2.2]]:
		var d: float = row[0]
		var from := Vector3(-d, SimConsts.BALL_RADIUS, 1.0)
		var to := Vector3(0.0, float(row[2]), -1.0)
		var b := launch_ball(solver.solve_direct(from, to, float(row[1]), env), Vector3.ZERO, from)
		var span := SimConsts.horizontal_length(to - from)
		var last := from
		var at := from
		for i in 400:
			b.integrate(SimConsts.DT, env)
			var run := SimConsts.horizontal_length(b.pos - from)
			if run >= span:
				var back := SimConsts.horizontal_length(last - from)
				at = last.lerp(b.pos, (span - back) / maxf(run - back, 1e-5))
				break
			last = b.pos
		check_near(at.y, to.y, 0.02, "struck at %.0f m/s from %.0f m, the ball crosses at the height it was solved for" % [row[1], d])
