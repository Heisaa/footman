extends SceneTree
## Which scenario trials show the bend and the dip, for a clip: a shot struck
## with a meant bend or a dip, how far the keeper misread it, and how it ended.
## The seed printed is what `./run.sh clip --scenario NAME --seed N` replays.
##     godot --headless --script res://tools/_bend_clip_finder.gd

const ROWS := ["fk-shot", "long-range"]
const TRIALS := 40


func _init() -> void:
	for name in ROWS:
		var s := SimScenarios.by_name(name)
		for i in TRIALS:
			var opts := SimRunner.Options.new()
			opts.seed_value = ScenarioBench.SEED_BASE + i
			opts.home_quality = 0.6
			opts.away_quality = 0.6
			opts.minutes = 90.0
			opts.scenario = s
			var m := SimRunner.build(opts)
			var r := s.run(m)
			var ctx := m.ctx
			var goal := false
			for e in ctx.telemetry.events:
				if int(e["ev"]) == SimTelemetry.Ev.GOAL:
					goal = true
			for e in ctx.telemetry.events:
				if int(e["ev"]) != SimTelemetry.Ev.TOUCH or int(e["kind"]) != SimTelemetry.Touch.SHOT:
					continue
				var spin: Vector3 = e["spin"]
				var vel: Vector3 = e["vel"]
				var top := spin.dot(Vector3.UP.cross(SimConsts.horizontal(vel).normalized()))
				var misread := 0.0
				for f in ctx.telemetry.events:
					if int(f["ev"]) == SimTelemetry.Ev.SHOT and int(f["t"]) == int(e["t"]):
						misread = float(f.get("k_misread", 0.0))
				if absf(spin.y) < 15.0 and top < 5.0:
					continue
				print("%-11s trial %2d seed %d  t %5.2f s  curl %5.1f  dip %5.1f  misread %.2f m  %s%s" % [
					name, i, opts.seed_value, float(e["t"]) * SimConsts.DT, spin.y, top, misread,
					r.resolution if "resolution" in r else "", "  GOAL" if goal else ""])
	quit()
