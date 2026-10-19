extends SceneTree
## The through ball, set: a passer with the ball, a runner on the shoulder of a
## back line of two going in behind, their keeper, nobody else. The geometry is
## drawn per trial. The passer plays the through ball the engine offers to the
## runner -- its price and parts recorded off the candidate -- and the drill
## runs until somebody other than the passer touches it. Price against
## arrival (the runner's touch first), by price and by how it was lost.
##
##   godot --headless --script res://tools/_through_drill.gd -- [--trials 300] [--att 1.0] [--def 0.6]
##       [--exp Class.var=v,...] [--rows] [--trace N]
##
## `--rows` prints every ball: the price, its parts, the situation and how it
## ended; `--json` the same as one JSON line each (`ROW {...}`). `--trace N` prints trial N's touches after the strike.

var _att := 1.0
var _def := 0.6
var _rows := false
var _json := false
var _trace := -1
var _draw := -1
## Seconds he holds it before the ball is chosen.
const SETTLE := 0.4


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var trials := 300
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--trials": trials = int(v)
			"--att": _att = float(v)
			"--def": _def = float(v)
			"--exp": ToolExperiments.apply(v)
			"--rows": _rows = true
			"--json": _json = true
			"--trace": _trace = int(v)
			"--draw": _draw = int(v)
	print("through ball, %d trials, ours %.2f v theirs %.2f" % [trials, _att, _def])
	var played: Array = []
	var none := 0
	for t in trials:
		var r := _trial(t)
		if r.is_empty():
			none += 1
			continue
		played.append(r)
	_report(played, none)
	quit()


