extends SceneTree
## Real open-play shots put on the engine's pitch (`tools/reference/
## sb_shots.py` writes them): the shooter where he stood, every man in the
## freeze frame where he stood, the keeper in his place, and the engine asked
## what the shot is worth there -- and, with `--play`, the shot struck and
## played until it is in, saved, blocked or out. How a chance behaves is what
## the format takes from football (`docs/THE_FORMAT.md`): per shot, the
## engine's price beside StatsBomb's expected goals and what happened.
## Footed shots only; the shooter is set over the ball, so a shot that was
## struck first time is priced as if he had it under control.
##
## `--play` is not a fair test of the act: the frame is the instant of the
## strike, and the engine's shooter winds up from a standstill from there
## while the men round him close and challenge, where the real one was
## already moving. Read the price.
##
## Men the frame does not show stand far off, in the shooting side's own
## half. `--urgency U` sets the format's scoring fit (0 is the engine
## without it, as football; the standard match is 0.68).
##
##   godot --headless --script res://tools/_real_shots.gd -- FILE [--urgency 0]
##       [--every K --offset J] [--play] [--rows] [--quality 0.8] [--exp Class.var=v,...]
##   --rows prints a `SHOT {json}` line a shot, for
##   `tools/reference/real_shots_report.py` to pool split runs

var _urgency := -1.0
var _quality := 0.8
var _play := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if not args.is_empty() else ""
	var every := 1
	var offset := 0
	var rows := args.has("--rows")
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--every": every = int(v)
			"--offset": offset = int(v)
			"--urgency": _urgency = float(v)
			"--quality": _quality = float(v)
			"--play": _play = true
			"--exp": ToolExperiments.apply(v)
	var shots: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	var n := 0
	var sums := {"xg": 0.0, "goal": 0.0, "price": 0.0, "played": 0.0, "on": 0.0, "blocked": 0.0}
	for k in shots.size():
		var s: Dictionary = shots[k]
		if k % every != offset or s["head"]:
			continue
		var r := _ask(s)
		if r.is_empty():
			continue
		n += 1
		sums["xg"] += float(s["xg"])
		sums["goal"] += 1.0 if s["goal"] else 0.0
		sums["price"] += r["price"]
		sums["played"] += 1.0 if r["played"] == "goal" else 0.0
		sums["on"] += 1.0 if r["played"] in ["goal", "saved"] else 0.0
		sums["blocked"] += 1.0 if r["played"] == "blocked" else 0.0
		if rows:
			print("SHOT " + JSON.stringify({"x": s["x"], "z": s["z"], "xg": s["xg"], "goal": s["goal"],
				"on": s["on"], "blocked": s["blocked"], "first_time": s["first_time"],
				"price": snappedf(r["price"], 0.0001), "played": r["played"]}))
	print("Real footed open-play shots in the engine: %d, urgency %s" % [n, "the match's" if _urgency < 0.0 else str(_urgency)])
	print("  StatsBomb xG %.3f a shot, scored %.3f; the engine's price %.3f%s" % [sums["xg"] / n, sums["goal"] / n, sums["price"] / n,
		(", played: scored %.3f, on target %.2f, blocked %.2f" % [sums["played"] / n, sums["on"] / n, sums["blocked"] / n]) if _play else ""])
	quit()


func _ask(s: Dictionary) -> Dictionary:
	var sc := SimScenario.new()
	sc.name = "real-shot"
	var picked := {}
	sc.place = func(scn: SimScenario, ctx: SimContext) -> void:
		picked.merge(_place(scn, ctx, s))
	var opts := SimRunner.Options.new()
	opts.seed_value = 1 + int(s["x"] * 100.0) % 997
	opts.trace = false
	opts.events = true
	opts.urgency = _urgency
	opts.home_quality = _quality
	opts.away_quality = _quality
	opts.scenario = sc
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	if not picked.has("shooter"):
		return {}
	var shooter := ctx.players[int(picked["shooter"])]
	SimDecision._generate(ctx, shooter)
	var best := {}
	for c in SimDecision.candidates:
		if int(c["action"]) == SimDecision.Action.SHOOT and not c.get("chip", false):
			if best.is_empty() or float(c["success"]) > float(best["success"]):
				best = c
	if best.is_empty():
		return {"price": 0.0, "played": "none"}
	var out := {"price": float(best["success"]), "played": ""}
	if _play:
		out["played"] = _play_it(m, shooter, best.duplicate())
	return out


