extends SceneTree
## A match's telemetry digest, for proving a switch bit-identical when off:
## run on the old code and the new, compare.
##   godot --headless --script res://tools/_digest.gd -- [--seeds 1,2] [--minutes 6] [--exp ...]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1, 2]
	var minutes := 6.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(x): return int(x))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
	for s in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = s
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		while not m.finished:
			m.tick()
		print("seed %d: %d events, digest %s" % [s, m.ctx.telemetry.events.size(), m.ctx.telemetry.digest().substr(0, 16)])
	quit()
