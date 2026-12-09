class_name TestBackPass
extends SimTestCase
## The back-pass law (`SimKeeper.is_back_pass`): a ball his own side kicked
## or threw to him is not the keeper's to handle, a header or a deflection is.


func run() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	for i in 300:
		m.tick()
	var ctx := m.ctx
	var k := ctx.teams[SimConsts.TEAM_HOME].keeper()
	var mate := ctx.players[ctx.teammate_ids(SimConsts.TEAM_HOME)[4]]
	var them := ctx.players[ctx.teammate_ids(SimConsts.TEAM_AWAY)[4]]
	ctx.ball.last_touch_team = k.team
	ctx.ball.last_touch_player = mate.id
	for kind in [SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS, SimTelemetry.Touch.THROW_IN]:
		ctx.ball.last_touch_kind = kind
		check(SimKeeper.is_back_pass(ctx, k), "a %s from his own side is a back-pass" % SimTelemetry.touch_name(kind))
	for kind in [SimTelemetry.Touch.HEADER, SimTelemetry.Touch.CHEST, SimTelemetry.Touch.DEFLECTION]:
		ctx.ball.last_touch_kind = kind
		check(not SimKeeper.is_back_pass(ctx, k), "a %s is not" % SimTelemetry.touch_name(kind))
	ctx.ball.last_touch_team = them.team
	ctx.ball.last_touch_player = them.id
	ctx.ball.last_touch_kind = SimTelemetry.Touch.GROUND_PASS
	check(not SimKeeper.is_back_pass(ctx, k), "and their pass is his to catch")

	# A back-pass at his feet in his area: played, not caught.
	var own_goal := ctx.pitch.own_goal(k.team)
	k.pos = own_goal + Vector3(-signf(own_goal.x) * 6.0, 0.0, 0.0)
	k.touch_cooldown = 0.0
	k.recovery_ticks = 0
	ctx.ball.reset(k.pos + Vector3(-signf(own_goal.x) * 0.5, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.vel = Vector3(signf(own_goal.x) * 2.0, 0.0, 0.0)
	ctx.ball.last_touch_team = k.team
	ctx.ball.last_touch_player = mate.id
	ctx.ball.last_touch_kind = SimTelemetry.Touch.GROUND_PASS
	ctx.ball.last_touch_tick = ctx.tick_index - 30
	ctx.tick_index += 1
	SimKeeper._try_gather(ctx, k)
	if k.strike_at >= 0:
		ctx.tick_index = k.strike_at
		SimExecution.tick_windups(ctx)
	check_equal(ctx.ball.last_touch_player, k.id, "the keeper plays a back-pass at his feet")
	check(ctx.ball.last_touch_kind != SimTelemetry.Touch.KEEPER_CATCH, "and does not pick it up")

	# Law 12 multi-touch preservation (`SimKeeper.way_round`): after taking a
	# controlling first touch on a back-pass, it is still a back-pass and may
	# not be picked up until cleared/passed or touched by an opponent.
	var keep_wr := SimKeeper.way_round
	SimKeeper.way_round = true
	ctx.ball.last_touch_team = k.team
	ctx.ball.last_touch_player = k.id
	ctx.ball.last_touch_kind = SimTelemetry.Touch.FIRST_TOUCH
	ctx.keeper_state[k.id] = {"feet": true, "back_pass": true}
	check(SimKeeper.is_back_pass(ctx, k), "a keeper's first touch on a back-pass stays a back-pass")
	ctx.ball.last_touch_kind = SimTelemetry.Touch.GROUND_PASS
	check(not SimKeeper.is_back_pass(ctx, k), "once passed away, it is no longer a back-pass")
	ctx.keeper_state.erase(k.id)

	# Chest-height back-pass inside the area is taken down on the chest rather
	# than ghosting past the keeper, and Law 12 back-pass state stays live.
	k.pos = own_goal + Vector3(-signf(own_goal.x) * 8.0, 0.0, 0.0)
	k.vel = Vector3.ZERO
	k.touch_cooldown = 0.0
	k.recovery_ticks = 0
	k.strike_at = -1
	ctx.ball.reset(k.pos + Vector3(-signf(own_goal.x) * 0.4, 1.15, 0.0))
	ctx.ball.vel = Vector3(signf(own_goal.x) * 4.0, -1.5, 0.0)
	ctx.ball.last_touch_team = k.team
	ctx.ball.last_touch_player = mate.id
	ctx.ball.last_touch_kind = SimTelemetry.Touch.LOFTED_PASS
	ctx.ball.last_touch_tick = ctx.tick_index - 30
	ctx.tick_index += 1
	SimKeeper._try_gather(ctx, k)
	check_equal(ctx.ball.last_touch_player, k.id, "an aerial back-pass at chest height is taken down by the keeper")
	check_equal(ctx.ball.last_touch_kind, SimTelemetry.Touch.CHEST, "and controlled on the chest rather than caught")
	check(SimKeeper.is_back_pass(ctx, k), "chested back-pass keeps Law 12 back-pass state live")
	ctx.keeper_state.erase(k.id)

	# `SimReceiving.announce` registers the keeper when `way_round` is on.
	ctx.receive_for = -1
	var pass_c := {"action": SimDecision.Action.GROUND_PASS, "target": k.id, "point": k.pos, "seconds": 0.8}
	SimKeeper.way_round = false
	SimReceiving.announce(ctx, mate, pass_c, 0.2)
	check_equal(ctx.receive_for, -1, "with way_round off, SimReceiving.announce skips the keeper")
	SimKeeper.way_round = true
	SimReceiving.announce(ctx, mate, pass_c, 0.2)
	check_equal(ctx.receive_for, k.id, "with way_round on, SimReceiving.announce registers the keeper")
	SimKeeper.way_round = keep_wr
