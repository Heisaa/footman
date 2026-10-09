class_name TestTouch
extends SimTestCase
## The touch model (PLAN.md §3.3) and the Phase 1 dribbling criterion.
##
## The headline requirement is that the ball is never glued to a foot: a
## dribbler pushes it ahead and runs onto it, and sometimes the touch gets away
## from them. Both of those are what the tests below measure.


func run() -> void:
	_dribble_puts_the_ball_ahead()
	_the_ball_is_never_glued_to_a_foot()
	_touches_sometimes_get_away()
	_pressure_widens_the_error()
	_first_touch_leaves_residual_pace()
	_pass_solver_lands_near_the_target()
	_execution_accuracy_falls_off_with_distance()
	_the_ball_is_on_a_foot()
	_the_curl_comes_off_the_striking_foot()
	_momentum_reads_the_body()
	_the_first_touch_turns_the_body()
	_the_shield_is_the_body()
	_a_faster_ball_is_harder_to_turn_first_time()
	_taking_it_down_defers_to_the_controlled_ball()
	_time_on_the_ball_counts_the_man_coming()
	_the_pass_prices_the_receivers_touch()
	_a_harder_strike_finds_less_of_the_frame()
	_the_lookahead_puts_the_defence_back()


static func _drill_context(seed_value: int = 5) -> SimContext:
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.minutes = 1.0
	return SimRunner.build(opts).ctx


func _dribble_puts_the_ball_ahead() -> void:
	var ctx := _drill_context()
	var p := ctx.players[9]
	p.pos = Vector3.ZERO
	p.vel = Vector3(5.0, 0.0, 0.0)
	p.facing = 0.0
	ctx.ball.reset(Vector3(0.5, SimConsts.BALL_RADIUS, 0.0))
	SimTouch.dribble(ctx, p, Vector3(1, 0, 0), 0.7)
	check_greater(ctx.ball.vel.x, p.vel.x, "a dribble touch must move the ball ahead of the runner")
	check_less(ctx.ball.vel.x, p.vel.x + 6.0, "but not blast it away")
	check_near(ctx.ball.vel.y, 0.0, 0.01, "a dribble touch keeps the ball down")


func _the_ball_is_never_glued_to_a_foot() -> void:
	# Run a real match and watch the distance from the ball to whoever last
	# touched it. If the ball were glued, that distance would sit near zero.
	#
	# Both bounds below are *shares of the samples*, and a share is settled long
	# before the whole-match count is. Ten match-minutes at the default clock
	# rate is 3600 ticks, so the `> 1000 samples` floor has room for a stoppage
	# or two; four was 1440, and one goal's restart took it under.
	var opts := SimRunner.Options.new()
	opts.seed_value = 21
	opts.minutes = 10.0
	var m := SimRunner.build(opts)
	var samples := 0
	var glued := 0
	var free_running := 0
	while not m.finished:
		m.tick()
		if not m.ctx.in_play:
			continue
		var holder := m.ctx.ball.last_touch_player
		if holder < 0:
			continue
		var d := m.ctx.players[holder].dist_to(m.ctx.ball.ground_pos())
		samples += 1
		if d < 0.35:
			glued += 1
		if d > 2.0:
			free_running += 1
	check_greater(float(samples), 1000.0, "the drill must have produced samples")
	check_less(float(glued) / float(samples), 0.25, "the ball must not sit on a player's foot")
	# Was 0.35, and it failed at 0.332 the moment rolling resistance went up
	# (SimConsts.ROLL_DECEL_DRY, 1.0 -> 1.6). That is the friction doing its job
	# rather than the ball becoming glued: a loose ball dies sooner, so it spends
	# fewer ticks out on its own before someone reaches it. The bound exists to
	# catch a ball welded to a foot, which would drive this toward zero, so it
	# still has plenty to say at 0.30 -- and it is deliberately a round number
	# below the measurement rather than fitted to it.
	check_greater(float(free_running) / float(samples), 0.30, "the ball must spend real time away from everyone")


