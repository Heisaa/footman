extends SceneTree
## The ball against what the engine says of it, with no match and no players:
## four parts, each a fault under everything that prices or meets a ball.
##
##   step    the shared forecast (`SimTrajectory.recompute`) against the ball it
##           forecasts, flown on at the match step: how far apart at 0.5, 1 and
##           2 s, the worst inside the horizon, and where and when each says
##           it first lands
##   solve   the solvers' launches flown at the match step: a lofted ball
##           against the point and flight it was solved for, a struck one
##           against the height asked for at its distance, a bent ground pass
##           against the spot it should have slowed to its pace at
##   ground  what slows a ball on the grass beside the same ball a hair above
##           it, how far a rolled ball runs, and what a ground pass is struck at
##   frame   balls struck at the posts and the bar: over the line, back into
##           play, or through the frame
##
##   godot --headless --script res://tools/_ball_probe.gd -- [--part NAME]
##       [--exp Class.var=v,...] [--seed N]

var _ctx: SimContext
var _env: SimEnv
var _pitch: SimPitch
var _bal: SimBallistics


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var part := "all"
	var seed_value := 1
	for i in args.size():
		if args[i] == "--exp":
			ToolExperiments.apply(args[i + 1])
		if args[i] == "--part":
			part = args[i + 1]
		if args[i] == "--seed":
			seed_value = int(args[i + 1])
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.trace = false
	var m := SimRunner.build(opts)
	_ctx = m.ctx
	_env = _ctx.env
	_pitch = _ctx.pitch
	_bal = _ctx.ballistics
	if part == "all" or part == "step":
		_step()
	if part == "all" or part == "solve":
		_solve()
	if part == "all" or part == "ground":
		_ground()
	if part == "all" or part == "frame":
		_frame(m)
	quit()


# --- step --------------------------------------------------------------------


func _launches() -> Array:
	var out := []
	var from := Vector3(-10.0, SimConsts.BALL_RADIUS, 4.0)
	for row in [[20.0, 1.3], [32.0, 1.9], [44.0, 2.4]]:
		var to := from + Vector3(float(row[0]), 0.0, 0.0)
		out.append(["lofted %d m" % int(row[0]), from, _bal.solve_lofted(from, to, float(row[1]), _env), Vector3.ZERO, false])
	var spin := Vector3.UP * 7.0
	var cross_to := from + Vector3(18.0, 1.7, 14.0)
	out.append(["cross, 7 rad/s", from, _bal.solve_lofted(from, cross_to, 1.5, _env, spin), spin, false])
	var goal := Vector3(_pitch.half_length, 1.2, 1.5)
	var spot := Vector3(_pitch.half_length - 22.0, SimConsts.BALL_RADIUS, -3.0)
	out.append(["shot 25 m/s", spot, _bal.solve_direct(spot, goal, 25.0, _env), Vector3.ZERO, false])
	for v in [14.0, 20.0]:
		var loft := SimBallistics.drive_loft(v)
		out.append(["ground pass %d m/s" % int(v), from, Vector3(v, loft, 0.0),
			Vector3(0.0, 0.0, v / SimConsts.BALL_RADIUS * SimBallistics.drive_backspin(loft)), loft <= 0.0])
	out.append(["chip", from, Vector3(8.0, 9.5, 0.0), Vector3(0.0, 0.0, 30.0), false])
	out.append(["dropping, bouncing", from + Vector3(0.0, 3.0, 0.0), Vector3(9.0, 0.0, 2.0), Vector3.ZERO, false])
	return out


func _step() -> void:
	print("\nstep: the forecast against the ball, metres apart")
	print("  %-22s %7s %7s %7s %7s   %s" % ["", "0.5 s", "1 s", "2 s", "worst", "first lands: forecast, ball (s) and apart (m)"])
	var traj := SimTrajectory.new()
	var worst_all := 0.0
	for row in _launches():
		var ball := SimBall.new()
		ball.reset(row[1])
		ball.launch(row[2], row[3])
		if row[4]:
			ball.grounded = true
		traj.recompute(ball, _env, _pitch)
		var fc_ground := traj.ground_index
		var fc_ground_at := traj.first_ground_point()
		var gaps := PackedFloat32Array()
		var land_tick := -1
		var land_at := Vector3.ZERO
		var airborne := not ball.grounded
		for tick in SimConsts.FORECAST_STEPS * 2:
			ball.integrate(SimConsts.DT, _env)
			if land_tick < 0 and airborne and ball.pos.y <= SimConsts.BALL_RADIUS \
					+ _env.surface_height(ball.pos.x, ball.pos.z) + 1e-3:
				land_tick = tick
				land_at = ball.pos
			airborne = not ball.grounded
			if tick % 2 == 1:
				gaps.append((traj.points[tick / 2] - ball.pos).length())
		var worst := 0.0
		for g in gaps:
			worst = maxf(worst, g)
		worst_all = maxf(worst_all, worst)
		var lands := "neither"
		if fc_ground >= 0 or land_tick >= 0:
			lands = "%.3f  %.3f   %.2f" % [traj.first_ground_time() if fc_ground >= 0 else -1.0,
				float(land_tick + 1) * SimConsts.DT if land_tick >= 0 else -1.0,
				(fc_ground_at - land_at).length() if fc_ground >= 0 and land_tick >= 0 else -1.0]
		print("  %-22s %7.3f %7.3f %7.3f %7.3f   %s" % [row[0], gaps[14], gaps[29], gaps[59], worst, lands])
	print("  worst of all %.3f m" % worst_all)


