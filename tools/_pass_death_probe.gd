extends SceneTree
## Where a failed ground pass died: the touch that ended it (kind, by whom),
## how far along the pass's line it was taken, how far off the line, and how
## far the man it was for was from that touch.
##
##   godot --headless --script res://tools/_pass_death_probe.gd -- --seeds 1,2 [--minutes 30] [--home 1.0] [--away 0.6] [--noise 1]

var _home_q := 1.0
var _away_q := 0.6
var _rows := []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = [1]
	var minutes := 30.0
	for i in args.size() - 1:
		match args[i]:
			"--seeds":
				seeds = []
				for s in args[i + 1].split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
			"--home": _home_q = float(args[i + 1])
			"--away": _away_q = float(args[i + 1])
			"--noise": SimStrikeModel.noise_scale = float(args[i + 1])
	for sd in seeds:
		_run(int(sd), minutes)
	_report()
	quit()


func _run(sd: int, minutes: float) -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = sd
	opts.minutes = minutes
	var swapped := sd % 2 == 0
	opts.home_quality = _away_q if swapped else _home_q
	opts.away_quality = _home_q if swapped else _away_q
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var ev: Array[Dictionary] = ctx.telemetry.events
	var fly := {}
	while not m.finished:
		var before := ev.size()
		m.tick()
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			match int(e["ev"]):
				SimTelemetry.Ev.PASS_ATTEMPT:
					fly = {}
					var kind := int(e.get("kind", -1))
					var tg := int(e.get("target", -1))
					if (kind == SimTelemetry.Touch.GROUND_PASS or kind == SimTelemetry.Touch.THROUGH_BALL) and tg >= 0:
						var team := int(e["team"])
						fly = {"seed": sd, "t": int(e["t"]), "side": team if not swapped else 1 - team,
							"team": team, "from": e["from"], "to": e["to"], "target": tg, "kind": kind}
				SimTelemetry.Ev.TOUCH:
					if fly.is_empty() or int(e["t"]) <= int(fly["t"]):
						continue
					var by := ctx.players[int(e["p"])]
					if by.team != int(fly["team"]):
						var at: Vector3 = e.get("from", ctx.ball.pos)
						var line: Vector3 = SimConsts.horizontal(fly["to"] - fly["from"])
						var L := line.length()
						var along := SimConsts.horizontal(at - fly["from"]).dot(line / maxf(L, 1e-3))
						var off := SimConsts.horizontal(at - fly["from"]).cross(line / maxf(L, 1e-3)).length()
						var rec := ctx.players[int(fly["target"])]
						_rows.append({"side": fly["side"], "kind": fly["kind"], "len": L, "along": along / maxf(L, 1e-3),
							"off": off, "rec_d": SimConsts.horizontal_length(rec.pos - at),
							"touch": SimTelemetry.touch_name(int(e.get("kind", -1))), "seed": sd, "t": fly["t"]})
					fly = {}
				SimTelemetry.Ev.OUT_OF_PLAY:
					fly = {}


func _report() -> void:
	for side in 2:
		var rows := _rows.filter(func(r): return r["side"] == side)
		print("side q %.2f: %d ground/through passes taken by them" % [_home_q if side == 0 else _away_q, rows.size()])
		var buckets := {"at his foot (<15%)": 0, "in the lane (15-80%)": 0, "at the receiver (80-115%)": 0, "past him (>115%)": 0}
		var touches := {}
		for r in rows:
			var a: float = r["along"]
			var b := "at his foot (<15%)" if a < 0.15 else ("in the lane (15-80%)" if a < 0.8 else ("at the receiver (80-115%)" if a < 1.15 else "past him (>115%)"))
			buckets[b] += 1
			touches[r["touch"]] = int(touches.get(r["touch"], 0)) + 1
		print("   ", buckets)
		print("   by their touch: ", touches)
		var near := rows.filter(func(r): return r["rec_d"] < 2.0).size()
		print("   receiver within 2 m of the touch: %d" % near)
	for r in _rows:
		if r["side"] == 0:
			print("  row seed %d t %d kind %d len %.1f along %.2f off %.1f rec_d %.1f %s" % [r["seed"], r["t"], r["kind"], r["len"], r["along"], r["off"], r["rec_d"], r["touch"]])
