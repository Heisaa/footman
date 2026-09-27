extends SceneTree
## Height in the `aerial` scenario: the first header of each trial, and
## whether it was won by the taller of the two men placed for it.
##
##   godot --headless --script res://tools/_height_aerial_probe.gd -- [--trials N]
func _initialize() -> void:
	var trials := 120
	var taller := 0
	var n := 0
	var contested := 0
	var contested_taller := 0
	for t in trials:
		var s := SimScenarios.by_name("aerial")
		var opts := SimRunner.Options.new()
		opts.seed_value = ScenarioBench.SEED_BASE + t
		opts.minutes = 90.0
		opts.scenario = s
		var m := SimRunner.build(opts)
		s.traced = true
		var r := s.run(m)
		var duel_at := -1.0
		for row in r.log:
			var e: Dictionary = row[1]
			if int(e["ev"]) == SimTelemetry.Ev.DUEL:
				duel_at = float(row[0])
			if int(e["ev"]) == SimTelemetry.Ev.TOUCH and int(e["kind"]) == SimTelemetry.Touch.HEADER:
				var w := m.ctx.players[int(e["p"])]
				var other: SimPlayer = null
				for q in m.ctx.players:
					if q.team != w.team and q.on_pitch and not q.is_keeper:
						if other == null or q.dist_to(w.pos) < other.dist_to(w.pos):
							other = q
				if other != null and absf(w.height - other.height) > 0.02:
					n += 1
					if w.height > other.height:
						taller += 1
					if absf(duel_at - float(row[0])) < 0.02:
						contested += 1
						if SimAerial.leap_reach(w) > SimAerial.leap_reach(other):
							contested_taller += 1
				break
	print("aerial: first header won by the taller man in %d of %d (%.0f%%); a same-tick contest in %d, won by the higher reach in %d" % [
		taller, n, 100.0 * taller / maxi(n, 1), contested, contested_taller])
	quit()