func _touches_sometimes_get_away() -> void:
	# The same intent, repeated, must not produce the same outcome: execution
	# error is where the 50/50s come from.
	var ctx := _drill_context(31)
	var p := ctx.players[9]
	var angles := PackedFloat32Array()
	for i in 200:
		p.pos = Vector3.ZERO
		p.vel = Vector3(6.0, 0.0, 0.0)
		p.touch_cooldown = 0.0
		ctx.ball.reset(Vector3(0.4, SimConsts.BALL_RADIUS, 0.0))
		SimTouch.dribble(ctx, p, Vector3(1, 0, 0), 0.6)
		angles.append(atan2(ctx.ball.vel.z, ctx.ball.vel.x))
	var spread := SimValidation.sd_of(angles)
	check_greater(spread, 0.01, "dribble touches must vary")
	check_less(spread, 0.5, "but not wildly")
	var worst := 0.0
	for a in angles:
		worst = maxf(worst, absf(a))
	check_greater(worst, spread * 1.8, "some touches must genuinely get away")


func _pressure_widens_the_error() -> void:
	var ctx := _drill_context(41)
	var p := ctx.players[9]
	p.pos = Vector3.ZERO
	p.vel = Vector3(4.0, 0.0, 0.0)
	ctx.pressure[p.id] = 0.0
	var calm := SimStrikeModel.aim_sigma(ctx, p, p.attrs.passing, 20.0, 0.055)
	ctx.pressure[p.id] = 2.0
	var harried := SimStrikeModel.aim_sigma(ctx, p, p.attrs.passing, 20.0, 0.055)
	check_greater(harried, calm * 1.15, "pressure must widen the error distribution")


func _first_touch_leaves_residual_pace() -> void:
	var ctx := _drill_context(51)
	var p := ctx.players[9]
	p.pos = Vector3.ZERO
	p.attrs.first_touch = 0.1
	p.attrs.technique = 0.1
	p.refresh_caps()
	var loose := 0
	for i in 60:
		p.touch_cooldown = 0.0
		ctx.ball.reset(Vector3(0.5, SimConsts.BALL_RADIUS, 0.0))
		ctx.ball.vel = Vector3(-18.0, 0.0, 0.0)
		SimReceive.first_touch(ctx, p, Vector3(1, 0, 0))
		if ctx.ball.ground_speed() > 3.0:
			loose += 1
	check_greater(float(loose), 20.0, "a poor first touch must leave the ball loose")


func _pass_solver_lands_near_the_target() -> void:
	var env := dry_env()
	var b := SimBallistics.new()
	for distance in [8.0, 18.0, 30.0]:
		var speed := b.ground_pass_speed(distance, 4.0, env)
		var run := b.ground_pass_range(speed, env)
		# A pass solved to arrive at 4 m/s is still travelling when it gets
		# there, so its total range is necessarily longer than the pass itself.
		check_greater(run, distance, "a pass must at least reach its target")
		var travel := b.ground_travel_time(distance, speed, env)
		check_between(travel, distance / 22.0, distance / 5.0, "a pass must arrive in a plausible time")
	# A lofted ball has to land near where it was aimed.
	var target := Vector3(28.0, 0.0, 6.0)
	var vel := b.solve_lofted(Vector3(0.0, SimConsts.BALL_RADIUS, 0.0), target, 1.5, env)
	var ball := launch_ball(vel)
	var closest := 999.0
	for i in 300:
		ball.integrate(SimConsts.DT, env)
		closest = minf(closest, SimConsts.horizontal_length(ball.pos - target))
		if ball.grounded:
			break
	check_less(closest, 3.0, "the lofted solver must land the ball near its target")


func _execution_accuracy_falls_off_with_distance() -> void:
	var ctx := _drill_context(61)
	var p := ctx.players[9]
	p.pos = Vector3.ZERO
	p.vel = Vector3.ZERO
	var near := SimStrikeModel.execution_accuracy(ctx, p, p.attrs.passing, 10.0, 0.055, SimPassModel.pass_tolerance(10.0))
	var far := SimStrikeModel.execution_accuracy(ctx, p, p.attrs.passing, 45.0, 0.055, SimPassModel.pass_tolerance(45.0))
	check_greater(near, 0.75, "a ten-metre pass is nearly always struck as intended")
	check_less(far, near - 0.15, "a forty-five-metre pass is not")


