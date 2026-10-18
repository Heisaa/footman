extends SceneTree
## Moments where the man on the ball has no pass the engine prices at 0.8 or
## better, drawn from above: 2 m a character, 60 m by 36 m round the ball,
## attacking right. `C` is the man on the ball, capitals are teammates by
## errand (S station, M mark, D drift, O offer, A ascent, U support, P pattern,
## R receive, H shoulder, others `T`), `x` the other side, `k` keepers. Under
## each picture, every teammate in 25 m and the best pass to him.
##
##   godot --headless --script res://tools/_nopass_map.gd -- SEED [COUNT] [Q]
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var sd := int(args[0])
	var count := int(args[1]) if args.size() > 1 else 6
	var q := float(args[2]) if args.size() > 2 else 1.0
	var opts := SimRunner.Options.new()
	opts.seed_value = sd
	opts.home_quality = q
	opts.away_quality = q
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var shown := 0
	var next_ok := 600
	while not m.finished and shown < count:
		m.tick()
		if ctx.tick_index < next_ok or not ctx.in_play:
			continue
		var pid := ctx.possession_player
		if pid < 0:
			continue
		var p := ctx.players[pid]
		if p.is_keeper or not SimMovement.at_his_feet(ctx, p) or p.strike_at >= 0:
			continue
		var state := ctx.rng.get_state()
		var options := SimDecision.options_for(ctx, p)
		ctx.rng.set_state(state)
		var best := {}
		var top := 0.0
		for ci in options.size():
			var c: Dictionary = options[ci]
			c["_parts"] = SimDecision.cand_parts.slice(ci * SimDecision.PARTS, (ci + 1) * SimDecision.PARTS)
			var a := int(c["action"])
			if a != SimDecision.Action.GROUND_PASS and a != SimDecision.Action.LOFTED_PASS and a != SimDecision.Action.THROUGH_BALL:
				continue
			var t := int(c.get("target", -1))
			var s: float = float(c.get("success", 0.0))
			top = maxf(top, s)
			if t >= 0 and (not best.has(t) or s > float(best[t]["success"])):
				best[t] = c
		if top >= 0.8:
			continue
		next_ok = ctx.tick_index + 900
		shown += 1
		_draw(ctx, p, best)
	quit()


static func _draw(ctx: SimContext, p: SimPlayer, best: Dictionary) -> void:
	var dir := ctx.pitch.attack_dir(p.team)
	var w := 30
	var h := 18
	var grid := []
	for r in h:
		var row := []
		for c in w:
			row.append(".")
		grid.append(row)
	var ball := ctx.ball.ground_pos()
	var letters := {"station": "S", "mark": "M", "drift": "D", "offer": "O", "ascent": "A",
		"support": "U", "pattern": "P", "receive": "R", "shoulder": "H"}
	for q in ctx.players:
		if not q.on_pitch:
			continue
		var rel := (q.pos - ball)
		var cx := int(round(rel.x * dir / 2.0)) + w / 2
		var cy := int(round(rel.z * dir / 2.0)) + h / 2
		if cx < 0 or cx >= w or cy < 0 or cy >= h:
			continue
		var ch := "x"
		if q.is_keeper:
			ch = "k"
		elif q.id == p.id:
			ch = "C"
		elif q.team == p.team:
			ch = letters.get(SimMovement.ERRAND_NAMES[q.errand], "T")
		grid[cy][cx] = ch
	var from_goal := (ball.x * dir + ctx.pitch.half_length)
	print("\nseed tick %d  carrier #%d  %.0f m from own goal  pressure %.2f  tempo %s" % [
		ctx.tick_index, p.id, from_goal, ctx.pressure_on(p), SimTempo.phase_of(ctx, p.team)])
	for r in h:
		print("  " + "".join(grid[r]))
	for mid in ctx.teammate_ids(p.team):
		var mate := ctx.players[mid]
		if mid == p.id or not mate.on_pitch or mate.dist_to(p.pos) > 25.0:
			continue
		var line := "   #%-2d %-8s %4.1f m  %-6s" % [mid, SimMovement.ERRAND_NAMES[mate.errand], mate.dist_to(p.pos),
			SimOffBall.KIND_NAMES[SimOffBall.intent_of(ctx, mate)]]
		if best.has(mid):
			var c: Dictionary = best[mid]
			var kinds := {SimDecision.Action.GROUND_PASS: "ground", SimDecision.Action.LOFTED_PASS: "lofted",
				SimDecision.Action.THROUGH_BALL: "through"}
			var pp: PackedFloat32Array = c["_parts"]
			line += "  best %s %.2f  space %.2f in time %.2f lane %.2f struck %.2f  to %.1f m" % [kinds[int(c["action"])],
				float(c["success"]), pp[SimDecision.PART_SPACE], pp[SimDecision.PART_IN_TIME],
				pp[SimDecision.PART_LANE], pp[SimDecision.PART_STRUCK], SimConsts.horizontal_length(c["point"] - p.pos)]
		else:
			line += "  no pass listed"
		print(line)