# --- solve -------------------------------------------------------------------


## The launch flown at the match step until it comes back down to `height`
## (or bounces): [along the line, across it, seconds].
func _fly_down(from: Vector3, vel: Vector3, spin: Vector3, to: Vector3) -> Array:
	var ball := SimBall.new()
	ball.pos = from
	ball.vel = vel
	ball.spin = spin
	ball.grounded = false
	var dir := SimConsts.horizontal(to - from).normalized()
	var t := 0.0
	var rising := vel.y > 0.0
	var at := from
	while t < 8.0:
		var falling := ball.vel.y < 0.0
		ball.integrate(SimConsts.DT, _env)
		t += SimConsts.DT
		if ball.vel.y <= 0.0:
			rising = false
		var land: float = maxf(to.y, SimConsts.BALL_RADIUS + _env.surface_height(ball.pos.x, ball.pos.z))
		at = ball.pos
		if not rising and (ball.pos.y <= land or (falling and ball.vel.y > 0.0)):
			break
	var rel := SimConsts.horizontal(at - from)
	return [rel.dot(dir), rel.x * dir.z - rel.z * dir.x, t]


func _solve() -> void:
	print("\nsolve: a lofted ball, flown at the match step, against what it was solved for")
	print("  %-26s %9s %9s %9s" % ["", "long (m)", "wide (m)", "late (s)"])
	var from := Vector3(-12.0, SimConsts.BALL_RADIUS, -6.0)
	var worst := 0.0
	for row in [[15.0, 1.1, 0.0, 0.0], [25.0, 1.6, 0.0, 0.0], [35.0, 2.0, 0.0, 0.0], [45.0, 2.5, 0.0, 0.0],
			[22.0, 1.5, 6.0, 1.7], [30.0, 1.8, 9.0, 1.7], [38.0, 2.1, -7.0, 0.0]]:
		var d := float(row[0])
		var to := from + Vector3(d * 0.9, float(row[3]), d * 0.436)
		to.y = maxf(to.y, SimConsts.BALL_RADIUS)
		var spin := Vector3.UP * float(row[2])
		var vel := _bal.solve_lofted(from, to, float(row[1]), _env, spin)
		var got := _fly_down(from, vel, spin, to)
		var asked := SimConsts.horizontal_length(to - from)
		print("  %-26s %9.2f %9.2f %9.3f" % ["%d m in %.1f s%s%s" % [int(d), row[1],
			", curl %d" % int(row[2]) if row[2] != 0.0 else "", ", to a head" if row[3] > 0.0 else ""],
			got[0] - asked, got[1], got[2] - float(row[1])])
		worst = maxf(worst, Vector2(got[0] - asked, got[1]).length())
	print("  worst %.2f m" % worst)

	print("\nsolve: a struck ball, flown at the match step, against the height asked for at its distance")
	print("  %-26s %9s %9s" % ["", "high (m)", "wide (m)"])
	var worst_y := 0.0
	for row in [[8.0, 20.0, 0.4, 0.0], [16.0, 24.0, 0.4, 0.0], [16.0, 24.0, 2.2, 0.0], [25.0, 27.0, 1.2, 0.0],
			[25.0, 22.0, 2.2, 0.0], [30.0, 26.0, 2.2, 5.0], [20.0, 18.0, 1.5, -6.0]]:
		var d := float(row[0])
		var spot := Vector3(_pitch.half_length - d, SimConsts.BALL_RADIUS, 2.0)
		var aim := Vector3(_pitch.half_length, float(row[2]), -1.0)
		var spin := Vector3.UP * float(row[3])
		var vel := _bal.solve_direct(spot, aim, float(row[1]), _env, spin)
		var ball := SimBall.new()
		ball.pos = spot
		ball.vel = vel
		ball.spin = spin
		ball.grounded = false
		var dist := SimConsts.horizontal_length(aim - spot)
		var dir := SimConsts.horizontal(aim - spot) / dist
		var last := spot
		var at := spot
		for _i in 600:
			ball.integrate(SimConsts.DT, _env)
			var run := SimConsts.horizontal_length(ball.pos - spot)
			if run >= dist:
				var back := SimConsts.horizontal_length(last - spot)
				at = last.lerp(ball.pos, clampf((dist - back) / maxf(run - back, 1e-4), 0.0, 1.0))
				break
			last = ball.pos
		var rel := SimConsts.horizontal(at - spot)
		print("  %-26s %9.3f %9.3f" % ["%d m at %d m/s, y %.1f%s" % [int(d), int(row[1]), row[2],
			", curl %d" % int(row[3]) if row[3] != 0.0 else ""], at.y - aim.y, rel.x * dir.z - rel.z * dir.x])
		worst_y = maxf(worst_y, absf(at.y - aim.y))
	print("  worst %.3f m" % worst_y)

	print("\nsolve: a bent ground pass, flown at the match step, against the spot it should slow to its pace at")
	print("  %-26s %9s %9s %9s" % ["", "long (m)", "wide (m)", "launch"])
	for row in [[14.0, 8.0], [22.0, 8.5], [30.0, 9.0], [38.0, 9.0]]:
		var d := float(row[0])
		var launch := _bal.ground_launch(d, float(row[1]), _env, 6.0, SimBallistics.BEND_LIFT)
		var speed := float(launch["speed"])
		var ball := SimBall.new()
		ball.reset(Vector3(-20.0, SimConsts.BALL_RADIUS, 0.0))
		var dir := Vector3.RIGHT.rotated(Vector3.UP, float(launch["yaw"]))
		ball.launch(dir * speed + Vector3.UP * (float(launch["loft"]) + SimBallistics.BEND_LIFT if float(launch["loft"]) > 0.0 else 0.0),
			Vector3(0.0, 6.0, 0.0) + Vector3.UP.cross(dir) * (-speed / SimConsts.BALL_RADIUS * float(launch["backspin"])))
		var start := ball.pos
		var t := 0.0
		while t < 8.0 and ball.vel.length() > float(row[1]):
			ball.integrate(SimConsts.DT, _env)
			t += SimConsts.DT
		print("  %-26s %9.2f %9.2f %9.1f" % ["%d m, arriving at %.1f" % [int(d), row[1]],
			ball.pos.x - start.x - d, ball.pos.z - start.z, speed])


