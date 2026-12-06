class_name TestKeeperRelease
extends SimTestCase
## A ball leaving the keeper's hands is his until it has left them (Law 12,
## `SimKeeper.releasing`), and he does not throw it through a man.


func run() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	for i in 600:
		m.tick()
		if m.ctx.in_play:
			break
	var ctx := m.ctx
	var k := ctx.teams[0].keeper()
	var mate: SimPlayer = null
	var o: SimPlayer = null
	for p in ctx.players:
		if not p.on_pitch or p.is_keeper:
			continue
		if p.team == k.team and mate == null:
			mate = p
		elif p.team != k.team and o == null:
			o = p
	var dir := ctx.pitch.attack_dir(k.team)
	var spot := ctx.pitch.own_goal(k.team) + Vector3(dir * 11.0, 0.0, 0.0)
	for p in ctx.players:
		if p != k and p != o and p != mate:
			p.pos = Vector3(-dir * 5.0, 0.0, -30.0) + Vector3(float(p.id), 0.0, 0.0)
	k.pos = spot
	k.facing = 0.0 if dir > 0.0 else PI
	o.pos = spot + Vector3(dir * 1.0, 0.0, 0.8)
	o.facing = PI if dir > 0.0 else 0.0
	mate.pos = spot + Vector3(dir * 3.0, 0.0, 25.0)
	for p in [k, o, mate]:
		p.vel = Vector3.ZERO
		p.recovery_ticks = 0
		p.touch_cooldown = 0
		p.strike_at = -1

	# The forward beside him heads the ball, unless it is leaving the hand.
	# He has watched it a second, so his reaction is not what keeps him off
	# it (`SimDuel.head_reacts`).
	for from_hands in [false, true]:
		var struck := ctx.tick_index
		ctx.tick_index += SimConsts.TICK_HZ
		ctx.ball.reset(spot + Vector3(dir * 0.9, SimSetPiece.THROW_HEIGHT, 0.4))
		ctx.ball.vel = Vector3(dir * 14.0, 1.0, 0.0)
		ctx.ball.last_touch_player = k.id if from_hands else mate.id
		ctx.ball.last_touch_team = k.team
		ctx.ball.last_touch_tick = struck
		ctx.ball.last_touch_kind = SimTelemetry.Touch.KEEPER_THROW if from_hands else SimTelemetry.Touch.HEADER
		ctx.ball.intended_target = mate.id
		ctx.hands_release_tick = struck if from_hands else -1
		o.ball_seen_tick = struck
		SimDuel.resolve_contacts(ctx)
		SimTouch.body_contact(ctx)
		if from_hands:
			check_equal(ctx.ball.last_touch_player, k.id, "nobody plays a ball leaving the keeper's hands")
		else:
			check_equal(ctx.ball.last_touch_player, o.id, "the same ball off anyone else is his to head")

	# Clear of him, it is anybody's.
	ctx.ball.reset(spot + Vector3(dir * (SimKeeper.RELEASE_CLEAR + 0.5), SimSetPiece.THROW_HEIGHT, 0.0))
	ctx.ball.last_touch_player = k.id
	ctx.ball.last_touch_kind = SimTelemetry.Touch.KEEPER_THROW
	ctx.ball.last_touch_tick = ctx.tick_index
	ctx.hands_release_tick = ctx.tick_index
	check(not SimKeeper.releasing(ctx, o), "a throw clear of the keeper can be cut out")

	# He throws to a man with nobody in the line, and not past one.
	o.pos = Vector3(-dir * 5.0, 0.0, -30.0)
	check_equal(SimKeeper._short_option(ctx, k), mate, "an open man is thrown to")
	o.pos = k.pos.lerp(mate.pos, 0.5)
	check(SimKeeper._short_option(ctx, k) != mate, "a man with a forward in the line is not")
