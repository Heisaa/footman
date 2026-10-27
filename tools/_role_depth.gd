extends SceneTree
## Each role's depth in its side's possession, once a second with the ball in
## play and a side on it, by the ball's third: metres from his own goal line,
## and past the ball; beside it his station's (`SimShape.shape_position`).
## Read as `tools/reference/dfl_role_depth.py` reads real tracking.
##
##   godot --headless --script res://tools/_role_depth.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...]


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
	var acc := {}
	var out_of_position := 0
	var lineups := 0
	for sv in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sv
		opts.world_seed = world
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		for p in ctx.players:
			lineups += 1
			out_of_position += 1 if _played(ctx, p) != p.role else 0
		while not m.finished:
			m.tick()
			if ctx.tick_index % SimConsts.TICK_HZ != 0 or not ctx.in_play or ctx.possession_team < 0:
				continue
			var att := ctx.possession_team
			var s := float(ctx.pitch.attack_dir(att))
			var bx: float = ctx.ball.pos.x * s
			var third := "own" if bx < -ctx.pitch.half_length / 3.0 else "middle" if bx < ctx.pitch.half_length / 3.0 else "final"
			for p in ctx.players:
				if not p.on_pitch or p.is_keeper or p.team != att:
					continue
				var g := _group(_played(ctx, p))
				var key: String = third + "|" + g
				if not acc.has(key):
					acc[key] = [0, 0.0, 0.0, 0.0, 0.0, 0.0]
				var a: Array = acc[key]
				a[0] += 1
				a[1] += p.pos.x * s + ctx.pitch.half_length
				a[2] += p.pos.x * s - bx
				a[3] += SimShape.shape_position(ctx, p).x * s + ctx.pitch.half_length
				a[4] += SimShape.shape_position(ctx, p, SimShape.SHAPE_BALL_LIVE, 1.0).x * s + ctx.pitch.half_length
				a[5] += ctx.man_phase_of(p)
	print("engine: %d of %d men out of position (`SimPlayer.role` against the slot's)" % [out_of_position, lineups])
	print("engine: depth in possession, metres from own goal (past the ball) [station]")
	for third in ["own", "middle", "final"]:
		var parts := PackedStringArray()
		for g in ["CB", "FB", "M", "W", "ST"]:
			var key: String = third + "|" + g
			if acc.has(key):
				var a: Array = acc[key]
				parts.append("%s %.0f (%+.0f) [%.0f, settled %.0f, phase %.2f]" % [g, a[1] / a[0], a[2] / a[0], a[3] / a[0], a[4] / a[0], a[5] / a[0]])
		print("  %-6s" % third)
		for part in parts:
			print("      " + part)
	quit()


static func _group(role: int) -> String:
	match role:
		SimRole.CB: return "CB"
		SimRole.FB: return "FB"
		SimRole.WIDE: return "W"
		SimRole.ST: return "ST"
	return "M"


## The role of the slot he plays, which is what real tracking's roles are.
static func _played(ctx: SimContext, p: SimPlayer) -> int:
	var f: SimFormation = ctx.teams[p.team].formation
	return f.roles[p.slot] if p.slot >= 0 and p.slot < f.roles.size() else p.role