## The shot struck, and played until it is decided.
func _play_it(m: SimMatch, shooter: SimPlayer, c: Dictionary) -> String:
	var ctx := m.ctx
	var ev: Array[Dictionary] = ctx.telemetry.events
	var seen := ev.size()
	SimExecution.execute(ctx, shooter, c, false)
	var limit := ctx.tick_index + int(4.0 / SimConsts.DT)
	while not m.finished and ctx.tick_index < limit:
		m.tick()
		while seen < ev.size():
			var e: Dictionary = ev[seen]
			seen += 1
			if int(e["ev"]) == SimTelemetry.Ev.GOAL:
				return "goal"
			if int(e["ev"]) == SimTelemetry.Ev.SAVE:
				return "saved"
		if not ctx.in_play:
			return "out"
		var t := ctx.ball.last_touch_player
		if t >= 0 and t != shooter.id and ctx.players[t].team != shooter.team:
			return "saved" if ctx.players[t].is_keeper else "blocked"
	return "none"


func _place(sc: SimScenario, ctx: SimContext, s: Dictionary) -> Dictionary:
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var shooter: SimPlayer = null
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if p.on_pitch and p.role == SimRole.ST:
			shooter = p
			break
	if shooter == null:
		return {}
	var at := Vector3(float(s["x"]) * dir, 0.0, float(s["z"]) * dir)
	sc.settle(ctx, at, shooter)
	# Everybody far off first; the frame then puts back the ones it shows.
	var spare := {team: [], SimConsts.other_team(team): []}
	for p in ctx.players:
		if not p.on_pitch or p == shooter:
			continue
		if p.is_keeper and p.team == team:
			continue
		spare[p.team].append(p)
		p.pos = Vector3(-35.0 * dir, 0.0, (float(p.id % 11) - 5.0) * 5.0)
	var their_keeper: SimPlayer = null
	for p: SimPlayer in spare[SimConsts.other_team(team)]:
		if p.is_keeper:
			their_keeper = p
	spare[SimConsts.other_team(team)].erase(their_keeper)
	var keeper_seen := false
	for man in s["men"]:
		var pos := Vector3(float(man["x"]) * dir, 0.0, float(man["z"]) * dir)
		if man["keeper"] and not man["ours"]:
			their_keeper.pos = pos
			keeper_seen = true
			continue
		var side: int = team if man["ours"] else SimConsts.other_team(team)
		if spare[side].is_empty():
			continue
		var p: SimPlayer = spare[side].pop_front()
		p.pos = pos
	if not keeper_seen:
		their_keeper.pos = SimKeeper.station(ctx, their_keeper, at)
	for p in ctx.players:
		p.vel = Vector3.ZERO
		var toward := SimConsts.horizontal(at - p.pos) if p != shooter else SimConsts.horizontal(ctx.pitch.target_goal(team) - p.pos)
		if toward.length() > 1e-3:
			p.facing = atan2(toward.z, toward.x)
	shooter.pos = at
	var to_goal := SimConsts.horizontal(ctx.pitch.target_goal(team) - at).normalized()
	ctx.ball.reset(Vector3(at.x, SimConsts.BALL_RADIUS, at.z) + to_goal * 0.4)
	ctx.ball.last_touch_player = shooter.id
	ctx.ball.last_touch_team = team
	# Set over it: a second on the ball, so the shot is on the list.
	shooter.spell_start_tick = ctx.tick_index - SimConsts.TICK_HZ
	ctx.shape_ball = ctx.ball.ground_pos()
	ctx.update_possession()
	SimPerception.look_round(ctx)
	return {"shooter": shooter.id}
