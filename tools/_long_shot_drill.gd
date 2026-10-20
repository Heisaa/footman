extends SceneTree
## The long shot, set: a man with the ball and a sight of goal from 22-38 m,
## their keeper, nobody else. The geometry is drawn per trial. He strikes the
## shot the engine offers -- its price and parts recorded off the candidate --
## and the drill runs until the keeper has it, it is out or it is in. Price
## against goals by range, and the act part by part: on target, the keeper
## beaten on those, and what the bend bought in the price.
##
##   godot --headless --script res://tools/_long_shot_drill.gd -- [--trials 300] [--att 1.0] [--def 0.6]
##       [--near 22] [--far 38] [--exp Class.var=v,...] [--rows]
##
## `--rows` prints every shot: the distance, the price and its parts, how it
## ended, where it crossed the line and where the keeper was.

## Seconds the keeper has to take up his position before the shot is chosen.
const SETTLE := 1.0
const BANDS := [26.0, 30.0, 34.0]

var _att := 1.0
var _def := 0.6
var _near := 22.0
var _far := 38.0
var _rows := false
## `--straight`: the shot offered, struck without its curl. The price is not
## asked again; this is for the act.
var _straight := false
## `--why`: the price's keeper, replayed as `SimKeeper.beaten_chance` reads
## him on the straight ball: where he meets it, the dive, his reach, the gap.
var _why := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var trials := 300
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--trials": trials = int(v)
			"--att": _att = float(v)
			"--def": _def = float(v)
			"--near": _near = float(v)
			"--far": _far = float(v)
			"--exp": ToolExperiments.apply(v)
			"--rows": _rows = true
			"--straight": _straight = true
			"--why": _why = true
	SimShotOptions.keep_parts = true
	print("long shot, %d trials, ours %.2f v theirs %.2f, %.0f-%.0f m" % [trials, _att, _def, _near, _far])
	# [n, said, goals, on target, on said, beat said, bend, kept]
	var by := {}
	var none := 0
	var brier := 0.0
	var n := 0
	for t in trials:
		var r := _trial(t)
		if r.is_empty():
			none += 1
			continue
		var band := BANDS.size()
		for b in BANDS.size():
			if r["d"] < BANDS[b]:
				band = b
				break
		var a: Array = by.get(band, [0, 0.0, 0, 0, 0.0, 0.0, 0.0, 0])
		a[0] += 1
		a[1] += r["said"]
		a[2] += 1 if r["end"] == "goal" else 0
		a[3] += 1 if r["on"] else 0
		a[4] += r["p_on"]
		a[5] += r["p_beat"]
		a[6] += r["bend"]
		a[7] += 1 if r["end"] == "kept" or r["end"] == "saved" else 0
		by[band] = a
		brier += (r["said"] - (1.0 if r["end"] == "goal" else 0.0)) ** 2
		n += 1
	print("  shot offered in %d of %d, Brier %.3f" % [n, trials, brier / maxf(n, 1)])
	print("    range   n   said goals | said: on  beat  bend | did: on  beaten (of on)  saved or held")
	for b in BANDS.size() + 1:
		if not by.has(b):
			continue
		var a: Array = by[b]
		var lo: float = _near if b == 0 else BANDS[b - 1]
		var hi: float = _far if b == BANDS.size() else BANDS[b]
		var k := float(a[0])
		print("   %2.0f-%2.0f m %3d  %.2f  %.2f |      %.2f  %.2f  %.2f |      %.2f  %.2f            %.2f" % [lo, hi, a[0],
			a[1] / k, a[2] / k, a[4] / k, a[5] / k, a[6] / k, a[3] / k, float(a[2]) / maxf(a[3], 1), a[7] / k])
	quit()


