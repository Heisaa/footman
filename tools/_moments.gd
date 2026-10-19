extends SceneTree
## The moments of a match that bear on one question, for a clip reel: every
## through ball (who got it) and every shot (how far out, how it ended), by
## tick. `--bookmarks` writes each as `bookmarks/reel/seedN-tT.md` for
## `./run.sh clip --from-bookmark res://bookmarks/reel/seedN-tT --exp ...`; the clip starts
## `MARK_PRELUDE` (5 s) before the tick.
##
##   godot --headless --script res://tools/_moments.gd -- [--seed 2] [--minutes 30]
##       [--home 1.0] [--away 1.0] [--exp Class.var=v,...] [--bookmarks]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := SimRunner.Options.new()
	opts.seed_value = 2
	opts.minutes = 30.0
	opts.home_quality = 1.0
	opts.away_quality = 1.0
	var bookmarks := false
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": opts.seed_value = int(v)
			"--minutes": opts.minutes = float(v)
			"--home": opts.home_quality = float(v)
			"--away": opts.away_quality = float(v)
			"--exp": ToolExperiments.apply(v)
			"--bookmarks": bookmarks = true
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var ev: Array[Dictionary] = ctx.telemetry.events
	var through := {}   # tick of the strike -> [team, passer, target]
	var pending := -1
	var rows: Array = []
	while not m.finished:
		var before := ev.size()
		m.tick()
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			match int(e["ev"]):
				SimTelemetry.Ev.TOUCH:
					var kind := int(e.get("kind", -1))
					var by := ctx.players[int(e["p"])]
					if pending >= 0 and kind != SimTelemetry.Touch.THROUGH_BALL:
						var th: Array = through[pending]
						var got := "theirs"
						if by.team == int(th[0]):
							got = "his" if by.id == int(th[2]) else "ours"
						if by.is_keeper and by.team != int(th[0]):
							got = "their keeper"
						rows.append([pending, "through ball, team %d, #%d to #%d: %s" % [th[0], th[1], th[2], got]])
						pending = -1
					if kind == SimTelemetry.Touch.THROUGH_BALL:
						pending = ctx.tick_index
						through[pending] = [by.team, by.id, ctx.ball.intended_target]
				SimTelemetry.Ev.SHOT:
					rows.append([ctx.tick_index, "shot, team %d, #%d from %.0f m, their keeper %.0f m off his line" % [
						int(e["team"]), int(e["p"]), float(e["dist"]), float(e.get("k_off", -1.0))]])
					rows[-1].append(e)
	for r in rows:
		var line := "t%-6d %s" % [r[0], r[1]]
		if r.size() > 2:
			var e: Dictionary = r[2]
			line += ": %s" % ("goal" if e.get("goal", false) else e.get("fate", "on target" if e.get("on_target", false) else "off"))
		print(line)
		if bookmarks:
			_write_bookmark(opts, int(r[0]), line)
	quit()


func _write_bookmark(opts: SimRunner.Options, tick: int, what: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://bookmarks/reel"))
	var path := "res://bookmarks/reel/seed%d-t%d.md" % [opts.seed_value, tick]
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("# seed %d, tick %d: %s\n\n    ./run.sh replay --seed %d --tick %d --around 6 --clock-rate %s --home %s --away %s\n" % [
		opts.seed_value, tick, what, opts.seed_value, tick, str(opts.clock_rate), str(opts.home_quality), str(opts.away_quality)])
