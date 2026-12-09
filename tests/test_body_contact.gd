class_name TestBodyContact
extends SimTestCase
## A ball runs into a body that did not choose to play it
## (`SimTouch.body_contact`): it comes off him, it is his touch for the laws,
## it is not his own ball leaving his foot, and it does not put a man back
## onside.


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
	var man: SimPlayer = null
	var other: SimPlayer = null
	for p in ctx.players:
		if p.on_pitch and not p.is_keeper:
			if man == null:
				man = p
			elif p.team != man.team and other == null:
				other = p
	for p in ctx.players:
		if p != man and p != other:
			p.pos = Vector3(0.0, 0.0, -30.0) + Vector3(float(p.id), 0.0, 0.0)
	man.pos = Vector3(10.0, 0.0, 0.0)
	man.vel = Vector3.ZERO
	man.recovery_ticks = 0
	man.block_since = -1
	man.strike_at = -1
	# His back to it: the contact rules will not have him play it.
	man.facing = 0.0
	other.pos = Vector3(-10.0, 0.0, 10.0)

	ctx.ball.reset(Vector3(9.7, 0.3, 0.05))
	ctx.ball.vel = Vector3(12.0, 0.0, 0.0)
	ctx.ball.last_touch_player = other.id
	ctx.ball.last_touch_team = other.team
	ctx.ball.last_touch_tick = ctx.tick_index - 60
	ctx.ball.last_touch_kind = SimTelemetry.Touch.GROUND_PASS
	ctx.ball.intended_target = -1
	ctx.tick_index += 1
	SimTouch.body_contact(ctx)
	check_equal(ctx.ball.last_touch_player, man.id, "a ball driven into a man's back is his touch")
	check_equal(ctx.ball.last_touch_kind, SimTelemetry.Touch.DEFLECTION, "logged as a deflection")
	check_less(ctx.ball.vel.x, 12.0 * SimTouch.BODY_RESTITUTION + 1.0,
		"and it comes off him, not through him at the pace it arrived")

	# His own ball, just played: it leaves his foot past his own body.
	ctx.ball.reset(Vector3(9.7, 0.3, 0.05))
	ctx.ball.vel = Vector3(12.0, 0.0, 0.0)
	ctx.ball.last_touch_player = man.id
	ctx.ball.last_touch_team = man.team
	ctx.ball.last_touch_tick = ctx.tick_index - 2
	ctx.tick_index += 1
	SimTouch.body_contact(ctx)
	check_equal(ctx.ball.last_touch_tick, ctx.tick_index - 3, "not his own ball leaving his foot")

	# A deflection does not reset a pending offside.
	ctx.offside_pending = other.id
	ctx.offside_tick = ctx.tick_index - 5
	ctx.ball.last_touch_player = man.id
	ctx.ball.last_touch_tick = ctx.tick_index
	ctx.ball.last_touch_kind = SimTelemetry.Touch.DEFLECTION
	SimReferee.update(ctx)
	check_equal(ctx.offside_pending, other.id, "a deflection off a defender does not put him back onside")


	# A man on the floor is a low body: a ball along the ground hits him, one
	# at knee height goes over.
	man.recovery_ticks = 20
	man.down = true
	for y in [0.2, 0.7]:
		ctx.ball.reset(Vector3(9.7, y, 0.05))
		ctx.ball.vel = Vector3(12.0, 0.0, 0.0)
		ctx.ball.last_touch_player = other.id
		ctx.ball.last_touch_team = other.team
		ctx.ball.last_touch_tick = ctx.tick_index - 60
		ctx.ball.intended_target = -1
		ctx.tick_index += 1
		SimTouch.body_contact(ctx)
		if y < SimTouch.DOWN_HEIGHT:
			check_equal(ctx.ball.last_touch_player, man.id, "a ball along the ground hits a man lying on it")
		else:
			check_equal(ctx.ball.last_touch_player, other.id, "one at knee height goes over him")
	# A standing man stumbling (`recovery_ticks > 0`, not `down`) keeps standing height.
	man.down = false
	ctx.ball.reset(Vector3(9.7, 0.7, 0.05))
	ctx.ball.vel = Vector3(12.0, 0.0, 0.0)
	ctx.ball.last_touch_player = other.id
	ctx.ball.last_touch_team = other.team
	ctx.ball.last_touch_tick = ctx.tick_index - 60
	ctx.ball.intended_target = -1
	ctx.tick_index += 1
	SimTouch.body_contact(ctx)
	check_equal(ctx.ball.last_touch_player, man.id, "a standing stumbling player keeps standing deflection height")
	man.recovery_ticks = 0

	# A keeper is a body too when no save is pending, and square to it: the
	# pace across him dies.
	var k := ctx.teams[man.team].keeper()
	for p in [man]:
		p.pos = Vector3(0.0, 0.0, -30.0)
	k.pos = Vector3(10.0, 0.0, 0.0)
	k.vel = Vector3.ZERO
	k.recovery_ticks = 0
	k.commit_ticks = 0
	ctx.keeper_state.erase(k.id)
	ctx.ball.reset(Vector3(9.7, 0.5, 0.2))
	ctx.ball.vel = Vector3(15.0, 0.0, 3.0)
	ctx.ball.last_touch_player = other.id
	ctx.ball.last_touch_team = other.team
	ctx.ball.last_touch_tick = ctx.tick_index - 60
	ctx.tick_index += 1
	SimTouch.body_contact(ctx)
	check_equal(ctx.ball.last_touch_player, k.id, "a shot at a keeper who has not reacted hits him")
	check_less(SimConsts.horizontal(ctx.ball.vel).length(), 6.0, "and dies off him rather than glancing on")
	check_near(SimKeeper._short_of(k, k.pos + Vector3(0.0, 0.0, 2.0), 3.0), 2.0 - SimKeeper.MISS_SHORT, 1e-4,
		"a dive that does not save it lands short of the ball's line")
	_kickoff_has_clear_lane()


func _kickoff_has_clear_lane() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 1
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	var taker := m.ctx.players[m.ctx.restart_taker]
	check_equal(taker.role, SimRole.ST, "kickoff picks the central striker from kickoff spots, not pre-snap #2")
	# Step past the kickoff pass and verify no own teammate deflects it.
	var deflected := false
	for i in 120:
		m.tick()
	for e in m.ctx.telemetry.events:
		if int(e["ev"]) == SimTelemetry.Ev.TOUCH and int(e["kind"]) == SimTelemetry.Touch.DEFLECTION \
				and int(e["team"]) == taker.team:
			deflected = true
			break
	check(not deflected, "kickoff pass reaches its teammate cleanly without hitting an own player")
