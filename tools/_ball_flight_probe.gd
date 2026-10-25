extends SceneTree
## How the engine's balls in the air fly, read the way `tools/reference/
## dfl_ball_flight.py` reads real ones: for every lofted pass (and, apart,
## every cross) in a match, the distance from where it leaves the grass to
## where it first comes back under 0.3 m, the time it was up, and the highest
## it went. A property of the act, per ball. Each ball is also printed as a
## `FLIGHT kind length seconds highest` line, to pool split runs.
##
##   godot --headless --script res://tools/_ball_flight_probe.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...]

const UP := 0.3


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var world := 4
	var minutes := 90.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(s): return int(s))
			"--world": world = int(v)
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
	var rows := {"lofted": [], "cross": []}
	for sv in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sv
		opts.world_seed = world
		opts.minutes = minutes
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var watching := ""
		var touch_tick := -1
		var left := Vector3.INF
		var left_tick := -1
		var apex := 0.0
		while not m.finished:
			m.tick()
			var b := ctx.ball
			if b.last_touch_tick != touch_tick:
				touch_tick = b.last_touch_tick
				watching = ""
				left = Vector3.INF
				if b.last_touch_kind == SimTelemetry.Touch.LOFTED_PASS:
					watching = "lofted"
				elif b.last_touch_kind == SimTelemetry.Touch.CROSS:
					watching = "cross"
			if watching == "":
				continue
			if is_inf(left.x):
				if b.pos.y >= UP:
					left = b.pos
					left_tick = ctx.tick_index
					apex = b.pos.y
				continue
			apex = maxf(apex, b.pos.y)
			if b.pos.y < UP:
				var row := [SimConsts.horizontal_length(b.pos - left), (ctx.tick_index - left_tick) * SimConsts.DT, apex]
				rows[watching].append(row)
				print("FLIGHT %s %.2f %.3f %.2f" % [watching, row[0], row[1], row[2]])
				watching = ""
	for kind in rows:
		var rs: Array = rows[kind]
		print("The engine's %s balls: %d" % [kind, rs.size()])
		print("  length     n   time up (median)   highest (median, quartiles)")
		for band in [[5, 10], [10, 15], [15, 20], [20, 25], [25, 30], [30, 40], [40, 55], [55, 80]]:
			var g := rs.filter(func(r): return r[0] >= band[0] and r[0] < band[1])
			if g.size() < 3:
				continue
			var ts := g.map(func(r): return r[1])
			var ap := g.map(func(r): return r[2])
			ts.sort()
			ap.sort()
			var q := func(a: Array, p: float): return a[int(p * (a.size() - 1))]
			print("  %2d-%2d m %4d   %.2f s            %.1f m (%.1f-%.1f)" % [band[0], band[1], g.size(),
				q.call(ts, 0.5), q.call(ap, 0.5), q.call(ap, 0.25), q.call(ap, 0.75)])
	quit()
