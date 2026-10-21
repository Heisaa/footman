extends SceneTree
## The wall pass (`wall-pass`): what the ball into the striker is priced at
## against what the act does. Each trial plays its first decision as the
## engine chooses, or with `--force` as the ball into the wall
## (`SimDecision.debug_explore_pass` for that one decision), and is run to
## the row's clock: who played what, whether the striker gave it back and
## where, the shots and how the trial ended.
##
##   godot --headless --script res://tools/_wall_probe.gd -- [--trials 200] [--force] [--def 0.6] [--seconds 6]
##       [--rows] [--exp ...]
##
## `--rows` prints the first decision's ball into the wall per trial: its
## success, parts, onward loss, gain, the one-two's return and score.
## `--timeline` follows the passer from his strike: when the one-two sends
## him, how far on he is and at what pace when the striker strikes, and how
## far ahead of the striker.

## The row's clock, which `--seconds` stretches.
static var seconds := 6.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var trials := 200
	var force := false
	var rows := false
	var timeline := false
	var def := 0.6
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--trials": trials = int(v)
			"--force": force = true
			"--rows": rows = true
			"--timeline": timeline = true
			"--def": def = float(v)
			"--seconds": seconds = float(v)
			"--exp": ToolExperiments.apply(v)
	var tally := {}
	var first := {}
	var priced := [0, 0.0, 0.0, 0.0]
	var lines := {}
	for t in trials:
		var r := _trial(t, force, rows, def)
		if r.has("tl"):
			var tl: Dictionary = r["tl"]
			for k in tl:
				if not lines.has(k):
					lines[k] = [0, 0.0]
				lines[k][0] += 1
				lines[k][1] += float(tl[k])
			if timeline:
				print("  trial %d %s, then %s" % [t, str(tl), r["end"]])
		tally[r["end"]] = int(tally.get(r["end"], 0)) + 1
		first[r["first"]] = int(first.get(r["first"], 0)) + 1
		tally["st " + str(r["st_act"])] = int(tally.get("st " + str(r["st_act"]), 0)) + 1
		if r.has("return_kind"):
			var key := "return %s: %s, then %s" % [r["return_kind"], r.get("return_got", "nobody"), r["end"]]
			tally[key] = int(tally.get(key, 0)) + 1
		for k in ["returned", "return_behind", "a_shot"]:
			tally[k] = int(tally.get(k, 0)) + (1 if r[k] else 0)
		tally["xg"] = float(tally.get("xg", 0.0)) + float(r["xg"])
		if r.has("said"):
			priced[0] += 1
			priced[1] += float(r["said"])
			priced[2] += float(r["onward"])
			priced[3] += 1.0 if r["arrived"] else 0.0
	print("wall-pass, %d trials%s, 1.0 v %.1f" % [trials, ", the ball into the wall forced" if force else "", def])
	print("  first act: %s" % str(first))
	print("  ended: %s" % str(tally))
	print("  xg a trial %.3f, shot in %.0f%%, the striker gave it back in %.0f%% (past the marker %.0f%%)" % [
		float(tally.get("xg", 0.0)) / trials, 100.0 * tally.get("a_shot", 0) / trials,
		100.0 * tally.get("returned", 0) / trials, 100.0 * tally.get("return_behind", 0) / trials])
	if not lines.is_empty():
		var parts: Array[String] = []
		for k in lines:
			parts.append("%s %.2f (%d)" % [k, lines[k][1] / lines[k][0], lines[k][0]])
		print("  the passer, from his strike into the wall: " + ", ".join(parts))
	if priced[0] > 0:
		print("  the ball into the wall, played: %d, said %.2f (onward %.3f), the striker had it %.0f%%" % [
			priced[0], priced[1] / priced[0], priced[2] / priced[0], 100.0 * priced[3] / priced[0]])
	quit()


