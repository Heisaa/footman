class_name TestClearingHeader
extends SimTestCase
## The clearing header under a cross: the man going to meet their ball in the
## air watches it in (`SimMovement.orient_under_ball`), and his header goes
## where his body can send it (`SimAerial.NECK_ARC`), behind for the corner
## when upfield is behind him. The foot clearance reads the same line
## (`SimTouch.clear_line`, `FOOT_ARC`).


func run() -> void:
	_watches_it_in()
	_heads_it_where_he_faces()
	_kicks_it_where_he_faces()


static func _settled_match() -> SimMatch:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	for i in 600:
		m.tick()
		if m.ctx.in_play and m.ctx.possession_player >= 0:
			break
	return m


static func _defender(ctx: SimContext) -> SimPlayer:
	for p in ctx.players:
		if p.on_pitch and not p.is_keeper and p.team == SimConsts.TEAM_HOME:
			return p
	return null


func _watches_it_in() -> void:
	var ctx := _settled_match().ctx
	var p := _defender(ctx)
	var dir := ctx.pitch.attack_dir(p.team)
	p.pos = ctx.pitch.penalty_spot(p.team) + Vector3(0.0, 0.0, 3.0)
	ctx.ball.pos = p.pos + Vector3(-6.0 * dir, 6.0, 12.0)
	ctx.ball.last_touch_team = SimConsts.other_team(p.team)
	ctx.chase_role[p.id] = SimMovement.CHASE_PRIMARY
	p.look_target = Vector3.INF
	SimMovement.orient_under_ball(ctx, p)
	check(not is_inf(p.look_target.x), "the man going to their ball in the air takes a look")
	var look := SimConsts.horizontal(p.look_target - p.pos)
	check_greater(look.dot(SimConsts.horizontal(ctx.ball.pos - p.pos)), 0.0, "toward the ball")
	check_greater(look.x * dir, 0.0, "and opened upfield")

	p.look_target = Vector3.INF
	ctx.ball.last_touch_team = p.team
	SimMovement.orient_under_ball(ctx, p)
	check(is_inf(p.look_target.x), "not for our own ball: that is `orient_receiver`'s")


func _heads_it_where_he_faces() -> void:
	var ctx := _settled_match().ctx
	var p := _defender(ctx)
	var dir := ctx.pitch.attack_dir(p.team)
	var spot := ctx.pitch.penalty_spot(p.team) + Vector3(0.0, 0.0, 3.0)
	var keep_noise := SimStrikeModel.noise_scale
	SimStrikeModel.noise_scale = 0.0
	for facing_own in [true, false]:
		p.pos = spot
		p.vel = Vector3.ZERO
		var toward := ctx.pitch.own_goal(p.team) - p.pos if facing_own else Vector3(dir, 0.0, 0.0)
		p.facing = atan2(toward.z, toward.x)
		ctx.ball.reset(p.pos + Vector3(0.0, 2.4, 0.0))
		ctx.ball.vel = Vector3(0.0, -3.0, -8.0)
		SimAerial.head_clear(ctx, p)
		var v := SimConsts.horizontal(ctx.ball.vel)
		if facing_own:
			check_less(v.x * dir, 0.0, "facing his own goal, it is not headed upfield behind him")
			check_less(p.heading_dir().angle_to(v), SimAerial.NECK_ARC + 0.4,
				"it goes within a neck's turn of his facing")
			var t: float = (ctx.pitch.own_goal(p.team).x - p.pos.x) / v.x
			check_greater(absf(p.pos.z + v.z * t), ctx.pitch.goal_half_width,
				"and wide of the post: behind for the corner")
		else:
			check_greater(v.x * dir, 0.0, "facing upfield, it is headed upfield")
	SimStrikeModel.noise_scale = keep_noise


## The foot clearance reads the same line with a swung leg's reach
## (`SimTouch.FOOT_ARC`): facing his own goal, it is not hacked upfield
## behind him.
func _kicks_it_where_he_faces() -> void:
	var ctx := _settled_match().ctx
	var p := _defender(ctx)
	var dir := ctx.pitch.attack_dir(p.team)
	p.pos = ctx.pitch.penalty_spot(p.team) + Vector3(0.0, 0.0, 3.0)
	p.vel = Vector3.ZERO
	var toward := ctx.pitch.own_goal(p.team) - p.pos
	p.facing = atan2(toward.z, toward.x)
	ctx.ball.reset(p.pos + Vector3(-0.5 * dir, SimConsts.BALL_RADIUS, 0.0))
	SimTouch.clearance(ctx, p)
	var v := SimConsts.horizontal(ctx.ball.vel)
	check_less(v.x * dir, 0.0, "facing his own goal, the foot clearance is not hacked upfield behind him")
	check_less(p.heading_dir().angle_to(v), SimTouch.FOOT_ARC + 0.4, "it goes within a leg's reach of his facing")
