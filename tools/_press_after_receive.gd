extends SceneTree
## How many of theirs are on a man soon after he receives the ball, read
## from positions alone the way `tools/reference/dfl_press_after.py` reads
## real tracking: five times a second, a reception is the man nearest the
## ball (within 1.5 m) changing to a teammate of the last man on it, and at
## the reception, one and two seconds on (while he is still the nearest to
## it) the opponents within 3 m and 5 m of him, and those within 10 m
## closing on him at 2 m/s or more.
##
##   godot --headless --script res://tools/_press_after_receive.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...]

const HZ := 5
const OFFSETS := [0, 5, 10]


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
	# Per offset: [receptions still on it, within 3 m, within 5 m, closing, hist of within 5 m]
	var tally := []
	for _o in OFFSETS:
		tally.append([0, 0, 0, 0, {}])
	var receptions := 0
	var step := SimConsts.TICK_HZ / HZ
	for sv in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sv
		opts.world_seed = world
		opts.minutes = minutes
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var last := -1
		# Live receptions: [receiver id, samples since].
		var live: Array = []
		while not m.finished:
			m.tick()
			if ctx.tick_index % step != 0:
				continue
			if not ctx.in_play:
				last = -1
				live.clear()
				continue
			var holder := _holder(ctx)
			var still: Array = []
			for r in live:
				var k := OFFSETS.find(int(r[1]))
				if holder == null or holder.id != int(r[0]):
					continue
				if k >= 0:
					_count(ctx, holder, tally[k])
				r[1] = int(r[1]) + 1
				if int(r[1]) <= OFFSETS[-1]:
					still.append(r)
			live = still
			if holder == null:
				continue
			if last >= 0 and holder.id != last and ctx.players[last].team == holder.team:
				receptions += 1
				_count(ctx, holder, tally[0])
				live.append([holder.id, 1])
			last = holder.id
	print("engine, %d matches of world %d: %d receptions" % [seeds.size(), world, receptions])
	_report(tally, receptions)
	quit()


static func _holder(ctx: SimContext) -> SimPlayer:
	var best: SimPlayer = null
	var bd := 1.5
	for p in ctx.players:
		if not p.on_pitch:
			continue
		var d := SimConsts.horizontal_length(p.pos - ctx.ball.pos)
		if d < bd:
			bd = d
			best = p
	return best


static func _count(ctx: SimContext, h: SimPlayer, row: Array) -> void:
	row[0] += 1
	var in5 := 0
	for o in ctx.players:
		if not o.on_pitch or o.team == h.team:
			continue
		var to_h := SimConsts.horizontal(h.pos - o.pos)
		var d := to_h.length()
		if d < 3.0:
			row[1] += 1
		if d < 5.0:
			in5 += 1
		if d < 10.0 and d > 0.1 and SimConsts.horizontal(o.vel).dot(to_h / d) >= 2.0:
			row[3] += 1
	row[2] += in5
	row[4][mini(in5, 3)] = int(row[4].get(mini(in5, 3), 0)) + 1


static func _report(tally: Array, receptions: int) -> void:
	for k in OFFSETS.size():
		var r: Array = tally[k]
		var n := maxi(int(r[0]), 1)
		var h: Dictionary = r[4]
		print("  +%.1f s: still on it %3.0f%%  within 3 m %.2f  within 5 m %.2f  closing within 10 m %.2f  within 5 m 0/1/2/3+: %s" % [
			float(OFFSETS[k]) / HZ, 100.0 * r[0] / maxf(receptions, 1), float(r[1]) / n, float(r[2]) / n, float(r[3]) / n,
			" / ".join([0, 1, 2, 3].map(func(x): return "%.0f%%" % (100.0 * int(h.get(x, 0)) / n)))])
