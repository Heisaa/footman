class_name TestCarryLottery
extends SimTestCase
## The shot a carry leads to priced as he will take it
## (`SimCarryOptions.carry_by_lottery`): the expectation over the aims he
## draws (`SimShotOptions.goals_by_lottery`), which is never above the best of
## the aims a shot not yet chosen is otherwise priced at.


func run() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var st: SimPlayer = null
	for pid in ctx.team_players[SimConsts.TEAM_HOME]:
		if not ctx.players[pid].is_keeper:
			st = ctx.players[pid]
			break
	var goal := ctx.pitch.target_goal(st.team)
	var out := -signf(goal.x)
	for p in ctx.players:
		if p != st and not p.is_keeper:
			p.pos = Vector3(-goal.x * 0.6, 0.0, p.pos.z)
			p.vel = Vector3.ZERO
	st.pos = Vector3(goal.x + out * 16.0, 0.0, 4.0)
	ctx.ball.pos = st.pos + Vector3(0.0, SimConsts.BALL_RADIUS, 0.0)
	ctx.update_pressure()
	var target := Vector3(goal.x + out * 12.0, 0.0, 2.0)
	var keep := SimCarryOptions.carry_by_lottery
	SimCarryOptions.carry_by_lottery = true
	var drawn := SimCarryOptions.carry_shot_gain(ctx, st, target)
	SimCarryOptions.carry_by_lottery = false
	var best := SimCarryOptions.carry_shot_gain(ctx, st, target)
	SimCarryOptions.carry_by_lottery = keep
	check_greater(drawn, 0.0, "a carry toward a shot is worth the shot")
	check_less(drawn, best + 1e-6, "the aims he draws are worth no more than his best one")
	var delay := SimValueField.time_to_arrive(st, target, 0.0) + SimCarryOptions.CARRY_SHOT_BEAT
	check_near(drawn, SimShotOptions.goals_by_lottery(ctx, st, target, false, delay) * SimCarryOptions.CARRY_SHOT_CONVERT,
		1e-6, "priced as the lottery's expectation")
