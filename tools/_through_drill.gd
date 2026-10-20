extends SceneTree
## The through ball, set: a passer with the ball, a runner on the shoulder of a
## back line of two going in behind, their keeper, nobody else. The geometry is
## drawn per trial. The passer plays the through ball the engine offers to the
## runner -- its price and parts recorded off the candidate -- and the drill
## runs until somebody other than the passer touches it. Price against
## arrival (the runner's touch first, and onside at the strike), by price, by
## how the receiver meets it and by how it was lost.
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
## About a through ball's wind-up, for placing the runner onside at the strike.
const WINDUP := 0.35
## The ball came this close to the runner and he never touched it: it went
## past him (`_report`).
const PASSED_GAP := 1.2
## Ticks after the strike the chase's assignment is read.
const SENT_TICKS := 12
## The tick of a traced trial at which #13's reach is walked sample by sample.
const TRACE_REACH_TICK := 24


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
		# Onside by half a metre at the strike, on his way: set back by what his
		# run gains on the line's drop over the settle and a wind-up. Placed
		# half a metre on, he was beyond the line at the decision in 54% of
		# trials.
		var gains := maxf(float(g["run_v"]) - float(g["drop"]), 0.0) * (SETTLE + WINDUP)
		runner.pos = mid + Vector3(-dir * (0.5 + gains), 0.0, float(g["run_z"]) * float(g["gap"]) * 0.5)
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
	# The lane, part by part: the real `lane_survival` asked again with each
	# defender left out, so his share is what the lane would gain without him.
	var dist := SimConsts.horizontal_length(point - ctx.ball.pos)
	var speed := ctx.ballistics.ground_pass_speed(dist, float(best.get("pace", 0.0)), ctx.env)
	var travel := ctx.ballistics.ground_travel_time(dist, speed, ctx.env)
	var windup := SimTouch.windup_for(SimTelemetry.Touch.THROUGH_BALL, dist, 0.0, false)
	var sigma := SimStrikeModel.aim_sigma(ctx, passer, passer.attrs.passing, dist,
		SimStrikeModel.GROUND_AIM_BASE, SimStrikeModel.faced_line(passer, point - ctx.ball.pos, windup))
	var bow := SimBallistics.curl_bow(float(best["curl"]), speed, dist) if best.has("curl") else 0.0
	var lane_all := SimPassModel.lane_survival(ctx, passer, ctx.ball.pos, point, travel, SimPassModel.LANE_TAIL,
		-1, bow, speed, sigma, windup)
	var takes := []
	for p in ctx.players:
		if p.on_pitch and p.team != runner.team:
			var without := SimPassModel.lane_survival(ctx, passer, ctx.ball.pos, point, travel, SimPassModel.LANE_TAIL,
				p.id, bow, speed, sigma, windup)
			var rel := SimConsts.horizontal(p.pos - ctx.ball.pos)
			var ldir := SimConsts.horizontal(point - ctx.ball.pos).normalized()
			takes.append({"id": p.id, "keeper": p.is_keeper, "take": 1.0 - lane_all / maxf(without, 1e-6),
				"along": rel.dot(ldir), "off": absf(rel.x * -ldir.z + rel.z * ldir.x)})
	var d_best := INF
	for p in ctx.players:
		if p.on_pitch and p.team != runner.team and not p.is_keeper:
			d_best = minf(d_best, SimConsts.horizontal_length(point - p.pos))
	feat["d_point"] = d_best
	if t == _trace and bool(best.get("to_feet", false)):
		# The price's meeting (`SimPassModel.meeting`) and the contest it asks
		# there: each man's time to it as the aimed contest reads him.
		var late := 0.0 if SimReceiving.warned_by(ctx, runner, passer, windup) else windup
		var met := SimPassModel.meeting(ctx, ctx.ball.pos, point, travel, windup, runner, late)
		var mp := Vector3(met.x, 0.0, met.z)
		print("    priced meeting (%.1f, %.1f), ball there %.2f s, %.1f m short of the point; threat sample %d of %d; space %.2f" % [
			met.x, met.z, met.w, SimConsts.horizontal_length(point - mp), SimReceiving._threat_k, SimReceiving.SAMPLES,
			ctx.value.control_at_pass(ctx, mp, runner.team, met.w, runner.id, passer.id, false)])
		for p in ctx.players:
			if p.on_pitch and (p == runner or (p.team != runner.team and not p.is_keeper)):
				print("      #%d %.1f m from it, %.2f s%s" % [p.id, SimConsts.horizontal_length(p.pos - mp),
					SimValueField.time_to_reach(p, mp, 0.0 if p == runner else SimValueField.reaction_of(p))
					+ (0.0 if p == runner else SimValueField.AIMED_STEP_IN), " (receiver, floored at the ball)" if p == runner else " (+ step-in)"])
	var off_now := SimReferee.would_be_offside(ctx, runner.team, runner.pos)
	var off_seen := SimReferee.would_be_offside(ctx, runner.team, SimPerception.believed_pos(ctx, passer, runner))
	var kind := "to feet" if bool(best.get("to_feet", false)) else \
		"in behind" if SimOffBall.is_running_in_behind(ctx, runner) else "led"
	SimExecution.execute(ctx, passer, best, false)
	var ev: Array[Dictionary] = ctx.telemetry.events
	var start := ctx.tick_index
	var struck := false
	var how := "nobody"
	var taker := -1
	var ours := false
	var secs := 0.0
	var strike_tick := -1
	var offside := false
	var frames := []
	# The runner's nearest pass to the ball in flight, and what the contact
	# rule said of it there (`SimDuel`): the ball that went past him.
	var near := {"gap": INF}
	# The ball nearest its point, and its speed there: the arrival it was
	# struck for (`pace`) against the one it had.
	var at_point := {"d": INF, "v": 0.0}
	while ctx.tick_index - start < 600 and how == "nobody":
		var before := ev.size()
		if t == _draw and (ctx.tick_index - start) % 12 == 0:
			frames.append(ToolBoard.snapshot(ctx, runner.id))
		if t == _trace and (ctx.tick_index - start) % 6 == 0:
			print("    +%.2f ball (%.1f, %.1f) %.1f m/s | runner (%.1f, %.1f) %.1f m/s %s, %.1f m from it | point %.1f m from runner" % [
				float(ctx.tick_index - start) * SimConsts.DT, ctx.ball.pos.x, ctx.ball.pos.z, SimConsts.horizontal_length(ctx.ball.vel),
				runner.pos.x, runner.pos.z, SimConsts.horizontal_length(runner.vel), SimMovement.ERRAND_NAMES[runner.errand],
				runner.dist_to(ctx.ball.pos), SimConsts.horizontal_length(point - runner.pos)])
			print("          race: runner earliest %.2f s, means to meet %.2f s; ball news to #13..: %s" % [
				SimChase.intercept_time(ctx, runner), ctx.receive_meet_in - float(ctx.tick_index - ctx.receive_meet_tick) * SimConsts.DT,
				str(ctx.players.filter(func(o): return o.on_pitch and o.team != runner.team and not o.is_keeper).map(
					func(o): return "#%d %.2f s role %d" % [o.id, SimChase.intercept_time(ctx, o), ctx.chase_role[o.id]]))])
			if ctx.tick_index - start == TRACE_REACH_TICK:
				var o13 := ctx.players[13]
				var traj := ctx.trajectory_now()
				var read := SimTrajectory.bend_read(o13)
				var news := SimDuel.ball_news_age(ctx, o13)
				print("          #13 reaction %.2f news %.2f passing %s count %d" % [o13.reaction, news, str(SimChase.a_pass_in_flight(ctx)), traj.count])
				for i in range(0, mini(traj.count, 120), 6):
					var smp := traj.at(i, read)
					var lp := SimChase.leg_point(o13, smp, true)
					var re := maxf(o13.reaction - maxf(news, 0.0), 0.0)
					var at := o13.pos + SimConsts.horizontal(o13.vel) * re
					print("            i%d t %.2f ball (%.1f, %.1f, y %.2f) leg (%.1f, %.1f) %.1f m away, arrive %.2f, station_reach %.2f" % [i, traj.time_of_index(i),
						smp.x, smp.z, smp.y, lp.x, lp.z, SimConsts.horizontal_length(lp - o13.pos),
						SimValueField.time_to_arrive(o13, lp, re),
						SimPassModel.station_reach(ctx, passer, o13, at, Vector3(smp.x, 0.0, smp.z), smp.y, re, re)])
			for o in ctx.players:
				if o.on_pitch and o.team != runner.team and not o.is_keeper:
					print("          #%d (%.1f, %.1f) %.1f m/s %s, %.1f m from the ball, facing %.0f deg off it" % [o.id, o.pos.x, o.pos.z,
						SimConsts.horizontal_length(o.vel), SimMovement.ERRAND_NAMES[o.errand], o.dist_to(ctx.ball.pos),
						rad_to_deg(SimConsts.horizontal(o.heading_dir()).angle_to(SimConsts.horizontal(ctx.ball.pos - o.pos)))])
		m.tick()
		if struck and ctx.offside_pending == runner.id:
			offside = true
		if struck:
			var to_point := SimConsts.horizontal_length(point - ctx.ball.pos)
			if to_point < float(at_point["d"]):
				at_point = {"d": to_point, "v": SimConsts.horizontal_length(ctx.ball.vel)}
			var gap := runner.dist_to(ctx.ball.pos)
			if t == _trace and gap < 2.5:
				print("      tick +%.3f gap %.2f m, ball %.1f m/s %+.2f m ahead of him along his run, facing %.0f deg off it, arc %s ready %s, body %.0f deg off his run, look %s, at %s ball %s move %s, cooldown %.2f, recovery %d, news %.2f" % [
					float(ctx.tick_index - strike_tick) * SimConsts.DT, gap, SimConsts.horizontal_length(ctx.ball.vel),
					SimConsts.horizontal(ctx.ball.pos - runner.pos).dot(SimConsts.horizontal(runner.vel).normalized()),
					rad_to_deg(SimConsts.horizontal(runner.heading_dir()).angle_to(SimConsts.horizontal(ctx.ball.pos - runner.pos))),
					SimDuel.in_reach_arc(runner, ctx.ball.pos), SimDuel._ready_for(ctx, runner),
					rad_to_deg(SimConsts.horizontal(runner.heading_dir()).angle_to(SimConsts.horizontal(runner.vel))), str(runner.look_target), str(runner.pos.snapped(Vector3(0.01,0.01,0.01))), str(ctx.ball.pos.snapped(Vector3(0.01,0.01,0.01))), str(runner.move_target.snapped(Vector3(0.01,0.01,0.01))), runner.touch_cooldown,
					runner.recovery_ticks, SimDuel.ball_news_age(ctx, runner)])
			if gap < float(near["gap"]):
				var to_ball := SimConsts.horizontal(ctx.ball.pos - runner.pos)
				near = {"gap": gap, "secs": float(ctx.tick_index - strike_tick) * SimConsts.DT,
					"facing": rad_to_deg(SimConsts.horizontal(runner.heading_dir()).angle_to(to_ball)),
					"ball_v": SimConsts.horizontal_length(ctx.ball.vel), "ball_y": ctx.ball.pos.y,
					"run_v": SimConsts.horizontal_length(runner.vel), "arc": SimDuel.in_reach_arc(runner, ctx.ball.pos),
					"ready": SimDuel._ready_for(ctx, runner), "errand": SimMovement.ERRAND_NAMES[runner.errand],
					"short": SimConsts.horizontal_length(point - ctx.ball.pos)}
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
				if t == _trace:
					print("    struck: vel (%.1f, %.2f, %.1f), curl %s, pace %.1f, loft for its speed %.2f" % [ctx.ball.vel.x, ctx.ball.vel.y, ctx.ball.vel.z,
						str(best.get("curl", "-")), float(best.get("pace", 0.0)), SimBallistics.drive_loft(SimConsts.horizontal_length(ctx.ball.vel))])
				struck = true
				strike_tick = ctx.tick_index
				offside = ctx.offside_pending == runner.id
				continue
			if not struck:
				continue
			ours = by.team == runner.team
			taker = by.id
			how = "ours" if ours else ("keeper" if by.is_keeper else "defender")
			# The flag went up at the strike (`SimReferee.on_pass`) and is
			# given when he plays it: not a ball that arrived.
			if by == runner and offside:
				ours = false
				how = "offside"
			secs = float(ctx.tick_index - strike_tick) * SimConsts.DT
			break
		# Who the chase sent, a beat after the strike: the act's answer to the
		# lane's question.
		if struck and ctx.tick_index - strike_tick == SENT_TICKS:
			for tk in takes:
				var o := ctx.players[int(tk["id"])]
				tk["role"] = ctx.chase_role[o.id]
				tk["errand"] = SimMovement.ERRAND_NAMES[o.errand]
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
	var r := {"t": t, "said": float(best["success"]), "ours": ours, "how": how, "secs": secs, "lane_all": lane_all, "takes": takes,
		"taker": taker, "kind": kind, "off_now": off_now, "off_seen": off_seen, "off_struck": offside,
		"space": parts[SimDecision.PART_SPACE], "lane": parts[SimDecision.PART_LANE],
		"struck": parts[SimDecision.PART_STRUCK], "g": g, "f": feat, "near": near, "at_point": at_point}
	if _json:
		print("ROW " + JSON.stringify(r))
	if _rows:
		print("  t%3d said %.2f (space %.2f lane %.2f struck %.2f) -> %-8s %.2f s | len %.1f point: %.1f from goal, keeper %.1f, defender %.1f, runner %.1f | run %.1f m/s line %.0f m" % [
			t, r["said"], r["space"], r["lane"], r["struck"], how, secs, feat["len"], feat["point_goal"], feat["k_point"],
			feat["d_point"], feat["r_point"], g["run_v"], g["line"]])
		if not ours and float(near["gap"]) <= PASSED_GAP:
			print("        went past him: %.2f m at %.2f s, %.1f m short of the point, ball %.1f m/s %.2f m up, he %.1f m/s %s facing %.0f deg off it%s%s" % [
				near["gap"], near["secs"], near["short"], near["ball_v"], near["ball_y"], near["run_v"], near["errand"],
				near["facing"], "" if near["arc"] else ", outside his arc", "" if near["ready"] else ", not ready"])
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
	# By how the receiver meets it (`SimReceiving.announce`).
	var kinds := {}
	for r in rows:
		var y := 1.0 if r["ours"] else 0.0
		var acc: Array = kinds.get(r["kind"], [0, 0.0, 0.0, 0.0])
		acc[0] += 1
		acc[1] += r["said"]
		acc[2] += y
		acc[3] += (r["said"] - y) * (r["said"] - y)
		kinds[r["kind"]] = acc
	for k in kinds:
		var a: Array = kinds[k]
		var n := float(a[0])
		print("    %-9s n %3d  said %.2f got %.2f  Brier %.3f" % [k, a[0], a[1] / n, a[2] / n, a[3] / n])
	var line := "    ended:"
	for h in hows:
		line += "  %s %d" % [h, hows[h]]
	print(line)
	# Lost balls that went within reach of him first, and why he did not play it.
	var passed := 0
	var why := {}
	var shorts := 0.0
	for r in rows:
		var n: Dictionary = r["near"]
		if r["ours"] or r["how"] == "offside" or float(n["gap"]) > PASSED_GAP:
			continue
		passed += 1
		shorts += float(n["short"])
		var k := "outside his arc" if not n["arc"] else "not ready" if not n["ready"] else \
			"too high" if float(n["ball_y"]) > SimAerial.HEADER_FROM else "in reach and ready"
		why[k] = int(why.get(k, 0)) + 1
	# The ball's speed at its point against the pace asked of it, for every
	# ball that got within a metre of its point.
	var ratios := []
	for r in rows:
		var ap: Dictionary = r["at_point"]
		if float(ap["d"]) <= 1.0 and float(r["f"]["pace"]) > 0.0:
			ratios.append(float(ap["v"]) / float(r["f"]["pace"]))
	ratios.sort()
	if not ratios.is_empty():
		print("    at its point the ball did x%.2f the pace asked (quartiles x%.2f-x%.2f, n %d)" % [
			ratios[ratios.size() / 2], ratios[ratios.size() / 4], ratios[ratios.size() * 3 / 4], ratios.size()])
	print("    lost after passing within %.1f m of him: %d of %d lost (%.1f m short of the point on average): %s" % [
		PASSED_GAP, passed, rows.size() - int(base * rows.size()), shorts / maxf(passed, 1), str(why)])
