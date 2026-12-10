extends SceneTree
## Running at a man, set: the `jockey` row's start -- a carrier at a run with
## the ball at his feet, a centre-back `--gap` metres down his run, his
## partner covering (`--lone` takes the partner off) -- played until the ball
## is theirs, dead, or the row's seconds pass. What is read is every carry's
## price against what the carry came to, by where the man stood from the
## ball's road, and how each trial ended.
##
##   godot --headless --script res://tools/_run_at_drill.gd -- [--trials 80] [--first T]
##       [--gap 4.5 | --mix] [--beside 0.5] [--pace 4.5] [--lone]
##       [--force at|any] [--rows] [--trace N] [--exp Class.var=v,...]
##
## A carry is kept when the next man to decide on the ball is ours, lost when
## one of theirs touches it first, open when the trial ended before either.
## `--force at` plays, at every decision with the man inside `NEAR` metres
## ahead, the ordinary carry nearest the line to him, whatever its price;
## `--force any` plays an ordinary carry drawn at random. Both are for the
## price: a price only read on the carries the side liked cannot be caught
## over-pricing the ones it now walks into. `--mix` cycles the gap over 3,
## 4.5, 6 and 9 m and the man's offset from his run over four values, by
## trial. A trial is its seed (4000 + index), so two settings are read as
## pairs. `--rows` prints a `DEC` line for each decision and a `TRIAL` line
## for each trial; `--trace N` prints trial N's decisions, every option priced.

const NEAR := 8.0
const MIX_GAPS := [3.0, 4.5, 6.0, 9.0]
const MIX_BESIDE := [0.5, -0.4, 1.2, 0.0]
## A man this near the ball's road is in it.
const IN_ROAD := 1.2

var _deciding: SimPlayer = null
var _force := ""
var _draw := RandomNumberGenerator.new()
var _decs := []


