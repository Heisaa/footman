extends SceneTree
## Pass-model calibration pooled over several matches: what the model said
## against what arrived, by kind and bucket, and each factor's mean on the
## balls that arrived against the ones that did not.
##
##   godot --headless --script res://tools/_calib_probe.gd -- [--exp Class.var=v,...]
##   (CAL_MIN=minutes in the environment, 30 by default)
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i] == "--exp":
			ToolExperiments.apply(args[i + 1])
	var sums := PackedFloat32Array()
	var parts := PackedFloat32Array()
	var minutes := float(OS.get_environment("CAL_MIN")) if OS.has_environment("CAL_MIN") else 30.0
	for sd in [3, 7, 11, 19, 23, 29, 31, 37, 41, 43]:
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		m.run_to_completion()
		if sums.size() != m.ctx.tallies.decision.calib.size():
			sums.resize(m.ctx.tallies.decision.calib.size())
			parts.resize(m.ctx.tallies.decision.calib_parts.size())
		for i in sums.size():
			sums[i] += m.ctx.tallies.decision.calib[i]
		for i in parts.size():
			parts[i] += m.ctx.tallies.decision.calib_parts[i]
	var nb := SimDecisionTally.CALIB_BUCKETS.size() + 1
	for kind in [SimDecision.Action.GROUND_PASS, SimDecision.Action.LOFTED_PASS, SimDecision.Action.THROUGH_BALL, SimDecision.Action.CROSS]:
		var line := "%-12s" % SimDecision.Action.keys()[kind]
		var tn := 0.0
		var ts := 0.0
		var tok := 0.0
		for b in nb:
			var base: int = (kind * nb + b) * SimDecisionTally.CAL_SLOTS
			var n := sums[base + SimDecisionTally.CAL_N]
			if n <= 0.0:
				continue
			tn += n
			ts += sums[base + SimDecisionTally.CAL_SAID]
			tok += sums[base + SimDecisionTally.CAL_OK]
			line += "  [%s n%d said %.2f got %.2f]" % [b, int(n), sums[base + SimDecisionTally.CAL_SAID] / n, sums[base + SimDecisionTally.CAL_OK] / n]
		print(line)
		if tn > 0:
			print("   total n%d said %.2f got %.2f" % [int(tn), ts / tn, tok / tn])
			var fl := "   factors (arrived / not):"
			for k in SimDecision.PARTS:
				var side_ok: int = kind * SimDecisionTally.CALIB_KIND_STRIDE + 1 * SimDecisionTally.CALIB_PART_STRIDE
				var side_no: int = kind * SimDecisionTally.CALIB_KIND_STRIDE
				var nok := parts[side_ok]
				var nno := parts[side_no]
				fl += " %s %.2f/%.2f" % [["space","in time","lane","control","struck"][k], parts[side_ok + 1 + k] / maxf(nok, 1), parts[side_no + 1 + k] / maxf(nno, 1)]
			print(fl)
	quit()