## `docs/THE_FOOTBALL.md` 35. The mechanism, not an outcome: the geometry of
## which side the ball is on, and that the side changes what a strike costs.
## Nothing here asserts that footedness makes the football better, because
## nobody has decided which way any match number should move for it.
func _the_ball_is_on_a_foot() -> void:
	var ctx := _drill_context()
	var p := ctx.players[9]
	p.pos = Vector3.ZERO
	p.vel = Vector3.ZERO
	p.facing = 0.0  # Facing +X, so +Z is his right.
	var right := Vector3(0, 0, 1)
	var left := Vector3(0, 0, -1)

	check_near(SimStrikeModel.lateral_of(p, right), 1.0, 0.01, "+Z is the right of a man facing +X")
	check_near(SimStrikeModel.lateral_of(p, left), -1.0, 0.01, "and -Z is his left")
	check_near(SimStrikeModel.lateral_of(p, Vector3(1, 0, 0)), 0.0, 0.01, "straight ahead is neither")

	# A right-footer opens onto his left. The ball to his right is the awkward
	# one, and that is the whole asymmetry the mechanic exists to create.
	p.attrs.foot = SimAttributes.FOOT_RIGHT
	p.attrs.weak_foot = 0.2
	check_near(SimStrikeModel.foot_cost(p, left), 0.0, 0.01, "a right-footer plays the ball to his left for nothing")
	check_greater(SimStrikeModel.foot_cost(p, right), 0.4, "and pays to play it to his right")
	check_greater(SimStrikeModel.aim_sigma(ctx, p, 0.6, 20.0, 0.05, right),
		SimStrikeModel.aim_sigma(ctx, p, 0.6, 20.0, 0.05, left),
		"so the ball on his wrong side is struck worse")
	check_less(SimStrikeModel.strike_range(p, right, 40.0), SimStrikeModel.strike_range(p, left, 40.0),
		"and struck shorter")

	# Mirrored, or the model has a handedness of its own.
	p.attrs.foot = SimAttributes.FOOT_LEFT
	check_near(SimStrikeModel.foot_cost(p, right), 0.0, 0.01, "and a left-footer is the mirror of him")
	check_greater(SimStrikeModel.foot_cost(p, left), 0.4, "in both directions")

	# The dial has to reach both ends. A genuinely two-footed player pays
	# nothing either way, which is what stops this being a flat tax on everyone.
	p.attrs.weak_foot = 1.0
	check_near(SimStrikeModel.foot_cost(p, right), 0.0, 0.01, "a two-footed man has no wrong side")
	check_near(SimStrikeModel.foot_cost(p, left), 0.0, 0.01, "on either flank")