# --- ground ------------------------------------------------------------------


func _ground() -> void:
	var flat := _env.duplicate_env()
	flat.surface_amplitude = 0.0
	flat.camber = 0.0
	print("\nground: what slows a ball (m/s^2), rolling on the grass and a hair above it")
	print("  %-10s %9s %9s" % ["pace", "rolling", "in the air"])
	for v in [4.0, 8.0, 12.0, 16.0, 20.0, 25.0]:
		var ball := SimBall.new()
		ball.reset()
		ball.vel = Vector3(v, 0.0, 0.0)
		ball.spin = Vector3(0.0, 0.0, -v / SimConsts.BALL_RADIUS)
		ball.grounded = true
		ball.integrate(SimConsts.DT, flat)
		var rolling: float = (v - ball.vel.x) / SimConsts.DT
		ball.reset(Vector3(0.0, 0.5, 0.0))
		ball.vel = Vector3(v, 0.0, 0.0)
		ball.grounded = false
		ball.integrate(SimConsts.DT, flat)
		print("  %-10s %9.2f %9.2f" % ["%d m/s" % int(v), rolling, (v - ball.vel.x) / SimConsts.DT])
	print("\nground: how far and how long a rolling ball runs")
	for v in [6.0, 10.0, 15.0, 20.0]:
		var ball := SimBall.new()
		ball.reset()
		ball.vel = Vector3(v, 0.0, 0.0)
		ball.spin = Vector3(0.0, 0.0, -v / SimConsts.BALL_RADIUS)
		ball.grounded = true
		var t := 0.0
		while ball.ground_speed() > 1e-3 and t < 30.0:
			ball.integrate(SimConsts.DT, flat)
			t += SimConsts.DT
		print("  rolled at %2d m/s: %5.1f m in %4.1f s" % [int(v), ball.pos.x, t])
	print("\nground: a ground pass, struck to arrive at its pace")
	print("  %-10s %9s %9s %9s %9s" % ["length", "arrives", "struck", "seconds", "runs to"])
	for d in [8.0, 15.0, 22.0, 30.0, 40.0]:
		var pace := SimPassModel.arrival_pace(_ctx, d, SimConsts.TEAM_HOME)
		var speed := _bal.ground_pass_speed(d, pace, _env)
		print("  %-10s %9.1f %9.1f %9.2f %9.1f" % ["%d m" % int(d), pace, speed,
			_bal.ground_travel_time(d, speed, _env), _bal.ground_pass_range(speed, _env)])
	# The rolling forecast beside the ball it forecasts.
	var traj := SimTrajectory.new()
	print("\nground: the forecast of a rolling ball against the ball, metres apart at 1 s and 2.5 s")
	for v in [5.0, 9.0, 14.0]:
		var ball := SimBall.new()
		ball.reset(Vector3(-15.0, SimConsts.BALL_RADIUS, 8.0))
		ball.vel = Vector3(v * 0.8, 0.0, v * 0.6)
		ball.spin = Vector3(ball.vel.z, 0.0, -ball.vel.x) / SimConsts.BALL_RADIUS
		ball.grounded = true
		ball.pos.y = SimConsts.BALL_RADIUS + _env.surface_height(ball.pos.x, ball.pos.z)
		traj.recompute(ball, _env, _pitch)
		var one := 0.0
		for tick in SimConsts.FORECAST_STEPS * 2:
			ball.integrate(SimConsts.DT, _env)
			if tick == 59:
				one = SimConsts.horizontal_length(traj.points[29] - ball.pos)
		print("  rolling at %2d m/s: %.3f  %.3f" % [int(v), one,
			SimConsts.horizontal_length(traj.points[SimConsts.FORECAST_STEPS - 1] - ball.pos)])


