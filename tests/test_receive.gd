class_name TestReceive
extends SimTestCase
## The receive (`SimReceiving`): a ground pass agreed at the plant. The
## mechanism, not the completion it was built for.
##
## The man it is for learns it at the plant when he can see the passer and at
## the strike when he cannot; knowing, he goes to meet it on its line; and he
## comes toward it when a defender could step onto its line ball-side of him,
## in the price as in the legs.


func run() -> void:
	_news_at_the_plant_only_for_a_man_who_sees_it()
	_he_meets_it_on_its_line_from_the_plant()
	_he_comes_in_front_of_a_man_on_the_line()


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


## The passer on the ball at the centre spot facing up the pitch, the receiver
## 16 m square of him facing him (or away), one of theirs two metres off the
## line at `on_line` metres along it, facing it (out of the way when
## negative), everybody else far off and out of sight.
static func _place(ctx: SimContext, passer: SimPlayer, receiver: SimPlayer, defender: SimPlayer,
		facing_him: bool, on_line: float) -> Vector3:
	var dir := ctx.pitch.attack_dir(passer.team)
	var to := Vector3(0.0, 0.0, 16.0)
	ctx.ball.reset(Vector3(0.0, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.last_touch_player = passer.id
	ctx.ball.last_touch_team = passer.team
	ctx.ball.last_touch_tick = ctx.tick_index - 30
	ctx.ball.intended_target = -1
	for p in ctx.players:
		if not p.on_pitch:
			continue
		p.vel = Vector3.ZERO
		p.recovery_ticks = 0
		p.strike_at = -1
		p.strike_act = {}
		if p.id == passer.id:
			p.pos = Vector3(-0.5 * dir, 0.0, -0.3)
			p.facing = atan2(0.0, dir)
		elif p.id == receiver.id:
			p.pos = to
			p.facing = -PI * 0.5 if facing_him else PI * 0.5
		elif p.id == defender.id and on_line >= 0.0:
			p.pos = Vector3(2.0, 0.0, on_line)
			p.facing = PI
		elif p.is_keeper:
			p.pos = Vector3((ctx.pitch.half_length - 1.0) * (dir if p.team != passer.team else -dir), 0.0, 0.0)
		else:
			p.pos = Vector3(-35.0 * dir, 0.0, -ctx.pitch.half_width + 2.0)
	# Nobody has seen anybody: the arc is the only way to see the passer.
	ctx.seen_ticks.fill(-100000)
	ctx.update_pressure()
	ctx.update_possession()
	return to


static func _cast(ctx: SimContext) -> Array:
	var passer := ctx.players[ctx.possession_player]
	var receiver: SimPlayer = null
	for id in ctx.teammate_ids(passer.team):
		var q := ctx.players[id]
		if q.id != passer.id and not q.is_keeper and q.on_pitch:
			receiver = q
			break
	var defender: SimPlayer = null
	for id in ctx.teammate_ids(SimConsts.other_team(passer.team)):
		var q := ctx.players[id]
		if not q.is_keeper and q.on_pitch:
			defender = q
			break
	return [passer, receiver, defender]


static func _pass(receiver: SimPlayer, to: Vector3) -> Dictionary:
	return {"action": SimDecision.Action.GROUND_PASS, "target": receiver.id, "point": to,
		"pace": 4.0, "first_time": false, "into_space": false}


func _news_at_the_plant_only_for_a_man_who_sees_it() -> void:
	for facing_him in [true, false]:
		var m := _settled_match()
		var ctx := m.ctx
		check(ctx.possession_player >= 0, "the match reached a holder")
		if ctx.possession_player < 0:
			return
		var cast := _cast(ctx)
		var passer: SimPlayer = cast[0]
		var receiver: SimPlayer = cast[1]
		var to := _place(ctx, passer, receiver, cast[2], facing_him, -1.0)
		SimExecution.execute(ctx, passer, _pass(receiver, to), false)
		check(passer.strike_at > ctx.tick_index, "the pass is wound up, not struck")
		var knows := SimReceiving.receiving(ctx, receiver)
		if facing_him:
			check(knows, "a receiver facing the passer knows the pass at the plant")
			check_equal(ctx.receive_news[receiver.id], ctx.tick_index, "his clock starts at the plant")
		else:
			check(not knows, "a receiver with his back to the passer does not know it at the plant")
			check_equal(ctx.receive_news[receiver.id], -1, "his clock waits for the strike")


func _he_meets_it_on_its_line_from_the_plant() -> void:
	var m := _settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return
	var cast := _cast(ctx)
	var passer: SimPlayer = cast[0]
	var receiver: SimPlayer = cast[1]
	var to := _place(ctx, passer, receiver, cast[2], true, -1.0)
	SimExecution.execute(ctx, passer, _pass(receiver, to), false)
	SimMovement.recompute_target(ctx, receiver)
	check_equal(receiver.errand, SimMovement.Errand.RECEIVE, "in the wind-up his errand is the receive")
	var from := SimConsts.horizontal(passer.anim_contact)
	var line := SimConsts.horizontal(to - from).normalized()
	var rel := SimConsts.horizontal(receiver.move_target - from)
	check_less(absf(rel.x * -line.z + rel.z * line.x), 0.05, "his target is on the ball's line")


func _he_comes_in_front_of_a_man_on_the_line() -> void:
	var m := _settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return
	var cast := _cast(ctx)
	var passer: SimPlayer = cast[0]
	var receiver: SimPlayer = cast[1]
	var defender: SimPlayer = cast[2]
	# Free: he lets it come to its point.
	var to := _place(ctx, passer, receiver, defender, true, -1.0)
	var from := ctx.ball.pos
	var free := SimPassModel.meeting(ctx, from, to, 2.0, 0.2, receiver)
	check_less(SimConsts.horizontal_length(Vector3(free.x, 0.0, free.z) - to), 1.0,
		"unmarked, he is met at the ball's point")
	# A man a leg and a stride off the line, ball-side of him: the price meets
	# it toward the ball, and the legs go where the price says.
	_place(ctx, passer, receiver, defender, true, 12.0)
	var marked := SimPassModel.meeting(ctx, from, to, 2.0, 0.2, receiver)
	check_less(marked.z, free.z - 1.0, "with a man ball-side, he comes toward the ball")
	SimExecution.execute(ctx, passer, _pass(receiver, to), false)
	SimMovement.recompute_target(ctx, receiver)
	check_less(receiver.move_target.z, free.z - 1.0, "his legs come toward it as the price did")
