extends SceneTree
## The `jockey` row trial by trial: where the carrier goes, how near the
## nearest defender gets to the ball, what his errand is while he is within
## the jockey's range, and which gate refuses the step-in (`trial N:`); the
## carry itself, touches and how far the ball is from him (`CARRY`); and one
## line a trial to sum (`ROW`: resolution, ticks, closest approach, ticks
## within range, of those with the ball at his feet, carrier's mean pace, the
## widest he got, his x at the end, jockey ticks, step-in ticks, ticks run at).
## And every act the carrier's side picked (`PICK`: trial, tick, kind, the
## nearest man of theirs along its road and beside it, how far the ball goes,
## its price, the parts met, escape, take and lane, the lane with nobody left
## out, his pace, how it ended), to hold a price against what came of it.
## `--trial N` prints that trial every tenth of a second and the carrier's
## first eight decisions with every candidate priced.
##
##   godot --headless --script res://tools/_jockey_probe.gd -- [--trials 8]
##       [--trial N] [--exp SimScenarios.jockey_gap=9.0,...]

## One picked act as a `PICK` line: what it was (`carry`, `knock`, or the
## action), where the nearest man of theirs stands from the ball along its
## road and beside it, how far the ball goes before he plays it again, the
## price and its parts for that man, the same road's lane with nobody left out
## (`lane_him`), his pace, and how it ended: `kept` (his side decided again),
## `lost` (the trial ended lost on it) or `open`.
func _pick_row(ctx: SimContext, p: SimPlayer, c: Dictionary) -> Dictionary:
	var ball := ctx.ball.ground_pos()
	var kind: String = SimDecision.Action.keys()[int(c["action"])]
	var parts: Dictionary = c.get("parts", {})
	if c.has("parts"):
		kind = "knock" if parts.has("seconds") else "carry"
	var landing := Vector3(c.get("landing", c["end"]))
	var road := SimConsts.horizontal(landing - ball)
	var travel := road.length()
	var dir: Vector3 = c.get("dir", road.normalized() if travel > 0.01 else Vector3.RIGHT)
	var man: SimPlayer = null
	for o in ctx.players:
		if o.team != p.team and o.on_pitch and not o.is_keeper and (man == null or o.dist_to(ball) < man.dist_to(ball)):
			man = o
	var to := SimConsts.horizontal(man.pos - ball)
	return {"t": ctx.tick_index, "kind": kind, "along": to.dot(dir), "beside": absf(to.x * -dir.z + to.z * dir.x),
		"travel": travel, "success": float(c["success"]), "met": float(parts.get("met", parts.get("knock_met", 0.0))),
		"escape": float(parts.get("escape", 1.0)), "take": float(parts.get("take", 0.0)), "lane": float(parts.get("lane", 1.0)),
		"lane_him": SimPassModel.lane_survival(ctx, p, ball, landing, float(c.get("when", parts.get("seconds", 0.0))), 0.0, -1)
			if travel > 0.05 else 1.0,
		"pace": p.vel.length(), "out": ""}


var _deciding: SimPlayer = null
var _shown := 0