func _trial(t: int, force: bool, rows: bool, def: float) -> Dictionary:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5001 + t
	opts.home_quality = 1.0
	opts.away_quality = def
	opts.scenario = SimScenarios.by_name("wall-pass")
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var team := opts.scenario.attacking_team
	var res := {"end": "none", "first": "", "returned": false, "return_behind": false, "a_shot": false, "xg": 0.0, "st_act": "-"}
	var state := {"decided": 0, "mid": -1, "st": -1, "pass_tick": -1}
	SimDecision.probe = func(_c: SimContext, p: SimPlayer) -> void:
		SimDecision.debug_explore_pass = 0.0
		if p.team == team and int(state["decided"]) == 0:
			state["mid"] = p.id
			if force:
				SimDecision.debug_explore_pass = 1.0
	var ev: Array[Dictionary] = ctx.telemetry.events
	var start := ctx.tick_index
	var marker_x := 0.0
	var tl := {}
	var strike_pos := Vector3.INF
	var strike_tick := -1
	var dir := ctx.pitch.attack_dir(team)
	while ctx.tick_index - start < int(seconds / SimConsts.DT):
		var before := ev.size()
		m.tick()
		if strike_tick >= 0 and not tl.has("sent s"):
			var mid := ctx.players[int(state["mid"])]
			if mid.errand == SimMovement.Errand.PATTERN:
				tl["sent s"] = float(ctx.tick_index - strike_tick) * SimConsts.DT
				tl["sent at m/s"] = SimConsts.horizontal_length(mid.vel)
		if int(state["decided"]) == 0 and int(state["mid"]) >= 0 and SimDecision._last_pick >= 0:
			state["decided"] = 1
			var mid := ctx.players[int(state["mid"])]
			var c: Dictionary = SimDecision.candidates[SimDecision._last_pick]
			res["first"] = SimDecision.Action.keys()[int(c["action"])]
			var marker := ctx.nearest_opponent(mid)
			marker_x = marker.pos.x * ctx.pitch.attack_dir(team) if marker != null else 0.0
			if int(c["action"]) == SimDecision.Action.GROUND_PASS:
				state["st"] = int(c["target"])
				res["said"] = float(c["success"])
				res["onward"] = SimDecision.onward_loss(ctx, mid, c)
				res["arrived"] = false
			if rows:
				for ci in SimDecision.candidates.size():
					var cc: Dictionary = SimDecision.candidates[ci]
					if int(cc["action"]) != SimDecision.Action.GROUND_PASS:
						continue
					var mate := ctx.players[int(cc["target"])]
					var pp := SimDecision.cand_parts.slice(ci * SimDecision.PARTS, (ci + 1) * SimDecision.PARTS)
					print("  trial %d #%d -> #%d succ %.2f parts %s onward %.3f gain %.3f one_two %.3f score %.4f%s" % [
						t, mid.id, mate.id, float(cc["success"]), str(Array(pp).map(func(x): return snappedf(x, 0.01))),
						SimDecision.onward_loss(ctx, mid, cc), float(cc["gain"]),
						SimExecution.one_two_gain(ctx, mid, mate, ctx.tactics(team)),
						SimDecision.score_of(ctx, mid, cc), " PLAYED" if SimDecision._last_pick == ci else ""])
		var done := false
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			match int(e["ev"]):
				SimTelemetry.Ev.TOUCH:
					var by := ctx.players[int(e["p"])]
					if bool(state.get("return_open", false)) and by.id != int(state["st"]):
						state["return_open"] = false
						res["return_got"] = "his" if by.id == int(state["mid"]) else "ours" if by.team == team else "theirs"
					if by.team != team:
						res["end"] = "lost"
						# Taken off the striker before he played it on: the
						# onward loss the ball into him is charged.
						if bool(res.get("arrived", false)) and str(res["st_act"]) == "-" and not bool(res["returned"]):
							res["st_act"] = "lost before he played it"
						done = true
					elif by.id == int(state["st"]) and res.has("arrived"):
						if bool(res["arrived"]) and str(res["st_act"]) == "-":
							res["st_act"] = SimTelemetry.touch_name(int(e.get("kind", -1)))
						res["arrived"] = true
				SimTelemetry.Ev.PASS_ATTEMPT:
					if strike_tick < 0 and int(e.get("p", -1)) == int(state["mid"]) \
							and int(e.get("target", -1)) == int(state["st"]):
						strike_tick = ctx.tick_index
						strike_pos = ctx.players[int(state["mid"])].pos
					if strike_tick >= 0 and not tl.has("struck s") and int(e.get("p", -1)) == int(state["st"]):
						var mid := ctx.players[int(state["mid"])]
						var st := ctx.players[int(state["st"])]
						tl["struck s"] = float(ctx.tick_index - strike_tick) * SimConsts.DT
						tl["on m"] = (mid.pos.x - strike_pos.x) * dir
						tl["pace"] = SimConsts.horizontal_length(mid.vel)
						tl["past wall m"] = (mid.pos.x - st.pos.x) * dir
						tl["to him"] = 1.0 if int(e.get("target", -1)) == mid.id else 0.0
					if int(e.get("p", -1)) == int(state["st"]) and int(e.get("target", -1)) == int(state["mid"]) \
							and not bool(res["returned"]):
						res["returned"] = true
						res["return_kind"] = SimTelemetry.touch_name(int(e.get("kind", -1)))
						state["return_open"] = true
						var to: Vector3 = e.get("to", Vector3.ZERO)
						res["return_behind"] = to.x * ctx.pitch.attack_dir(team) > marker_x
				SimTelemetry.Ev.SHOT:
					if int(e["team"]) == team:
						res["a_shot"] = true
						res["xg"] = float(res["xg"]) + float(e.get("quality", 0.0))
						res["end"] = "shot"
						done = true
				SimTelemetry.Ev.FOUL, SimTelemetry.Ev.OUT_OF_PLAY:
					res["end"] = "stopped"
					done = true
		if done:
			break
	SimDecision.probe = Callable()
	SimDecision.debug_explore_pass = 0.0
	if not tl.is_empty():
		res["tl"] = tl
	return res
