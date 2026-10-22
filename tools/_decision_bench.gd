extends SceneTree
## What one on-ball decision costs to generate, measured at every decision of
## a match: `SimDecision.options_for` repeated in the decision's own state, so
## two builds of the decision can be timed against each other on the same
## moments without the noise of the rest of the tick. The repeats run before
## the real decision and leave it alone.
##
##   godot --headless --script res://tools/_decision_bench.gd -- [--seed 1] [--minutes 10]
##       [--repeats 5] [--exp Class.var=v]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := SimRunner.Options.new()
	opts.seed_value = 1
	opts.minutes = 10.0
	opts.clock_rate = 10.0
	opts.home_quality = 1.0
	opts.away_quality = 1.0
	var repeats := 5
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": opts.seed_value = int(v)
			"--minutes": opts.minutes = float(v)
			"--repeats": repeats = int(v)
			"--exp": ToolExperiments.apply(v)
	var m := SimRunner.build(opts)
	var costs := PackedFloat64Array()
	var options := [0]
	SimDecision.probe = func(c: SimContext, p: SimPlayer) -> void:
		var t := Time.get_ticks_usec()
		for _r in repeats:
			options[0] += SimDecision.options_for(c, p).size()
		costs.append(float(Time.get_ticks_usec() - t) / 1000.0 / repeats)
	while not m.finished:
		m.tick()
	SimDecision.probe = Callable()
	var sorted := costs.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for c in costs:
		total += c
	print("seed %d, %d decisions, %d options: mean %.2f  p50 %.2f  p90 %.2f  max %.2f ms" % [
		opts.seed_value, n, options[0] / maxi(repeats, 1), total / maxf(n, 1), sorted[n / 2],
		sorted[n * 9 / 10], sorted[n - 1]])
	quit()