func _initialize() -> void:
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _deciding = p
	SimCarryOptions.debug_parts = true
	var args := OS.get_cmdline_user_args()
	var trials := 80
	var first := 0
	var gap := 4.5
	var beside := 0.5
	var pace := 4.5
	var mix := false
	var lone := false
	var rows := false
	var trace := -1
	for i in args.size():
		var v: String = args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--exp": ToolExperiments.apply(v)
			"--trials": trials = int(v)
			"--first": first = int(v)
			"--gap": gap = float(v)
			"--beside": beside = float(v)
			"--pace": pace = float(v)
			"--mix": mix = true
			"--lone": lone = true
			"--rows": rows = true
			"--trace": trace = int(v)
			"--force": _force = v
	SimDecision.debug_force = _forced
	var ends := {}
	for index in range(first, first + trials):
		if trace >= 0 and index != trace:
			continue
		var g: float = MIX_GAPS[index % 4] if mix else gap
		var b: float = MIX_BESIDE[(index / 4) % 4] if mix else beside
		SimScenarios.jockey_gap = g
		_draw.seed = 9000 + index
		var s := SimScenarios.by_name("jockey")
		var base: Callable = s.place
		s.place = func(sc: SimScenario, ctx: SimContext) -> void:
			base.call(sc, ctx)
			var ball := ctx.ball.ground_pos()
			var men := _theirs(ctx, sc.attacking_team, ball)
			var carrier: SimPlayer = ctx.players[ctx.ball.last_touch_player] if ctx.ball.last_touch_player >= 0 \
				else ctx.nearest_to(ball, sc.attacking_team)
			var dir := ctx.pitch.attack_dir(sc.attacking_team)
			carrier.vel = Vector3(dir * pace, 0.0, 0.0)
			if not men.is_empty():
				var cb: SimPlayer = men[0]
				cb.pos = Vector3(cb.pos.x, 0.0, carrier.pos.z + b)
				cb.facing = atan2(carrier.pos.z - cb.pos.z, carrier.pos.x - cb.pos.x)
			if lone and men.size() > 1:
				men[1].on_pitch = false
			ctx.update_possession()
		# The decision still waiting on what came of it, if any.
		var cur := []
		var trial_decs := []
		s.checks.append(SimScenario.on_tick("drill", func(sc: SimScenario, ctx: SimContext, _st: Dictionary) -> bool:
			var ours := sc.attacking_team
			if not cur.is_empty() and cur[0]["out"] == "" and ctx.ball.last_touch_team == ours:
				# How far the ball got from the man who played it, and for how long
				# it was out of his reach.
				var off: float = ctx.players[int(cur[0]["by"])].dist_to(ctx.ball.ground_pos())
				cur[0]["widest"] = maxf(cur[0]["widest"], off)
				if off > SimConsts.CONTROL_RANGE:
					cur[0]["out_of_reach"] += SimConsts.DT
			if not cur.is_empty() and cur[0]["out"] == "" and ctx.ball.last_touch_team != ours \
					and ctx.ball.last_touch_tick > int(cur[0]["t"]):
				var taker: SimPlayer = ctx.players[ctx.ball.last_touch_player]
				cur[0]["out"] = "lost"
				cur[0]["after"] = float(ctx.tick_index - int(cur[0]["t"])) * SimConsts.DT
				cur[0]["ran"] = SimConsts.horizontal_length(ctx.ball.ground_pos() - cur[0]["from"])
				cur[0]["how"] = "keeper" if taker.is_keeper else "taken"
			if _deciding != null and _deciding.team == ours and SimDecision._last_pick >= 0 \
					and SimDecision._last_pick < SimDecision.candidates.size():
				if not cur.is_empty() and cur[0]["out"] == "":
					cur[0]["out"] = "kept"
					cur[0]["after"] = float(ctx.tick_index - int(cur[0]["t"])) * SimConsts.DT
					cur[0]["ran"] = SimConsts.horizontal_length(ctx.ball.ground_pos() - cur[0]["from"])
				var row := _dec_row(ctx, _deciding, SimDecision.candidates[SimDecision._last_pick], index, g, b)
				trial_decs.append(row)
				cur.clear()
				cur.append(row)
				if trace >= 0:
					_print_decision(ctx, _deciding)
			_deciding = null
			if trace >= 0 and ctx.tick_index % 6 == 0:
				var ball := ctx.ball.ground_pos()
				var men := _theirs(ctx, ours, ball)
				var on_it: SimPlayer = ctx.nearest_to(ball, ours)
				print("  %5.2f  ball (%5.1f,%5.1f) %4.1f m/s, last touch #%d | ours #%d (%5.1f,%5.1f) %.1f m/s, %.2f m off it | theirs #%d (%5.1f,%5.1f) %.1f m/s, %.2f m off it, %s" % [
					float(ctx.tick_index) * SimConsts.DT, ball.x, ball.z, SimConsts.horizontal(ctx.ball.vel).length(),
					ctx.ball.last_touch_player, on_it.id, on_it.pos.x, on_it.pos.z, on_it.vel.length(), on_it.dist_to(ball),
					men[0].id, men[0].pos.x, men[0].pos.z, men[0].vel.length(), men[0].dist_to(ball),
					SimMovement.Errand.keys()[men[0].errand]])
			return false))
		var opts := SimRunner.Options.new()
		opts.seed_value = 4000 + index
		opts.home_quality = 0.6
		opts.away_quality = 0.6
		opts.minutes = 90.0
		opts.scenario = s
		var m := SimRunner.build(opts)
		var r := s.run(m)
		var how: String = SimScenario.RESOLUTIONS[r.resolution]
		ends[how] = int(ends.get(how, 0)) + 1
		for row in trial_decs:
			if row["out"] == "":
				row["out"] = "open"
			_decs.append(row)
			if rows or trace >= 0:
				print("DEC %d %d %s %s gap %.1f along %.2f beside %.2f closing %.1f pace %.1f ahead %.2f travel %.2f price %.2f"
					% [index, row["t"], row["kind"], "forced" if row["forced"] else "picked", row["man"], row["along"],
					row["beside"], row["closing"], row["pace"], row["ahead"], row["travel"], row["price"]]
					+ " ctrl %.2f escape %.2f take %.2f met %.2f met_share %.2f face %.2f lane %.2f lane_him %.2f %s %.2f %s"
					% [row["ctrl"], row["escape"], row["take"], row["met"], row["met_share"], row["face"], row["lane"],
					row["lane_him"], row["out"], row["after"], row["errand"]]
					+ " when %.2f ran %.2f lead %.2f widest %.2f out_of_reach %.2f first %.2f" % [row["when"], row["ran"],
					row["lead"], row["widest"], row["out_of_reach"], row["first"]])
		if rows or trace >= 0:
			print("TRIAL %d gap %.1f beside %.1f %s %d decisions" % [index, g, b, how, trial_decs.size()])
	SimDecision.debug_force = Callable()
	SimDecision.probe = Callable()
	_report(ends)
	quit()


## Their outfielders on the pitch, nearest the ball first.
func _theirs(ctx: SimContext, ours: int, ball: Vector3) -> Array:
	var men := []
	for o in ctx.players:
		if o.team != ours and o.on_pitch and not o.is_keeper:
			men.append(o)
	men.sort_custom(func(x: SimPlayer, y: SimPlayer) -> bool: return x.dist_to(ball) < y.dist_to(ball))
	return men