## `docs/THE_FOOTBALL.md` 36. The sign is the point: the curl used to be
## zero-mean, so this asserts which way the ball goes and not how far.
func _the_curl_comes_off_the_striking_foot() -> void:
	var ctx := _drill_context()
	var p := ctx.players[9]
	p.pos = Vector3.ZERO
	p.vel = Vector3.ZERO
	p.facing = 0.0
	p.attrs.technique = 0.9
	p.attrs.weak_foot = 0.05  # One-footed, so the strong foot strikes everything.
	var ahead := Vector3(1, 0, 0)

	# Spin about +UP deflects the ball toward UP.cross(vel), which is the
	# striker`s left. The inside of the right boot turns it that way.
	p.attrs.foot = SimAttributes.FOOT_RIGHT
	var mean_right := 0.0
	for i in 200:
		mean_right += SimStrikeModel.curl_for(ctx, p, ahead, SimStrikeModel.CROSS_CURL, SimStrikeModel.CROSS_CURL_SIGMA)
	check_greater(mean_right / 200.0, 0.5, "a right-footed strike bends to his left")

	p.attrs.foot = SimAttributes.FOOT_LEFT
	var mean_left := 0.0
	for i in 200:
		mean_left += SimStrikeModel.curl_for(ctx, p, ahead, SimStrikeModel.CROSS_CURL, SimStrikeModel.CROSS_CURL_SIGMA)
	check_less(mean_left / 200.0, -0.5, "and a left-footed one to his right")

	# And the bend a viewer would actually name: a right-footed corner from the
	# left flag swings in. The taker stands at the corner facing the goalmouth,
	# which is what `SimSetPiece` sets his body to before he strikes it.
	var goal := ctx.pitch.target_goal(p.team)
	var flag := Vector3(goal.x, 0.0, -ctx.pitch.half_width)
	p.pos = flag
	p.attrs.foot = SimAttributes.FOOT_RIGHT
	var upfield := SimConsts.horizontal(goal - flag)
	p.facing = atan2(upfield.z, upfield.x)
	var aim := goal + Vector3(-6.5 * ctx.pitch.attack_dir(p.team), 2.1, 0.0)
	var curl := SimStrikeModel.curl_for(ctx, p, aim - flag, SimStrikeModel.CROSS_CURL, 0.0)
	# Positive yaw sends it to his left, and facing the goalmouth from that flag
	# his left is the goal.
	var bend := Vector3.UP.cross(SimConsts.horizontal(aim - flag).normalized()) * curl
	check_greater(bend.dot(SimConsts.horizontal(goal - aim).normalized()), 0.0,
		"a right-footed corner from the left flag swings toward the goal")


func _momentum_reads_the_body() -> void:
	# The run-up behind a strike is the pace along the hips, not the pace: the
	# body is its own state, and a shuffle across it carries no swing.
	var p := make_player(0.6, 0.6)
	p.facing = 0.0
	p.vel = Vector3(0.0, 0.0, 6.0)
	check_near(SimStrikeModel.momentum_of(p), SimStrikeModel.FACING_STATIC_SHARE, 1e-6, "a man shuffling across his hips has a standing man's run-up")
	p.vel = Vector3(-6.0, 0.0, 0.0)
	check_near(SimStrikeModel.momentum_of(p), SimStrikeModel.FACING_STATIC_SHARE, 1e-6, "and so has a backpedal")
	p.vel = Vector3(6.0, 0.0, 0.0)
	check_greater(SimStrikeModel.momentum_of(p), 0.8, "a man running through his hips has most of it")
	check_near(SimStrikeModel.strike_scale(p, Vector3(1, 0, 0)), 1.0, 1e-6, "and a ball straight ahead costs nothing either way")


func _the_first_touch_turns_the_body() -> void:
	# A ball running up the pitch, taken across into +X by a man facing along
	# its line: the hips turn with the ball, by no more than the ball turned.
	var ctx := _drill_context()
	var p := ctx.players[9]
	p.pos = Vector3.ZERO
	p.vel = Vector3.ZERO
	p.facing = PI * 0.5
	p.attrs.first_touch = 0.7
	p.attrs.technique = 0.7
	ctx.ball.reset(Vector3(0.0, SimConsts.BALL_RADIUS, -0.3))
	ctx.ball.vel = Vector3(0.0, 0.0, 6.0)
	SimReceive.first_touch(ctx, p, Vector3(1, 0, 0))
	check_near(angle_difference(p.facing, 0.0), 0.0, 0.05, "the first touch turns the body onto the ball it set")
	check_greater(p.look_target.x - p.pos.x, 1.0, "and holds the look there")


func _the_shield_is_the_body() -> void:
	var carrier := make_player()
	carrier.pos = Vector3.ZERO
	carrier.facing = 0.0
	var man := make_player()
	man.pos = Vector3(-2.0, 0.0, 0.0)
	check_near(SimDuel.shielded(carrier, man), 1.0, 1e-6, "a man square at his back is fully shielded")
	man.pos = Vector3(2.0, 0.0, 0.0)
	check_near(SimDuel.shielded(carrier, man), 0.0, 1e-6, "a man in his face is not")
	man.pos = Vector3(0.0, 0.0, 2.0)
	check_near(SimDuel.shielded(carrier, man), 0.5, 1e-6, "and side-on is half")


