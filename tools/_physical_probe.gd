extends SceneTree
## How bunched the men are, how fast they run and how close the nearest
## opponent is to the man on the ball, per second of play: the picture at
## any instant, read the way `tools/reference/dfl_physical.py` reads real
## tracking (`docs/reference/physical.md` sets the two side by side). Per
## second of simulated time with the ball in play, never per match.
##
##   godot --headless --script res://tools/_physical_probe.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...]
##       [--pairs]: which errands the teammates within 1.5 m of each other
##       were on, and whether one of them had the ball
##       [--fast]: what the outfielders over 5.5 m/s were doing, by errand,
##       and how far off where they were going

const BANDS := [["walk", 0.0, 2.0], ["jog", 2.0, 4.0], ["run", 4.0, 5.5], ["high", 5.5, 7.0], ["sprint", 7.0, 99.0]]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var world := 4
	var minutes := 90.0
	var pairs := {}
	var want_pairs := args.has("--pairs")
	var want_fast := args.has("--fast")
	var fast := {}
	var fast_total := 0.0
	var out_time := 0.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(s): return int(s))
			"--world": world = int(v)
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
	var secs := 0
	var close_pairs := 0
	var close_mates := 0
	var most_hist := {}
	var seven := 0
	var speed_time := {}
	var top := {}
	var gaps: Array[float] = []
	for sv in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = sv
		opts.world_seed = world
		opts.minutes = minutes
		opts.trace = false
		var m := SimRunner.build(opts)
		var ctx := m.ctx
		var peak := {}
		while not m.finished:
			m.tick()
			if not ctx.in_play:
				continue
			for p in ctx.players:
				if not p.on_pitch:
					continue
				var r := SimRole.name_of(p.role) if not p.is_keeper else "GK"
				var v := SimConsts.horizontal_length(p.vel)
				if not speed_time.has(r):
					speed_time[r] = {}
				for b in BANDS:
					if v >= b[1] and v < b[2]:
						speed_time[r][b[0]] = float(speed_time[r].get(b[0], 0.0)) + SimConsts.DT
				peak[p.id] = maxf(float(peak.get(p.id, 0.0)), v)
				if want_fast and not p.is_keeper:
					out_time += SimConsts.DT
					if v >= 5.5:
						var e := _errand(ctx, p)
						var key := "%s, %s" % [e, "ours" if ctx.possession_team == p.team else "theirs"]
						if not fast.has(key):
							fast[key] = [0.0, 0.0]
						fast[key][0] += SimConsts.DT
						fast[key][1] += p.dist_to(p.move_target) * SimConsts.DT
						fast_total += SimConsts.DT
			if ctx.tick_index % SimConsts.TICK_HZ != 0:
				continue
			secs += 1
			var on: Array[SimPlayer] = []
			for p in ctx.players:
				if p.on_pitch:
					on.append(p)
			var most := 0
			for a in on.size():
				var near := 0
				for b in on.size():
					if a == b:
						continue
					var d := on[a].dist_to(on[b].pos)
					if d < 4.0:
						near += 1
					if b > a and d < 1.5:
						close_pairs += 1
						if on[a].team == on[b].team:
							close_mates += 1
							if want_pairs:
								var names := [_errand(ctx, on[a]), _errand(ctx, on[b])]
								names.sort()
								var key := " + ".join(names)
								if names == ["mark", "mark"]:
									var same := on[a].marking_target == on[b].marking_target
									var box := ctx.pitch.in_own_penalty_area(on[a].team, on[a].pos)
									key += " (%s man%s)" % ["same" if same else "different", ", own box" if box else ""]
								pairs[key] = int(pairs.get(key, 0)) + 1
				most = maxi(most, near + 1)
			most_hist[most] = int(most_hist.get(most, 0)) + 1
			if most >= 7:
				seven += 1
			var c := ctx.possession_player
			if c >= 0 and ctx.players[c].dist_to(ctx.ball.pos) <= 1.5:
				var best := INF
				for p in on:
					if p.team != ctx.players[c].team:
						best = minf(best, p.dist_to(ctx.players[c].pos))
				gaps.append(best)
		for pid in peak:
			var p := ctx.players[pid]
			var r := SimRole.name_of(p.role) if not p.is_keeper else "GK"
			if not top.has(r):
				top[r] = []
			top[r].append(peak[pid])
	print("The engine, %d matches of world %d, %d seconds with the ball in play (sampled once a second)." % [seeds.size(), world, secs])
	print("\n== Bunching, per second in play")
	print("  pairs within 1.5 m: %.2f a second (teammates %.2f)" % [float(close_pairs) / secs, float(close_mates) / secs])
	var keys := most_hist.keys()
	keys.sort()
	print("  the most men within 4 m of one man (him included): " + ", ".join(keys.map(
		func(k): return "%d: %.1f%%" % [k, 100.0 * most_hist[k] / secs])))
	print("  seconds with seven or more: %.2f%% of seconds in play" % (100.0 * seven / secs))
	print("\n== Running, share of time in play by speed band (m/s: walk <2, jog 2-4, run 4-5.5, high 5.5-7, sprint 7+)")
	for r in ["GK", "CB", "FB", "DM", "CM", "AM", "W", "ST"]:
		if not speed_time.has(r):
			continue
		var t: Dictionary = speed_time[r]
		var tot := 0.0
		for b in BANDS:
			tot += float(t.get(b[0], 0.0))
		var tops: Array = top.get(r, [0.0])
		tops.sort()
		print("  %-3s %s   top speed median %.1f m/s, best %.1f" % [r, "  ".join(BANDS.map(
			func(b): return "%s %4.1f%%" % [b[0], 100.0 * float(t.get(b[0], 0.0)) / tot])),
			tops[tops.size() / 2], tops[-1]])
	gaps.sort()
	var g := gaps.size()
	if g > 0:
		print("\n== The man on the ball's nearest opponent (%d seconds)" % g)
		print("  median %.1f m; under 2 m %.0f%%, 2-5 m %.0f%%, 5-10 m %.0f%%, over 10 m %.0f%%" % [
			gaps[g / 2], 100.0 * gaps.filter(func(x): return x < 2.0).size() / g,
			100.0 * gaps.filter(func(x): return x >= 2.0 and x < 5.0).size() / g,
			100.0 * gaps.filter(func(x): return x >= 5.0 and x < 10.0).size() / g,
			100.0 * gaps.filter(func(x): return x >= 10.0).size() / g])
	if want_fast:
		print("\n== Outfielders over 5.5 m/s: %.1f%% of their time; by what they were doing, whose ball, and how far off their point" % (100.0 * fast_total / out_time))
		var fk := fast.keys()
		fk.sort_custom(func(a, b): return fast[a][0] > fast[b][0])
		for k in fk.slice(0, 18):
			print("  %5.1f%%  %-28s %4.1f m off" % [100.0 * fast[k][0] / fast_total, k, fast[k][1] / fast[k][0]])
	if want_pairs:
		print("\n== Teammates within 1.5 m, by what each was doing")
		var ks := pairs.keys()
		ks.sort_custom(func(a, b): return pairs[a] > pairs[b])
		for k in ks.slice(0, 20):
			print("  %4d  %s" % [pairs[k], k])
	quit()


static func _errand(ctx: SimContext, p: SimPlayer) -> String:
	if p.id == ctx.possession_player:
		return "ON THE BALL"
	if p.is_keeper:
		return "keeper"
	return SimMovement.ERRAND_NAMES[p.errand]