## The candidate to play in place of the pick, or -1 (`SimDecision.debug_force`).
func _forced(ctx: SimContext, player: SimPlayer) -> int:
	if _force == "":
		return -1
	var ball := ctx.ball.ground_pos()
	var men := _theirs(ctx, player.team, ball)
	if men.is_empty():
		return -1
	var to := SimConsts.horizontal(men[0].pos - ball)
	if to.length() > NEAR or to.dot(Vector3(ctx.pitch.attack_dir(player.team), 0.0, 0.0)) <= 0.0:
		return -1
	var carries: Array[int] = []
	for i in SimDecision.candidates.size():
		var c: Dictionary = SimDecision.candidates[i]
		if int(c["action"]) == SimDecision.Action.DRIBBLE and c.has("max_ahead") and not c.has("push") \
				and c.has("parts") and (c["parts"] as Dictionary).has("take"):
			carries.append(i)
	if carries.is_empty():
		return -1
	if _force == "any":
		return carries[_draw.randi_range(0, carries.size() - 1)]
	var best := -1
	var best_dot := cos(deg_to_rad(30.0))
	for i in carries:
		var d: float = (SimDecision.candidates[i]["dir"] as Vector3).dot(to.normalized())
		if d > best_dot:
			best_dot = d
			best = i
	return best


func _dec_row(ctx: SimContext, p: SimPlayer, c: Dictionary, index: int, gap: float, beside: float) -> Dictionary:
	var ball := ctx.ball.ground_pos()
	var parts: Dictionary = c.get("parts", {})
	var kind: String = SimDecision.Action.keys()[int(c["action"])]
	if c.has("parts"):
		kind = "knock" if c.has("push") else "carry"
	var landing := Vector3(c.get("landing", c["end"]))
	var road := SimConsts.horizontal(landing - ball)
	var travel := road.length()
	var dir: Vector3 = c.get("dir", road.normalized() if travel > 0.01 else Vector3.RIGHT)
	var men := _theirs(ctx, p.team, ball)
	var man: SimPlayer = men[0]
	var to := SimConsts.horizontal(man.pos - ball)
	var when := float(c.get("when", parts.get("seconds", 0.0)))
	var softmax: int = SimDecision._last_pick
	return {"trial": index, "t": ctx.tick_index, "kind": kind,
		"forced": _force != "" and kind == "carry" and to.length() <= NEAR, "gap": gap, "set_beside": beside,
		"man": to.length(), "along": to.dot(dir), "beside": absf(to.x * -dir.z + to.z * dir.x),
		"closing": -SimConsts.horizontal(man.vel).dot(to.normalized()) if to.length() > 0.01 else 0.0,
		"pace": p.vel.length(), "ahead": float(c.get("max_ahead", c.get("push", 0.0))), "travel": travel,
		"price": float(c["success"]), "ctrl": float(parts.get("ctrl", 1.0)), "escape": float(parts.get("escape", 1.0)),
		"take": float(parts.get("take", 0.0)), "met": float(parts.get("met", parts.get("knock_met", 0.0))),
		"met_share": float(parts.get("met_share", parts.get("knock_share", 0.0))), "face": float(parts.get("face", 1.0)),
		"lane": float(parts.get("lane", 1.0)),
		"first": float(parts.get("first", parts.get("knock_first", 0.0))),
		"lane_him": SimPassModel.lane_survival(ctx, p, ball, landing, when, 0.0, -1) if travel > 0.05 else 1.0,
		"errand": SimMovement.Errand.keys()[man.errand], "out": "", "after": 0.0, "how": "", "pick": softmax,
		"when": when, "from": ball, "ran": 0.0, "lead": SimConsts.horizontal(ball - p.pos).dot(dir),
		"by": p.id, "widest": 0.0, "out_of_reach": 0.0}


func _print_decision(ctx: SimContext, p: SimPlayer) -> void:
	var goal := ctx.pitch.target_goal(p.team)
	var to_goal := SimConsts.horizontal(goal - p.pos).normalized()
	var men := _theirs(ctx, p.team, ctx.ball.ground_pos())
	print("  decision at t%d, he is at (%.1f, %.1f) moving %.1f m/s; their nearest #%d at (%.1f, %.1f) moving %.1f m/s, %s"
		% [ctx.tick_index, p.pos.x, p.pos.z, p.vel.length(), men[0].id, men[0].pos.x, men[0].pos.z, men[0].vel.length(),
		SimMovement.Errand.keys()[men[0].errand]])
	var lines := []
	for ci in SimDecision.candidates.size():
		var c: Dictionary = SimDecision.candidates[ci]
		var dir: Vector3 = c.get("dir", SimConsts.horizontal(Vector3(c["end"]) - p.pos).normalized())
		var ang := rad_to_deg(to_goal.signed_angle_to(dir, Vector3.UP)) if dir.length() > 0.1 else 0.0
		var score := SimDecision.score_of(ctx, p, c)
		var parts := ""
		if c.has("parts"):
			var pd: Dictionary = c["parts"]
			for k in pd:
				parts += " %s %.2f" % [k, float(pd[k])]
			parts += " | lands %.1f m on, in %.2f s" % [
				SimConsts.horizontal_length(Vector3(c.get("landing", c["end"])) - ctx.ball.ground_pos()), float(c.get("when", 0.0))]
		lines.append([score, "    %s %-12s %+5.0f deg  success %.2f  gain %+.3f  loss %.3f  score %+.4f" % [
			"->" if ci == SimDecision._last_pick else "  ", SimDecision.Action.keys()[int(c["action"])], ang,
			float(c["success"]), float(c["gain"]), float(c["loss"]), score] + ("\n         " + parts if parts != "" else "")])
	lines.sort_custom(func(x, y): return x[0] > y[0])
	for l in lines:
		print(l[1])


