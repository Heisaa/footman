extends SceneTree
## What puts the ball over the goal line: by whose touch and which kind.
func _initialize() -> void:
	var corner := {}
	var goal_kick := {}
	var throws := 0
	var shots := 0
	for sd in [41, 43, 47, 53, 59, 61, 67, 71]:
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		opts.minutes = 45.0
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var was_in := true
		var last_kind := {}
		while not m.finished:
			var before := ctx.telemetry.events.size()
			m.tick()
			for k in range(before, ctx.telemetry.events.size()):
				var e: Dictionary = ctx.telemetry.events[k]
				if e["ev"] == SimTelemetry.Ev.TOUCH:
					last_kind["k"] = SimTelemetry.TOUCH_NAMES[int(e["kind"])]
				elif e["ev"] == SimTelemetry.Ev.SHOT:
					shots += 1
				elif e["ev"] == SimTelemetry.Ev.SET_PIECE:
					var kind := int(e.get("kind", -1))
					var name: String = last_kind.get("k", "?")
					if kind == SimSetPiece.Kind.CORNER:
						corner[name] = int(corner.get(name, 0)) + 1
					elif kind == SimSetPiece.Kind.THROW_IN:
						throws += 1
					elif kind == SimSetPiece.Kind.GOAL_KICK:
						goal_kick[name] = int(goal_kick.get(name, 0)) + 1
	print("eight halves; shots %d, throw-ins %d\n  corners from: %s\n  goal kicks from: %s" % [shots, throws, corner, goal_kick])
	quit()
