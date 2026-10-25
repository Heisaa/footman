extends SceneTree
## Building out against a press: the goal kick played short, and the man it
## reaches. At his first touch, every teammate as he stands -- how far, how
## free (nearest opponent), how far forward -- and the ball to him as the
## decision prices it, if it is on the list at all. Averaged over trials, by
## role. The probe ends each trial there (`options_for` draws from the
## match's generator, so the trial would not be the trial any more).
##
##   godot --headless --script res://tools/_buildout_probe.gd -- [--trials 30]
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
	# role -> [n, distance, free, forward, offered, success when offered]
	var by := {}
	var reached := 0
	var best_fwd := 0.0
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
		var receiver: SimPlayer = null
		var limit := ctx.tick_index + int(12.0 / SimConsts.DT)
		while not m.finished and ctx.tick_index < limit:
			m.tick()
			var holder := ctx.possession_player
			if ctx.in_play and holder >= 0 and not ctx.players[holder].is_keeper \
					and ctx.players[holder].team == team and ctx.ball.last_touch_player == holder:
				receiver = ctx.players[holder]
				break
		if receiver == null:
			continue
		reached += 1
		var dir := ctx.pitch.attack_dir(team)
		var offered := {}
		var parts := {}
		var cands := SimDecision.options_for(ctx, receiver)
		for ci in cands.size():
			var c: Dictionary = cands[ci]
			var a := int(c["action"])
			if a == SimDecision.Action.GROUND_PASS or a == SimDecision.Action.THROUGH_BALL or a == SimDecision.Action.LOFTED_PASS:
				var tid := int(c.get("target", -1))
				if tid >= 0 and float(c["success"]) >= float(offered.get(tid, -1.0)):
					offered[tid] = float(c["success"])
					var at := ci * SimDecision.PARTS
					if SimDecision.cand_parts.size() >= at + SimDecision.PARTS:
						parts[tid] = "space %.2f in time %.2f lane %.2f control %.2f struck %.2f (%s)" % [
							SimDecision.cand_parts[at + SimDecision.PART_SPACE], SimDecision.cand_parts[at + SimDecision.PART_IN_TIME],
							SimDecision.cand_parts[at + SimDecision.PART_LANE], SimDecision.cand_parts[at + SimDecision.PART_CONTROL],
							SimDecision.cand_parts[at + SimDecision.PART_STRUCK], SimDecision.Action.keys()[a].to_lower()]
		var best_here := 0.0
		if listing:
			print("trial %d: #%d %s receives at %.0f m from goal" % [t, receiver.shirt, SimRole.name_of(receiver.role),
				ctx.pitch.orient(team, receiver.pos).x + ctx.pitch.half_length])
		for pid in ctx.team_players[team]:
			var p := ctx.players[pid]
			if p.id == receiver.id or not p.on_pitch:
				continue
			var opp := ctx.nearest_opponent(p)
			var free := opp.dist_to(p.pos) if opp != null else 30.0
			var fwd := (p.pos.x - receiver.pos.x) * dir
			var rn := "GK" if p.is_keeper else SimRole.name_of(p.role)
			var a: Array = by.get(rn, [0, 0.0, 0.0, 0.0, 0, 0.0])
			a[0] += 1
			a[1] += p.dist_to(receiver.pos)
			a[2] += free
			a[3] += fwd
			if offered.has(p.id):
				a[4] += 1
				a[5] += float(offered[p.id])
				if fwd > 5.0:
					best_here = maxf(best_here, float(offered[p.id]))
			by[rn] = a
			if listing:
				print("    #%-2d %-3s %5.1f m away, %4.1f m free, %+5.1f m forward, %s" % [p.shirt, rn,
					p.dist_to(receiver.pos), free, fwd,
					("priced %.2f: %s" % [offered[p.id], parts.get(p.id, "")]) if offered.has(p.id) else "not on the list"])
		best_fwd += best_here
	print("the short goal kick reached a man in %d of %d trials (their plan: %s)" % [reached, trials, away_plan])
	print("best ball more than 5 m forward, as priced: %.2f on average" % (best_fwd / maxf(reached, 1)))
	print("role    away    free   forward   on the list   priced")
	for rn in by:
		var a: Array = by[rn]
		var n := float(a[0])
		print("%-5s %6.1f  %6.1f  %+7.1f   %5.0f%%      %.2f" % [rn, a[1] / n, a[2] / n, a[3] / n,
			100.0 * a[4] / n, a[5] / maxf(float(a[4]), 1.0)])
	quit()
