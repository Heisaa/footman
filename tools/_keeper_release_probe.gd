extends SceneTree
## Every ball out of a keeper's hands over several matches: thrown or punted,
## and whose it is at the next touch and `LATER` seconds on.
##
##   godot --headless --script res://tools/_keeper_release_probe.gd -- [--seeds 1,2,3,4]
##       [--minutes 60] [--exp Class.var=v,...]

const LATER := 5.0


func _initialize() -> void:
	var seeds := [1, 2, 3, 4]
	var minutes := 60.0
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(x): return int(x))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
	# kind -> [count, next ours, later ours]
	var by := {}
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		opts.minutes = minutes
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var ev: Array[Dictionary] = ctx.telemetry.events
		var seen := 0
		var open: Array[Dictionary] = []
		while not m.finished:
			m.tick()
			while seen < ev.size():
				var e: Dictionary = ev[seen]
				seen += 1
				if int(e["ev"]) != SimTelemetry.Ev.TOUCH:
					continue
				var by_p := ctx.players[int(e["p"])]
				for r in open:
					if not r.has("next") and by_p.id != int(r["k"]):
						r["next"] = by_p.team == int(r["team"])
				if by_p.is_keeper and ctx.hands_release_tick >= ctx.tick_index - 1:
					var kind := "throw" if int(e.get("kind", -1)) == SimTelemetry.Touch.KEEPER_THROW else "punt"
					open.append({"kind": kind, "k": by_p.id, "team": by_p.team, "tick": ctx.tick_index})
			for r in open:
				if not r.has("later") and ctx.tick_index - int(r["tick"]) >= int(LATER / SimConsts.DT):
					r["later"] = ctx.possession_team == int(r["team"])
					var a: Array = by.get(r["kind"], [0, 0, 0])
					a[0] += 1
					a[1] += 1 if bool(r.get("next", false)) else 0
					a[2] += 1 if bool(r["later"]) else 0
					by[r["kind"]] = a
			open = open.filter(func(r: Dictionary) -> bool: return not r.has("later"))
	for k in by:
		var a: Array = by[k]
		print("%s %d: next touch ours %.0f%%, ours %.0f s on %.0f%%" % [k, a[0], 100.0 * a[1] / a[0], LATER, 100.0 * a[2] / a[0]])
	quit()
