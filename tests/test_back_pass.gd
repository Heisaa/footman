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
	check_equal(ctx.ball.last_touch_player, k.id, "the keeper plays a back-pass at his feet")
	check(ctx.ball.last_touch_kind != SimTelemetry.Touch.KEEPER_CATCH, "and does not pick it up")
