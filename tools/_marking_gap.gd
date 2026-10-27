extends SceneTree
## How near the nearest of theirs stands to each man of the side on the ball,
## once a second of play with a side on it, by how far the man is from the
## ball: read as `tools/reference/dfl_marking.py` reads real tracking. With
## each, what the nearest was doing (`SimMovement.Errand`).
##
##   godot --headless --script res://tools/_marking_gap.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...] [--far]
##
## `--far`: for the forwards and wingers 30 m or more from the ball, who is
## nearest them (role and errand, and whether he marks that man) and how the
## gap lies: along the pitch toward his goal or away, and across.

const BANDS := [[0.0, 10.0], [10.0, 20.0], [20.0, 30.0], [30.0, 45.0], [45.0, 200.0]]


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
	# Per band: [n, nearest summed, within 3 m, within 5 m, {errand: n}]
	var rows := []
	for _b in BANDS:
		rows.append([0, 0.0, 0, 0, {}])
	var seconds := 0
	# Men 30 m or more from the ball, by role group: [n, nearest summed].
	var far := {}
	var want_far := args.has("--far")
	# `--far`: per role group: {who: n}, [n, ahead of him summed, across summed, the marker's pull summed]
	var far_who := {}
	var far_gap := {}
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
			seconds += 1
			var ball := SimConsts.horizontal(ctx.ball.pos)
			for p in ctx.players:
				if not p.on_pitch or p.is_keeper or p.team != ctx.possession_team:
					continue
				var db := SimConsts.horizontal_length(p.pos - ball)
				var near := INF
				var who: SimPlayer = null
				for o in ctx.players:
					if o.on_pitch and o.team != p.team:
						var d := SimConsts.horizontal_length(o.pos - p.pos)
						if d < near:
							near = d
							who = o
				if want_far and db >= 30.0 and who != null and not who.is_keeper:
					var g2 := _group(_played(ctx, p))
					if g2 == "ST" or g2 == "W":
						if not far_who.has(g2):
							far_who[g2] = {}
							far_gap[g2] = [0, 0.0, 0.0, 0]
						var wk := "%s %s%s" % [_group(_played(ctx, who)), SimMovement.ERRAND_NAMES[who.errand],
							" him" if who.marking_target == p.id else ""]
						far_who[g2][wk] = int(far_who[g2].get(wk, 0)) + 1
						var dir := float(ctx.pitch.attack_dir(p.team))
						var gap := SimConsts.horizontal(who.pos - p.pos)
						far_gap[g2][0] += 1
						far_gap[g2][1] += gap.x * dir
						far_gap[g2][2] += absf(gap.z)
						far_gap[g2][3] += 1 if who.marking_target == p.id else 0
				if db >= 30.0:
					var g := _group(_played(ctx, p))
					if not far.has(g):
						far[g] = [0, 0.0]
					far[g][0] += 1
					far[g][1] += near
				for i in BANDS.size():
					if db >= BANDS[i][0] and db < BANDS[i][1]:
						var r: Array = rows[i]
						r[0] += 1
						r[1] += near
						r[2] += 1 if near < 3.0 else 0
						r[3] += 1 if near < 5.0 else 0
						var key: String = "keeper" if who.is_keeper else SimMovement.ERRAND_NAMES[who.errand]
						r[4][key] = int(r[4].get(key, 0)) + 1
	print("engine, %d matches of world %d: %d seconds with a side on the ball" % [seeds.size(), world, seconds])
	for i in BANDS.size():
		var r: Array = rows[i]
		var n := maxi(int(r[0]), 1)
		var by: Dictionary = r[4]
		var keys := by.keys()
		keys.sort_custom(func(a, b): return int(by[a]) > int(by[b]))
		var top := PackedStringArray()
		for k in keys.slice(0, 3):
			top.append("%s %.0f%%" % [k, 100.0 * int(by[k]) / n])
		print("  %2.0f-%3.0f m from the ball: n %6d, nearest of theirs %.1f m, within 3 m %3.0f%%, within 5 m %3.0f%%  (nearest: %s)" % [
			BANDS[i][0], BANDS[i][1], r[0], float(r[1]) / n, 100.0 * r[2] / n, 100.0 * r[3] / n, ", ".join(top)])
	var parts := PackedStringArray()
	var gs := far.keys()
	gs.sort()
	for g in gs:
		parts.append("%s n %d %.1f m" % [g, far[g][0], far[g][1] / maxf(far[g][0], 1)])
	print("  30 m or more from the ball, by role: " + ", ".join(parts))
	for g in far_who:
		var by: Dictionary = far_who[g]
		var ks := by.keys()
		ks.sort_custom(func(a, b): return int(by[a]) > int(by[b]))
		var fg: Array = far_gap[g]
		var nf := maxf(fg[0], 1)
		var top := PackedStringArray()
		for k in ks.slice(0, 5):
			top.append("%s %.0f%%" % [k, 100.0 * int(by[k]) / nf])
		print("  %s 30 m+ from the ball: nearest %s; he stands %.1f m toward our goal of him, %.1f m across; marking him %.0f%%" % [
			g, ", ".join(top), fg[1] / nf, fg[2] / nf, 100.0 * fg[3] / nf])
	quit()


static func _group(role: int) -> String:
	var name := SimRole.name_of(role)
	if name.ends_with("CB"):
		return "CB"
	if name in ["LB", "RB", "LWB", "RWB", "FB", "WB"]:
		return "FB"
	if name in ["LW", "RW", "LM", "RM", "W", "WM"]:
		return "W"
	if name in ["ST", "CF", "SS"]:
		return "ST"
	return "M"


## The role of the slot he plays, which is what real tracking's roles are.
static func _played(ctx: SimContext, p: SimPlayer) -> int:
	var f: SimFormation = ctx.teams[p.team].formation
	return f.roles[p.slot] if p.slot >= 0 and p.slot < f.roles.size() else p.role
