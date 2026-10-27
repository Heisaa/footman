extends SceneTree
## How many of theirs are on a man soon after he receives the ball, read
## from positions alone the way `tools/reference/dfl_press_after.py` reads
## real tracking: five times a second, a reception is the man nearest the
## ball (within 1.5 m) changing to a teammate of the last man on it, and at
## the reception, one and two seconds on (while he is still the nearest to
## it) the opponents within 3 m and 5 m of him, and those within 10 m
## closing on him at 2 m/s or more; and beside them, how many of his own
## side are within 5 m and closing on him within 10 m, and of theirs within
## 10 m at any pace.
##
##   godot --headless --script res://tools/_press_after_receive.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...] [--why] [--passes]
##
## `--passes`: only receptions from a man at least `PASS_FROM` off where the
## receiver takes it (where the last man was when last on the ball), as
## `dfl_press_after.py --passes` reads them.
##
## `--why`: the engine's own reasons, which real tracking has not got: the
## men within 5 m and those closing within 10 m, by what sent them
## (`SimMovement.Errand`), and how far from the receiver the point they were
## running to was.

const HZ := 5
const PASS_FROM := 8.0
const OFFSETS := [0, 5, 10]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var world := 4
	var minutes := 90.0
	_why = args.has("--why")
	var passes := args.has("--passes")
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
		tally.append([0, 0, 0, 0, {}, 0, 0, 0])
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
		var last_at := Vector3.INF
		# Live receptions: [receiver id, samples since].
		var live: Array = []
		while not m.finished:
			m.tick()
			if ctx.tick_index % step != 0:
				continue
			if not ctx.in_play:
				for od in _open:
					_dwell[bool(od[2])].append([float(ctx.tick_index - int(od[1])) * SimConsts.DT, "dead"])
				_open.clear()
				last = -1
				live.clear()
				continue
			_remember(ctx)
			_follow_own(ctx)
			var holder := _holder(ctx)
			if _why:
				for q in ctx.players:
					var hist: Array = _back.get(q.id, [])
					hist.append(SimConsts.horizontal(q.pos))
					if hist.size() > HZ + 1:
						hist.pop_front()
					_back[q.id] = hist
			var still: Array = []
			for r in live:
				var k := OFFSETS.find(int(r[1]))
				if holder == null or holder.id != int(r[0]):
					continue
				if k >= 0:
					_count(ctx, holder, tally[k], k)
				if int(r[1]) == HZ:
					_kept[bool(r[2])][1] += 1
				r[1] = int(r[1]) + 1
				if int(r[1]) <= OFFSETS[-1]:
					still.append(r)
			live = still
			if holder == null:
				continue
			var still_open: Array = []
			for od in _open:
				if holder.id == int(od[0]):
					still_open.append(od)
				else:
					_dwell[bool(od[2])].append([float(ctx.tick_index - int(od[1])) * SimConsts.DT,
						"ours" if holder.team == int(od[3]) else "theirs"])
					if str(od[5]) != "":
						_by_third[str(od[5])].append(float(ctx.tick_index - int(od[1])) * SimConsts.DT)
					var hist: Array = _ring.get(int(od[0]), [])
					if hist.size() >= 2:
						var was: Vector3 = hist[-2]
						var d := was - (od[4] as Vector3)
						_carried[bool(od[2])].append([d.length(), d.x * ctx.pitch.attack_dir(int(od[3]))])
			_open = still_open
			var here := SimConsts.horizontal(holder.pos)
			var travelled := not is_inf(last_at.x) and (here - last_at).length() >= PASS_FROM
			if last >= 0 and holder.id != last and ctx.players[last].team == holder.team \
					and (travelled or not passes):
				receptions += 1
				_count(ctx, holder, tally[0], 0)
				_about_spot(ctx, holder)
				if _why:
					_split(ctx, holder)
				var free := true
				for o in ctx.players:
					if o.on_pitch and o.team != holder.team and SimConsts.horizontal_length(o.pos - holder.pos) < 5.0:
						free = false
				_kept[free][0] += 1
				live.append([holder.id, 1, free])
				_pending.append([holder.id, ctx.tick_index, free, ctx.telemetry.events.size()])
				var hx: float = holder.pos.x * ctx.pitch.attack_dir(holder.team)
				var third := "" if not free else "own" if hx < -17.5 else "middle" if hx < 17.5 else "final"
				_open.append([holder.id, ctx.tick_index, free, holder.team, SimConsts.horizontal(holder.pos), third])
			last = holder.id
			last_at = here
	print("engine, %d matches of world %d: %d receptions" % [seeds.size(), world, receptions])
	for t in ["own", "middle", "final"]:
		var v: Array = _by_third[t]
		var mv := maxf(v.size(), 1)
		print("  free, taken in the %s third: n %d, kept 2 s or more %.0f%%, 3 s or more %.0f%%" % [
			t, v.size(), 100.0 * v.filter(func(x): return x >= 2.0).size() / mv, 100.0 * v.filter(func(x): return x >= 3.0).size() / mv])
	for free in [true, false]:
		var dd: Array = _dwell[free]
		var md := maxf(dd.size(), 1)
		var bands := [[0.0, 0.41], [0.41, 1.01], [1.01, 2.01], [2.01, 3.01], [3.01, 999.0]]
		var shares := PackedStringArray()
		for b in bands:
			shares.append("%.0f%%" % (100.0 * dd.filter(func(v: Array) -> bool: return float(v[0]) + 1e-9 > b[0] and float(v[0]) + 1e-9 <= b[1]).size() / md))
		print("  %s, how long he is on it: %s; then ours %.0f%%, theirs %.0f%%, dead %.0f%%" % [
			"free" if free else "pressed", " / ".join(shares),
			100.0 * dd.filter(func(v: Array) -> bool: return v[1] == "ours").size() / md,
			100.0 * dd.filter(func(v: Array) -> bool: return v[1] == "theirs").size() / md,
			100.0 * dd.filter(func(v: Array) -> bool: return v[1] == "dead").size() / md])
		var c: Array = _carried[free]
		var mc := maxf(c.size(), 1)
		var moved := 0.0
		var fwd := 0.0
		var five := 0
		for v in c:
			moved += float(v[0])
			fwd += float(v[1])
			five += 1 if float(v[0]) >= 5.0 else 0
		print("      moved with it %.1f m, %.1f m of it forward; 5 m or more %.0f%%" % [moved / mc, fwd / mc, 100.0 * five / mc])
	for free in [true, false]:
		var kk: Array = _kept[free]
		print("  %s: %d receptions, still on it a second on %.0f%%" % [
			"nobody of theirs within 5 m" if free else "one of theirs within 5 m", kk[0], 100.0 * kk[1] / maxf(kk[0], 1)])
		var o: Array = _own[free]
		print("      by the engine's touches a second on: his, not passed %.0f%% (last a dribble %d, a first touch %d; the ball %.1f m off him), passed on %.0f%%" % [
			100.0 * o[0] / maxf(kk[0], 1), o[2], o[3], o[4] / maxf(o[0], 1), 100.0 * o[1] / maxf(kk[0], 1)])
	for k in 2:
		var acc: Array = _before if k == 0 else _at
		var m := maxi(int(acc[0]), 1)
		print("  theirs about the spot %s: nearest %.1f m, within 5 m %.2f, within 10 m %.2f" % [
			"a second before" if k == 0 else "at the reception", float(acc[1]) / m, float(acc[2]) / m, float(acc[3]) / m])
	_report(tally, receptions)
	if _why:
		_report_why(tally)
	quit()


