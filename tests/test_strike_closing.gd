class_name TestStrikeClosing
extends SimTestCase
## The strike's aim error priced with the press and the challenge on him when
## it is struck (`SimShotOptions.strike_closing`): the field's own numbers are
## the sum of each man's (`SimContext.press_and_challenge`), and a keeper
## charging the striker makes the same shot worth less than one standing.
## And a keeper on his way to a corner is priced where his pace carries him
## by the strike (`SimShotOptions.keeper_carries`).


func run() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var st := _striker(ctx)
	var k: SimPlayer = ctx.teams[SimConsts.TEAM_AWAY].keeper()
	var goal := ctx.pitch.target_goal(st.team)
	var out := -signf(goal.x)

	# One model: the field sums the same terms the price reads.
	ctx.update_pressure()
	for p in ctx.players:
		if not p.on_pitch:
			continue
		var press := 0.0
		var chal := 0.0
		for oid in ctx.opponent_ids(p.team):
			var o := ctx.players[oid]
			if o.on_pitch:
				var pc := SimContext.press_and_challenge(p.pos, p.vel, p.heading_dir(), o.pos, o.vel, o.attrs.tackling)
				press += pc[0]
				chal += pc[1]
		check_near(ctx.pressure_on(p), clampf(press, 0.0, 2.5), 1e-5, "pressure is the sum of each man's")
		check_near(ctx.challenge_on(p), clampf(chal, 0.0, 2.0), 1e-5, "challenge is the sum of each man's")

	# A clear sight of goal from 15 m, nobody else near.
	for p in ctx.players:
		if p != st and p != k:
			p.pos = Vector3(-goal.x * 0.6, 0.0, p.pos.z)
			p.vel = Vector3.ZERO
	st.pos = Vector3(goal.x + out * 15.0, 0.0, 0.0)
	st.vel = Vector3.ZERO
	ctx.ball.pos = st.pos + Vector3(-out * 0.4, SimConsts.BALL_RADIUS, 0.0)
	ctx.ball.vel = Vector3.ZERO
	k.pos = Vector3(goal.x + out * 9.0, 0.0, 0.0)
	k.recovery_ticks = 0
	ctx.update_pressure()
	var aim := Vector3(goal.x, 0.4, 3.0)
	var keep := SimShotOptions.strike_closing
	# His run read by the press alone, not by where it carries him.
	var keep_carry := SimShotOptions.keeper_carries
	SimShotOptions.keeper_carries = false
	for on in [true, false]:
		SimShotOptions.strike_closing = on
		k.vel = Vector3.ZERO
		var standing := SimShotOptions.expected_goals(ctx, st, ctx.ball.pos, aim)
		k.vel = Vector3(out * 7.0, 0.0, 0.0)
		var charging := SimShotOptions.expected_goals(ctx, st, ctx.ball.pos, aim)
		if on:
			check_less(charging, standing - 0.005, "a keeper charging him is on him by the strike")
		else:
			check_near(charging, standing, 1e-6, "off, the keeper's run is not read")
	SimShotOptions.strike_closing = keep

	# A keeper already on his way to the corner aimed at is there by the
	# strike (`keeper_carries`); off, he is read where he stands.
	k.pos = Vector3(goal.x + out * 2.0, 0.0, 0.0)
	for on in [true, false]:
		SimShotOptions.keeper_carries = on
		k.vel = Vector3.ZERO
		var still := SimShotOptions.expected_goals(ctx, st, ctx.ball.pos, aim)
		k.vel = Vector3(0.0, 0.0, 4.0)
		var going := SimShotOptions.expected_goals(ctx, st, ctx.ball.pos, aim)
		if on:
			check_less(going, still - 0.02, "a keeper moving to the corner aimed at is there when it is struck")
		else:
			check_near(going, still, 1e-6, "off, his pace is not read")
	SimShotOptions.keeper_carries = keep_carry


func _striker(ctx: SimContext) -> SimPlayer:
	for pid in ctx.team_players[SimConsts.TEAM_HOME]:
		var p := ctx.players[pid]
		if not p.is_keeper and p.on_pitch:
			return p
	return null
