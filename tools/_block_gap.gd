extends SceneTree
## How the two sides stand about the ball, once a second of play with a side
## on the ball: each side's outfielders within 10, 20 and 30 m of the ball,
## its width and depth (10th to 90th percentile of its outfielders across and
## along the pitch), and how far its centre is from the ball across the
## pitch. By the ball's third from the side on the ball's view. Read as
## `tools/reference/dfl_block.py` reads real tracking.
##
##   godot --headless --script res://tools/_block_gap.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...] [--why]
##
## `--why`: the men within 10 m of the ball by what sent them
## (`SimMovement.Errand`), per third and side.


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
	var why := args.has("--why")
	var errands := {}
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
			var b := SimConsts.horizontal(ctx.ball.pos)
			var bx: float = b.x * ctx.pitch.attack_dir(att)
			var third := "own third" if bx < -ctx.pitch.half_length / 3.0 else "middle third" if bx < ctx.pitch.half_length / 3.0 else "final third"
			for side in ["attack", "defence"]:
				var xs := PackedFloat32Array()
				var zs := PackedFloat32Array()
				var near := [0, 0, 0]
				for p in ctx.players:
					if not p.on_pitch or p.is_keeper or (p.team == att) != (side == "attack"):
						continue
					var d := SimConsts.horizontal_length(p.pos - b)
					near[0] += 1 if d < 10.0 else 0
					if why and d < 10.0:
						var ek: String = third + "|" + side
						if not errands.has(ek):
							errands[ek] = {}
						var name: String = "on the ball" if p.id == ctx.possession_player else SimMovement.ERRAND_NAMES[p.errand]
						errands[ek][name] = int(errands[ek].get(name, 0)) + 1
					near[1] += 1 if d < 20.0 else 0
					near[2] += 1 if d < 30.0 else 0
					xs.append(p.pos.x)
					zs.append(p.pos.z)
				if xs.size() < 9:
					continue
				var key: String = third + "|" + side
				if not acc.has(key):
					acc[key] = [0, 0, 0, 0, 0.0, 0.0, 0.0]
				var a: Array = acc[key]
				a[0] += 1
				a[1] += near[0]
				a[2] += near[1]
				a[3] += near[2]
				a[4] += _pct(zs, 0.9) - _pct(zs, 0.1)
				a[5] += _pct(xs, 0.9) - _pct(xs, 0.1)
				var mz := 0.0
				for z in zs:
					mz += z
				a[6] += absf(mz / zs.size() - b.z)
	print("engine, %d matches of world %d" % [seeds.size(), world])
	for third in ["own third", "middle third", "final third"]:
		for side in ["attack", "defence"]:
			var key: String = third + "|" + side
			if not acc.has(key):
				continue
			var a: Array = acc[key]
			var n := float(a[0])
			print("  %-12s %-7s n %6d: within 10/20/30 m %.2f / %.2f / %.2f; width %.1f, depth %.1f, centre %.1f m across from the ball" % [
				third, side, a[0], a[1] / n, a[2] / n, a[3] / n, a[4] / n, a[5] / n, a[6] / n])
			if why and errands.has(key):
				var by: Dictionary = errands[key]
				var ks := by.keys()
				ks.sort_custom(func(x, y): return int(by[x]) > int(by[y]))
				var parts := PackedStringArray()
				for k in ks:
					parts.append("%s %.2f" % [k, int(by[k]) / n])
				print("      within 10 m: " + ", ".join(parts))
	quit()


static func _pct(v: PackedFloat32Array, q: float) -> float:
	var s := Array(v)
	s.sort()
	return float(s[mini(s.size() - 1, int(q * (s.size() - 1) + 0.5))])