func _trial(t: int) -> Dictionary:
	var draw := RandomNumberGenerator.new()
	draw.seed = 9100 + t
	var g := {
		"line": draw.randf_range(16.0, 30.0),   # their line, metres from goal
		"gap": draw.randf_range(6.0, 20.0),     # between the two centre-backs
		"lat": draw.randf_range(-12.0, 12.0),   # the line's centre, across
		"run_z": draw.randf_range(-1.6, 1.6),   # the runner, as a share of the gap from the middle
		"run_v": draw.randf_range(2.0, 7.0),    # his pace in behind
		"back": draw.randf_range(8.0, 26.0),   # the passer, this far behind the line
		"pass_z": draw.randf_range(-20.0, 20.0),
		"drop": draw.randf_range(0.0, 2.5),     # the defenders' backward pace
	}
	var sc := SimScenario.new()
	sc.name = "through"
	sc.attacking_team = SimConsts.TEAM_HOME
	var ids := {}
	sc.place = func(s: SimScenario, ctx: SimContext) -> void:
		var team := s.attacking_team
		var dir := ctx.pitch.attack_dir(team)
		var goal_x := ctx.pitch.target_goal(team).x
		var line_x: float = goal_x - dir * float(g["line"])
		var passer: SimPlayer = (SimScenarios._of_role(ctx, team, SimRole.CM) + SimScenarios._of_role(ctx, team, SimRole.AM))[0]
		var runner: SimPlayer = SimScenarios._of_role(ctx, team, SimRole.ST)[0]
		var opp := SimConsts.other_team(team)
		var cbs := SimScenarios._of_role(ctx, opp, SimRole.CB).slice(0, 2)
		var from := Vector3(line_x - dir * float(g["back"]), 0.0, float(g["pass_z"]))
		s.settle(ctx, from, passer)
		passer.pos = from - Vector3(dir * 0.5, 0.0, 0.0)
		passer.spell_prep_seconds = 2.0
		var mid := Vector3(line_x, 0.0, float(g["lat"]))
		for i in cbs.size():
			var cb: SimPlayer = cbs[i]
			cb.pos = mid + Vector3(0.0, 0.0, (float(i) - 0.5) * float(g["gap"]))
			cb.vel = Vector3(dir * float(g["drop"]), 0.0, 0.0)
			SimScenarios._face(cb, from)
		# Onside by half a metre, on his way.
		runner.pos = mid + Vector3(-dir * 0.5, 0.0, float(g["run_z"]) * float(g["gap"]) * 0.5)
		runner.vel = Vector3(dir * float(g["run_v"]), 0.0, 0.0)
		SimScenarios._face(runner, runner.pos + Vector3(dir, 0.0, 0.0))
		SimScenarios._face(passer, runner.pos)
		var keepers := [SimScenarios._keeper_of(ctx, opp)]
		SimScenarios._only(ctx, [passer, runner] + cbs + keepers)
		ctx.update_possession()
		ids["p"] = passer.id
		ids["r"] = runner.id
	var opts := SimRunner.Options.new()
	opts.seed_value = 9100 + t
	opts.home_quality = _att
	opts.away_quality = _def
	opts.scenario = sc
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var passer := ctx.players[int(ids["p"])]
	var runner := ctx.players[int(ids["r"])]
	# He keeps it a moment, so his picture of the line is formed and the run
	# and the line are moving when the ball is chosen.
	for i in int(SETTLE / SimConsts.DT):
		passer.touch_cooldown = maxf(passer.touch_cooldown, SimConsts.DT * 2.0)
		passer.next_decision_tick = ctx.tick_index + 2
		m.tick()
	ctx.ball.vel = Vector3.ZERO
	ctx.ball.pos = passer.pos + passer.heading_dir() * 0.5
	ctx.ball.pos.y = SimConsts.BALL_RADIUS
	passer.touch_cooldown = 0.0
	var options := SimDecision.options_for(ctx, passer)
	var best := {}
	var parts := PackedFloat32Array()
	for ci in options.size():
		var c: Dictionary = options[ci]
		if int(c["action"]) == SimDecision.Action.THROUGH_BALL and int(c.get("target", -1)) == runner.id \
				and (best.is_empty() or float(c["success"]) > float(best["success"])):
			best = c
			parts = SimDecision.cand_parts.slice(ci * SimDecision.PARTS, (ci + 1) * SimDecision.PARTS)
	if best.is_empty():
		if t == _trace:
			print("    no through ball; gates %s %s; offered: %s" % [str(SimDecisionTally.BEHIND_GATES), str(ctx.tallies.decision.behind_gate),
				str(options.map(func(c): return int(c["action"])))])
		return {}
	var keeper := SimScenarios._keeper_of(ctx, SimConsts.other_team(runner.team))
	var point: Vector3 = best["point"]
	var feat := {
		"len": SimConsts.horizontal_length(point - passer.pos),
		"k_point": SimConsts.horizontal_length(point - keeper.pos),
		"point_goal": SimConsts.horizontal_length(point - ctx.pitch.target_goal(runner.team)),
		"r_point": SimConsts.horizontal_length(point - runner.pos),
		"pace": float(best.get("pace", 0.0)),
	}
	var d_best := INF
	for p in ctx.players:
		if p.on_pitch and p.team != runner.team and not p.is_keeper:
			d_best = minf(d_best, SimConsts.horizontal_length(point - p.pos))
	feat["d_point"] = d_best
	SimExecution.execute(ctx, passer, best, false)
	var ev: Array[Dictionary] = ctx.telemetry.events
	var start := ctx.tick_index
	var struck := false
	var how := "nobody"
	var ours := false
	var secs := 0.0
	var strike_tick := -1
	var frames := []
	while ctx.tick_index - start < 600 and how == "nobody":
		var before := ev.size()
		if t == _draw and (ctx.tick_index - start) % 12 == 0:
			frames.append(ToolBoard.snapshot(ctx, runner.id))
		if t == _trace and (ctx.tick_index - start) % 12 == 0:
			print("    +%.2f ball (%.1f, %.1f) %.1f m/s | runner (%.1f, %.1f) %.1f m/s %s, %.1f m from it | point %.1f m from runner" % [
				float(ctx.tick_index - start) * SimConsts.DT, ctx.ball.pos.x, ctx.ball.pos.z, SimConsts.horizontal_length(ctx.ball.vel),
				runner.pos.x, runner.pos.z, SimConsts.horizontal_length(runner.vel), SimMovement.ERRAND_NAMES[runner.errand],
				runner.dist_to(ctx.ball.pos), SimConsts.horizontal_length(point - runner.pos)])
		m.tick()
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			if int(e["ev"]) != SimTelemetry.Ev.TOUCH:
				continue
			var by := ctx.players[int(e["p"])]
			if t == _trace:
				print("    +%.2f #%d %s %s at (%.1f, %.1f)" % [float(ctx.tick_index - start) * SimConsts.DT, by.id,
					"ours" if by.team == runner.team else "THEIRS", SimTelemetry.touch_name(int(e.get("kind", -1))),
					ctx.ball.pos.x, ctx.ball.pos.z])
			if by == passer and not struck:
				struck = true
				strike_tick = ctx.tick_index
				continue
			if not struck:
				continue
			ours = by.team == runner.team
			how = "ours" if ours else ("keeper" if by.is_keeper else "defender")
			secs = float(ctx.tick_index - strike_tick) * SimConsts.DT
			break
		if struck and not ctx.pitch.in_bounds(ctx.ball.pos):
			how = "out"
			break
	if t == _draw:
		frames.append(ToolBoard.snapshot(ctx, runner.id))
		var gx := ctx.pitch.target_goal(runner.team).x * ctx.pitch.attack_dir(0)
		ToolBoard.view_center = Vector2(gx - 24.0 * signf(gx), 0.0)
		ToolBoard.view_half = Vector2(26.0, 22.0)
		ToolBoard.px = 11.0
		var path := "res://runs/story/through_t%d.png" % t
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://runs/story"))
		ToolBoard.sheet(ctx, frames, path)
		print("    drew %s (%s)" % [ProjectSettings.globalize_path(path), how])
	var r := {"said": float(best["success"]), "ours": ours, "how": how, "secs": secs,
		"space": parts[SimDecision.PART_SPACE], "lane": parts[SimDecision.PART_LANE],
		"struck": parts[SimDecision.PART_STRUCK], "g": g, "f": feat}
	if _json:
		print("ROW " + JSON.stringify(r))
	if _rows:
		print("  t%3d said %.2f (space %.2f lane %.2f struck %.2f) -> %-8s %.2f s | len %.1f point: %.1f from goal, keeper %.1f, defender %.1f, runner %.1f | run %.1f m/s line %.0f m" % [
			t, r["said"], r["space"], r["lane"], r["struck"], how, secs, feat["len"], feat["point_goal"], feat["k_point"],
			feat["d_point"], feat["r_point"], g["run_v"], g["line"]])
	return r


