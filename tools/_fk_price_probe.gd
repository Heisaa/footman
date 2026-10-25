extends SceneTree
## A free kick's price at the kick, out of delivering range: in one match, at
## each such free kick, the taker's priced list part by part (success, the
## onward loss, the gain, the ball's worth kept there, the loss) with where
## each ball goes, and whose the ball was at the next touch.
##
##   godot --headless --script res://tools/_fk_price_probe.gd -- [--seed 1]
##       [--world N] [--minutes 10] [--kicks 3] [--top 12] [--exp Class.var=v,...]

func _initialize() -> void:
	var seed_value := 1
	var world := -1
	var minutes := 10.0
	var kicks := 3
	var top := 12
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": seed_value = int(v)
			"--world": world = int(v)
			"--minutes": minutes = float(v)
			"--kicks": kicks = int(v)
			"--top": top = int(v)
			"--exp": ToolExperiments.apply(v)
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.minutes = minutes
	opts.trace = false
	opts.world_seed = world
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var seen := 0
	var last_kick := -1
	while not m.finished and seen < kicks:
		var kind := ctx.restart_kind
		var team := ctx.restart_team
		m.tick()
		if kind != SimSetPiece.Kind.FREE_KICK and kind != SimSetPiece.Kind.INDIRECT_FREE_KICK:
			continue
		var taker: SimPlayer = null
		for pid in ctx.team_players[team]:
			var p := ctx.players[pid]
			if not p.strike_act.is_empty() and bool(p.strike_act.get("restart", false)):
				taker = p
		if taker == null or ctx.tick_index - last_kick < 60:
			continue
		last_kick = ctx.tick_index
		seen += 1
		var picked: Dictionary = taker.strike_act["c"]
		print("free kick at %.2f (tick %d), team %d, taker %s at %s, attacking %+.0f; picked %s to %s" % [
			ctx.minute(), ctx.tick_index, team, SimRole.name_of(taker.role),
			_v(ctx.ball.pos), ctx.pitch.attack_dir(team), _act(picked), _to(ctx, picked)])
		if not picked.get("priced", false):
			print("   (not priced: scripted kick)")
		_list(SimClone.of_match(m), taker.id, picked, top)
		var copy := SimClone.of_match(m)
		var limit := copy.ctx.tick_index + int(8.0 / SimConsts.DT)
		while not copy.finished and copy.ctx.tick_index < limit:
			copy.tick()
			var h := copy.ctx.possession_player
			if h >= 0 and h != taker.id:
				print("   next touch: %s %s at %s" % ["ours" if copy.ctx.players[h].team == team else "THEIRS",
					SimRole.name_of(copy.ctx.players[h].role), _v(copy.ctx.players[h].pos)])
				break
	quit()


static func _v(p: Vector3) -> String:
	return "(%.1f, %.1f)" % [p.x, p.z]


static func _act(c: Dictionary) -> String:
	return SimDecision.Action.keys()[int(c.get("action", 0))].to_lower()


static func _to(ctx: SimContext, c: Dictionary) -> String:
	var tid := int(c.get("target", -1))
	return "-" if tid < 0 else "%s %s" % [SimRole.name_of(ctx.players[tid].role), _v(c.get("point", Vector3.ZERO))]


static func _list(m: SimMatch, taker_id: int, picked: Dictionary, top: int) -> void:
	var ctx := m.ctx
	var taker := ctx.players[taker_id]
	var dir := ctx.pitch.attack_dir(taker.team)
	taker.strike_act = {}
	if OS.get_cmdline_user_args().has("--men"):
		for pid in ctx.team_players[taker.team]:
			var p := ctx.players[pid]
			var opp := ctx.nearest_opponent(p)
			var bi := taker.id * ctx.players.size() + p.id
			print("     %-3s %s  believed %s %.1f s old, vel %s  ahead %+5.1f  marker %.1f m%s" % [SimRole.name_of(p.role), _v(p.pos),
				_v(SimPerception.believed_pos(ctx, taker, p)), (ctx.tick_index - ctx.belief_ticks[bi]) * SimConsts.DT, _v(p.vel),
				(p.pos.x - ctx.ball.pos.x) * dir, opp.dist_to(p.pos) if opp != null else -1.0,
				"  beyond line" if (p.pos.x - SimReferee.offside_line(ctx, p.team)) * dir > 0.0 else ""])
	SimDecision._generate(ctx, taker)
	var rows: Array[Dictionary] = []
	for c in SimDecision.candidates:
		if not SimSetPiece.FREE_KICK_ACTS.has(int(c["action"])):
			continue
		var point: Vector3 = c["point"]
		rows.append({"c": c, "score": SimDecision.score_of(ctx, taker, c),
			"fwd": (point.x - ctx.ball.pos.x) * dir})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
	print("   %d priced; act, to, forward m, dist, success, onward, gain, kept(end), loss, score" % rows.size())
	for i in mini(top, rows.size()):
		var c: Dictionary = rows[i]["c"]
		var point: Vector3 = c["point"]
		var kept := SimPossessionValue.possession_value(ctx, taker.team, c["end"], -1,
			ctx.tactics(taker.team).territory_weight())
		var chosen := int(c.get("target", -1)) == int(picked.get("target", -2)) \
			and int(c["action"]) == int(picked.get("action", -2)) \
			and SimConsts.horizontal_length(point - picked.get("point", Vector3.INF)) < 0.5
		print("   %s %-12s %-22s %+6.1f %5.1f  s %.2f  on %.2f  g %.3f  k %.3f  l %.3f  %+.4f" % [
			"*" if chosen else " ", _act(c), _to(ctx, c), rows[i]["fwd"],
			SimConsts.horizontal_length(point - ctx.ball.pos), float(c["success"]),
			SimDecision.onward_loss(ctx, taker, c), float(c["gain"]), kept, float(c["loss"]), rows[i]["score"]])
