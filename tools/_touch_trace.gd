extends SceneTree
## Every touch between two clock times: who, what kind, where, the ball after.
##   godot --headless --script res://tools/_touch_trace.gd -- [--seed 1] [--world 4] [--from 3.1] [--to 3.9] [--exp ...]

func _initialize() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 1
	opts.world_seed = 4
	opts.trace = false
	var from_min := 3.1
	var to_min := 3.9
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": opts.seed_value = int(v)
			"--world": opts.world_seed = int(v)
			"--from": from_min = float(v)
			"--to": to_min = float(v)
			"--exp": ToolExperiments.apply(v)
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var last := -1
	while not m.finished and ctx.minute() < to_min:
		m.tick()
		if ctx.minute() < from_min:
			last = ctx.ball.last_touch_tick
			continue
		if ctx.ball.last_touch_tick != last:
			last = ctx.ball.last_touch_tick
			var p := ctx.players[ctx.ball.last_touch_player]
			var v := ctx.ball.vel
			var near := 0
			for q in ctx.players:
				if q.on_pitch and q.dist_to(ctx.ball.pos) < 4.0:
					near += 1
			print("%d:%04.1f  %2d t%d %-3s %-14s at (%5.1f, %4.1f, %5.1f)  out h %4.1f up %+5.1f  [%d within 4 m]%s" % [
				int(ctx.minute()), fmod(ctx.minute(), 1.0) * 60.0, p.id, p.team, SimRole.name_of(p.role),
				SimTelemetry.Touch.keys()[ctx.ball.last_touch_kind] if ctx.ball.last_touch_kind >= 0 else "?",
				ctx.ball.pos.x, ctx.ball.pos.y, ctx.ball.pos.z, Vector2(v.x, v.z).length(), v.y, near,
				"" if ctx.in_play else "  (dead)"])
	quit()
