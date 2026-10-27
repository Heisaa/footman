extends SceneTree
## Where the striker stands against their back line, once a second of play
## with his side on the ball, by how far the ball is from him: metres past
## their last outfielder (negative is in front of the line), the nearest of
## theirs to him, and how high their line stands. Read as
## `tools/reference/dfl_striker_line.py` reads real tracking.
##
##   godot --headless --script res://tools/_striker_line.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...]

const BANDS := [[0.0, 15.0], [15.0, 30.0], [30.0, 45.0], [45.0, 200.0]]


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
	var rows := []
	for _b in BANDS:
		rows.append([0, 0.0, 0.0, 0.0, {}, 0.0, 0.0, 0.0, 0.0])
	for sv in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sv
		opts.world_seed = world
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		while not m.finished:
			m.tick()
			if ctx.tick_index % SimConsts.TICK_HZ != 0 or not ctx.in_play or ctx.possession_team < 0:
				continue
			var att := ctx.possession_team
			var s := float(ctx.pitch.attack_dir(att))
			var line := -INF
			for o in ctx.players:
				if o.on_pitch and not o.is_keeper and o.team != att:
					line = maxf(line, o.pos.x * s)
			var own_line := INF
			for o in ctx.players:
				if o.on_pitch and not o.is_keeper and o.team == att:
					own_line = minf(own_line, o.pos.x * s)
			for p in ctx.players:
				if not p.on_pitch or p.team != att or _played(ctx, p) != SimRole.ST:
					continue
				var db := SimConsts.horizontal_length(p.pos - ctx.ball.pos)
				var near := INF
				for o in ctx.players:
					if o.on_pitch and not o.is_keeper and o.team != att:
						near = minf(near, SimConsts.horizontal_length(o.pos - p.pos))
				for i in BANDS.size():
					if db >= BANDS[i][0] and db < BANDS[i][1]:
						var r: Array = rows[i]
						r[0] += 1
						r[1] += p.pos.x * s - line
						r[2] += near
						r[3] += ctx.pitch.half_length - line
						r[5] += SimShape.shape_position(ctx, p).x * s - line
						r[6] += p.move_target.x * s - line
						r[7] += p.pos.x * s - own_line
						r[8] += ctx.ball.pos.x * s
						var e: String = SimMovement.ERRAND_NAMES[p.errand]
						r[4][e] = int(r[4].get(e, 0)) + 1
	print("engine: the striker against their last line")
	for i in BANDS.size():
		var r: Array = rows[i]
		var n := maxf(r[0], 1)
		var by: Dictionary = r[4]
		var ks := by.keys()
		ks.sort_custom(func(a, b): return int(by[a]) > int(by[b]))
		var top := PackedStringArray()
		for k in ks.slice(0, 3):
			top.append("%s %.0f%%" % [k, 100.0 * int(by[k]) / n])
		print("  ball %2.0f-%3.0f m from him: n %6d, past their line %+.1f m, nearest of theirs %.1f m, their line %.1f m from their goal  (he: %s)" % [
			BANDS[i][0], BANDS[i][1], r[0], r[1] / n, r[2] / n, r[3] / n, ", ".join(top)])
		print("      his station %+.1f m past the line, his target %+.1f m; %.1f m ahead of our last line, the ball at %+.1f" % [
			r[5] / n, r[6] / n, r[7] / n, r[8] / n])
	quit()


## The role of the slot he plays, which is what real tracking's roles are.
static func _played(ctx: SimContext, p: SimPlayer) -> int:
	var f: SimFormation = ctx.teams[p.team].formation
	return f.roles[p.slot] if p.slot >= 0 and p.slot < f.roles.size() else p.role
