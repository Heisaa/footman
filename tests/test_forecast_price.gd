class_name TestForecastPrice
extends SimTestCase
## The keeper's half of a shot priced on the ball's forecast
## (`SimKeeper.priced_by_forecast`): a ball struck through his body is his
## wherever the forecast's steps fall about him, as the act asks it every
## tick; a ball dropping in front of him that he gets to first he claims; and
## the goal is given where the ball went over the line (`SimMatch.goal_at_line`).


func run() -> void:
	var keep_forecast := SimKeeper.priced_by_forecast
	var keep_line := SimMatch.goal_at_line
	SimKeeper.priced_by_forecast = true
	_through_body()
	_claimed()
	SimKeeper.priced_by_forecast = keep_forecast
	_over_the_line()
	SimMatch.goal_at_line = keep_line


func _build() -> SimMatch:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	return SimRunner.build(opts)


func _through_body() -> void:
	var m := _build()
	var ctx := m.ctx
	var k: SimPlayer = ctx.teams[SimConsts.TEAM_AWAY].keeper()
	var goal := ctx.pitch.own_goal(k.team)
	var out := -signf(goal.x)
	k.recovery_ticks = 0
	var from := Vector3(goal.x + out * 10.0, SimConsts.BALL_RADIUS, 0.0)
	var aim := Vector3(goal.x, 0.6, 0.0)
	# At 30 m/s a forecast step is a metre: wherever he stands between two
	# of them, the ball goes through him.
	for step in 5:
		k.pos = Vector3(goal.x + out * (4.0 + 0.2 * step), 0.0, 0.0)
		check_near(SimKeeper.beaten_chance(ctx, k, from, aim, 30.0, 0.0, 0.2, 0.0), 0.0, 1e-6,
			"a ball struck through him %.1f m along is his" % (0.2 * step))
	k.pos = Vector3(goal.x + out * 4.0, 0.0, 0.0)
	check_greater(SimKeeper.beaten_chance(ctx, k, from, Vector3(goal.x, 2.0, 3.2), 30.0, 0.0, 0.2, 0.0), 0.9,
		"one struck high past him from 10 m beats him")
	# A soft one from range is priced to the line however long it takes, and
	# one that dies short of it never beats him.
	k.pos = Vector3(goal.x + out * 1.0, 0.0, 0.0)
	var far := Vector3(goal.x + out * 32.0, SimConsts.BALL_RADIUS, 0.0)
	check_less(SimKeeper.beaten_chance(ctx, k, far, Vector3(goal.x, 0.3, 2.5), 12.0, 0.0, 0.3, 0.0), 0.5,
		"a soft ball from 32 m he has all the time in the world for")
	check_near(SimKeeper.beaten_chance(ctx, k, far, Vector3(goal.x, 0.0, 2.5), 3.0, 0.0, 0.3, 0.0), 0.0, 1e-6,
		"a ball that dies short of the line never beats him")


func _claimed() -> void:
	var m := _build()
	var ctx := m.ctx
	var k: SimPlayer = ctx.teams[SimConsts.TEAM_AWAY].keeper()
	var goal := ctx.pitch.own_goal(k.team)
	var out := -signf(goal.x)
	k.recovery_ticks = 0
	k.pos = Vector3(goal.x + out * 1.0, 0.0, 0.0)
	# Nobody of theirs near enough to contest it.
	for p in ctx.players:
		if p.team != k.team:
			p.pos = Vector3(-goal.x * 0.5, 0.0, 0.0)
	# A second in the air to his top corner: time to go and take it.
	var from := Vector3(goal.x + out * 20.0, SimConsts.BALL_RADIUS, 0.0)
	var aim := Vector3(goal.x, 2.2, 3.2)
	var claimed := SimKeeper.beaten_chance(ctx, k, from, aim, 20.0, 0.0, 0.3, 0.0)
	SimKeeper.honest_station = false
	var unclaimed := SimKeeper.beaten_chance(ctx, k, from, aim, 20.0, 0.0, 0.3, 0.0)
	SimKeeper.honest_station = true
	check_near(claimed, 0.0, 1e-6, "a ball coming down in his area that he gets to first is claimed")
	check_greater(unclaimed, claimed, "without the claim the same ball is priced on his dive")


func _over_the_line() -> void:
	# Over the line just inside the post, going away from the goal: by the
	# next tick it is past the post's line, and it was a goal.
	for on in [false, true]:
		SimMatch.goal_at_line = on
		var m := _build()
		var ctx := m.ctx
		var hw := ctx.pitch.goal_half_width
		var x := ctx.pitch.half_length + SimConsts.BALL_RADIUS + 0.1
		ctx.ball.pos = Vector3(x, 0.5, hw + 0.04)
		ctx.ball.vel = Vector3(25.0, 0.0, 20.0)
		m._check_ball_out_of_play()
		check_equal(ctx.score[0] + ctx.score[1], 1 if on else 0,
			"in off the inside of the post, judged where it crossed" if on else "judged a step later, out")
	# Wide of the post coming across: in by the next tick, and it was not.
	for on in [false, true]:
		SimMatch.goal_at_line = on
		var m := _build()
		var ctx := m.ctx
		var hw := ctx.pitch.goal_half_width
		var x := ctx.pitch.half_length + SimConsts.BALL_RADIUS + 0.1
		ctx.ball.pos = Vector3(x, 0.5, hw - 0.02)
		ctx.ball.vel = Vector3(25.0, 0.0, -20.0)
		m._check_ball_out_of_play()
		check_equal(ctx.score[0] + ctx.score[1], 0 if on else 1,
			"wide of the post, judged where it crossed" if on else "judged a step later, in")
