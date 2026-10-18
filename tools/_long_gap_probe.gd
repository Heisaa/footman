extends SceneTree
## How far below the best option the best long ball sits, per on-ball decision,
## and what it is made of: success, gain, loss. Under the plan named.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var sd := int(args[0]) if args.size() > 0 else 7
	var plan := SimTactics.high_press_direct() if (args.size() > 1 and args[1] == "press") else SimTactics.deep_block_patient()
	var opts := SimRunner.Options.new()
	opts.seed_value = sd
	opts.minutes = 20.0
	opts.home_tactics = plan
	opts.away_tactics = plan.clone()
	var m := SimRunner.build(opts)
	var rows: Array = []
	SimDecision.probe = func(ctx: SimContext, p: SimPlayer) -> void:
		var state := ctx.rng.get_state()
		SimDecision.options_for(ctx, p)
		var n := SimDecision.candidates.size()
		if n == 0:
			ctx.rng.set_state(state)
			return
		var scores := PackedFloat32Array()
		var w := PackedFloat32Array()
		SimDecision._score_all(ctx, p, scores, -1)
		var tw := SimDecision._softmax_weights(p, scores, w)
		var best := 0
		var bl := -1
		var tot := 0.0
		for i in n:
			tot += w[i]
			if scores[i] > scores[best]:
				best = i
			if int(SimDecision.candidates[i]["action"]) in SimPlanPick.LONG and (bl < 0 or scores[i] > scores[bl]):
				bl = i
		if bl >= 0:
			var c: Dictionary = SimDecision.candidates[bl]
			var b: Dictionary = SimDecision.candidates[best]
			rows.append([scores[best], scores[bl], tw.x, float(c["success"]), float(c["gain"]), float(c["loss"]), float(b["success"]), int(b["action"]), w[bl] / tot])
		ctx.rng.set_state(state)
	m.run_to_completion()
	SimDecision.probe = Callable()
	rows.sort_custom(func(a, b): return (a[0] - a[1]) / a[2] < (b[0] - b[1]) / b[2])
	var gaps := PackedFloat32Array()
	var share := 0.0
	for r in rows:
		gaps.append((r[0] - r[1]) / r[2])
		share += r[8]
	print("%d decisions with a long option; mean softmax share of the best long %.3f" % [rows.size(), share / maxf(rows.size(), 1)])
	for q in [0.1, 0.25, 0.5, 0.75]:
		var r: Array = rows[int(q * (rows.size() - 1))]
		print("  q%.2f gap %.1f temps  best %.4f long %.4f  long s=%.2f gain=%.4f loss=%.4f  best s=%.2f act=%d" % [q, gaps[int(q * (rows.size() - 1))], r[0], r[1], r[3], r[4], r[5], r[6], r[7]])
	quit()
