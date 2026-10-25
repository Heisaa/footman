extends SceneTree
## What each restart's kick does and what follows it, per kick, read the way
## `tools/reference/set_piece_acts.py` reads real ones (`docs/reference/
## set_piece_acts.md` sets the two side by side): a corner's swing, where it
## ends, whether it went straight out, which side got to it first, and a shot
## or a goal within `AFTER` seconds; a free kick by its distance from goal; a
## goal kick short or long by how many of the other side stand in the
## kicker's third; a throw-in's length and direction. Per kick, never per
## match: how many restarts a match holds is the format's own.
##
##   godot --headless --script res://tools/_restart_acts.gd -- [--seeds 1,2]
##       [--world 4] [--minutes 90] [--exp Class.var=v,...]
##   ... -- --scenario corner-left,corner-right [--trials 20]
##   ... -- [--save FILE]: the rows as well, for `--load A,B,...`, which
##       reads saved rows instead of playing and reports them pooled

const AFTER := 10.0
## A ball this far off the line from the kick to where it was first played
## was bent; less is called straight.
const SWING_MIN := 0.5

var rows: Array[Dictionary] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var world := 4
	var minutes := 90.0
	var scenarios: Array = []
	var trials := 20
	var save := ""
	var load: Array = []
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds": seeds = Array(v.split(",")).map(func(s): return int(s))
			"--world": world = int(v)
			"--minutes": minutes = float(v)
			"--scenario": scenarios = Array(v.split(","))
			"--trials": trials = int(v)
			"--exp": ToolExperiments.apply(v)
			"--save": save = v
			"--load": load = Array(v.split(","))
	if not load.is_empty():
		for path in load:
			for r in str_to_var(FileAccess.get_file_as_string(path)):
				rows.append(r)
		_report()
		quit()
		return
	if scenarios.is_empty():
		for sv in seeds:
			var opts := SimRunner.Options.new()
			opts.seed_value = sv
			opts.world_seed = world
			opts.minutes = minutes
			opts.trace = false
			_watch(SimRunner.build(opts), -1)
	else:
		for name in scenarios:
			for t in trials:
				var opts := SimRunner.Options.new()
				opts.seed_value = 4000 + t
				opts.trace = false
				opts.scenario = SimScenarios.by_name(name)
				var m := SimRunner.build(opts)
				_watch(m, m.ctx.tick_index + int((opts.scenario.seconds + AFTER) / SimConsts.DT))
	if save != "":
		var f := FileAccess.open(save, FileAccess.WRITE)
		f.store_string(var_to_str(rows))
	_report()
	quit()


## Plays the match on (to `until`, or its end) and files a row per restart.
func _watch(m: SimMatch, until: int) -> void:
	var ctx := m.ctx
	var ev: Array[Dictionary] = ctx.telemetry.events
	var seen := ev.size()
	var open: Array[Dictionary] = []
	var pending := {}
	# A scenario that starts on a dead ball logged its restart before the first tick.
	for e in ev:
		if int(e["ev"]) == SimTelemetry.Ev.SET_PIECE:
			pending = {"kind": int(e["kind"]), "team": int(e["team"]), "spot": e["pos"]}
	var was_live := ctx.in_play
	var went_dead := -1
	while not m.finished and (until < 0 or ctx.tick_index < until):
		m.tick()
		if was_live and not ctx.in_play:
			went_dead = ctx.tick_index
		was_live = ctx.in_play
		for r in open:
			if not r.has("first") and not r.has("out"):
				r["path"].append(ctx.ball.pos)
				var b := ctx.ball.pos
				if absf(b.x) > ctx.pitch.half_length or absf(b.z) > ctx.pitch.half_width:
					r["out"] = b
		while seen < ev.size():
			var e: Dictionary = ev[seen]
			seen += 1
			var k := int(e["ev"])
			if k == SimTelemetry.Ev.SET_PIECE:
				pending = {"kind": int(e["kind"]), "team": int(e["team"]), "spot": e["pos"]}
			elif k == SimTelemetry.Ev.TOUCH:
				var by := ctx.players[int(e["p"])]
				if not pending.is_empty() and by.team == int(pending["team"]):
					var r := pending
					pending = {}
					r["tick"] = ctx.tick_index
					r["taker"] = by.id
					r["from"] = ctx.ball.pos
					r["touch"] = int(e.get("kind", -1))
					r["path"] = [ctx.ball.pos]
					r["press"] = _press(ctx, int(r["team"]))
					r["dir"] = ctx.pitch.attack_dir(int(r["team"]))
					r["dead"] = (ctx.tick_index - went_dead) * SimConsts.DT if went_dead >= 0 else -1.0
					r["shots"] = 0
					r["goal"] = false
					open.append(r)
				for r in open:
					if not r.has("first") and not r.has("out") and by.id != int(r["taker"]):
						r["first"] = "ours" if by.team == int(r["team"]) else "theirs"
						r["at"] = ctx.ball.pos
			elif k == SimTelemetry.Ev.SHOT:
				for r in open:
					if int(e["team"]) == int(r["team"]) and int(e["p"]) != -1:
						r["shots"] = int(r["shots"]) + 1
						if r["shots"] == 1:
							r["shot_kind_first"] = int(e["p"]) == int(r["taker"]) and r.get("first", "") == ""
			elif k == SimTelemetry.Ev.GOAL:
				for r in open:
					if int(e["team"]) == int(r["team"]):
						r["goal"] = true
		for r in open.duplicate():
			if (ctx.tick_index - int(r["tick"])) * SimConsts.DT >= AFTER:
				rows.append(r)
				open.erase(r)
	for r in open:
		rows.append(r)


