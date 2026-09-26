extends SceneTree
## Ground passes the model rated under 0.55: each factor's mean on the ones that
## arrived against the ones that did not, and how many of each.
func _initialize() -> void:
	SimDecision.calib_logging = true
	var rows: Array = []
	for sd in [3, 7, 11, 19, 23, 29]:
		SimDecision.calib_log = []
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		var m := SimRunner.build(opts)
		m.run_to_completion()
		rows.append_array(SimDecision.calib_log)
	var names := ["space", "in time", "lane", "control", "struck"]
	for band in [[0.0, 0.55], [0.55, 0.8], [0.8, 1.01]]:
		var sums := [[0.0, 0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0, 0.0]]
		var n := [0, 0]
		for r in rows:
			if int(r[0]) != SimDecision.Action.GROUND_PASS:
				continue
			var said := 1.0
			for k in 5:
				said *= float(r[2 + k])
			if said < band[0] or said >= band[1]:
				continue
			var i := 1 if bool(r[1]) else 0
			n[i] += 1
			for k in 5:
				sums[i][k] += float(r[2 + k])
		var line := "said %.2f-%.2f: arrived %d, lost %d |" % [band[0], band[1], n[1], n[0]]
		for k in 5:
			line += " %s %.2f/%.2f" % [names[k], sums[1][k] / maxf(n[1], 1), sums[0][k] / maxf(n[0], 1)]
		print(line)
	quit()
