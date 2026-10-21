extends SceneTree
## What one tick costs, tick by tick, in a match built the way the 3D view
## builds it: the spread against the 16.7 ms frame, and the worst ticks by
## stage with what was happening in them. The view steps the sim one tick a
## frame at 1x, so a tick over the frame is a dropped frame whatever the GPU.
##
##   godot --headless --script res://tools/_tick_cost_probe.gd -- [--seed 1] [--minutes 90]
##       [--clock-rate 10] [--debug] [--worst 15] [--exp Class.var=v]
##
## `--debug` turns on `SimDebug`, as the view's debug overlay does.

const FRAME_MS := 16.7


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := SimRunner.Options.new()
	opts.seed_value = 1
	opts.minutes = 90.0
	opts.clock_rate = 10.0
	opts.home_quality = 1.0
	opts.away_quality = 1.0
	var worst_n := 15
	var debug := false
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": opts.seed_value = int(v)
			"--minutes": opts.minutes = float(v)
			"--clock-rate": opts.clock_rate = float(v)
			"--debug": debug = true
			"--worst": worst_n = int(v)
			"--exp": ToolExperiments.apply(v)
	var m := SimRunner.build(opts)
	m.profile_enabled = true
	SimDebug.enabled = debug
	var decided := [0]
	SimDecision.probe = func(_c: SimContext, _p: SimPlayer) -> void:
		decided[0] += 1
	var costs := PackedFloat64Array()
	var rows: Array = []
	var stage_all := {}
	var before := {}
	while not m.finished:
		before = m.profile.duplicate()
		decided[0] = 0
		var in_play := m.ctx.in_play
		var t := Time.get_ticks_usec()
		m.tick()
		var ms := float(Time.get_ticks_usec() - t) / 1000.0
		costs.append(ms)
		var stages := {}
		for k in m.profile:
			var d := float(int(m.profile[k]) - int(before.get(k, 0))) / 1000.0
			if d > 0.0:
				stages[k] = d
		rows.append([ms, m.ctx.tick_index - 1, stages, decided[0], in_play])
	SimDecision.probe = Callable()
	var n := costs.size()
	var sorted := costs.duplicate()
	sorted.sort()
	var total := 0.0
	for c in costs:
		total += c
	var over_half := 0
	var over := 0
	for c in costs:
		if c > FRAME_MS * 0.5:
			over_half += 1
		if c > FRAME_MS:
			over += 1
	print("seed %d, %d ticks, %.0f ms in all%s" % [opts.seed_value, n, total, ", debug on" if debug else ""])
	print("  per tick: mean %.3f  p50 %.3f  p90 %.3f  p99 %.3f  p99.9 %.3f  max %.2f ms" % [
		total / n, sorted[n / 2], sorted[n * 9 / 10], sorted[n * 99 / 100], sorted[n * 999 / 1000], sorted[n - 1]])
	print("  over half a frame (%.1f ms): %d ticks (%.2f%%), over a frame: %d (%.3f%%), about %.1f a minute of play" % [
		FRAME_MS * 0.5, over_half, 100.0 * over_half / n, over, 100.0 * over / n,
		float(over) / (float(n) / SimConsts.TICK_HZ / 60.0)])
	# Where the time goes, in all ticks and in the slow ones.
	var slow_stage := {}
	var slow_n := 0
	var dec_slow := 0
	var dec_all := 0
	for r in rows:
		for k in r[2]:
			stage_all[k] = float(stage_all.get(k, 0.0)) + float(r[2][k])
		if int(r[3]) > 0:
			dec_all += 1
		if float(r[0]) > FRAME_MS * 0.5:
			slow_n += 1
			if int(r[3]) > 0:
				dec_slow += 1
			for k in r[2]:
				slow_stage[k] = float(slow_stage.get(k, 0.0)) + float(r[2][k])
	var keys := stage_all.keys()
	keys.sort_custom(func(a, b): return float(stage_all[a]) > float(stage_all[b]))
	print("  stage: share of all time, mean ms in a slow tick")
	for k in keys:
		print("    %-14s %5.1f%%  %6.2f" % [k, 100.0 * float(stage_all[k]) / total,
			float(slow_stage.get(k, 0.0)) / maxf(slow_n, 1)])
	for with in [true, false]:
		var part := PackedFloat64Array()
		for r in rows:
			if (int(r[3]) > 0) == with:
				part.append(float(r[0]))
		part.sort()
		var cnt := part.size()
		if cnt > 0:
			var late := 0
			for c in part:
				if c > FRAME_MS:
					late += 1
			print("  %s: %d ticks, p50 %.2f  p99 %.2f  max %.2f ms, over a frame %d" % [
				"with an on-ball decision" if with else "without one", cnt, part[cnt / 2], part[cnt * 99 / 100],
				part[cnt - 1], late])
	print("  ticks with an on-ball decision: %.1f%% of all, %.0f%% of the slow ones" % [
		100.0 * dec_all / n, 100.0 * dec_slow / maxf(slow_n, 1)])
	rows.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	print("  the worst %d:" % worst_n)
	for i in mini(worst_n, rows.size()):
		var r: Array = rows[i]
		var parts: Array[String] = []
		var st: Dictionary = r[2]
		var sk := st.keys()
		sk.sort_custom(func(a, b): return float(st[a]) > float(st[b]))
		for k in sk.slice(0, 3):
			parts.append("%s %.1f" % [k, float(st[k])])
		print("    t%-6d %6.2f ms  %s%s, %d decisions; %s" % [int(r[1]), float(r[0]),
			"in play" if bool(r[4]) else "dead", "", int(r[3]), ", ".join(parts)])
	quit()