## How many of the other side's outfielders stand within 35 m of the kicking
## side's goal line.
static func _press(ctx: SimContext, team: int) -> int:
	var n := 0
	for pid in ctx.team_players[SimConsts.other_team(team)]:
		var p := ctx.players[pid]
		if p.on_pitch and not p.is_keeper and SimConsts.horizontal_length(Vector3(p.pos.x - ctx.pitch.own_goal(team).x, 0, 0)) < 35.0:
			n += 1
	return n


func _pct(n: int, d: int) -> String:
	return "%3.0f%%" % (100.0 * n / d) if d > 0 else "  - "


## Where the kick was first played, or left the pitch, or where it was at the end.
static func _end(r: Dictionary) -> Vector3:
	if r.has("at"):
		return r["at"]
	if r.has("out"):
		return r["out"]
	return r["path"][-1]


## +1 inswinging (the ball bows away from the goal line and comes back to
## it), -1 outswinging, 0 straight.
static func _swing(r: Dictionary) -> int:
	var path: Array = r["path"]
	if path.size() < 4:
		return 0
	var a: Vector3 = path[0]
	var b: Vector3 = path[-1]
	var chord := Vector2(b.x - a.x, b.z - a.z)
	if chord.length() < 1.0:
		return 0
	var best := 0.0
	var best_p := Vector3.ZERO
	for p: Vector3 in path:
		var d := chord.normalized().cross(Vector2(p.x - a.x, p.z - a.z))
		if absf(d) > absf(best):
			best = d
			best_p = p
	if absf(best) < SWING_MIN:
		return 0
	# The chord's point level with the bow, and which of the two is nearer
	# the goal line.
	var t := clampf(Vector2(best_p.x - a.x, best_p.z - a.z).dot(chord) / chord.length_squared(), 0.0, 1.0)
	var on_chord := a.lerp(b, t)
	return 1 if absf(best_p.x) < absf(on_chord.x) else -1