## The first-time strike's aim error grows with the pace of the ball being
## turned, not only with the turn, and the pace is the ball's against the man.
func _a_faster_ball_is_harder_to_turn_first_time() -> void:
	var square := Vector3(0.0, 0.0, 1.0)
	var slow := SimTouch.first_time_aim(Vector3(-4.0, 0.0, 0.0), square)
	var firm := SimTouch.first_time_aim(Vector3(-8.0, 0.0, 0.0), square)
	var driven := SimTouch.first_time_aim(Vector3(-16.0, 0.0, 0.0), square)
	check_less(slow, firm, "a slow ball is easier to put square first time than a firm one")
	check_less(firm, driven, "and a driven one is harder still")
	var back := Vector3(1.0, 0.0, 0.0)
	check_near(SimTouch.first_time_aim(Vector3(-16.0, 0.0, 0.0), back),
		SimTouch.first_time_aim(Vector3(-4.0, 0.0, 0.0), back), 1e-6,
		"a layoff straight back is the ball's own pace doing the work, at any pace")
	var ctx := _drill_context(41)
	var p := ctx.players[9]
	ctx.ball.vel = Vector3(9.0, 0.0, 0.0)
	p.vel = Vector3.ZERO
	var standing := SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, p), square)
	p.vel = Vector3(7.0, 0.0, 0.0)
	var running_on := SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, p), square)
	check_less(running_on, standing, "a ball he runs onto comes at him slower than one he stands for")


## Taking an arriving ball down is priced against the ball he would play once
## it is under control, not against the first-time one: a cleaner strike after
## the touch makes the touch worth more.
func _taking_it_down_defers_to_the_controlled_ball() -> void:
	var ctx := _drill_context(41)
	var p := ctx.players[9]
	var ahead := p.pos + Vector3(ctx.pitch.attack_dir(p.team) * 15.0, 0.0, 0.0)
	var ball := {"action": SimDecision.Action.GROUND_PASS, "end": ahead, "success": 0.5,
		"gain": 0.3, "loss": 0.05, "bias": 1.0}
	var hold := {"action": SimDecision.Action.HOLD, "end": p.pos, "success": 0.9,
		"gain": 0.0, "loss": 0.05, "bias": 1.0}
	SimDecision.candidates.clear()
	SimDecision.candidates.append(ball)
	SimDecision.candidates.append(hold)
	var first_time_only := SimDecision.hold_score(ctx, p, hold, 0)
	ball["set_success"] = 0.8
	var controlled := SimDecision.hold_score(ctx, p, hold, 0)
	check_greater(controlled, first_time_only, "a cleaner ball after the touch makes the touch worth more")
	check_near(float(SimDecision.as_controlled(ball)["success"]), 0.8, 1e-6,
		"the deferred ball is the controlled one")
	SimDecision.candidates.clear()


## A man sprinting in from nine metres is outside every distance the pressure
## field reads, and he is on the receiver in about a second: time on the ball
## counts him.
func _time_on_the_ball_counts_the_man_coming() -> void:
	var ctx := _drill_context(41)
	var p := ctx.players[9]
	for oid in ctx.opponent_ids(p.team):
		ctx.players[oid].pos = Vector3(-40.0, 0.0, 30.0)
		ctx.players[oid].vel = Vector3.ZERO
	p.pos = Vector3.ZERO
	p.vel = Vector3.ZERO
	ctx.update_pressure()
	var alone := ctx.closed_on(p)
	var o := ctx.players[ctx.opponent_ids(p.team)[3]]
	o.pos = Vector3(9.0, 0.0, 0.0)
	o.vel = Vector3(-7.0, 0.0, 0.0)
	SimPerception.ensure_storage(ctx)
	ctx.belief_ticks[p.id * ctx.players.size() + o.id] = -1
	ctx.update_pressure()
	check_near(ctx.pressure_on(p) + ctx.challenge_on(p), 0.0, 1e-6, "nine metres out reads as no pressure")
	check_near(alone, 0.0, 1e-6, "nobody near is open")
	check_greater(ctx.closed_on(p), 0.2, "but a man there at a sprint is closing him down")


