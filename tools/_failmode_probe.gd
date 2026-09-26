extends SceneTree
## Ground passes, each factor against the failure it predicts: `lane` against
## balls cut out on the way (an opponent's touch before 80% of the pass),
## `space` x `in time` against balls lost at the arrival. Observed rates
## against the model's mean for each.
func _initialize() -> void:
	SimDecision.calib_logging = true
	var n := 0
	var cut := 0
	var at_arrival := 0
	var lane_miss := 0.0
	var arrive_miss := 0.0
	var struck_miss := 0.0
	var by_band := {}
	for sd in [3, 7, 11, 19, 23, 29]:
		SimDecision.calib_log = []
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var last := {}
		var seen_log := 0
		while not m.finished:
			var before := ctx.telemetry.events.size()
			m.tick()
			var lost_at := -1.0
			for k in range(before, ctx.telemetry.events.size()):
				var e: Dictionary = ctx.telemetry.events[k]
				var ev := int(e["ev"])
				if ev == SimTelemetry.Ev.PASS_ATTEMPT and int(e.get("kind", -1)) == SimTelemetry.Touch.GROUND_PASS:
					last[int(e["team"])] = [e["from"], e["to"]]
				elif ev == SimTelemetry.Ev.TOUCH and last.has(1 - int(e.get("team", 0))):
					var pr: Array = last[1 - int(e.get("team", 0))]
					var line: Vector3 = SimConsts.horizontal(pr[1] - pr[0])
					if line.length() > 1.0:
						lost_at = SimConsts.horizontal(e["from"] - pr[0]).dot(line) / line.length_squared()
			while seen_log < SimDecision.calib_log.size():
				var r: Array = SimDecision.calib_log[seen_log]
				seen_log += 1
				if int(r[0]) != SimDecision.Action.GROUND_PASS:
					continue
				n += 1
				var space := float(r[2])
				var in_time := float(r[3])
				var lane := float(r[4])
				var struck := float(r[6])
				lane_miss += 1.0 - lane
				arrive_miss += 1.0 - space * in_time
				struck_miss += 1.0 - struck
				var said := space * in_time * lane * struck
				var band := "low" if said < 0.55 else ("mid" if said < 0.8 else "high")
				if not by_band.has(band):
					by_band[band] = [0, 0, 0, 0.0, 0.0]
				by_band[band][0] += 1
				by_band[band][3] += 1.0 - lane
				by_band[band][4] += 1.0 - space * in_time
				if not bool(r[1]):
					if lost_at >= 0.0 and lost_at < 0.8:
						cut += 1
						by_band[band][1] += 1
					else:
						at_arrival += 1
						by_band[band][2] += 1
	print("ground passes %d: cut on the way %.3f (lane said %.3f), lost at arrival %.3f (space x in time said %.3f), struck said miss %.3f" % [n, float(cut) / n, lane_miss / n, float(at_arrival) / n, arrive_miss / n, struck_miss / n])
	for b in by_band:
		var v: Array = by_band[b]
		print("  %s n %d: cut %.3f (said %.3f)  at arrival %.3f (said %.3f)" % [b, v[0], float(v[1]) / v[0], v[3] / v[0], float(v[2]) / v[0], v[4] / v[0]])
	quit()