## Theirs about the spot a reception is taken on, a second before it (from
## `_ring`, every man's last `HZ` + 1 samples) and at it: [n, nearest summed,
## within 5 m, within 10 m].
static var _ring := {}
## Still the man on it a second on, by whether one of theirs was within 5 m
## at the reception: {free: [receptions, still on it]}
static var _kept := {true: [0, 0], false: [0, 0]}
## The same receptions a second on by the engine's own account: [still his
## ball (nobody else has touched it), and of those his last touch was a
## pass, a dribble, the first touch; the ball's distance from him summed]
static var _own := {true: [0, 0, 0, 0, 0.0], false: [0, 0, 0, 0, 0.0]}
static var _pending: Array = []
## As `dfl_press_after.py` reads it: how long he is the man on it, to the
## sample the nearest man within 1.5 m is somebody else or the ball is
## dead. {free: [[seconds, "ours"/"theirs"/"dead"]...]}; open ones in
## `_open`: [id, tick, free, team].
static var _dwell := {true: [], false: []}
static var _open: Array = []
## Per free/pressed, each dwell ended by another man on it: [metres he
## moved, metres of it toward their goal]
static var _carried := {true: [], false: []}
## Free receptions' dwell by the third the ball was taken in.
static var _by_third := {"own": [], "middle": [], "final": []}
static var _before := [0, 0.0, 0, 0]
static var _at := [0, 0.0, 0, 0]


static func _remember(ctx: SimContext) -> void:
	for q in ctx.players:
		var hist: Array = _ring.get(q.id, [])
		hist.append(SimConsts.horizontal(q.pos) if q.on_pitch else Vector3.INF)
		if hist.size() > HZ + 1:
			hist.pop_front()
		_ring[q.id] = hist