func _trial(t: int) -> Dictionary:
	var draw := RandomNumberGenerator.new()
	draw.seed = 7300 + t
	var d := draw.randf_range(_near, _far)
	var across := draw.randf_range(-0.5, 0.5)
	var sc := SimScenario.new()
	sc.name = "long-shot"
	sc.attacking_team = SimConsts.TEAM_HOME
	var ids := {}
	sc.place = func(s: SimScenario, ctx: SimContext) -> void:
		var team := s.attacking_team
		var goal := ctx.pitch.target_goal(team)
		var dir := ctx.pitch.attack_dir(team)
		# Within half a right angle of straight on, so the frame is in sight.
		var ang := across * PI / 4.0
		var from := goal + Vector3(-dir * d * cos(ang), 0.0, d * sin(ang))
		var shooter: SimPlayer = (SimScenarios._of_role(ctx, team, SimRole.AM) + SimScenarios._of_role(ctx, team, SimRole.ST))[0]
		s.settle(ctx, from, shooter)
		shooter.pos = from - Vector3(dir * 0.5, 0.0, 0.0)
		shooter.spell_prep_seconds = 2.0
		SimScenarios._face(shooter, goal)
		var keeper := SimScenarios._keeper_of(ctx, SimConsts.other_team(team))
		SimScenarios._only(ctx, [shooter, keeper])
		ctx.update_possession()
		ids["s"] = shooter.id
	var opts := SimRunner.Options.new()
	opts.seed_value = 7300 + t
	opts.home_quality = _att
	opts.away_quality = _def
	opts.scenario = sc
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var shooter := ctx.players[int(ids["s"])]
	for i in int(SETTLE / SimConsts.DT):
		shooter.touch_cooldown = maxf(shooter.touch_cooldown, SimConsts.DT * 2.0)
		shooter.next_decision_tick = ctx.tick_index + 2
		shooter.vel = Vector3.ZERO
		m.tick()
	SimScenarios._face(shooter, ctx.pitch.target_goal(shooter.team))
	ctx.ball.vel = Vector3.ZERO
	ctx.ball.pos = shooter.pos + shooter.heading_dir() * 0.5
	ctx.ball.pos.y = SimConsts.BALL_RADIUS
	shooter.touch_cooldown = 0.0
	var options := SimDecision.options_for(ctx, shooter)
	var best := {}
	for c in options:
		if int(c["action"]) == SimDecision.Action.SHOOT and (best.is_empty() or float(c["success"]) > float(best["success"])):
			best = c
	if best.is_empty():
		return {}
	var parts: Dictionary = best.get("parts", {})
	var p_on := float(parts.get("on", 0.0))
	var p_beat := float(parts.get("beat", 0.0))
	var keeper := SimScenarios._keeper_of(ctx, SimConsts.other_team(shooter.team))
	var goal := ctx.pitch.target_goal(shooter.team)
	var k_off := absf(keeper.pos.x - goal.x)
	var dist := SimConsts.horizontal_length(goal - ctx.ball.pos)
	if _why:
		var aim: Vector3 = best["aim"]
		var chord := SimConsts.horizontal(aim - ctx.ball.pos)
		var along := chord / chord.length()
		var u := clampf(SimConsts.horizontal(keeper.pos - ctx.ball.pos).dot(along) / chord.length(), 0.0, 1.0)
		var at := ctx.ball.pos.lerp(aim, u)
		var speed := SimTouch.shot_speed(shooter, float(best["power"]), aim - ctx.ball.pos)
		var windup := SimTouch.windup_for(SimTelemetry.Touch.SHOT, dist, float(best["power"]), false)
		var dive := SimKeeper._priced_dive_time(keeper, u * chord.length() / maxf(speed, 1.0), windup)
		var reach := SimKeeper.reach_at(ctx, keeper, dive, dist)
		var hands := Vector3(keeper.pos.x, 0.85, keeper.pos.z)
		print("  why t%d: aim z %+.1f y %.1f, %.1f m/s; at him (u %.2f) the ball is %.1f m across, %.1f m up; dive %.2f s, reach %.2f m; save at the hands %.2f, at the edge %.2f" % [
			t, aim.z - goal.z, aim.y, speed, u, SimConsts.horizontal_length(at - hands), at.y, dive, reach,
			SimKeeper.save_odds(ctx, keeper, 1.0, speed, dist), SimKeeper.save_odds(ctx, keeper, 0.0, speed, dist)])
		if best.has("curl"):
			var curl := float(best["curl"])
			var v := speed if best.has("trivela") else speed * SimStrikeModel.SHOT_BENT_PACE
			var bow := SimBallistics.curl_bow(curl, v, chord.length())
			var left := Vector3.UP.cross(along)
			var bat := at + left * (4.0 * bow * u * (1.0 - u))
			var bdive := SimKeeper._priced_dive_time(keeper, u * chord.length() / maxf(v, 1.0), windup)
			var read_at := SimKeeper._priced_read(keeper, bat, left, v, curl, bdive)
			print("       bent: curl %.1f rad/s%s, %.1f m/s, bow %+.2f m; at him %.1f m across, read at %.1f m, misread %.2f m; beaten %.2f against %.2f straight" % [
				curl, " (outside)" if best.has("trivela") else "", v, bow, SimConsts.horizontal_length(bat - hands),
				SimConsts.horizontal_length(read_at - hands), SimKeeper._misread_cost(keeper, bat, read_at),
				SimKeeper.beaten_chance(ctx, keeper, ctx.ball.pos, aim, v, curl, windup, 0.0),
				SimKeeper.beaten_chance(ctx, keeper, ctx.ball.pos, aim, speed, 0.0, windup, 0.0)])
	if _straight:
		best.erase("curl")
		best.erase("trivela")
	SimExecution.execute(ctx, shooter, best, false)
	var cross := Vector3.INF
	var k_at := Vector3.INF
	var dived := false
	var ev: Array[Dictionary] = ctx.telemetry.events
	var start := ctx.tick_index
	var end := ""
	var shot_rec := {}
	var shot := false
	while ctx.tick_index - start < 400 and end == "":
		var before := ev.size()
		var was := ctx.ball.pos
		m.tick()
		if keeper.commit_ticks > 0 and keeper.commit_airborne:
			dived = true
		# Where it crossed his line, and where he was then.
		if shot and is_inf(cross.x) and signf(ctx.ball.pos.x - goal.x) != signf(was.x - goal.x) or \
				shot and is_inf(cross.x) and absf(ctx.ball.pos.x) >= absf(goal.x) - 0.01:
			cross = ctx.ball.pos
			k_at = keeper.pos
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			match int(e["ev"]):
				SimTelemetry.Ev.SHOT:
					shot = true
					# Filled in as the ball crosses the goal plane (`SimReferee`).
					shot_rec = e
				SimTelemetry.Ev.GOAL:
					end = "goal"
				SimTelemetry.Ev.SAVE:
					if end == "":
						end = "saved"
				SimTelemetry.Ev.SET_PIECE:
					if end == "":
						end = "out"
				SimTelemetry.Ev.TOUCH:
					var by := ctx.players[int(e["p"])]
					if shot and by.is_keeper and end == "":
						end = "kept"
	if end == "":
		end = "none"
	var on := end == "goal" or end == "saved" or end == "kept" or bool(shot_rec.get("on_target", false))
	var r := {"d": dist, "said": float(best["success"]), "p_on": p_on, "p_beat": p_beat,
		"bend": float(best["success"]) / maxf(p_on * p_beat, 1e-4), "on": on, "end": end}
	if _rows:
		var line := "  t%-3d %.1f m  said %.3f (on %.2f beat %.2f bend x%.2f%s)  keeper %.1f m off  -> %s%s" % [t, dist, r["said"],
			p_on, p_beat, r["bend"], ", curl" if best.has("curl") else "", k_off, end, " (on target)" if on else ""]
		if not is_inf(cross.x):
			line += " | crossed z %+.1f y %.1f, keeper at z %+.1f (%.1f m off it)%s" % [cross.z - goal.z, cross.y, k_at.z - goal.z,
				Vector2(cross.z - k_at.z, cross.y - 1.0).length(), ", dived" if dived else ""]
		print(line)
	return r
