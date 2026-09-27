extends SceneTree
## The save model over full matches: shots, goals, saves (and how many were
## at the body), spills, and balls that passed through a keeper -- a moving
## ball crossing his line toward goal within 0.3 m of him, below 1.9 m, that
## he has not touched 0.1 s later.
##
##   godot --headless --script res://tools/_save_probe.gd
func _initialize() -> void:
	var tot := {"shots": 0, "goals": 0, "saves": 0, "body saves": 0, "caught": 0, "spilled": 0, "through a keeper": 0}
	for sd in [3, 7, 11, 13, 17]:
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		# A ball that crosses his line toward goal within `BODY` of him, below
		# his head, and that he has not touched 0.1 s later: through him. Read
		# at the crossing, not at the nearest tick, because a save is taken
		# the tick the ball draws level.
		var pending := []
		var prev := ctx.ball.pos
		while not m.finished:
			m.tick()
			var b := ctx.ball.pos
			for team in 2:
				var k := ctx.teams[team].keeper()
				if k == null or not k.on_pitch or not ctx.in_play:
					continue
				var side := signf(ctx.pitch.own_goal(team).x)
				if (prev.x - k.pos.x) * side < 0.0 and (b.x - k.pos.x) * side >= 0.0 \
						and absf(b.z - k.pos.z) < 0.3 and b.y < 1.9 and ctx.ball.last_touch_player != k.id:
					pending.append([k.id, ctx.tick_index + 6])
			var keep := []
			for pnd in pending:
				if ctx.ball.last_touch_player == int(pnd[0]):
					continue
				if ctx.tick_index >= int(pnd[1]):
					tot["through a keeper"] += 1
				else:
					keep.append(pnd)
			pending = keep
			prev = b
		for e in ctx.telemetry.events:
			match int(e["ev"]):
				SimTelemetry.Ev.SHOT:
					tot["shots"] += 1
				SimTelemetry.Ev.GOAL:
					tot["goals"] += 1
				SimTelemetry.Ev.SAVE:
					tot["saves"] += 1
					if bool(e.get("body", false)):
						tot["body saves"] += 1
					if bool(e.get("caught", false)):
						tot["caught"] += 1
				SimTelemetry.Ev.PARRY:
					if String(e.get("where", "")) == "spilled":
						tot["spilled"] += 1
	print("five matches: %s" % str(tot))
	quit()
