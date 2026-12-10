class_name TestGoalFrame
extends SimTestCase
## The goal frame (`SimBall.goal_frame`): the mechanisms, not match rates.
##
## - A ball comes off a post and the bar, with the frame's share of the pace
##   it went in at and all of the pace it had along it.
## - Inside the posts' faces and clear of them it is not touched, and there is
##   no frame where no goals stand.
## - The forecast has the frame, because it is the ball's own step; a solver's
##   trial flight does not.
## - With a frame standing a goal is judged where the ball passed the back of
##   it: a ball across the goal inside the far post is in.
## - A shot that comes off the frame ends there (`SimMatch._off_the_frame`).


func run() -> void:
	_a_ball_comes_off_a_post_and_the_bar()
	_what_misses_the_frame_is_not_touched()
	_the_forecast_has_the_frame_and_a_solver_does_not()
	_across_the_goal_inside_the_far_post_is_a_goal()
	_a_shot_off_the_frame_ends_there()


## Flat grass with a regulation pitch's goals on it.
static func _with_goals() -> SimEnv:
	var env := dry_env()
	env.surface_amplitude = 0.0
	env.camber = 0.0
	env.stand_goals(SimPitch.regulation())
	return env


## A ball in flight at `from` with `vel`, stepped for `seconds`.
static func _fly(env: SimEnv, from: Vector3, vel: Vector3, seconds: float) -> SimBall:
	var b := SimBall.new()
	b.pos = from
	b.vel = vel
	b.grounded = false
	advance(b, env, seconds)
	return b


func _a_ball_comes_off_a_post_and_the_bar() -> void:
	var env := _with_goals()
	var r := SimConsts.GOAL_FRAME_RADIUS
	var post := Vector3(env.frame_x - r, 0.0, env.frame_half_width + r)
	# Square at the middle of a post, a metre up, from four metres out.
	var b := SimBall.new()
	b.pos = Vector3(post.x - 4.0, 1.0, post.z)
	b.vel = Vector3(20.0, 2.0, 0.0)
	b.grounded = false
	var into := 0.0
	for _i in 30:
		into = b.vel.x
		b.integrate(SimConsts.DT, env)
		if b.frame_struck:
			break
	check(b.frame_struck, "a ball struck at a post meets it")
	check(not b.frame_hit_bar, "and it is the post it met")
	check_near(b.frame_hit_at.x, post.x - SimConsts.BALL_RADIUS - r, 0.01, "at its face, a ball's radius off it")
	# In the step that met it: the air's share of one tick is the tolerance.
	check_near(b.vel.x, -into * SimConsts.GOAL_FRAME_RESTITUTION, 0.15, "it comes back with the frame's share of the pace it went in at")
	check_less(b.pos.x, post.x - SimConsts.BALL_RADIUS - r + 1e-4, "and is in front of the post, not through it")
	# Glancing: half a ball inside the post's middle, so it goes on and in.
	var glance := _fly(env, Vector3(post.x - 4.0, 1.0, post.z - 0.2), Vector3(20.0, 0.0, 0.0), 0.3)
	check(glance.frame_struck, "a ball half on the post meets it")
	check_less(glance.vel.z, -1.0, "and is turned away from it, into the goal")
	check_greater(glance.vel.x, 1.0, "going on, not back")
	# The pace along the post is not the frame's to take: a ball rising up it.
	var rising := _fly(env, Vector3(post.x - 2.0, 0.5, post.z), Vector3(15.0, 6.0, 0.0), 0.2)
	check(rising.frame_struck, "a rising ball meets the post")
	check_greater(rising.vel.y, 3.5, "and keeps its climb")
	# The bar, from underneath on the way up.
	var bar_y := env.frame_height + r
	var under := _fly(env, Vector3(env.frame_x - r - 3.0, bar_y - 1.6, 0.5), Vector3(18.0, 9.0, 0.0), 0.3)
	check(under.frame_struck and under.frame_hit_bar, "a ball climbing into the bar meets it")
	check_less(under.pos.y, bar_y, "and is sent down off it, not through it")
	# A shot covers more than the frame is wide in a tick: swept, not tested where it ends up.
	var hard := _fly(env, Vector3(post.x - 5.0, 1.0, post.z), Vector3(34.0, 0.0, 0.0), 0.3)
	check(hard.frame_struck, "the hardest ball struck does not step over the post")
	# Along the grass.
	var rolled := SimBall.new()
	rolled.reset(Vector3(post.x - 3.0, SimConsts.BALL_RADIUS, post.z))
	rolled.vel = Vector3(9.0, 0.0, 0.0)
	rolled.spin = Vector3(0.0, 0.0, -9.0 / SimConsts.BALL_RADIUS)
	advance(rolled, env, 0.6)
	check(rolled.frame_struck and rolled.vel.x < 0.0, "a ball rolled at the post comes back off it")
	check(rolled.grounded, "still on the grass")


