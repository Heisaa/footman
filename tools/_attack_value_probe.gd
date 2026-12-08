extends SceneTree
## What a possession is worth from where it stands, read off what came of it:
## every outfield decision of a side, with the ball where it was, how deep
## their back line stood, the press on him and how far the act he chose takes
## the ball back, against the shots the rest of that possession made. The
## question is what an attack already under way is worth that the grass under
## the ball is not, and so what a long ball back gives up when it is kept.
##
##   godot --headless --script res://tools/_attack_value_probe.gd -- [--seeds 1,2] [--minutes 30]
##       [--home 1.0] [--away 1.0] [--exp Class.var=v,...]
##
## Writes one `DEC {json}` a decision: `x` the ball's metres toward their goal
## from halfway, `line` their back line's metres from their goal line (the
## second-deepest outfielder, as `SimPossessionValue` reads a line), `press`
## the nearest opponent's distance, `back` how far the act's end is behind the
## ball, `a` the act, `phase` the possession's (`SimTempo`), and the rest of
## the possession: `xg` the summed quality of its shots, `shots`, `goal`.
## `on` is the seconds to the possession's last decision. How crowded the ball
## is: `c10`, `c15`, `c25` their outfielders within that many metres of it,
## `o15` ours within 15 m, `side` theirs on its side of the pitch's length,
## `free` the seconds before one of theirs can be on him
## (`SimContext.time_free`).

var _rows: Array = []
var _deciding: SimPlayer = null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = [1]
	var minutes := 30.0
	var home := 1.0
	var away := 1.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds":
				seeds = Array(v.split(",")).map(func(x): return int(x))
			"--minutes": minutes = float(v)
			"--home": home = float(v)
			"--away": away = float(v)
			"--exp": ToolExperiments.apply(v)
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _deciding = p
	for sd in seeds:
		_match(int(sd), minutes, home, away)
	quit()


func _match(seed_value: int, minutes: float, home: float, away: float) -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.minutes = minutes
	opts.home_quality = home
	opts.away_quality = away
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var ev: Array[Dictionary] = ctx.telemetry.events
	var rows: Array = []
	## possession id -> [xg, shots, goal]
	var spells := {}
	var shots: Array[Dictionary] = []
	while not m.finished:
		var before := ev.size()
		_deciding = null
		m.tick()
		for k in range(before, ev.size()):
			if int(ev[k]["ev"]) == SimTelemetry.Ev.SHOT:
				shots.append(ev[k])
		if _deciding == null or _deciding.is_keeper or SimDecision._last_pick < 0 \
				or SimDecision._last_pick >= SimDecision.candidates.size():
			continue
		var c: Dictionary = SimDecision.candidates[SimDecision._last_pick]
		var team := _deciding.team
		var dir := ctx.pitch.attack_dir(team)
		var o := ctx.nearest_to(ctx.ball.pos, SimConsts.other_team(team))
		var end: Vector3 = c.get("end", ctx.ball.pos)
		# How crowded the ball is: their outfielders within 10, 15 and 25 m of
		# it, ours within 15 m, and how many of theirs stand on its side of the
		# pitch's length.
		var c10 := 0
		var c15 := 0
		var c25 := 0
		var o15 := 0
		var side := 0
		for q in ctx.players:
			if not q.on_pitch or q.is_keeper or q == _deciding:
				continue
			var dq := q.dist_to(ctx.ball.pos)
			if q.team == team:
				o15 += 1 if dq < 15.0 else 0
				continue
			c10 += 1 if dq < 10.0 else 0
			c15 += 1 if dq < 15.0 else 0
			c25 += 1 if dq < 25.0 else 0
			side += 1 if q.pos.z * ctx.ball.pos.z > 0.0 else 0
		var tf: float = ctx.time_free[_deciding.id] if _deciding.id < ctx.time_free.size() else 9.0
		rows.append({"c10": c10, "c15": c15, "c25": c25, "o15": o15, "side": side, "free": minf(tf, 9.0),
			"seed": seed_value, "tick": ctx.tick_index, "team": team,
			"q": home if team == 0 else away, "poss": ctx.possession_id,
			"x": ctx.ball.pos.x * dir, "z": absf(ctx.ball.pos.z), "line": _line(ctx, SimConsts.other_team(team)),
			"own": _line(ctx, team),
			"press": o.dist_to(ctx.ball.pos) if o != null else 99.0,
			"back": (ctx.ball.pos.x - end.x) * dir,
			"len": SimConsts.horizontal_length(end - ctx.ball.pos),
			"a": SimDecision.Action.keys()[int(c["action"])],
			"phase": SimTempo.NAMES[SimTempo.phase_of(ctx, team)]})
	# A shot's possession is the one its event was logged in.
	for s in shots:
		var pid := int(s["poss"])
		var acc: Array = spells.get(pid, [0.0, 0, false])
		acc[0] += float(s.get("quality", 0.0))
		acc[1] += 1
		acc[2] = acc[2] or bool(s.get("goal", false))
		spells[pid] = acc
	# How long the side went on having it: the possession's last decision.
	var last := {}
	for r in rows:
		last[int(r["poss"])] = int(r["tick"])
	for r in rows:
		r["on"] = snappedf(float(int(last[int(r["poss"])]) - int(r["tick"])) * SimConsts.DT, 0.01)
		var acc: Array = spells.get(int(r["poss"]), [0.0, 0, false])
		r["xg"] = acc[0]
		r["shots"] = acc[1]
		r["goal"] = acc[2]
		print("DEC " + JSON.stringify(r))


## A side's back line: the second-deepest outfielder's metres from its own
## goal line, as `SimPossessionValue._measure_exposure` reads it.
static func _line(ctx: SimContext, team: int) -> float:
	var own_goal := ctx.pitch.own_goal(team)
	var dir := ctx.pitch.attack_dir(team)
	var deepest := INF
	var line := INF
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		var up := (p.pos.x - own_goal.x) * dir
		if up < deepest:
			line = deepest
			deepest = up
		elif up < line:
			line = up
	return line
