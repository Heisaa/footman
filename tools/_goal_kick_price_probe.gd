extends SceneTree
## The goal kick's price against what became of it. At the kick, the keeper's
## priced list part by part -- success, the onward loss and what it reads
## (the receiver's time, his way out as it stands and when the ball would
## reach it, `SimDecision.restart_press`), the ball's worth kept, the loss -- and
## then the trial played on: whether the side lost it before it reached the
## middle third, and where. `--list` prints each trial's list.
##
##   godot --headless --script res://tools/_goal_kick_price_probe.gd -- [--trials 30]
##       [--away-plan press] [--exp Class.var=v,...] [--list]

func _initialize() -> void:
	var trials := 30
	var away_plan := "press"
	var listing := false
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--trials": trials = int(v)
			"--away-plan": away_plan = v
			"--exp": ToolExperiments.apply(v)
			"--list": listing = true
	# kind -> [n, lost, escaped, success, onward, score]
	var by := {}
	var by_holders := {}
	var lost_x := 0.0
	var n_lost := 0
	for t in trials:
		var opts := SimRunner.Options.new()
		opts.seed_value = 4001 + t
		opts.minutes = 90.0
		opts.trace = false
		opts.scenario = SimScenarios.by_name("goal-kick")
		opts.away_tactics = SimTactics.by_name(away_plan)
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var team := ctx.restart_team if ctx.restart_team >= 0 else 0
		var keeper: SimPlayer = null
		for pid in ctx.team_players[team]:
			if ctx.players[pid].is_keeper:
				keeper = ctx.players[pid]
		var limit := ctx.tick_index + int(16.0 / SimConsts.DT)
		var chosen := {}
		var listed: Array[Dictionary] = []
		while not m.finished and ctx.tick_index < limit:
			m.tick()
			if keeper.strike_act.is_empty() or not bool(keeper.strike_act.get("restart", false)):
				continue
			chosen = keeper.strike_act["c"]
			listed = _list(SimClone.of_match(m), keeper.id, team)
			break
		if chosen.is_empty():
			continue
		var kind := _kind(ctx, team, chosen)
		var escape := -ctx.pitch.half_length / 3.0
		var fate := "none"
		var where := 0.0
		var holders: Array[int] = []
		var first_free := INF
		while not m.finished and ctx.tick_index < limit:
			m.tick()
			var h := ctx.possession_player
			if ctx.in_play and h >= 0 and ctx.players[h].team == team and not ctx.players[h].is_keeper \
					and (holders.is_empty() or holders[-1] != h):
				holders.append(h)
				if holders.size() == 1:
					first_free = ctx.time_free[h]
			var x := ctx.pitch.orient(team, ctx.ball.ground_pos()).x
			if ctx.possession_team == SimConsts.other_team(team) or \
					(not ctx.in_play and ctx.restart_team == SimConsts.other_team(team)):
				fate = "lost"
				where = x
				break
			if ctx.in_play and ctx.possession_team == team and x >= escape:
				fate = "out"
				break
		var a: Array = by.get(kind, [0, 0, 0, 0.0, 0.0, 0.0])
		a[0] += 1
		if fate == "lost":
			a[1] += 1
			lost_x += where + ctx.pitch.half_length
			n_lost += 1
		elif fate == "out":
			a[2] += 1
		for c in listed:
			if c["chosen"]:
				a[3] += c["success"]
				a[4] += c["onward"]
				a[5] += c["score"]
				break
		by[kind] = a
		var chain := PackedStringArray()
		for h in holders:
			chain.append(SimRole.name_of(ctx.players[h].role))
		var hk := "after %d of ours" % holders.size()
		by_holders[hk] = int(by_holders.get(hk, 0)) + (1 if fate == "lost" else 0)
		if listing:
			print("trial %d: %s -> %s%s, through %s (first had %.1f s free)" % [t, kind, fate, (" at %.0f m from goal" % (where + ctx.pitch.half_length)) if fate == "lost" else "", " ".join(chain), first_free])
			for c in listed:
				print("   %s %-8s %-4s %5.1f m  success %.2f  onward %.2f (time %+.1f s, out %.2f)  ahead %.2f  kept %.3f  loss %.3f  score %+.4f" % [
					"*" if c["chosen"] else " ", c["act"], c["to"], c["dist"], c["success"], c["onward"],
					c["time"], c["outlet"], c["ahead"], c["kept"], c["loss"], c["score"]])
	print("goal kicks against %s, by what was played:" % away_plan)
	print("kind     n   lost   out    success  onward  score")
	for k in by:
		var a: Array = by[k]
		var n := float(a[0])
		print("%-6s %3d   %3.0f%%  %3.0f%%    %.2f    %.2f   %+.4f" % [k, a[0], 100.0 * a[1] / n, 100.0 * a[2] / n,
			a[3] / n, a[4] / n, a[5] / n])
	print("lost, by how many of ours had it: %s" % str(by_holders))
	if n_lost > 0:
		print("lost on average %.0f m from the kicking goal" % (lost_x / n_lost))
	quit()


static func _kind(ctx: SimContext, team: int, c: Dictionary) -> String:
	var a := int(c.get("action", -1))
	if a == SimDecision.Action.CLEAR:
		return "clear"
	var d := SimConsts.horizontal_length(c.get("point", ctx.ball.pos) - ctx.ball.pos)
	return "long" if d >= SimPassOptions.SECOND_BALL_FROM else "short"


## The keeper's priced list on a copy of the match at the kick, each
## candidate's parts.
static func _list(m: SimMatch, keeper_id: int, team: int) -> Array[Dictionary]:
	var ctx := m.ctx
	var keeper := ctx.players[keeper_id]
	var picked: Dictionary = keeper.strike_act["c"]
	keeper.strike_act = {}
	SimDecision._generate(ctx, keeper)
	var out: Array[Dictionary] = []
	for c in SimDecision.candidates:
		if not SimSetPiece.GOAL_KICK_ACTS.has(int(c["action"])):
			continue
		var tid := int(c.get("target", -1))
		var to := "-" if tid < 0 else SimRole.name_of(ctx.players[tid].role)
		var point: Vector3 = c["point"]
		var after := float(c["flight"]) if c.has("flight") \
			else SimDecision._pass_travel(ctx, SimConsts.horizontal_length(point - ctx.ball.pos), team)
		var kept := SimPossessionValue.possession_value(ctx, team, c["end"], -1,
			ctx.tactics(team).territory_weight())
		out.append({
			"act": SimDecision.Action.keys()[int(c["action"])].to_lower().replace("_pass", ""),
			"to": to,
			"dist": SimConsts.horizontal_length(point - ctx.ball.pos),
			"success": float(c["success"]),
			"onward": SimDecision.onward_loss(ctx, keeper, c),
			"time": SimPassModel.receiver_time(ctx, keeper, point, after),
			"outlet": SimDecision.outlet_quality(ctx, ctx.players[tid], point) if tid >= 0 else 0.0,
			"ahead": SimDecision.outlet_quality(ctx, ctx.players[tid], point, after) if tid >= 0 else 0.0,
			"kept": kept,
			"loss": float(c["loss"]),
			"score": SimDecision.score_of(ctx, keeper, c),
			"chosen": tid == int(picked.get("target", -2)) and int(c["action"]) == int(picked.get("action", -2)),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
	return out