static func _about_spot(ctx: SimContext, h: SimPlayer) -> void:
	var spot := SimConsts.horizontal(h.pos)
	for k in 2:
		var acc: Array = _before if k == 0 else _at
		var nearest := INF
		var in5 := 0
		var in10 := 0
		for o in ctx.players:
			if o.team == h.team:
				continue
			var hist: Array = _ring.get(o.id, [])
			if hist.size() <= HZ:
				return
			var at: Vector3 = hist[0] if k == 0 else hist[-1]
			if is_inf(at.x):
				continue
			var d := (at - spot).length()
			nearest = minf(nearest, d)
			in5 += 1 if d < 5.0 else 0
			in10 += 1 if d < 10.0 else 0
		acc[0] += 1
		acc[1] += nearest
		acc[2] += in5
		acc[3] += in10


static func _follow_own(ctx: SimContext) -> void:
	var still: Array = []
	for pe in _pending:
		if ctx.tick_index - int(pe[1]) < SimConsts.TICK_HZ:
			still.append(pe)
			continue
		var ev := ctx.telemetry.events
		var his := true
		var last := -1
		for i in range(int(pe[3]), ev.size()):
			var e: Dictionary = ev[i]
			if int(e["ev"]) != SimTelemetry.Ev.TOUCH:
				continue
			if int(e["p"]) != int(pe[0]):
				his = false
				break
			last = int(e.get("kind", -1))
		var o: Array = _own[bool(pe[2])]
		if his:
			if SimTelemetry.is_pass_kind(last):
				o[1] += 1
			else:
				o[0] += 1
				o[2] += 1 if last == SimTelemetry.Touch.DRIBBLE else 0
				o[3] += 1 if last == SimTelemetry.Touch.FIRST_TOUCH else 0
				o[4] += SimConsts.horizontal_length(ctx.players[int(pe[0])].pos - ctx.ball.pos)
	_pending = still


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


## `--why`: per offset and errand, [within 5 m, closing within 10 m,
## summed metres from the receiver to where the closing men were running].
static var _why := false
static var _whys := {}
## `--why`, at the reception: [receptions, closing markers marking him,
## closing markers marking another, receptions with a chaser closing and a
## marker of his closing too, ... with only one of them]
static var _dup := [0, 0, 0, 0, 0]
## `--why`: each man's position a second ago (`HZ` samples back), and for
## his own side within 5 m at a reception: [n, already within 5 m of the
## spot a second before, metres he came, metres the receiver came].
static var _back := {}
## `--why`, at the reception, split by whether the ball was a pass meant for
## him: [n, his own within 5 m, theirs within 5 m, theirs closing within 10 m]
static var _kinds := {"a pass meant for him": [0, 0, 0, 0], "anything else": [0, 0, 0, 0]}


static func _split(ctx: SimContext, h: SimPlayer) -> void:
	var r: Array = _kinds["a pass meant for him" if ctx.ball.intended_target == h.id else "anything else"]
	r[0] += 1
	for o in ctx.players:
		if not o.on_pitch or o == h:
			continue
		var to_h := SimConsts.horizontal(h.pos - o.pos)
		var d := to_h.length()
		if d < 5.0:
			r[1 if o.team == h.team else 2] += 1
		if o.team != h.team and d < 10.0 and d > 0.1 and SimConsts.horizontal(o.vel).dot(to_h / d) >= 2.0:
			r[3] += 1
static var _came := [0, 0, 0.0, 0.0]


