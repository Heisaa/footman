class_name TestHarvest
extends SimTestCase
## A harvested moment (`Harvest`) replays the geometry it was taken from: saved
## from the attack of the side going the other way, placed with the home side
## attacking, every man
## stands as far from the ball and from the goal he attacks as he did.


func run() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	for i in 600:
		m.tick()
	var ctx := m.ctx
	# The side attacking -x, so the replay (home attacking +x at kick-off)
	# has to turn everything through half a circle: the case a frame bug hides
	# in. Which side that is depends on the half the match has reached.
	var team := SimConsts.TEAM_HOME if ctx.pitch.attack_dir(SimConsts.TEAM_HOME) < 0.0 else SimConsts.TEAM_AWAY
	ctx.ball.last_touch_team = team
	var entry := Harvest._framed(ctx, Harvest._snapshot(ctx), team, "shot", 5)
	var goal := ctx.pitch.target_goal(team)
	var before := []
	for side in 2:
		var t := team if side == 0 else SimConsts.other_team(team)
		for id in ctx.teammate_ids(t):
			var p := ctx.players[id]
			before.append([p.dist_to(ctx.ball.pos), p.dist_to(goal), p.heading_dir().dot((goal - p.pos).normalized())])
	var ball_to_goal := SimConsts.horizontal_length(goal - ctx.ball.pos)

	var s := Harvest.scenario(JSON.parse_string(JSON.stringify(entry)))
	var m2 := SimRunner.build(opts)
	s.place.call(s, m2.ctx)
	var c2 := m2.ctx
	var home_goal := c2.pitch.target_goal(s.attacking_team)
	check_near(SimConsts.horizontal_length(home_goal - c2.ball.pos), ball_to_goal, 0.01,
		"the ball stands as far from the goal attacked")
	var i := 0
	var worst := 0.0
	var worst_face := 0.0
	for side in 2:
		var t := s.attacking_team if side == 0 else SimConsts.other_team(s.attacking_team)
		for id in c2.teammate_ids(t):
			var p := c2.players[id]
			var b: Array = before[i]
			worst = maxf(worst, absf(p.dist_to(c2.ball.pos) - float(b[0])))
			worst = maxf(worst, absf(p.dist_to(home_goal) - float(b[1])))
			worst_face = maxf(worst_face, absf(p.heading_dir().dot((home_goal - p.pos).normalized()) - float(b[2])))
			i += 1
	check_less(worst, 0.01, "every man stands as far from the ball and the goal as he did")
	check_less(worst_face, 0.01, "and faces the goal as he did")