## The receiver's touch is priced at the pace the ball meets him and the time
## he will have once it does.
func _the_pass_prices_the_receivers_touch() -> void:
	var ctx := _drill_context(41)
	var passer := ctx.players[8]
	var mate := ctx.players[9]
	for oid in ctx.opponent_ids(passer.team):
		ctx.players[oid].pos = Vector3(-40.0, 0.0, 30.0)
		ctx.players[oid].vel = Vector3.ZERO
	var point := Vector3(10.0, 0.0, 0.0)
	var soft := SimPassModel.receiver_touch(ctx, passer, mate, point, 1.0, 5.0)
	var firm := SimPassModel.receiver_touch(ctx, passer, mate, point, 1.0, 14.0)
	check_greater(soft, firm, "a firm ball is a harder touch than a soft one")
	var o := ctx.players[ctx.opponent_ids(passer.team)[3]]
	o.pos = point + Vector3(2.0, 0.0, 0.0)
	var closed := SimPassModel.receiver_touch(ctx, passer, mate, point, 1.0, 14.0)
	check_less(closed, firm, "and costs more on a man about to be closed down")


## The decision prices a harder strike as the share of the frame it still
## finds: wider error, less of the goal.
func _a_harder_strike_finds_less_of_the_frame() -> void:
	var ctx := _drill_context(41)
	check_near(SimStrikeModel.normal_cdf(0.0), 0.5, 1e-6, "the middle of the normal is a half")
	check_near(SimStrikeModel.normal_cdf(1.0), 0.8413, 1e-3, "and one sigma is 84%")
	var goal := ctx.pitch.target_goal(SimConsts.TEAM_HOME)
	var from := goal + Vector3(-ctx.pitch.attack_dir(SimConsts.TEAM_HOME) * 16.0, 0.0, 3.0)
	var aim := Vector3(goal.x, 0.6, 2.5)
	var set_strike := SimStrikeModel.on_target(ctx, from, aim, 0.05, SimTouch.SHOT_ELEVATION_SPREAD)
	var ft := SimStrikeModel.on_target(ctx, from, aim, 0.05 * SimTouch.FIRST_TIME_HARD,
		SimTouch.SHOT_ELEVATION_SPREAD)
	check_less(ft, set_strike, "a first-time ball forced square finds less of the frame")
	var p := ctx.players[0]
	check_near(SimTouch.volley_sigma(p, SimConsts.BALL_RADIUS), 1.0, 1e-6, "a ball at rest is no volley")
	check_near(SimTouch.volley_power(SimConsts.BALL_RADIUS), 1.0, 1e-6, "and adds no pace")
	check_greater(SimTouch.volley_sigma(p, SimConsts.BALL_RADIUS + 0.4), 1.0, "a ball off the grass is")


## The run-worth-waiting-for lookahead moves the defence and puts it back
## exactly: the match is not touched by the question.
func _the_lookahead_puts_the_defence_back() -> void:
	var ctx := _drill_context(41)
	var team := SimConsts.TEAM_HOME
	var before := PackedVector3Array()
	for oid in ctx.opponent_ids(team):
		ctx.players[oid].desired_vel = Vector3(3.0, 0.0, -2.0)
		before.append(ctx.players[oid].pos)
	SimDecision._advance_defence(ctx, team, 1.0)
	var o := ctx.players[ctx.opponent_ids(team)[2]]
	check_near(o.pos.distance_to(before[2]), sqrt(13.0), 1e-4, "a defender is advanced by where his legs are taking him")
	SimDecision._restore_defence(ctx, team)
	var same := true
	for i in ctx.opponent_ids(team).size():
		same = same and ctx.players[ctx.opponent_ids(team)[i]].pos == before[i]
	check(same, "and every one is put back where he stood")
