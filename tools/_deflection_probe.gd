extends SceneTree
## Who the ball comes off: for every body deflection, whether the man it hit
## was the one the pass was for, a teammate of the man who struck it, or an
## opponent, what kind of touch it came from, and who had it next.
##
##   godot --headless --script res://tools/_deflection_probe.gd -- --seeds 1,2 [--minutes 30] [--home 1.0] [--away 0.6] [--exp ...]

var _home_q := 1.0
var _away_q := 0.6
var _counts := {}
var _total_touches := 0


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
	for sd in seeds:
		_run(int(sd), minutes)
	var keys := _counts.keys()
	keys.sort_custom(func(a, b): return _counts[a] > _counts[b])
	print("touches %d" % _total_touches)
	for k in keys:
		print("  %4d  %s" % [_counts[k], k])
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
	var prev_kind := -1
	var prev_team := -1
	var target := -1
	var pending := ""
	while not m.finished:
		var before := ev.size()
		m.tick()
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			match int(e["ev"]):
				SimTelemetry.Ev.PASS_ATTEMPT:
					target = int(e.get("target", -1))
				SimTelemetry.Ev.TOUCH:
					_total_touches += 1
					var kind := int(e.get("kind", -1))
					var p := ctx.players[int(e["p"])]
					if pending != "":
						var key := pending + " -> next " + ("same side as deflector" if p.team == int(pending.get_slice("|", 1)) else "other side")
						_counts[key.get_slice("|", 0) + key.substr(key.find(" -> "))] = int(_counts.get(key.get_slice("|", 0) + key.substr(key.find(" -> ")), 0)) + 1
						pending = ""
					if kind == SimTelemetry.Touch.DEFLECTION:
						var who := "opponent of striker"
						if p.team == prev_team:
							who = "the man it was for" if p.id == target else "striker's teammate"
						var label := "%s, off a %s" % [who, SimTelemetry.touch_name(prev_kind)]
						_counts[label] = int(_counts.get(label, 0)) + 1
						pending = label + "|" + str(p.team)
					if kind != SimTelemetry.Touch.DEFLECTION:
						prev_kind = kind
						prev_team = p.team
						if not SimTelemetry.is_pass_kind(kind):
							target = -1
