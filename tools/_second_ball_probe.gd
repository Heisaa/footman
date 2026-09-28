extends SceneTree
## The second ball (50). In the crossing and corner rows, from the defence's
## first touch: what the touch was, how far upfield it went, and who played the
## ball next -- theirs or ours, and whether it was a race either side could
## have won. Then how the ball got back to the attacking side when it did.
##
##   godot --headless --script res://tools/_second_ball_probe.gd -- [--trials N] [--rows a,b]

const ROWS := ["cross-early", "cross-right", "cross-deep", "corner-right", "corner-left"]


func _initialize() -> void:
	var trials := 40
	var rows: Array = ROWS
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--trials":
			trials = int(args[i + 1])
		if args[i] == "--rows":
			rows = Array(args[i + 1].split(","))
	var verbose := "--verbose" in args
	var all := {}
	for name in rows:
		var row := {}
		for t in trials:
			var s := SimScenarios.by_name(name)
			var snap := {}
			s.set_meta("snap", snap)
			s.checks.append(SimScenario.on_tick("probe", func(sc: SimScenario, ctx: SimContext, _st: Dictionary) -> bool:
				if ctx.ball.last_touch_tick == ctx.tick_index or ctx.ball.last_touch_tick == ctx.tick_index - 1:
					if not snap.has(ctx.ball.last_touch_tick):
						var bodies := []
						for p in ctx.players:
							if p.on_pitch and not p.is_keeper:
								bodies.append([p.id, p.pos, p.vel])
						snap[ctx.ball.last_touch_tick] = bodies
				return false))
			var opts := SimRunner.Options.new()
			opts.seed_value = ScenarioBench.SEED_BASE + t
			opts.home_quality = 0.6
			opts.away_quality = 0.6
			opts.minutes = 90.0
			opts.scenario = s
			var m := SimRunner.build(opts)
			s.run(m)
			var line := _read(s, m.ctx, row)
			if verbose and line != "":
				print("  %s t%d: %s" % [name, t, line])
		print("\n%s  (%d trials)" % [name, trials])
		_print(row)
		for k in row:
			all[k] = all.get(k, 0.0) + row[k]
	print("\nall rows")
	_print(all)
	quit()


## From the defence's first touch: the touch, and the next touch by anybody
## other than the man who made it.
static func _read(sc: SimScenario, ctx: SimContext, row: Dictionary) -> String:
	var dfn := SimConsts.other_team(sc.attacking_team)
	var ev := ctx.telemetry.events
	var first := -1
	for i in ev.size():
		var e: Dictionary = ev[i]
		if int(e["ev"]) == SimTelemetry.Ev.TOUCH and int(e["team"]) == dfn:
			first = i
			break
	if first < 0:
		return ""
	var e0: Dictionary = ev[first]
	var kind0 := SimTelemetry.touch_name(int(e0["kind"]))
	var who0 := ctx.players[int(e0["p"])]
	var k0 := "first touch: %s%s" % ["keeper " if who0.is_keeper else "", kind0]
	row[k0] = row.get(k0, 0.0) + 1.0
	var from: Vector3 = e0["from"]
	var vel: Vector3 = e0["vel"]
	var up := ctx.pitch.attack_dir(dfn)
	# The next touch by somebody else, and whose.
	var next := -1
	for j in range(first + 1, ev.size()):
		var e: Dictionary = ev[j]
		var k := int(e["ev"])
		if k == SimTelemetry.Ev.SET_PIECE or k == SimTelemetry.Ev.GOAL:
			next = j
			break
		if k == SimTelemetry.Ev.TOUCH and int(e["p"]) != who0.id:
			next = j
			break
	var out := "%s at (%.0f, %.0f) vel up %.1f side %.1f y %.1f" % [k0, from.x, from.z,
		vel.x * up, vel.z, vel.y]
	if next < 0:
		row["next: nobody"] = row.get("next: nobody", 0.0) + 1.0
		return out + " -> nobody"
	var en: Dictionary = ev[next]
	if int(en["ev"]) != SimTelemetry.Ev.TOUCH:
		row["next: a restart or goal"] = row.get("next: a restart or goal", 0.0) + 1.0
		return out + " -> restart/goal"
	var at: Vector3 = en["from"]
	var gained := (at.x - from.x) * up
	var mine := int(en["team"]) == dfn
	var key := "next: %s (%s)" % ["ours" if mine else "theirs", SimTelemetry.touch_name(int(en["kind"]))]
	row[key] = row.get(key, 0.0) + 1.0
	var gk := "  gained upfield before the next touch, %s" % ["ours" if mine else "theirs"]
	row[gk + " sum"] = row.get(gk + " sum", 0.0) + gained
	row[gk + " n"] = row.get(gk + " n", 0.0) + 1.0
	var dt := float(int(en["t"]) - int(e0["t"])) * SimConsts.DT
	var extra := ""
	var snap: Dictionary = sc.get_meta("snap", {})
	if snap.has(int(e0["t"])):
		# Everyone's place and pace at the first touch, raced to where the
		# next touch was: the nearest two of each side, by the time each
		# needed, against the time the ball took.
		var bodies: Array = snap[int(e0["t"])]
		var best := {dfn: [], sc.attacking_team: []}
		for b in bodies:
			var q := ctx.players[b[0]]
			var keep_vel := q.vel
			q.vel = b[2]
			var tt := SimValueField.time_to_arrive_from(q, b[1], at, 0.0)
			q.vel = keep_vel
			best[q.team].append([tt, b[0], SimConsts.horizontal_length(b[1] - at)])
		for team in best:
			best[team].sort_custom(func(a, b): return a[0] < b[0])
		var fmt := func(arr: Array) -> String:
			var parts := []
			for i in mini(2, arr.size()):
				parts.append("#%d %.1fs/%.0fm" % [arr[i][1], arr[i][0], arr[i][2]])
			return ", ".join(parts)
		extra = "  | ours %s  theirs %s" % [fmt.call(best[dfn]), fmt.call(best[sc.attacking_team])]
		var margin: float = best[dfn][0][0] - best[sc.attacking_team][0][0]
		var mk := "  race to the next touch, ours minus theirs (s)"
		row[mk + " sum"] = row.get(mk + " sum", 0.0) + margin
		row[mk + " n"] = row.get(mk + " n", 0.0) + 1.0
	return out + " -> %s %s after %.2f s, %.1f m upfield of the first touch%s" % [
		"ours" if mine else "THEIRS", SimTelemetry.touch_name(int(en["kind"])), dt, gained, extra]


static func _print(row: Dictionary) -> void:
	var keys := row.keys()
	keys.sort()
	for k in keys:
		if String(k).ends_with(" n"):
			continue
		if String(k).ends_with(" sum"):
			var base := String(k).trim_suffix(" sum")
			print("  %s %.1f m" % [base, row[k] / maxf(row[base + " n"], 1.0)])
			continue
		print("  %-40s %3d" % [k, int(row[k])])
