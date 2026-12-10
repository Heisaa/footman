class_name TestHeader
extends SimTestCase
## A header is a forehead on a ball (`SimAerial`, *The head on the ball*):
## the ball is where his head can be (`HEAD_RANGE`), the push comes off his
## forehead (`off_the_forehead`), and the pace is what his neck's speed gives
## the ball that met it (`header_pace`).


func run() -> void:
	_the_pace_is_the_necks()
	_the_header_played_is_the_one_priced()
	_the_ball_is_at_his_head()
	_the_push_is_off_his_forehead()
	_behind_his_ear_it_is_glanced()
	_a_mishit_stays_on_his_forehead()
	_the_view_is_told_when_it_reaches_him()
	_he_goes_where_his_head_meets_it()
	_he_watches_his_own_sides_ball_in()


func _the_pace_is_the_necks() -> void:
	var cross := Vector3(-15.0, -5.0, 0.0)
	var pace := cross.length()
	var neck := 5.0
	var back := SimAerial.header_pace(cross, -cross / pace, neck, Vector3.ZERO)
	check_near(back, SimAerial.HEAD_GIVES * (neck + pace) - pace, 0.01,
		"a ball sent back the way it came leaves at what the head gives less what the ball brought")
	check_near(SimAerial.header_pace(cross, -cross / pace, 0.0, Vector3.ZERO),
		(SimAerial.HEAD_GIVES - 1.0) * pace, 0.01, "off a head held still, what a wall returns")
	var across := SimAerial.header_pace(cross, Vector3(0.0, 0.0, 1.0), neck, Vector3.ZERO)
	check_greater(across, back + 1.0, "turned across him it keeps more of its pace than sent back")
	check_near(SimAerial.head_speed_for(cross, Vector3(0.0, 0.0, across), Vector3.ZERO), neck, 0.01,
		"and that pace is the one his neck's speed gives, read back")
	var on := SimAerial.header_pace(cross, (cross / pace).rotated(Vector3.UP, deg_to_rad(15.0)), neck, Vector3.ZERO)
	check_greater(on, pace * 0.96, "a glance keeps the pace the ball came with")
	var run := SimAerial.header_pace(cross, -cross / pace, neck, Vector3(4.0, 0.0, 0.0))
	check_greater(run, back + 4.0, "a man running into it heads it harder than one standing")
	var away := SimAerial.header_pace(cross, -cross / pace, neck, Vector3(-4.0, 0.0, 0.0))
	check_less(away, back - 4.0, "and one backing away from it, softer")
	var poor := make_player()
	var good := make_player()
	poor.attrs.heading = 0.2
	good.attrs.heading = 0.9
	check_greater(SimAerial.neck_speed(good), SimAerial.neck_speed(poor) + 1.0,
		"the neck's speed is his heading")


func _the_header_played_is_the_one_priced() -> void:
	var ctx := TestClearingHeader._settled_match().ctx
	var p := TestClearingHeader._defender(ctx)
	var keep := SimStrikeModel.noise_scale
	SimStrikeModel.noise_scale = 0.0
	p.vel = Vector3(3.0, 0.0, 0.0)
	p.facing = 0.0
	ctx.ball.reset(p.pos + Vector3(0.5, 2.0, 0.0))
	ctx.ball.vel = Vector3(-2.0, -3.0, -15.0)
	var cross := ctx.ball.vel
	var want := SimAerial.header_pace(cross, Vector3(cos(-0.1), sin(-0.1), 0.0), SimAerial.neck_speed(p), p.vel)
	check_near(SimTouch.header_velocity(ctx, p, Vector3(1.0, 0.0, 0.0), -0.1).length(), want, 1e-3,
		"the header is played at the pace his neck gives that ball")
	check_near(SimTouch.header_velocity(ctx, p, Vector3(1.0, 0.0, 0.0), -0.1, SimAerial.KNOCK_POWER).length(),
		want * SimAerial.KNOCK_POWER, 1e-3, "and a cushion lets through its share of that")
	# The error in the weight of it is drawn either side of what he meant,
	# and a neck giving all it has has no more to give.
	var fastest := 0.0
	var slowest := INF
	for i in 40:
		ctx.ball.reset(p.pos + Vector3(0.5, 2.0, 0.0))
		ctx.ball.vel = cross
		SimTouch.header(ctx, p, Vector3(1.0, 0.0, 0.0), -0.1, SimAerial.AT_GOAL)
		fastest = maxf(fastest, ctx.ball.vel.length())
		slowest = minf(slowest, ctx.ball.vel.length())
	check_less(fastest, want + 0.01, "the error in a full header never adds to it")
	check_less(slowest, want - 0.5, "and does cost it")
	check_less(SimAerial.head_speed_for(cross, ctx.ball.vel, p.vel), SimAerial.neck_speed(p) + 0.05,
		"so the ball that left is one his head could send")
	SimStrikeModel.noise_scale = keep


