extends SceneTree
## Spells of possession that ended with no event to say how
## (`SimDiagnostics.PF_OTHER`, "lost otherwise"), and the ones the other side
## picked up loose: the losing side's last touch, the other side's first after
## it, and the seconds between.
##
##   godot --headless --script res://tools/_lost_how_probe.gd -- [--seeds 1,2]
##       [--minutes 10] [--exp Class.var=v,...] [--runaway]
##
## One `LOST` line a spell: seed, fate, the last touch's tick and kind, the
## next touch's kind, the seconds between, and the spell's touches and length.
##
## `--runaway` lists instead the carries the clip finder calls "the ball runs
## away from its carrier" (`ClipFinder._runaway`), one `AWAY` line each: how
## far the touch was meant to go (`ahead`; a knock is one past
## `SimTouch.DRIBBLE_AHEAD_MAX`), how far the ball got from him, and whose
## touch came next and after how long.


func _initialize() -> void:
	var seeds := [1]
	var minutes := 10.0
	var runaway := false
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(x): return int(x))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
			"--runaway": runaway = true
	for s in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(s)
		opts.minutes = minutes
		opts.trace = runaway
		var m := SimRunner.build(opts)
		while not m.finished:
			m.tick()
		var ctx := m.ctx
		var events: Array = ctx.telemetry.events
		var table: Dictionary = SimDiagnostics._possession_table(ctx, events)
		var touches := []
		for e in events:
			if int(e["ev"]) == SimTelemetry.Ev.TOUCH:
				touches.append(e)
		var names: Array = SimTelemetry.Touch.keys()
		if runaway:
			for row in ClipFinder._runaway(ctx, ClipFinder._dead_ticks(ctx)):
				var at := int(row[0])
				for k in touches.size():
					var e: Dictionary = touches[k]
					if int(e["t"]) != at or int(e["kind"]) != SimTelemetry.Touch.DRIBBLE:
						continue
					var ahead := float(e.get("ahead", 0.0))
					var who := "nobody"
					var kind := "none"
					var after := -1.0
					if k + 1 < touches.size():
						var n: Dictionary = touches[k + 1]
						who = "his" if int(n.get("team", -1)) == int(e.get("team", -2)) else "theirs"
						kind = str(names[int(n["kind"])]).to_lower()
						after = float(int(n["t"]) - at) / float(SimConsts.TICK_HZ)
					print("AWAY seed=%d t=%d ahead=%.2f %s got=%.1f next=%s:%s after=%.2f" % [
						s, at, ahead, "knock" if ahead > SimTouch.DRIBBLE_AHEAD_MAX else "carry",
						float(row[1]), who, kind, after])
					break
			continue
		for poss in table:
			var sp: Dictionary = table[poss]
			var fate := int(sp["fate"])
			if fate != SimDiagnostics.PF_OTHER and fate != SimDiagnostics.PF_LOOSE:
				continue
			var team := int(sp["team"])
			var last: Dictionary = {}
			var next: Dictionary = {}
			for e in touches:
				var t := int(e["t"])
				if int(e.get("team", -1)) == team and t >= int(sp["first"]) and t <= int(sp["last"]):
					last = e
				elif not last.is_empty() and t >= int(last["t"]) and int(e.get("team", -1)) != team:
					next = e
					break
			if last.is_empty():
				print("LOST seed=%d fate=%s last=none" % [s, SimDiagnostics.POSS_FATES[fate].replace(" ", "_")])
				continue
			var nk := "none"
			var gap := -1.0
			if not next.is_empty():
				nk = str(names[int(next["kind"])]).to_lower()
				gap = float(int(next["t"]) - int(last["t"])) / float(SimConsts.TICK_HZ)
			print("LOST seed=%d fate=%s t=%d last=%s next=%s gap=%.2f touches=%d seconds=%.1f" % [
				s, SimDiagnostics.POSS_FATES[fate].replace(" ", "_"), int(last["t"]),
				str(names[int(last["kind"])]).to_lower(), nk, gap, int(sp["touches"]), float(sp["seconds"])])
	quit()
