extends SceneTree
## The back-pass law: a keeper may not handle a ball a teammate deliberately
## kicked to him. Over full matches, each keeper catch and what the touch
## before it was: a pass by his own side is a handled back-pass.
##
##   godot --headless --script res://tools/_backpass_probe.gd
func _initialize() -> void:
	for sd in [3, 7, 11]:
		var opts := SimRunner.Options.new()
		opts.seed_value = sd
		var m := SimRunner.build(opts)
		m.run_to_completion()
		var prev: Dictionary = {}
		var handled := 0
		var catches := 0
		for e in m.ctx.telemetry.events:
			if int(e["ev"]) != SimTelemetry.Ev.TOUCH:
				continue
			if int(e["kind"]) == SimTelemetry.Touch.KEEPER_CATCH:
				catches += 1
				if not prev.is_empty() and int(prev["team"]) == int(e["team"]) \
						and SimTelemetry.is_pass_kind(int(prev["kind"])) and int(prev["kind"]) != SimTelemetry.Touch.THROW_IN:
					handled += 1
			prev = e
		print("seed %d: keeper catches %d, straight from his own side's kicked pass %d" % [sd, catches, handled])
	quit()