func _what_misses_the_frame_is_not_touched() -> void:
	var env := _with_goals()
	var r := SimConsts.GOAL_FRAME_RADIUS
	var reach := SimConsts.BALL_RADIUS + r
	var face := env.frame_half_width
	var x := env.frame_x - 4.0
	# A hand inside the post's inside face, and a hand outside its outside one.
	var inside := _fly(env, Vector3(x, 1.0, face - SimConsts.BALL_RADIUS - 0.03), Vector3(22.0, 0.0, 0.0), 0.3)
	check(not inside.frame_struck, "a ball clear inside the post goes in untouched")
	check_greater(inside.pos.x, env.frame_x, "and is over the line")
	var outside := _fly(env, Vector3(x, 1.0, face + r + reach + 0.03), Vector3(22.0, 0.0, 0.0), 0.3)
	check(not outside.frame_struck, "a ball clear outside it goes by untouched")
	var over := _fly(env, Vector3(x, env.frame_height + r + reach + 0.1, 0.0), Vector3(22.0, 0.5, 0.0), 0.2)
	check(not over.frame_struck, "and one over the bar goes over")
	# No goals stood: grass a bench or a table is flown over.
	var bare := dry_env()
	var through := _fly(bare, Vector3(x, 1.0, face + r), Vector3(22.0, 0.0, 0.0), 0.3)
	check(not through.frame_struck, "where no goals stand there is no frame")
	check(not _fly(env.duplicate_env(), Vector3(x, 1.0, face + r), Vector3(22.0, 0.0, 0.0), 0.3).frame_struck,
		"and a copy of the grass does not take the goals with it")
	# The switch off is the engine before it.
	SimBall.goal_frame = false
	var before := _fly(env, Vector3(x, 1.0, face + r), Vector3(22.0, 0.0, 0.0), 0.3)
	SimBall.goal_frame = true
	check(not before.frame_struck and before.pos.x > env.frame_x, "with the switch off the ball goes through the post")


func _the_forecast_has_the_frame_and_a_solver_does_not() -> void:
	var env := _with_goals()
	var pitch := SimPitch.regulation()
	var r := SimConsts.GOAL_FRAME_RADIUS
	var post := Vector3(env.frame_x - r, 0.0, env.frame_half_width + r)
	var b := SimBall.new()
	b.pos = Vector3(post.x - 6.0, 1.0, post.z)
	b.vel = Vector3(20.0, 3.0, 0.0)
	b.grounded = false
	var traj := SimTrajectory.new()
	traj.recompute(b, env, pitch)
	var furthest := -INF
	for i in traj.count:
		furthest = maxf(furthest, traj.points[i].x)
	check_less(furthest, post.x, "the forecast of a ball struck at a post has it come back off the post")
	advance(b, env, 1.0)
	check_less(traj.points[29].distance_to(b.pos), 1e-4, "and it is where the ball is a second on")
	# And rolled at it: a rolling ball's forecast is a straight line read off
	# a curve, which would run on through the post, so near a frame it is
	# stepped like the ball.
	var rolled := SimBall.new()
	rolled.reset(Vector3(post.x - 5.0, SimConsts.BALL_RADIUS, post.z))
	rolled.vel = Vector3(10.0, 0.0, 0.0)
	rolled.spin = Vector3(0.0, 0.0, -10.0 / SimConsts.BALL_RADIUS)
	traj.recompute(rolled, env, pitch)
	furthest = -INF
	for i in traj.count:
		furthest = maxf(furthest, traj.points[i].x)
	check_less(furthest, post.x, "the forecast of a ball rolled at a post has it come back too")
	check_near(traj.first_ground_time(), 0.0, 1e-6, "and it is still a ball on the grass now")
	# The same strike asked of a solver is flown in free air: it finds the
	# launch that reaches the point, post or no post.
	var solver := SimBallistics.new()
	var from := Vector3(post.x - 6.0, SimConsts.BALL_RADIUS, post.z)
	var to := Vector3(post.x + 4.0, 1.0, post.z)
	var with_frame := solver.solve_direct(from, to, 22.0, env)
	var without := SimBallistics.new().solve_direct(from, to, 22.0, env.duplicate_env())
	check_less(with_frame.distance_to(without), 1e-4, "a launch is solved through a post as if it were not there")


