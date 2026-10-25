extends SceneTree
## One lofted pass struck at each length on an empty pitch, flown until it
## first comes back under 0.3 m: the time it was up, where it came down and
## the highest it went, against the length and flight it was asked for. The
## act alone (`SimBallistics.bounce_lands`); `SimStrikeModel.noise_scale=0`
## takes the strike's error out.
##
##   godot --headless --script res://tools/_loft_bench.gd -- [--exp Class.var=v,...]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--exp":
			ToolExperiments.apply(args[i + 1])
	for d in [8.0, 12.0, 15.0, 20.0, 23.0, 30.0, 40.0]:
		var opts := SimRunner.Options.new()
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var p := ctx.players[ctx.team_players[0][5]]
		for q in ctx.players:
			if q != p:
				q.pos = Vector3(0, 0, 33.0)
		p.pos = Vector3(-20, 0, 0)
		p.facing = 0.0
		p.attrs.passing = 1.0
		ctx.ball.reset(Vector3(-19.6, SimConsts.BALL_RADIUS, 0))
		ctx.in_play = true
		SimTouch.lofted_pass(ctx, p, Vector3(-19.6 + d, 0, 0), SimStrikeModel.lofted_flight(d), -1)
		var t := 0.0
		var apex := 0.0
		var up := false
		while t < 6.0:
			ctx.ball.integrate(SimConsts.DT, ctx.env)
			t += SimConsts.DT
			apex = maxf(apex, ctx.ball.pos.y)
			if ctx.ball.pos.y >= 0.3:
				up = true
			elif up:
				break
		print("asked %4.1f m in %.2f s (lands at %.1f): up %.2f s, came down at %4.1f m, highest %.1f m" % [d, SimStrikeModel.lofted_flight(d * (1.0 - SimTouch.LOFT_RUNON_SHARE)), d * (1.0 - SimTouch.LOFT_RUNON_SHARE), t, ctx.ball.pos.x + 19.6, apex])
	quit()
