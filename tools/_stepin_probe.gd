extends SceneTree
## The step-in's parts, each tick of the `jockey` drill: whether the defender
## has arrived (jockey weight), the gap closing, whether he is covered, and
## the weight the body steps on. Which one holds it at zero.
##
##   godot --headless --script res://tools/_stepin_probe.gd


func _initialize() -> void:
	for trial in 4:
		var s := SimScenarios.jockey_drill()
		s.checks.append(SimScenario.on_tick("probe", func(sc: SimScenario, ctx: SimContext, _st: Dictionary) -> bool:
			var holder_id := ctx.ball.last_touch_player
			if holder_id < 0 or ctx.players[holder_id].team != sc.attacking_team:
				return false
			var holder: SimPlayer = ctx.players[holder_id]
			var at := ctx.ball.ground_pos()
			for p in ctx.players:
				if p.team == sc.attacking_team or not p.on_pitch or p.is_keeper:
					continue
				var d := p.dist_to(holder.pos)
				if d > 12.0:
					continue
				var to_me := SimConsts.horizontal(p.pos - holder.pos)
				var closing: float = (holder.vel - p.vel).dot(to_me / maxf(to_me.length(), 1e-3))
				print("  t%6.2f  p%-2d d %5.1f  jockey %.2f  closing %5.2f  hv %.1f pv %.1f  covered %s  step %.2f  errand %d" % [
					ctx.clock, p.id, d, SimDefending.jockey_weight(ctx, p, holder, at), closing,
					SimConsts.horizontal(holder.vel).length(), SimConsts.horizontal(p.vel).length(),
					SimDefending._covered(ctx, p), SimDefending.step_in_weight(ctx, p, holder, at), p.errand])
			return false))
		var opts := SimRunner.Options.new()
		opts.seed_value = ScenarioBench.SEED_BASE + trial
		opts.home_quality = 0.6
		opts.away_quality = 0.6
		opts.minutes = 90.0
		opts.scenario = s
		print("trial %d" % trial)
		s.run(SimRunner.build(opts))
	quit()