## A match with nobody on the pitch and the ball in play at `spot`, struck at
## 22 m/s to cross the goal line at `aim`: stepped through the ball and the
## match's own out-of-play test until it is given or a second and a half is up.
static func _struck_in_a_match(spot_back: float, from_z: float, aim_z: float, aim_y: float) -> SimMatch:
	var opts := SimRunner.Options.new()
	opts.trace = false
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	for p in ctx.players:
		p.on_pitch = false
	ctx.in_play = true
	var spot := Vector3(ctx.pitch.half_length - spot_back, SimConsts.BALL_RADIUS, from_z)
	ctx.ball.reset(spot)
	ctx.ball.launch(ctx.ballistics.solve_direct(spot, Vector3(ctx.pitch.half_length, aim_y, aim_z), 22.0, ctx.env), Vector3.ZERO)
	return m


func _across_the_goal_inside_the_far_post_is_a_goal() -> void:
	# Struck from wide to cross the back of the frame a hand inside the far
	# post's face: by the time the whole ball is over the line it is behind
	# that post, wider than its face, and it is a goal.
	var m := _struck_in_a_match(14.0, -12.0, SimConsts.GOAL_HALF_WIDTH - 0.09, 1.0)
	var ctx := m.ctx
	var wide_when_given := 0.0
	for _i in 90:
		ctx.ball.integrate(SimConsts.DT, ctx.env)
		if ctx.ball.over_goal_line(ctx.pitch):
			wide_when_given = absf(ctx.ball.pos.z)
		m._check_ball_out_of_play()
		if not ctx.in_play:
			break
	check(not ctx.ball.frame_struck, "the ball goes inside the far post untouched")
	check_greater(wide_when_given, ctx.pitch.goal_half_width, "when the whole of it is over the line it is behind the post")
	check_equal(ctx.score[0] + ctx.score[1], 1, "and it is a goal: judged where it passed the back of the frame")
	# The same ball a hand outside that post's middle comes off it and is not.
	var off := _struck_in_a_match(14.0, -12.0, SimConsts.GOAL_HALF_WIDTH + SimConsts.GOAL_FRAME_RADIUS + 0.1, 1.0)
	for _i in 90:
		off.ctx.ball.integrate(SimConsts.DT, off.ctx.env)
		off._check_ball_out_of_play()
		if not off.ctx.in_play:
			break
	check(off.ctx.ball.frame_struck, "a ball on the outside half of the post meets it")
	check_equal(off.ctx.score[0] + off.ctx.score[1], 0, "and is not a goal")


func _a_shot_off_the_frame_ends_there() -> void:
	var m := _struck_in_a_match(16.0, 0.0, SimConsts.GOAL_HALF_WIDTH + SimConsts.GOAL_FRAME_RADIUS, 1.0)
	var ctx := m.ctx
	var shooter: SimPlayer = ctx.players[ctx.team_players[SimConsts.TEAM_HOME][9]]
	# The shot's record as the strike opens it, and the ball his.
	ctx.ball.last_touch_player = shooter.id
	ctx.ball.last_touch_team = shooter.team
	ctx.ball.last_touch_tick = ctx.tick_index
	SimTouch._log_shot(ctx, shooter, ctx.ball.pos, Vector3(ctx.pitch.half_length, 1.0, 0.0), 0.3, false, 16.0)
	var shot := ctx.active_shot
	for _i in 60:
		ctx.ball.integrate(SimConsts.DT, ctx.env)
		if ctx.ball.frame_struck:
			m._off_the_frame()
			break
	var struck := ctx.telemetry.filter(SimTelemetry.Ev.WOODWORK)
	check_equal(struck.size(), 1, "a ball off the frame is in the log")
	if struck.size() == 1:
		check_equal(str(struck[0]["part"]), "post", "as the post")
		check_equal(int(struck[0]["p"]), shooter.id, "with the man whose ball it was")
	check_equal(str(shot.get("woodwork", "")), "post", "and on the shot it was")
	check(not ctx.ball.frame_struck, "the match has taken the report off the ball")
	SimReferee.close_shot(ctx, true)
	check_equal(str(shot.get("fate", "")), "off the post", "the shot ended at the post, whoever touched it next")