func _initialize() -> void:
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _deciding = p
	SimCarryOptions.debug_parts = true
	var args := OS.get_cmdline_user_args()
	var trials := 8
	var only := -1
	for i in args.size():
		if args[i] == "--exp":
			ToolExperiments.apply(args[i + 1])
		if args[i] == "--trials":
			trials = int(args[i + 1])
		if args[i] == "--trial":
			only = int(args[i + 1])
	for index in trials:
		if only >= 0 and index != only:
			continue
		var s := SimScenarios.by_name("jockey")
		s.checks = SimScenarioChecks.for_name("jockey")
		var rows := []
		var picks := []
		s.checks.append(SimScenario.on_tick("probe", func(sc: SimScenario, ctx: SimContext, _st: Dictionary) -> bool:
			var holder_id := ctx.ball.last_touch_player
			if holder_id < 0:
				return false
			var holder: SimPlayer = ctx.players[holder_id]
			var at := ctx.ball.ground_pos()
			if _deciding != null and _deciding.team == sc.attacking_team and SimDecision._last_pick >= 0 \
					and SimDecision._last_pick < SimDecision.candidates.size():
				if not picks.is_empty() and picks[-1]["out"] == "":
					picks[-1]["out"] = "kept"
				picks.append(_pick_row(ctx, _deciding, SimDecision.candidates[SimDecision._last_pick]))
			if only >= 0 and _deciding != null and _deciding.team == sc.attacking_team and SimDecision._last_pick >= 0 \
					and SimDecision._last_pick < SimDecision.candidates.size() and _shown < 8:
				_shown += 1
				var goal := ctx.pitch.target_goal(sc.attacking_team)
				var to_goal := SimConsts.horizontal(goal - _deciding.pos).normalized()
				print("  decision %d at t%d, he is at (%.1f, %.1f) moving %.1f m/s, %d candidates" % [_shown, ctx.tick_index,
					_deciding.pos.x, _deciding.pos.z, _deciding.vel.length(), SimDecision.candidates.size()])
				var lines := []
				for ci in SimDecision.candidates.size():
					var c: Dictionary = SimDecision.candidates[ci]
					var dir: Vector3 = c.get("dir", SimConsts.horizontal(Vector3(c["end"]) - _deciding.pos).normalized())
					var ang := rad_to_deg(to_goal.signed_angle_to(dir, Vector3.UP)) if dir.length() > 0.1 else 0.0
					var score := SimDecision.score_of(ctx, _deciding, c)
					var parts := ""
					if c.has("parts"):
						var pd: Dictionary = c["parts"]
						for k in pd:
							parts += " %s %.2f" % [k, float(pd[k])]
						parts += " | lands %.1f m on, in %.2f s" % [SimConsts.horizontal_length(Vector3(c.get("landing", c["end"])) - ctx.ball.ground_pos()), float(c.get("when", 0.0))]
					lines.append([score, "    %s %-12s %+5.0f deg  %4.1f m  success %.2f  gain %+.3f  loss %.3f  bias %.2f  score %+.4f" % [
						"->" if ci == SimDecision._last_pick else "  ", SimDecision.Action.keys()[int(c["action"])], ang,
						SimConsts.horizontal_length(Vector3(c["end"]) - _deciding.pos), float(c["success"]), float(c["gain"]),
						float(c["loss"]), float(c.get("bias", 1.0)), score] + ("\n         " + parts if parts != "" else "")])
				lines.sort_custom(func(x, y): return x[0] > y[0])
				for l in lines:
					print(l[1])
			_deciding = null
			var near := -1
			var best := INF
			for p in ctx.players:
				if p.team != sc.attacking_team and p.on_pitch and p.dist_to(at) < best:
					best = p.dist_to(at)
					near = p.id
			var d: SimPlayer = ctx.players[near]
			rows.append({
				"t": ctx.tick_index, "h": holder.pos, "hv": holder.vel, "ball": holder.dist_to(at),
				"feet": SimMovement.at_his_feet(ctx, holder), "d": d.id, "dist": best, "errand": d.errand,
				"jw": SimDefending.jockey_weight(ctx, d, holder, at),
				"gate": SimDefending.step_in_refusal(ctx, d, holder, at),
				"press": SimDefending.press_on_weight(ctx, d), "dpos": d.pos, "dv": d.vel.length(),
				"ours": holder.team == sc.attacking_team,
				"touch": ctx.ball.last_touch_tick == ctx.tick_index - 1 and holder.team == sc.attacking_team,
			})
			return false))
		var opts := SimRunner.Options.new()
		opts.seed_value = 4000 + index
		opts.home_quality = 0.6
		opts.away_quality = 0.6
		opts.minutes = 90.0
		opts.scenario = s
		var m := SimRunner.build(opts)
		var r := s.run(m)
		var t0: int = rows[0]["t"] if not rows.is_empty() else 0
		var near_ticks := 0
		var feet_near := 0
		var errands := {}
		var gates := {}
		var closest := INF
		for row in rows:
			closest = minf(closest, row["dist"])
			if row["dist"] <= SimDefending.JOCKEY_FAR:
				near_ticks += 1
				if row["feet"]:
					feet_near += 1
				var en: String = SimMovement.Errand.keys()[row["errand"]]
				errands[en] = int(errands.get(en, 0)) + 1
				var g: String = row["gate"] if row["gate"] != "" else "(steps)"
				if row["jw"] <= 0.0:
					g = "jw=0"
				gates[g] = int(gates.get(g, 0)) + 1
		var speed := 0.0
		var wide := 0.0
		var run_at := 0
		for row in rows:
			speed += row["hv"].length()
			wide = maxf(wide, absf(row["h"].z))
			if row["gate"] == "" or row["gate"] == "carrier sprinting" or row["gate"] == "no cover":
				run_at += 1
		var touches := 0
		var ball_off := 0.0
		var loose := 0
		var carry_ticks := 0
		for row in rows:
			if not row["ours"]:
				continue
			carry_ticks += 1
			touches += 1 if row["touch"] else 0
			ball_off += row["ball"]
			loose += 1 if row["ball"] > SimConsts.CONTROL_RANGE else 0
		for pk in picks:
			if pk["out"] == "":
				pk["out"] = "lost" if SimScenario.RESOLUTIONS[r.resolution] == "lost" else "open"
			print("PICK %d %d %s %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.1f %s" % [index, pk["t"], pk["kind"], pk["along"],
				pk["beside"], pk["travel"], pk["success"], pk["met"], pk["escape"], pk["take"], pk["lane"], pk["lane_him"],
				pk["pace"], pk["out"]])
		print("CARRY %d %d %d %.3f %d" % [index, carry_ticks, touches, ball_off / maxf(float(carry_ticks), 1.0), loose])
		var last: Dictionary = rows[rows.size() - 1]
		print("ROW %d %s %d %.2f %d %d %.2f %.1f %.1f %d %d %d" % [index, SimScenario.RESOLUTIONS[r.resolution], rows.size(), closest,
			near_ticks, feet_near, speed / maxf(float(rows.size()), 1.0), wide, last["h"].x,
			int(errands.get("JOCKEY", 0)), int(errands.get("STEP_IN", 0)), run_at])
		print("trial %d: %s, %d ticks; closest %.1f m; within 5 m %d ticks (ball at feet %d); errands %s; gates %s" % [
			index, SimScenario.RESOLUTIONS[r.resolution], rows.size(), closest, near_ticks, feet_near, errands, gates])
		if only >= 0:
			for row in rows:
				if (int(row["t"]) - t0) % 6 != 0:
					continue
				print("  %4.1f  carrier (%5.1f,%5.1f) %.1f m/s  ball %.1f m%s | def #%d (%5.1f,%5.1f) %.1f m/s  %.1f m off  %-8s jw %.2f press %.2f %s" % [
					float(int(row["t"]) - t0) / 60.0, row["h"].x, row["h"].z, row["hv"].length(), row["ball"],
					"" if row["feet"] else "*", row["d"], row["dpos"].x, row["dpos"].z, row["dv"], row["dist"],
					SimMovement.Errand.keys()[row["errand"]], row["jw"], row["press"], row["gate"]])
	# The hook holds this script; left set, the engine frees it twice on the way out.
	SimDecision.probe = Callable()
	quit()
