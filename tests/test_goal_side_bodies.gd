class_name TestGoalSideBodies
extends SimTestCase
## Over a delay, the man sent to the ball gets goal-side of where the strike
## will be, as his errand takes him (`SimDuel.goal_side_bodies`): a chaser two
## metres behind the spot is in the shot's lane a second on.


func run() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var o: SimPlayer = null
	for pid in ctx.team_players[SimConsts.TEAM_AWAY]:
		if not ctx.players[pid].is_keeper:
			o = ctx.players[pid]
			break
	var goal := ctx.pitch.own_goal(o.team)
	var out := -signf(goal.x)
	var from := Vector3(goal.x + out * 15.0, SimConsts.BALL_RADIUS, 0.0)
	var dir := SimConsts.horizontal(goal - from).normalized()
	var length := SimConsts.horizontal_length(goal - from)
	o.pos = from - dir * 2.0 + Vector3(0.0, 0.0, 0.5)
	o.vel = dir * 6.0
	o.errand = SimMovement.Errand.CHASE
	var keep := SimDuel.goal_side_bodies
	SimDuel.goal_side_bodies = true
	var goes := SimDuel.standing_block(o, from, dir, length, 22.0, 0.08, 1.0, 0.4, 0.3, true)
	var played := SimDuel.standing_block(o, from, dir, length, 22.0, 0.08, 1.0, 0.4, 0.3, false)
	SimDuel.goal_side_bodies = false
	var stays := SimDuel.standing_block(o, from, dir, length, 22.0, 0.08, 1.0, 0.4, 0.3, true)
	SimDuel.goal_side_bodies = keep
	check_greater(goes, 0.3, "a chaser behind the spot is goal-side of it a second on")
	check_near(stays, 0.0, 1e-6, "off, he runs at the spot and stops behind it")
	check_near(played, 0.0, 1e-6, "a ball played to a man is not a ball he is already on")