func _line(name: String, rows: Array) -> void:
	if rows.is_empty():
		print("  %-46s none" % name)
		return
	var kept := 0
	var lost := 0
	var price := 0.0
	var sq := 0.0
	var parts := {"ctrl": 0.0, "escape": 0.0, "take": 0.0, "met": 0.0, "lane": 0.0, "lane_him": 0.0}
	var settled := 0
	for r in rows:
		if r["out"] == "kept":
			kept += 1
		elif r["out"] == "lost":
			lost += 1
		if r["out"] == "kept" or r["out"] == "lost":
			settled += 1
			price += r["price"]
			sq += pow(r["price"] - (1.0 if r["out"] == "kept" else 0.0), 2.0)
			for k in parts:
				parts[k] += r[k]
	if settled == 0:
		print("  %-46s none" % name)
		return
	var n := float(settled)
	print("  %-46s n %4d  priced %.2f  kept %.2f  brier %.3f | ctrl %.2f escape %.2f take %.2f met %.2f lane %.2f, with him %.2f" % [
		name, settled, price / n, float(kept) / n, sq / n, parts["ctrl"] / n, parts["escape"] / n, parts["take"] / n,
		parts["met"] / n, parts["lane"] / n, parts["lane_him"] / n])


func _report(ends: Dictionary) -> void:
	var total := 0
	for k in ends:
		total += int(ends[k])
	var out := "Running at a man, %d trials: " % total
	for k in SimScenario.RESOLUTIONS:
		if ends.has(k):
			out += "%s %d  " % [k, ends[k]]
	print(out)
	var carries := _decs.filter(func(r): return r["kind"] == "carry")
	var knocks := _decs.filter(func(r): return r["kind"] == "knock")
	print("Carries, price against kept (a carry is kept when ours decides on the ball next):")
	_line("every carry", carries)
	_line("the ball goes past a man in its road", carries.filter(func(r):
		return r["along"] > 0.0 and r["beside"] < IN_ROAD and r["travel"] > r["along"]))
	_line("the ball stops short of a man in its road", carries.filter(func(r):
		return r["along"] > 0.0 and r["beside"] < IN_ROAD and r["travel"] <= r["along"]))
	_line("  ... and he is within 2 m of the ball", carries.filter(func(r):
		return r["along"] > 0.0 and r["beside"] < IN_ROAD and r["travel"] <= r["along"] and r["man"] < 2.0))
	_line("across or away, the man within 3 m", carries.filter(func(r):
		return not (r["along"] > 0.0 and r["beside"] < IN_ROAD) and r["man"] < 3.0))
	_line("across or away, the man further off", carries.filter(func(r):
		return not (r["along"] > 0.0 and r["beside"] < IN_ROAD) and r["man"] >= 3.0))
	_line("the knock past a man", knocks)
	print("By price:")
	for lo in [0.0, 0.2, 0.4, 0.6, 0.8, 0.9]:
		var hi: float = 0.9 if lo == 0.8 else (1.01 if lo == 0.9 else lo + 0.2)
		_line("priced %.1f-%.1f" % [lo, minf(hi, 1.0)], carries.filter(func(r): return r["price"] >= lo and r["price"] < hi))
	print("By how near the man is, every carry:")
	for lo in [0.0, 1.0, 2.0, 3.0, 5.0]:
		var hi: float = {0.0: 1.0, 1.0: 2.0, 2.0: 3.0, 3.0: 5.0, 5.0: 99.0}[lo]
		_line("man %.0f-%.0f m off" % [lo, minf(hi, 9.0)], carries.filter(func(r): return r["man"] >= lo and r["man"] < hi))
	var picks := {}
	for r in _decs:
		picks[r["kind"]] = int(picks.get(r["kind"], 0)) + 1
	print("Acts picked: %s" % [picks])
