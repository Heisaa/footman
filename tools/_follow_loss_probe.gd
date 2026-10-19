extends SceneTree
## What a received ball is worth to the man who gets it: for every ground pass
## that reached the man it was for, the time he had at the arrival as the
## passer could have priced it (`SimPassModel.receiver_time` at the strike),
## his first touch, and whether his side had lost the ball within `AFTER`
## seconds of his first touch. The curve the follow-on turnover is priced off.
##
##   godot --headless --script res://tools/_follow_loss_probe.gd -- --seeds 1,2 [--minutes 30] [--home 1.0] [--away 0.6] [--exp ...]

const AFTER := 2.0
var _rows := []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = [1]
	var minutes := 30.0
	var hq := 1.0
	var aq := 0.6
	for i in args.size() - 1:
		match args[i]:
			"--seeds":
				seeds = []
				for s in args[i + 1].split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
			"--home": hq = float(args[i + 1])
			"--away": aq = float(args[i + 1])
	for sd in seeds:
		_run(int(sd), minutes, hq, aq)
	_report()
	quit()


func _run(sd: int, minutes: float, hq: float, aq: float) -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = sd
	opts.minutes = minutes
	opts.home_quality = hq
	opts.away_quality = aq
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var ev: Array[Dictionary] = ctx.telemetry.events
	var fly := {}
	var held: Array = []
	while not m.finished:
		var before := ev.size()
		m.tick()
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			match int(e["ev"]):
				SimTelemetry.Ev.PASS_ATTEMPT:
					fly = {}
					var tg := int(e.get("target", -1))
					if int(e.get("kind", -1)) == SimTelemetry.Touch.GROUND_PASS and tg >= 0:
						var passer := ctx.players[int(e["p"])]
						var to: Vector3 = e["to"]
						var arrive := SimDecision._pass_travel(ctx, SimConsts.horizontal_length(to - passer.pos), passer.team)
						fly = {"target": tg, "team": passer.team, "t": int(e["t"]),
							"rt": SimPassModel.receiver_time(ctx, passer, to, arrive),
							"ft": ctx.players[tg].attrs.first_touch}
				SimTelemetry.Ev.TOUCH:
					var by := int(e["p"])
					var team := ctx.players[by].team
					for h in held.duplicate():
						if team != int(h["team"]):
							h["lost"] = true
							_rows.append(h)
							held.erase(h)
					if not fly.is_empty() and int(e["t"]) > int(fly["t"]):
						if by == int(fly["target"]):
							fly["at"] = ctx.tick_index
							held.append(fly)
						fly = {}
				SimTelemetry.Ev.OUT_OF_PLAY, SimTelemetry.Ev.FOUL:
					for h in held:
						h["lost"] = false
						_rows.append(h)
					held.clear()
					fly = {}
		for h in held.duplicate():
			if float(ctx.tick_index - int(h["at"])) * SimConsts.DT > AFTER:
				h["lost"] = false
				_rows.append(h)
				held.erase(h)


func _report() -> void:
	var edges := [-INF, 0.0, 0.5, 1.0, 1.5, 2.0, INF]
	print("received ground passes %d; lost inside %.1f s, by time he had at the arrival" % [_rows.size(), AFTER])
	for skill in ["first touch < 0.7", "first touch >= 0.7"]:
		var line := "  %-20s" % skill
		for b in edges.size() - 1:
			var n := 0
			var lost := 0
			for r in _rows:
				if (float(r["ft"]) >= 0.7) != (skill == "first touch >= 0.7"):
					continue
				if float(r["rt"]) >= edges[b] and float(r["rt"]) < edges[b + 1]:
					n += 1
					lost += 1 if r["lost"] else 0
			line += "  [%s,%s) %d/%d %.0f%%" % [str(edges[b]), str(edges[b + 1]), lost, n, 100.0 * lost / maxf(n, 1)]
		print(line)
