extends SceneTree
## Who is in a crowd: in-play samples with `CROWD` or more outfielders within
## 10 m of the ball, split by the side on the ball and the side out of it,
## by role and by errand, and how far the ball is from the goal it is in front
## of. `tests/test_match.gd` wants fewer than 15. The side on the ball's
## centre-halves in a crowd are printed with where they were sent: that is how
## the score's push into the other box was found (`SimMovement.rest_defence`).
##
##   godot --headless --script res://tools/_crowd_probe.gd -- [--seed 8]
##       [--minutes 60] [--crowd 15] [--exp Class.var=v,...]

func _initialize() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 8
	opts.minutes = 60.0
	opts.trace = false
	var crowd := 15
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": opts.seed_value = int(v)
			"--minutes": opts.minutes = float(v)
			"--crowd": crowd = int(v)
			"--exp": ToolExperiments.apply(v)
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var n := 0
	var by := {}
	while not m.finished:
		m.tick()
		if not ctx.in_play or ctx.tick_index % 30 != 0 or ctx.possession_team < 0:
			continue
		var ball := ctx.ball.ground_pos()
		var near: Array[SimPlayer] = []
		for p in ctx.players:
			if p.on_pitch and not p.is_keeper and p.dist_to(ball) < 10.0:
				near.append(p)
		if near.size() < crowd:
			continue
		n += 1
		var goal_d := minf(ball.distance_to(ctx.pitch.target_goal(0)), ball.distance_to(ctx.pitch.target_goal(1)))
		print("t%d: %d near, ball %.0f m from a goal" % [ctx.tick_index, near.size(), goal_d])
		for p in near:
			if p.team == ctx.possession_team and p.role == SimRole.CB:
				var o := func(v: Vector3) -> float: return ctx.pitch.orient(p.team, v).x + ctx.pitch.half_length
				print("    their CB #%d %s: at %.0f, target %.0f, station %.0f, phase %.2f man %.2f, score push %.1f" % [
					p.shirt, SimMovement.ERRAND_NAMES[p.errand], o.call(p.pos), o.call(p.move_target),
					o.call(SimShape.shape_position(ctx, p)), ctx.shape_phase_of(p.team), ctx.man_phase_of(p),
					SimGameState.push(ctx, p.team, 1.0)])
			var side := "on" if p.team == ctx.possession_team else "off"
			var key := "%s %s %s" % [side, SimRole.name_of(p.role), SimMovement.ERRAND_NAMES[p.errand]]
			by[key] = int(by.get(key, 0)) + 1
	print("%d crowded samples" % n)
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a] > by[b])
	for k in keys:
		print("  %-28s %d" % [k, by[k]])
	quit()
