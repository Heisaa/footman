extends SceneTree
## Per team per full match: passes, completed share, shots, goals, touches per
## possession spell and the mean seconds a man holds the ball.
func _initialize() -> void:
	var seeds := [3, 7, 11, 19]
	var passes := 0
	var ok := 0
	var shots := 0
	var goals := 0
	var corners := 0
	var thirds := [0, 0, 0]
	var box := 0
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		var m := SimRunner.build(opts)
		while not m.finished:
			var before := m.ctx.telemetry.events.size()
			m.tick()
			for k in range(before, m.ctx.telemetry.events.size()):
				var te: Dictionary = m.ctx.telemetry.events[k]
				if int(te["ev"]) == SimTelemetry.Ev.TOUCH:
					var team := int(te.get("team", 0))
					var x := m.ctx.pitch.orient(team, te.get("from", Vector3.ZERO)).x
					thirds[clampi(int((x + m.ctx.pitch.half_length) / (m.ctx.pitch.half_length * 2.0 / 3.0)), 0, 2)] += 1
					if m.ctx.pitch.in_opponent_penalty_area(team, te.get("from", Vector3.ZERO)):
						box += 1
		for e in m.ctx.telemetry.events:
			match int(e["ev"]):
				SimTelemetry.Ev.PASS_ATTEMPT: passes += 1
				SimTelemetry.Ev.PASS_OUTCOME:
					if bool(e.get("ok", false)): ok += 1
				SimTelemetry.Ev.SHOT: shots += 1
				SimTelemetry.Ev.GOAL: goals += 1
				SimTelemetry.Ev.SET_PIECE:
					if int(e.get("kind", -1)) == SimSetPiece.Kind.CORNER: corners += 1
	var teams := 2.0 * seeds.size()
	var tt := float(thirds[0] + thirds[1] + thirds[2])
	print("touches by third own/middle/final: %.0f%% %.0f%% %.0f%%, box touches per team %.1f" % [100.0 * thirds[0] / tt, 100.0 * thirds[1] / tt, 100.0 * thirds[2] / tt, box / (2.0 * seeds.size())])
	print("per team per match (n=%d matches): passes %.1f completed %.0f%% shots %.1f goals %.2f corners %.1f" % [seeds.size(), passes / teams, 100.0 * ok / maxf(passes, 1), shots / teams, goals / teams, corners / teams])
	quit()