func _report() -> void:
	var by_kind := {}
	var dead := {}
	for r in rows:
		if float(r.get("dead", -1.0)) >= 0.0:
			var k: String = SimSetPiece.kind_name(int(r["kind"]))
			if not dead.has(k):
				dead[k] = []
			dead[k].append(float(r["dead"]))
	for r in rows:
		var k := int(r["kind"])
		if not by_kind.has(k):
			by_kind[k] = []
		by_kind[k].append(r)
	print("Restarts per kick, the engine. Within %.0f s of the kick." % AFTER)
	var corners: Array = by_kind.get(SimSetPiece.Kind.CORNER, [])
	if not corners.is_empty():
		var n := corners.size()
		var short := corners.filter(func(r): return _len(r) < 15.0)
		var long_ := corners.filter(func(r): return _len(r) >= 15.0)
		var ins := long_.filter(func(r): return _swing(r) == 1).size()
		var outs := long_.filter(func(r): return _swing(r) == -1).size()
		print("\n== corner: %d" % n)
		print("  delivered: inswinging %s, outswinging %s, straight %s; short (under 15 m) %s" % [
			_pct(ins, long_.size()), _pct(outs, long_.size()), _pct(long_.size() - ins - outs, long_.size()),
			_pct(short.size(), n)])
		var ln := long_.size()
		var out_goal := long_.filter(func(r): return r.has("out") and absf(r["out"].x) > 52.5).size()
		var out_side := long_.filter(func(r): return r.has("out") and absf(r["out"].x) <= 52.5).size()
		var box := long_.filter(func(r): return _in_box(r))
		var six := box.filter(func(r): var e := _end(r); return absf(e.x) >= 47.0 and absf(e.z) <= 9.16)
		var near := box.filter(func(r): return signf(_end(r).z) == signf(r["spot"].z))
		print("  delivered (%d): straight out over the goal line %s, over the touchline %s" % [ln, _pct(out_goal, ln), _pct(out_side, ln)])
		print("    first played in the box %s; of those, six-yard box %s; near half %s / far half %s" % [
			_pct(box.size(), ln), _pct(six.size(), box.size()), _pct(near.size(), box.size()), _pct(box.size() - near.size(), box.size())])
		var dists := box.map(func(r): return 52.5 - absf(_end(r).x))
		var across := box.map(func(r): return absf(_end(r).z))
		dists.sort()
		across.sort()
		if not dists.is_empty():
			print("    end, metres from goal line: median %.1f; across from the goal's middle, median %.1f" % [
				dists[dists.size() / 2], across[across.size() / 2]])
		var firsts := long_.filter(func(r): return r.has("first"))
		print("    first to it after the kick: ours %s, theirs %s (%d with a contact)" % [
			_pct(firsts.filter(func(r): return r["first"] == "ours").size(), firsts.size()),
			_pct(firsts.filter(func(r): return r["first"] == "theirs").size(), firsts.size()), firsts.size()])
		print("  a shot by the kicking side within %.0f s: %s; a goal %s" % [AFTER,
			_pct(corners.filter(func(r): return int(r["shots"]) > 0).size(), n),
			_pct(corners.filter(func(r): return r["goal"]).size(), n)])
	var fks: Array = by_kind.get(SimSetPiece.Kind.FREE_KICK, []) + by_kind.get(SimSetPiece.Kind.INDIRECT_FREE_KICK, [])
	for band in ["under 25 m", "25-40 m", "40-60 m", "over 60 m"]:
		var rs := fks.filter(func(r): return _band(r) == band)
		if rs.is_empty():
			continue
		var n := rs.size()
		var direct := rs.filter(func(r): return int(r["touch"]) == SimTelemetry.Touch.SHOT)
		var passes := rs.filter(func(r): return int(r["touch"]) != SimTelemetry.Touch.SHOT)
		print("\n== free kick, %s from goal: %d" % [band, n])
		print("  shot direct %s" % _pct(direct.size(), n))
		if not passes.is_empty():
			var pn := passes.size()
			print("  passed (%d): into the box %s, short (under 15 m) %s, backwards %s, in the air %s, ours first %s, out %s" % [
				pn, _pct(passes.filter(func(r): return _in_box(r)).size(), pn),
				_pct(passes.filter(func(r): return _len(r) < 15.0).size(), pn),
				_pct(passes.filter(func(r): return _forward(r) < -2.0).size(), pn),
				_pct(passes.filter(func(r): return _peak(r) > 2.0).size(), pn),
				_pct(passes.filter(func(r): return r.get("first", "") == "ours").size(), pn),
				_pct(passes.filter(func(r): return r.has("out") and not r.has("first")).size(), pn)])
			print("  a shot by the kicking side within %.0f s: %s" % [AFTER,
				_pct(passes.filter(func(r): return int(r["shots"]) > 0).size(), pn)])
	var gks: Array = by_kind.get(SimSetPiece.Kind.GOAL_KICK, [])
	if not gks.is_empty():
		print("\n== goal kick: %d" % gks.size())
		print("  played short (under 30 m) overall %s" % _pct(gks.filter(func(r): return _len(r) < 30.0).size(), gks.size()))
		for key in ["0", "1-2", "3+"]:
			var rs := gks.filter(func(r): var p := int(r["press"]); return (p == 0 and key == "0") or (p >= 1 and p <= 2 and key == "1-2") or (p >= 3 and key == "3+"))
			print("  with %s of theirs in the kicker's third (%d): short %s; first to it ours %s" % [key, rs.size(),
				_pct(rs.filter(func(r): return _len(r) < 30.0).size(), rs.size()),
				_pct(rs.filter(func(r): return r.get("first", "") == "ours").size(), rs.filter(func(r): return r.has("first")).size())])
	print("\n== the ball dead before the kick, seconds of play (median, quartiles)")
	for k in dead:
		var g: Array = dead[k]
		g.sort()
		print("    %-14s %4d   %.1f (%.1f-%.1f)" % [k, g.size(), g[g.size() / 2], g[g.size() / 4], g[g.size() * 3 / 4]])
	var throws: Array = by_kind.get(SimSetPiece.Kind.THROW_IN, [])
	if not throws.is_empty():
		var n := throws.size()
		var lens := throws.map(func(r): return _len(r))
		lens.sort()
		print("\n== throw-in: %d" % n)
		print("  length median %.0f m; forward %s, backward %s; ours first %s; a shot within %.0f s %s" % [
			lens[n / 2], _pct(throws.filter(func(r): return _forward(r) > 2.0).size(), n),
			_pct(throws.filter(func(r): return _forward(r) < -2.0).size(), n),
			_pct(throws.filter(func(r): return r.get("first", "") == "ours").size(), n), AFTER,
			_pct(throws.filter(func(r): return int(r["shots"]) > 0).size(), n)])


static func _len(r: Dictionary) -> float:
	return SimConsts.horizontal_length(_end(r) - r["from"])


static func _peak(r: Dictionary) -> float:
	var h := 0.0
	for p: Vector3 in r["path"]:
		h = maxf(h, p.y)
	return h


## Metres the kick went toward the goal the kicking side attacks.
static func _forward(r: Dictionary) -> float:
	return (_end(r).x - r["from"].x) * float(r["dir"])


static func _in_box(r: Dictionary) -> bool:
	var e := _end(r)
	return e.x * float(r["dir"]) >= 36.0 and absf(e.z) <= 20.16


static func _band(r: Dictionary) -> String:
	var spot: Vector3 = r["spot"]
	var d := Vector2(52.5 - spot.x * float(r["dir"]), spot.z).length()
	return "under 25 m" if d < 25.0 else "25-40 m" if d < 40.0 else "40-60 m" if d < 60.0 else "over 60 m"