static func _count(ctx: SimContext, h: SimPlayer, row: Array, k: int) -> void:
	row[0] += 1
	if _why:
		if not _whys.has(k):
			_whys[k] = {}
		var by: Dictionary = _whys[k]
		var chasing := false
		var his_marker := false
		if k == 0:
			_dup[0] += 1
		for o in ctx.players:
			if not o.on_pitch or o.team == h.team:
				continue
			var to_h := SimConsts.horizontal(h.pos - o.pos)
			var d := to_h.length()
			var key: String = "keeper" if o.is_keeper else SimMovement.ERRAND_NAMES[o.errand]
			if not by.has(key):
				by[key] = [0, 0, 0.0]
			if d < 5.0:
				by[key][0] += 1
			if d < 10.0 and d > 0.1 and SimConsts.horizontal(o.vel).dot(to_h / d) >= 2.0:
				by[key][1] += 1
				by[key][2] += SimConsts.horizontal_length(o.move_target - h.pos)
				if k == 0 and o.errand == SimMovement.Errand.MARK:
					if o.marking_target == h.id:
						_dup[1] += 1
						his_marker = true
					else:
						_dup[2] += 1
				if k == 0 and o.errand == SimMovement.Errand.CHASE:
					chasing = true
		if k == 0 and chasing and his_marker:
			_dup[3] += 1
		elif k == 0 and (chasing or his_marker):
			_dup[4] += 1
	var in5 := 0
	for o in ctx.players:
		if not o.on_pitch or o == h:
			continue
		var to_h := SimConsts.horizontal(h.pos - o.pos)
		var d := to_h.length()
		if o.team == h.team:
			var near := d < 5.0
			var closing := d < 10.0 and d > 0.1 and SimConsts.horizontal(o.vel).dot(to_h / d) >= 2.0
			if near:
				row[5] += 1
				if _why and k == 0 and (_back.get(o.id, []) as Array).size() > HZ \
						and (_back.get(h.id, []) as Array).size() > HZ:
					var was: Vector3 = _back[o.id][0]
					var spot := SimConsts.horizontal(h.pos)
					_came[0] += 1
					_came[1] += 1 if (was - spot).length() < 5.0 else 0
					_came[2] += (SimConsts.horizontal(o.pos) - was).length()
					_came[3] += (spot - (_back[h.id][0] as Vector3)).length()
			if closing:
				row[6] += 1
			if _why and (near or closing):
				var ok: String = "ours: " + ("keeper" if o.is_keeper else SimMovement.ERRAND_NAMES[o.errand])
				if o.errand == SimMovement.Errand.OFFER:
					ok += " " + ["none", "show", "space", "behind", "box", "decoy", "second", "wide"][SimOffBall.intent_of(ctx, o)]
				if not _whys.has(k):
					_whys[k] = {}
				if not _whys[k].has(ok):
					_whys[k][ok] = [0, 0, 0.0]
				_whys[k][ok][0] += 1 if near else 0
				if closing:
					_whys[k][ok][1] += 1
					_whys[k][ok][2] += SimConsts.horizontal_length(o.move_target - h.pos)
			continue
		if d < 10.0:
			row[7] += 1
		if d < 3.0:
			row[1] += 1
		if d < 5.0:
			in5 += 1
		if d < 10.0 and d > 0.1 and SimConsts.horizontal(o.vel).dot(to_h / d) >= 2.0:
			row[3] += 1
	row[2] += in5
	row[4][mini(in5, 3)] = int(row[4].get(mini(in5, 3), 0)) + 1


static func _report_why(tally: Array) -> void:
	var n0 := maxi(int(_dup[0]), 1)
	for key in _kinds:
		var r: Array = _kinds[key]
		var nk := maxi(int(r[0]), 1)
		print("  at the reception, %s (%d): his own within 5 m %.2f, theirs within 5 m %.2f, theirs closing within 10 m %.2f" % [
			key, r[0], float(r[1]) / nk, float(r[2]) / nk, float(r[3]) / nk])
	var nc := maxi(int(_came[0]), 1)
	print("  his own side within 5 m at the reception, n %d: already within 5 m of the spot a second before %.0f%%; came %.1f m, the receiver %.1f m" % [
		_came[0], 100.0 * _came[1] / nc, _came[2] / nc, _came[3] / nc])
	print("  at the reception: closing markers marking him %.2f, marking another %.2f; a chaser and his own marker both closing %.0f%%, one of them %.0f%%" % [
		float(_dup[1]) / n0, float(_dup[2]) / n0, 100.0 * _dup[3] / n0, 100.0 * _dup[4] / n0])
	for k in OFFSETS.size():
		if not _whys.has(k):
			continue
		var n := maxi(int(tally[k][0]), 1)
		print("  +%.1f s, by errand: within 5 m / closing within 10 m (closing men's target from him)" % (float(OFFSETS[k]) / HZ))
		var by: Dictionary = _whys[k]
		var keys := by.keys()
		keys.sort_custom(func(a, b): return int(by[a][0]) + int(by[a][1]) > int(by[b][0]) + int(by[b][1]))
		for key in keys:
			var r: Array = by[key]
			if int(r[0]) + int(r[1]) == 0:
				continue
			print("    %-10s %.2f / %.2f%s" % [key, float(r[0]) / n, float(r[1]) / n,
				" (%.1f m)" % (float(r[2]) / int(r[1])) if int(r[1]) > 0 else ""])


static func _report(tally: Array, receptions: int) -> void:
	for k in OFFSETS.size():
		var r: Array = tally[k]
		var n := maxi(int(r[0]), 1)
		var h: Dictionary = r[4]
		print("  +%.1f s: still on it %3.0f%%  within 3 m %.2f  within 5 m %.2f  closing within 10 m %.2f  within 5 m 0/1/2/3+: %s" % [
			float(OFFSETS[k]) / HZ, 100.0 * r[0] / maxf(receptions, 1), float(r[1]) / n, float(r[2]) / n, float(r[3]) / n,
			" / ".join([0, 1, 2, 3].map(func(x): return "%.0f%%" % (100.0 * int(h.get(x, 0)) / n)))])
		print("          ours within 5 m %.2f  ours closing within 10 m %.2f  theirs within 10 m %.2f" % [
			float(r[5]) / n, float(r[6]) / n, float(r[7]) / n])
