extends SceneTree
## What the ball into the wall is made of in `wall-pass`: the passer's list
## with each pass's factors, and every opponent the lane charges on the ball
## into the striker, with where he stands against its line.
##     godot --headless --script res://tools/_wallpass_probe.gd -- [SEEDS]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := int(args[0]) if args.size() > 0 else 8
	var s := SimScenarios.by_name("wall-pass")
	var succ := 0.0
	var totals := PackedFloat32Array()
	totals.resize(SimDecision.PARTS)
	var found := 0
	for i in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = 4001 + i
		opts.scenario = s
		opts.home_quality = 0.6
		opts.away_quality = 0.6
		opts.clock_rate = 10.0
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var man: SimPlayer = ctx.players[ctx.ball.last_touch_player]
		var ticks := int(args[1]) if args.size() > 1 else 0
		for t in ticks:
			m.tick()
		for pid in ctx.team_players[man.team]:
			var q := ctx.players[pid]
			if q.role == SimRole.ST and q.on_pitch:
				print("  ST #%d pos (%.1f,%.1f) vel (%.1f,%.1f) errand %s intent %s target (%.1f,%.1f)" % [q.shirt, q.pos.x, q.pos.z, q.vel.x, q.vel.z,
					SimMovement.ERRAND_NAMES[q.errand], str(SimOffBall.intent_of(ctx, q)), q.move_target.x, q.move_target.z])
		var options := SimDecision.options_for(ctx, man)
		var parts := SimDecision.cand_parts
		for c in options.size():
			var o: Dictionary = options[c]
			if int(o["action"]) != SimDecision.Action.GROUND_PASS:
				continue
			var mate: SimPlayer = ctx.players[int(o["target"])]
			if mate.role != SimRole.ST:
				continue
			var p: Vector3 = o.get("point", mate.pos)
			var b := c * SimDecision.PARTS
			found += 1
			succ += float(o["success"])
			for k in SimDecision.PARTS:
				totals[k] += parts[b + k]
			if i < 3:
				print("seed %d: pass to #%d, %.1f m, mate at %.1f m; succ %.3f gain %.3f bias %.2f | space %.2f in_time %.2f lane %.2f ctrl %.2f struck %.2f" % [
					opts.seed_value, mate.shirt, SimConsts.horizontal_length(p - ctx.ball.pos),
					man.dist_to(mate.pos), float(o["success"]), float(o["gain"]), float(o.get("bias", 1.0)),
					parts[b], parts[b + 1], parts[b + 2], parts[b + 3], parts[b + 4]])
				var tac := ctx.tactics(man.team)
				var marker := ctx.nearest_opponent(man)
				print("    one_two_gain %.3f  xt at the point %.3f  has pattern %s  marker #%d %.1f m  length_bias %.2f" % [
					SimExecution.one_two_gain(ctx, man, mate, tac), ctx.value.xt_at(man.team, p, ctx.pitch),
					tac.has_pattern(SimPattern.Kind.ONE_TWO), marker.shirt, marker.dist_to(man.pos),
					1.0 / (1.0 + SimConsts.horizontal_length(p - ctx.ball.pos) * 0.21)])
				for k in options.size():
					print("      %s score %.4f succ %.2f gain %.3f bias %.2f" % [SimDecision.Action.keys()[int(options[k]["action"])], float(options[k].get("score", NAN)),
						float(options[k]["success"]), float(options[k]["gain"]), float(options[k].get("bias", 1.0))])
				var line := SimConsts.horizontal(p - ctx.ball.pos)
				var dir := line.normalized()
				for oid in ctx.opponent_ids(man.team):
					var d := ctx.players[oid]
					if not d.on_pitch or d.is_keeper:
						continue
					var rel := SimConsts.horizontal(d.pos - ctx.ball.pos)
					var along := rel.dot(dir)
					var lat := absf(rel.x * dir.z - rel.z * dir.x)
					var cut := SimPassModel.cut_chance(ctx, man, d, d.pos, ctx.ball.pos, dir, line.length(),
						maxf(line.length() - SimPassModel.FEET_TAIL, line.length() * 0.5), 0.6, 0.0, 0.0)
					print("    #%d %s along %.1f lat %.2f cut %.2f" % [d.shirt, str(d.role), along, lat, cut])
			break
	if found > 0:
		print("mean of %d: succ %.3f space %.2f in_time %.2f lane %.2f ctrl %.2f struck %.2f" % [found, succ / found,
			totals[0] / found, totals[1] / found, totals[2] / found, totals[3] / found, totals[4] / found])
	quit()
