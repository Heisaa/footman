extends SceneTree
## Where a man off the ball points his body: how often the ball is behind
## him, outside the eyes' arc (`SimPerception.EYES_HALF`), and how often he
## is open to it (within 60 degrees), by what he is doing.
##
##     godot --headless --script res://tools/_facing_probe.gd [-- --seeds 1,2 --minutes 10 --exp Class.var=v]
##
## Every outfield man on the pitch in open play who is not on the ball, every
## tick, split by pace (standing, walking, jogging, running, sprinting), by
## errand and by side (on the ball or not), and how long a spell with the
## ball behind him lasts.

const BANDS := [0.3, 2.0, 4.0, 6.0, INF]
const BAND_NAMES := ["standing", "walking", "jogging", "running", "sprinting"]
const OPEN := PI / 3.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var minutes := 10.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds":
				seeds = []
				for s in v.split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
	# [ticks, behind, open, looking] by key
	var by_band := {}
	var by_errand := {}
	var by_side := {}
	var all := [0, 0, 0, 0]
	var play := {"ticks": 0, "all": 0, "speed": 0.0}
	var behind_runs := []
	var run_len := {}
	# [count, seed, tick]: ticks with the most men walking or jogging with the
	# ball behind them, to watch.
	var worst := []
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		run_len.clear()
		while not m.finished:
			m.tick()
			var ctx := m.ctx
			play["all"] += 1
			if not ctx.in_play:
				run_len.clear()
				continue
			var ball := ctx.ball.pos
			play["ticks"] += 1
			var turned := 0
			for p in ctx.players:
				if not p.on_pitch or p.is_keeper or p.down:
					continue
				play["speed"] += SimConsts.horizontal_length(p.vel)
				if ctx.ball.last_touch_player == p.id and p.dist_to(ball) < 2.0:
					continue
				var to := SimConsts.horizontal(ball - p.pos)
				var d := to.length()
				if d < 1.0:
					continue
				var off := absf(angle_difference(p.facing, atan2(to.z, to.x)))
				var behind := off > SimPerception.EYES_HALF
				var open := off < OPEN
				var looking := p.look_target.is_finite()
				var sp := SimConsts.horizontal_length(p.vel)
				var b := 0
				while sp >= BANDS[b]:
					b += 1
				var side := "on the ball" if ctx.possession_team == p.team else "off the ball"
				var errand: String = SimMovement.ERRAND_NAMES[p.errand] if p.errand < SimMovement.ERRAND_NAMES.size() else str(p.errand)
				for pair in [[by_band, BAND_NAMES[b]], [by_errand, errand], [by_side, side]]:
					var t: Dictionary = pair[0]
					if not t.has(pair[1]):
						t[pair[1]] = [0, 0, 0, 0]
					_add(t[pair[1]], behind, open, looking)
				_add(all, behind, open, looking)
				if behind and b >= 1 and b <= 2:
					turned += 1
				if behind:
					run_len[p.id] = int(run_len.get(p.id, 0)) + 1
				elif run_len.has(p.id):
					behind_runs.append(int(run_len[p.id]))
					run_len.erase(p.id)
			if turned >= 6:
				worst.append([turned, int(sd), ctx.tick_index])
	print("In play %.0f%% of the time; outfield men's mean speed in play %.2f m/s" % [
		100.0 * play["ticks"] / maxf(play["all"], 1), play["speed"] / maxf(play["ticks"] * 20.0, 1)])
	print("Outfield men off the ball in open play, %d man-ticks" % all[0])
	_row("all", all)
	print("\nby pace")
	for k in BAND_NAMES:
		if by_band.has(k):
			_row(k, by_band[k])
	print("\nby side")
	for k in by_side:
		_row(k, by_side[k])
	print("\nby errand")
	var keys := by_errand.keys()
	keys.sort_custom(func(a, b) -> bool: return by_errand[a][0] > by_errand[b][0])
	for k in keys:
		_row(k, by_errand[k])
	worst.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	var shown := []
	for w in worst:
		var near := false
		for o in shown:
			if o[1] == w[1] and absi(o[2] - w[2]) < 600:
				near = true
		if not near:
			shown.append(w)
		if shown.size() >= 6:
			break
	if not shown.is_empty():
		print("\nmost men walking or jogging with the ball behind them at once:")
		for w in shown:
			print("  %d men, seed %d tick %d (%.0f s)" % [w[0], w[1], w[2], w[2] * SimConsts.DT])
	behind_runs.sort()
	if not behind_runs.is_empty():
		var n := behind_runs.size()
		print("\nspells with the ball behind him: %d, median %.1f s, 90th %.1f s, longest %.1f s" % [n,
			behind_runs[n / 2] * SimConsts.DT, behind_runs[n * 9 / 10] * SimConsts.DT, behind_runs[n - 1] * SimConsts.DT])
	quit()


static func _add(t: Array, behind: bool, open: bool, looking: bool) -> void:
	t[0] += 1
	if behind:
		t[1] += 1
	if open:
		t[2] += 1
	if looking:
		t[3] += 1


static func _row(name: String, t: Array) -> void:
	var n := maxf(t[0], 1)
	print("  %-14s %8d   ball behind him %5.1f%%   open to it %5.1f%%   a look held %5.1f%%" % [
		name, t[0], 100.0 * t[1] / n, 100.0 * t[2] / n, 100.0 * t[3] / n])