func _report(rows: Array, none: int) -> void:
	if rows.is_empty():
		print("  no through ball offered in any trial")
		return
	var brier := 0.0
	var b := {}
	var hows := {}
	for r in rows:
		var y := 1.0 if r["ours"] else 0.0
		brier += (r["said"] - y) * (r["said"] - y)
		var k := mini(int(r["said"] * 5.0), 4)
		var acc: Array = b.get(k, [0, 0.0, 0.0, 0.0, 0.0, 0.0])
		acc[0] += 1
		acc[1] += r["said"]
		acc[2] += y
		acc[3] += r["space"]
		acc[4] += r["lane"]
		acc[5] += r["struck"]
		b[k] = acc
		hows[r["how"]] = int(hows.get(r["how"], 0)) + 1
	var base := 0.0
	for r in rows:
		base += 1.0 if r["ours"] else 0.0
	base /= rows.size()
	var base_brier := base * (1.0 - base)
	print("  played %d (not offered in %d), arrived %.0f%%, Brier %.3f against %.3f for the base rate" % [
		rows.size(), none, 100.0 * base, brier / rows.size(), base_brier])
	print("    said   n   said  got | space  lane struck")
	var keys := b.keys()
	keys.sort()
	for k in keys:
		var a: Array = b[k]
		var n := float(a[0])
		print("    %.1f+ %4d   %.2f  %.2f |  %.2f  %.2f  %.2f" % [k / 5.0, a[0], a[1] / n, a[2] / n, a[3] / n, a[4] / n, a[5] / n])
	var line := "    ended:"
	for h in hows:
		line += "  %s %d" % [h, hows[h]]
	print(line)