# --- frame -------------------------------------------------------------------


## One ball struck from 14 m to cross the line at `z` and `y`, played through
## the match's own out-of-play test: "goal", "out", or "play" if it is still
## on the pitch a second and a half later. In capitals if it came off the
## frame on the way.
func _strike_at(m: SimMatch, z: float, y: float, speed: float, from_z: float) -> String:
	var ctx := m.ctx
	var goals: int = ctx.score[0] + ctx.score[1]
	for p in ctx.players:
		p.on_pitch = false
	ctx.in_play = true
	var spot := Vector3(_pitch.half_length - 14.0, SimConsts.BALL_RADIUS, from_z)
	var aim := Vector3(_pitch.half_length, y, z)
	ctx.ball.reset(spot)
	ctx.ball.launch(_bal.solve_direct(spot, aim, speed, _env), Vector3.ZERO)
	var got := "play"
	for _i in 90:
		ctx.ball.integrate(SimConsts.DT, _env)
		m._check_ball_out_of_play()
		if ctx.score[0] + ctx.score[1] > goals:
			got = "goal"
			break
		if not ctx.in_play:
			got = "out"
			break
	return got.to_upper() if ctx.ball.frame_struck else got


## The same strike with the frame as built and with it standing: the letter
## for the first, and whether the second touched it.
func _both(m: SimMatch, z: float, y: float, from_z: float) -> Array:
	var got := _strike_at(m, z, y, 22.0, from_z)
	var built := SimBall.goal_frame
	SimBall.goal_frame = true
	var standing := _strike_at(m, z, y, 22.0, from_z)
	SimBall.goal_frame = built
	return [got.substr(0, 1), standing == standing.to_upper()]


func _frame(m: SimMatch) -> void:
	var post: float = _pitch.goal_half_width
	print("\nframe: balls struck from 14 m at 22 m/s to cross the line every 4 cm across a post, then up the bar")
	print("  (g goal, o out, p still in play; in capitals off the frame)")
	var reach := 0
	var off := 0
	for from_z in [0.0, -12.0, 12.0]:
		var line := "  a post, struck from z %5.1f: " % from_z
		var z := post - 0.29
		while z <= post + 0.41 + 1e-6:
			var got := _both(m, z, 1.0, from_z)
			line += "%s " % got[0]
			reach += 1 if got[1] else 0
			off += 1 if got[1] and got[0] == String(got[0]).to_upper() else 0
			z += 0.04
		print(line)
	var bar: float = _pitch.goal_height
	var line_bar := "  the bar, struck from z   0.0: "
	var y := bar - 0.29
	while y <= bar + 0.41 + 1e-6:
		var got := _both(m, 0.5, y, 0.0)
		line_bar += "%s " % got[0]
		reach += 1 if got[1] else 0
		off += 1 if got[1] and got[0] == String(got[0]).to_upper() else 0
		y += 0.04
	print(line_bar)
	print("  of %d balls whose path meets the frame, %d came off it" % [reach, off])