func _the_ball_is_at_his_head() -> void:
	check_near(SimAerial.contact_range(SimAerial.HEADER_FROM + 0.2),
		SimAerial.HEAD_LEAN + SimAerial.HEAD_RADIUS + SimConsts.BALL_RADIUS, 1e-6,
		"a ball over his shoulders is his inside a lean and the two radii")
	check_less(SimAerial.contact_range(SimAerial.HEADER_FROM + 0.2), SimConsts.CONTROL_RANGE,
		"which is nearer than a boot reaches")
	var ctx := TestClearingHeader._settled_match().ctx
	var p := TestClearingHeader._defender(ctx)
	var n := 0
	for o in ctx.players:
		if o != p:
			o.pos = Vector3(-40.0 + 2.0 * float(n), 0.0, 30.0)
			o.vel = Vector3.ZERO
			n += 1
	for near in [false, true]:
		p.pos = ctx.pitch.penalty_spot(p.team) + Vector3(0.0, 0.0, 3.0)
		p.vel = Vector3.ZERO
		p.facing = 0.0
		p.touch_cooldown = 0.0
		p.recovery_ticks = 0
		ctx.ball.reset(p.pos + Vector3(0.6 if near else 1.2, 2.0, 0.0))
		ctx.ball.vel = Vector3(-10.0, -2.0, 0.0)
		ctx.ball.last_touch_player = -1
		ctx.ball.last_touch_team = -1
		SimDuel.resolve_contacts(ctx)
		if near:
			check_equal(ctx.ball.last_touch_player, p.id, "a ball 0.6 m from him at head height is headed")
			check_equal(ctx.ball.last_touch_kind, SimTelemetry.Touch.HEADER, "with his head")
		else:
			check(ctx.ball.last_touch_player != p.id, "a ball 1.2 m from him at head height is not his yet")


func _the_push_is_off_his_forehead() -> void:
	var p := make_player()
	p.facing = 0.0
	var at_him := Vector3(-15.0, -4.0, 0.0)
	var back := Vector3(12.0, 3.0, 0.0)
	check(SimAerial.off_the_forehead(p, at_him, back), "a ball coming at his face is sent back off his forehead")
	check(SimAerial.off_the_forehead(p, at_him, Vector3(2.0, 2.0, 12.0)), "and turned across him")
	p.facing = PI
	check(not SimAerial.off_the_forehead(p, at_him, back), "with his back to it he cannot send it back")
	check(SimAerial.can_head(p, at_him), "though he can still get the side of his head to it")
	p.attrs.heading = 0.0
	check(not SimAerial.can_head(p, Vector3(-30.0, 0.0, 0.0)), "and not to one going flat away from his face faster than his neck")


func _behind_his_ear_it_is_glanced() -> void:
	var ctx := TestClearingHeader._settled_match().ctx
	var p := TestClearingHeader._defender(ctx)
	var keep := SimStrikeModel.noise_scale
	SimStrikeModel.noise_scale = 0.0
	# Out of his own box and his own half: nothing to clear, so he looks for a
	# man or nods it down; and the ball is going the way he faces.
	var dir := ctx.pitch.attack_dir(p.team)
	p.pos = Vector3(20.0 * dir, 0.0, 0.0)
	p.vel = Vector3.ZERO
	p.facing = 0.0 if dir > 0.0 else PI
	var n := 0
	for o in ctx.players:
		if o != p:
			o.pos = Vector3(-40.0 * dir + 2.0 * dir * float(n), 0.0, 30.0)
			n += 1
	ctx.ball.reset(p.pos + Vector3(0.0, 2.0, 0.3))
	var passing := Vector3(14.0 * dir, -3.0, 0.0)
	ctx.ball.vel = passing
	var before := ctx.telemetry.events.size()
	SimAerial._head(ctx, p)
	var intent := -1
	for i in range(before, ctx.telemetry.events.size()):
		var e: Dictionary = ctx.telemetry.events[i]
		if int(e["ev"]) == SimTelemetry.Ev.TOUCH:
			intent = int(e.get("head", -1))
	check_equal(intent, SimAerial.GLANCED, "a ball coming from behind his ear is glanced, whatever he wanted")
	var push := ctx.ball.vel - passing
	check_greater(push.normalized().dot(p.heading_dir()), cos(SimAerial.NECK_ARC) - 0.01,
		"and the glance comes off his forehead too")
	check_greater(SimConsts.horizontal(ctx.ball.vel).dot(SimConsts.horizontal(passing)), 0.0,
		"so the ball goes on the way it was going")
	SimStrikeModel.noise_scale = keep


func _he_goes_where_his_head_meets_it() -> void:
	var p := make_player()
	p.pos = Vector3(3.0, 0.0, 0.0)
	check_near(SimChase.leg_point(p, Vector3(0.0, 1.9, 0.0), false).x, SimAerial.HEAD_LEAN, 1e-5,
		"he is in time for a ball at head height a lean short of under it")
	check_near(SimChase.leg_point(p, Vector3(0.0, 1.2, 0.0), false).x, 0.0, 1e-5,
		"and for one at his chest only under it")
	# A ball dropping steeply is at a head's height for less than a tenth of
	# a second, between one sample of the walk and the next: the man a
	# stride from where it comes into his reach is sent there, not to where
	# it reaches his chest.
	var ctx := TestClearingHeader._settled_match().ctx
	var man := TestClearingHeader._defender(ctx)
	man.pos = Vector3.ZERO
	man.vel = Vector3.ZERO
	man.facing = 0.0
	for k in 3:
		ctx.ball.reset(Vector3(-5.0, 6.0 + 0.33 * float(k), 1.0))
		ctx.ball.vel = Vector3(8.0, -4.0, 0.0)
		ctx.invalidate_trajectory()
		var meets := SimMovement.intercept_at(ctx, man)
		var traj := ctx.trajectory_now()
		var i := clampi(roundi(meets.w / SimConsts.FORECAST_DT) - 1, 0, traj.count - 1)
		check_between(traj.points[i].y, SimAerial.HEADER_FROM - 0.25, man.head_reach() + 1e-3,
			"a man a stride off a steep ball goes to where it comes into his head's reach")


func _he_watches_his_own_sides_ball_in() -> void:
	var ctx := TestClearingHeader._settled_match().ctx
	var p := TestClearingHeader._defender(ctx)
	var dir := ctx.pitch.attack_dir(p.team)
	p.pos = Vector3(15.0 * dir, 0.0, 0.0)
	p.look_target = Vector3.INF
	# His own side's long ball, coming straight up the pitch at him.
	ctx.ball.reset(p.pos + Vector3(-12.0 * dir, 6.0, 0.0))
	ctx.ball.vel = Vector3(10.0 * dir, -2.0, 0.0)
	ctx.ball.last_touch_team = p.team
	ctx.ball.last_touch_player = -1
	for i in ctx.chase_role.size():
		ctx.chase_role[i] = SimMovement.CHASE_NONE
	ctx.chase_role[p.id] = SimMovement.CHASE_PRIMARY
	SimMovement.orient_receiver(ctx, p)
	check(not is_inf(p.look_target.x), "the man his own side's high ball is coming to takes a look")
	var look := SimConsts.horizontal(p.look_target - p.pos).normalized()
	check_greater(look.dot(SimConsts.horizontal(ctx.ball.pos - p.pos).normalized()), cos(SimAerial.NECK_ARC),
		"square enough to it that his forehead can send it back")


func _a_mishit_stays_on_his_forehead() -> void:
	var ctx := TestClearingHeader._settled_match().ctx
	var p := TestClearingHeader._defender(ctx)
	p.pos = Vector3.ZERO
	p.vel = Vector3.ZERO
	p.facing = 0.0
	var at_him := Vector3(-14.0, -3.0, 0.0)
	var from := Vector3(0.5, 2.0, 0.0)
	ctx.ball.reset(from)
	ctx.ball.vel = at_him
	# The header furthest round that his forehead still sends.
	var edge := Vector3.RIGHT
	for deg in range(0, 180, 2):
		var dir := Vector3(cos(deg_to_rad(deg)), 0.0, sin(deg_to_rad(deg)))
		if SimAerial.off_the_forehead(p, at_him, SimTouch.header_velocity(ctx, p, dir, 0.1)):
			edge = dir
	check_greater(edge.angle_to(Vector3.RIGHT), 0.5, "the test's header is one turned across him")
	var keep := SimStrikeModel.noise_scale
	SimStrikeModel.noise_scale = 4.0
	var worst := 1.0
	var moved := 0
	var meant := SimTouch.header_velocity(ctx, p, edge, 0.1)
	for i in 40:
		ctx.ball.reset(from)
		ctx.ball.vel = at_him
		SimTouch.header(ctx, p, edge, 0.1, SimAerial.TO_A_MAN)
		var push := ctx.ball.vel - at_him
		worst = minf(worst, push.normalized().dot(p.heading_dir()))
		if ctx.ball.vel.distance_to(meant) > 0.5:
			moved += 1
	SimStrikeModel.noise_scale = keep
	check_greater(moved, 20, "the error still moves the header")
	check_greater(worst, cos(SimAerial.NECK_ARC) - 1e-3, "and never takes the push off his forehead")


## What the snapshot says of a ball coming to a head, for the view's leap
## (`SimMatch._write_aerial_forecast`).
func _the_view_is_told_when_it_reaches_him() -> void:
	var m := TestClearingHeader._settled_match()
	var ctx := m.ctx
	var p := TestClearingHeader._defender(ctx)
	var n := 0
	for o in ctx.players:
		if o != p:
			o.pos = Vector3(-40.0 + 2.0 * float(n), 0.0, 30.0)
			o.vel = Vector3.ZERO
			n += 1
	p.pos = Vector3.ZERO
	p.vel = Vector3.ZERO
	p.facing = PI
	p.strike_at = -1
	# Nobody is chasing it: he is told because it is coming to his forehead.
	for i in ctx.chase_role.size():
		ctx.chase_role[i] = SimMovement.CHASE_NONE
	var snap := SimSnapshot.new()
	var coming := Vector3(9.0, -3.0, 0.0)
	for lead in [0.35, 0.3, 0.25]:
		ctx.ball.reset(Vector3(-9.0 * lead, 2.0 + 3.0 * lead + 4.9 * lead * lead, 0.2))
		ctx.ball.vel = coming
		ctx.ball.last_touch_player = -1
		ctx.ball.last_touch_team = SimConsts.other_team(p.team)
		m.write_snapshot(snap)
		# The tick it comes into his reach, on the ball itself.
		var ball := SimBall.new()
		ball.copy_state_from(ctx.ball)
		var first := -1
		for step in 40:
			if ball.pos.y > SimAerial.HEADER_FROM and ball.pos.y <= SimAerial.leap_reach(p) \
					and SimConsts.horizontal_length(ball.pos - p.pos) <= SimAerial.HEAD_RANGE:
				first = step
				break
			ball.integrate(SimConsts.DT, ctx.env)
		check_greater(first, 4, "the test's ball comes into his head's reach some ticks from now")
		var told: int = snap.player_aerial_tick[p.id] - ctx.tick_index
		check_between(float(told), float(first) - 1.0, float(first),
			"the tick he is told is the one it comes into his reach, not the forecast's next sample")
		check_less(SimConsts.horizontal_length(snap.player_aerial_pos[p.id] - p.pos), SimAerial.HEAD_RANGE + 0.05,
			"and the point is where his head meets it")
	# In his reach now, it is now.
	ctx.ball.reset(Vector3(-0.5, 1.95, 0.0))
	ctx.ball.vel = coming
	ctx.ball.last_touch_player = -1
	m.write_snapshot(snap)
	check_equal(snap.player_aerial_tick[p.id], ctx.tick_index, "a ball in his reach this tick is told as this tick")
	# With his back to it and the ball going flat past him faster than his
	# neck, it is not his (`SimAerial.can_head`), and he is not told.
	p.facing = 0.0
	ctx.ball.reset(Vector3(-3.0, 1.95, 0.2))
	ctx.ball.vel = Vector3(30.0, 0.0, 0.0)
	m.write_snapshot(snap)
	check_equal(snap.player_aerial_tick[p.id], -1, "a ball his forehead cannot get to is not announced")
	# Nor the ball he has just headed, still by his head as it leaves.
	p.facing = PI
	ctx.ball.reset(Vector3(-0.5, 1.95, 0.0))
	ctx.ball.vel = Vector3(-12.0, 2.0, 0.0)
	ctx.ball.last_touch_player = p.id
	ctx.ball.last_touch_team = p.team
	p.anim_touch_tick = ctx.tick_index
	m.write_snapshot(snap)
	check_equal(snap.player_aerial_tick[p.id], -1, "the ball he has just played is not coming to him")
