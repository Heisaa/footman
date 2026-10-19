extends SceneTree
## The end of a ground pass, from the receiver's side: whether the ball got to
## him untouched, and if it did, whether he played it -- and if he did not,
## whether he was ever on its line, at what pace he went to it, and which gate
## of the contact rule refused him.
##
## A pass the model calls safe and the engine loses is lost somewhere along
## the ball's road, and the two ends want different work: cut out in the lane
## is the defence and the lane model (`SimPassModel.cut_chance`); arriving at a
## man who does not play it is the receiver's legs and the contact rule.
##
##   godot --headless --script res://tools/_reception_probe.gd -- --seeds 3,7 [--minutes 90] [--q 0.6]
##
## One `REC {json}` line per pass and a summary at the end.

const LEVEL_AHEAD := 3.0
const EARLY_TICKS := 18
const FOLLOW_TICKS := 360

var _rows: Array[Dictionary] = []
var _quality := 0.6
var _away := -1.0
## "press,block": the home plan and the away one, swapped on even seeds.
var _plans := ""
## Received balls being followed for `AFTER_TICKS`: still ours, and how not.
var _after: Array[Dictionary] = []
## The success of the act each passer planted, by passer, until its strike.
var _said := {}
var _plant_view := {}
const AFTER_TICKS := 120


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = [3]
	var minutes := 90.0
	for i in args.size() - 1:
		if args[i] == "--q":
			_quality = float(args[i + 1])
		match args[i]:
			"--seeds":
				seeds = []
				for s in args[i + 1].split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(args[i + 1])
			"--exp": ToolExperiments.apply(args[i + 1])
			"--errand": SimReceiving.errand_on = args[i + 1] != "off"
			"--plans": _plans = args[i + 1]
			"--noise": SimStrikeModel.noise_scale = float(args[i + 1])
			"--away": _away = float(args[i + 1])
	for sd in seeds:
		_run(int(sd), minutes)
	_summary()
	quit()


func _run(sd: int, minutes: float) -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = sd
	opts.minutes = minutes
	opts.home_quality = _quality
	opts.away_quality = _quality if _away < 0.0 else _away
	if _plans != "":
		var names := _plans.split(",")
		opts.home_tactics = SimTactics.by_name(names[0] if sd % 2 == 1 else names[1])
		opts.away_tactics = SimTactics.by_name(names[1] if sd % 2 == 1 else names[0])
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var ev: Array[Dictionary] = ctx.telemetry.events
	var flying: Array[Dictionary] = []
	while not m.finished:
		var before := ev.size()
		m.tick()
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			var kind := int(e["ev"])
			_follow_after(ctx, e)
			if kind == SimTelemetry.Ev.DUEL and not flying.is_empty():
				var fc: Dictionary = flying[0]
				var tg := int(fc["target"])
				if int(e["winner"]) == tg or int(e.get("loser", -1)) == tg:
					var won := int(e["winner"]) == tg
					_contests[0 if won else 1] += 1
					fc["contest"] = "won" if won else "lost"
			if kind == SimTelemetry.Ev.WINDUP:
				# What the engine said the ball was worth, off the act he planted.
				var wp := ctx.players[int(e["p"])]
				if wp.strike_act.has("c"):
					_said[wp.id] = float(wp.strike_act["c"].get("success", -1.0))
					# And whether the man it is for could see it planted: how far
					# off his hips the passer stood, and how long since he last had
					# him in his eyes.
					var rt := int(wp.strike_act["c"].get("target", -1))
					if rt >= 0 and rt < ctx.players.size():
						var rr := ctx.players[rt]
						var to_p := SimConsts.horizontal(wp.pos - rr.pos)
						var face := SimConsts.horizontal(rr.heading_dir())
						_plant_view[wp.id] = {
							"off_hips": rad_to_deg(face.angle_to(to_p)) if to_p.length() > 0.1 else 0.0,
							"seen_age": float(ctx.tick_index - ctx.seen_ticks[rr.id * ctx.players.size() + wp.id]) * SimConsts.DT \
								if rr.id * ctx.players.size() + wp.id < ctx.seen_ticks.size() else -1.0,
							"saw": SimPerception.saw_recently(ctx, rr, wp),
							"speed": SimConsts.horizontal(rr.vel).length() / maxf(rr.max_speed(), 0.1)}
			if kind == SimTelemetry.Ev.PASS_ATTEMPT:
				# A new pass ends whatever was being followed.
				for c in flying:
					_close(c, "none")
				flying.clear()
				var tk := int(e.get("kind", -1))
				var target := int(e.get("target", -1))
				if (tk == SimTelemetry.Touch.GROUND_PASS or tk == SimTelemetry.Touch.THROUGH_BALL) and target >= 0 \
						and not ctx.players[target].is_keeper:
					flying.append({"seed": sd, "tick": int(e["t"]), "target": target, "team": int(e["team"]),
						"kind": tk, "passer": int(e["p"]), "min_d": INF, "pace_sum": 0.0, "pace_n": 0,
						"level": false, "dist": SimConsts.horizontal_length(e["to"] - e["from"]),
						"aim": SimConsts.horizontal(e["to"]),
						"rec_to_aim_0": SimConsts.horizontal_length(e["to"] - ctx.players[target].pos),
						"rec_errand_0": SimMovement.ERRAND_NAMES[ctx.players[target].errand],
						"rec_intent_0": SimOffBall.KIND_NAMES[SimOffBall.intent_of(ctx, ctx.players[target])],
						"rec_speed_0": SimConsts.horizontal(ctx.players[target].vel).length(),
						"marker": _marker(ctx, ctx.players[target], e["from"]),
						"rec_toward_aim_0": SimConsts.horizontal(ctx.players[target].vel).dot(SimConsts.horizontal(e["to"] - ctx.players[target].pos).normalized()),
						"said": float(_said.get(int(e["p"]), -1.0)),
						"plant_view": _plant_view.get(int(e["p"]), {})})
					_said.erase(int(e["p"]))
					_plant_view.erase(int(e["p"]))
			elif kind == SimTelemetry.Ev.TOUCH and not flying.is_empty():
				var c: Dictionary = flying[0]
				if int(e["t"]) <= int(c["tick"]):
					continue
				var by := int(e["p"])
				var who := "target" if by == int(c["target"]) else ("mate" if int(e.get("team", -1)) == int(c["team"]) else "theirs")
				c["first_kind"] = int(e.get("kind", -1))
				_close(c, who)
				flying.clear()
				if who == "target":
					_after.append({"row": c, "tick": int(e["t"]), "kind": int(e.get("kind", -1)),
						"touches": 0, "duel": false})
			elif (kind == SimTelemetry.Ev.OUT_OF_PLAY or kind == SimTelemetry.Ev.FOUL or kind == SimTelemetry.Ev.OFFSIDE) \
					and not flying.is_empty():
				_close(flying[0], "dead")
				flying.clear()
		for a in _after.duplicate():
			if ctx.tick_index - int(a["tick"]) > AFTER_TICKS:
				_settle_after(a, "kept: still his")
		if flying.is_empty():
			continue
		var c: Dictionary = flying[0]
		if ctx.tick_index - int(c["tick"]) > FOLLOW_TICKS:
			_close(c, "none")
			flying.clear()
			continue
		_track(ctx, c)


func _follow_after(ctx: SimContext, e: Dictionary) -> void:
	for a in _after.duplicate():
		var c: Dictionary = a["row"]
		if int(e["t"]) <= int(a["tick"]):
			continue
		var kind := int(e["ev"])
		if kind == SimTelemetry.Ev.DUEL:
			a["duel"] = true
		elif kind == SimTelemetry.Ev.PASS_ATTEMPT and int(e["p"]) == int(c["target"]):
			_settle_after(a, "kept: he passed it")
		elif kind == SimTelemetry.Ev.SHOT and int(e.get("team", -1)) == int(c["team"]):
			_settle_after(a, "kept: a shot")
		elif kind == SimTelemetry.Ev.OUT_OF_PLAY or kind == SimTelemetry.Ev.FOUL:
			_settle_after(a, "dead ball")
		elif kind == SimTelemetry.Ev.TOUCH:
			if int(e["p"]) == int(c["target"]):
				a["touches"] = int(a["touches"]) + 1
			elif int(e.get("team", -1)) != int(c["team"]):
				var how := "lost: tackled" if bool(a["duel"]) else "lost: taken off him, no duel"
				if int(a["touches"]) == 0:
					how += ", before his second touch"
				_settle_after(a, how)
			else:
				_settle_after(a, "kept: a mate has it")


func _settle_after(a: Dictionary, how: String) -> void:
	var row: Dictionary = a["row"]
	row["after"] = how
	_after_counts[how] = int(_after_counts.get(how, 0)) + 1
	var k := "first touch " + SimTelemetry.touch_name(int(a["kind"]))
	if not _after_by_kind.has(k):
		_after_by_kind[k] = {}
	_after_by_kind[k][how] = int(_after_by_kind[k].get(how, 0)) + 1
	_after.erase(a)


var _after_counts := {}
## Duels the man a pass was for was in while it came: won, lost.
var _contests := [0, 0]
var _after_by_kind := {}


func _track(ctx: SimContext, c: Dictionary) -> void:
	var r := ctx.players[int(c["target"])]
	var b := ctx.ball
	var d := r.dist_to(b.pos)
	if d < float(c["min_d"]):
		c["min_d"] = d
		var seen := r.ball_seen_tick
		c["at_min_arc"] = int(SimDuel.in_reach_arc(r, b.pos))
		c["at_min_ready"] = int(SimDuel._ready_for(ctx, r))
		r.ball_seen_tick = seen
		c["at_min_can"] = int(r.can_touch())
		c["at_min_height"] = int(SimTouch.playable_height(r, b.pos.y))
		c["at_min_recovery"] = int(r.recovery_ticks > 0)
		c["at_min_ball_v"] = SimConsts.horizontal(b.vel).length()
	var pace := SimConsts.horizontal(r.vel).length() / maxf(r.max_speed(), 0.1)
	# Coming to meet it: his pace toward the ball, while it is still coming.
	var to_ball := SimConsts.horizontal(b.pos - r.pos)
	if to_ball.length() > 1.0 and not bool(c["level"]):
		c["meet_sum"] = float(c.get("meet_sum", 0.0)) + SimConsts.horizontal(r.vel).dot(to_ball.normalized())
		c["meet_n"] = int(c.get("meet_n", 0)) + 1
	c["pace_sum"] = float(c["pace_sum"]) + pace
	# The first 0.3 s after the strike: his pace, and how much of it goes
	# toward the aim (negative: a run still to undo).
	if ctx.tick_index - int(c["tick"]) <= EARLY_TICKS:
		var to_aim := SimConsts.horizontal(c["aim"] - SimConsts.horizontal(r.pos))
		c["early_sum"] = float(c.get("early_sum", 0.0)) + pace
		c["early_toward"] = float(c.get("early_toward", 0.0)) \
			+ (SimConsts.horizontal(r.vel).dot(to_aim.normalized()) if to_aim.length() > 0.3 else 0.0)
		c["early_n"] = int(c.get("early_n", 0)) + 1
	c["pace_n"] = int(c["pace_n"]) + 1
	c["cap_sum"] = float(c.get("cap_sum", 0.0)) + r.move_speed_cap / maxf(r.max_speed(), 0.1)
	if r.errand == SimMovement.Errand.CHASE:
		c["chase_n"] = int(c.get("chase_n", 0)) + 1
	# The ball at the aim point: where is he?
	var aim: Vector3 = c["aim"]
	if not c.has("t_aim") and SimConsts.horizontal(b.pos).distance_to(aim) < 1.0:
		c["t_aim"] = float(ctx.tick_index - int(c["tick"])) * SimConsts.DT
		c["rec_at_aim"] = SimConsts.horizontal(r.pos).distance_to(aim)
	if not c.has("t_rec_aim") and SimConsts.horizontal(r.pos).distance_to(aim) < 1.0:
		c["t_rec_aim"] = float(ctx.tick_index - int(c["tick"])) * SimConsts.DT
	# The ball a few metres short of getting level with him: is he on its line?
	var bv := SimConsts.horizontal(b.vel)
	if not c.has("lat_0") and bv.length() > 0.5:
		var u0 := bv.normalized()
		var rel0 := SimConsts.horizontal(r.pos - b.pos)
		c["lat_0"] = absf(rel0.x * -u0.z + rel0.z * u0.x)
		c["ahead_0"] = rel0.dot(u0)
		c["pace_0"] = SimConsts.horizontal(r.vel).length() / maxf(r.max_speed(), 0.1)
		# His run against the ball: toward its line (+) or away (-).
		var n0 := Vector3(-u0.z, 0.0, u0.x) * signf(rel0.x * -u0.z + rel0.z * u0.x)
		c["toward_line_0"] = -SimConsts.horizontal(r.vel).dot(n0)
		c["target_off_line_0"] = absf(SimConsts.horizontal(r.move_target - b.pos).x * -u0.z + SimConsts.horizontal(r.move_target - b.pos).z * u0.x)
	if not bool(c["level"]) and bv.length() > 0.5:
		var u := bv.normalized()
		var rel := SimConsts.horizontal(r.pos - b.pos)
		var ahead := rel.dot(u)
		if ahead <= LEVEL_AHEAD:
			c["level"] = true
			c["lat_at_level"] = absf(rel.x * -u.z + rel.z * u.x)
			c["pace_at_level"] = pace
			c["ball_v_at_level"] = bv.length()
			c["ahead_at_level"] = ahead
			c["t_level"] = float(ctx.tick_index - int(c["tick"])) * SimConsts.DT


func _close(c: Dictionary, who: String) -> void:
	c["outcome"] = who
	c["pace"] = float(c["pace_sum"]) / maxf(float(c["pace_n"]), 1.0)
	c["cap"] = float(c.get("cap_sum", 0.0)) / maxf(float(c["pace_n"]), 1.0)
	c["chase_share"] = float(c.get("chase_n", 0)) / maxf(float(c["pace_n"]), 1.0)
	c["meet"] = float(c.get("meet_sum", 0.0)) / maxf(float(c.get("meet_n", 0)), 1.0)
	c["early_pace"] = float(c.get("early_sum", 0.0)) / maxf(float(c.get("early_n", 0)), 1.0)
	c["early_toward"] = float(c.get("early_toward", 0.0)) / maxf(float(c.get("early_n", 0)), 1.0)
	c.erase("early_sum")
	c.erase("meet_sum")
	c.erase("pace_sum")
	c.erase("cap_sum")
	if is_inf(float(c["min_d"])):
		c["min_d"] = -1.0
	var dump := c.duplicate()
	dump.erase("aim")
	print("REC " + JSON.stringify(dump))
	_rows.append(c)


func _summary() -> void:
	var n := _rows.size()
	if n == 0:
		return
	var counts := {}
	for c in _rows:
		counts[c["outcome"]] = int(counts.get(c["outcome"], 0)) + 1
	print("\n%d ground passes to a man: %s" % [n, JSON.stringify(counts)])
	# Lost before it got level with him, or after.
	var before := 0
	var after := 0
	var reached := []
	for c in _rows:
		if c["outcome"] == "theirs" and not bool(c["level"]):
			before += 1
		elif bool(c["level"]):
			reached.append(c)
	print("  lost before it reached him: %d (%.0f%%)" % [before, 100.0 * before / n])
	var won := reached.filter(func(c): return c["outcome"] == "target" or c["outcome"] == "mate")
	var missed := reached.filter(func(c): return c["outcome"] == "theirs" or c["outcome"] == "none" or c["outcome"] == "dead")
	print("  reached him: %d, ours next %d, not ours %d (%.0f%% of reached)" % [
		reached.size(), won.size(), missed.size(), 100.0 * missed.size() / maxf(reached.size(), 1)])
	for pair in [["ours next", won], ["not ours", missed]]:
		var rows: Array = pair[1]
		if rows.is_empty():
			continue
		var lat := 0.0
		var pace_l := 0.0
		var pace := 0.0
		var cap := 0.0
		var off := 0
		var mind := 0.0
		var chase := 0.0
		for c in rows:
			lat += float(c["lat_at_level"])
			pace_l += float(c["pace_at_level"])
			pace += float(c["pace"])
			cap += float(c["cap"])
			mind += float(c["min_d"])
			chase += float(c["chase_share"])
			if float(c["lat_at_level"]) > SimConsts.CONTROL_RANGE:
				off += 1
		var k := float(rows.size())
		print("    %-9s off the line at level %.2f m (beyond reach %.0f%%), closest %.2f m, pace %.2f of top (%.2f with the ball level), cap %.2f, chasing %.0f%% of the flight" % [
			pair[0], lat / k, 100.0 * off / k, mind / k, pace / k, pace_l / k, cap / k, 100.0 * chase / k])
	print("  contests at the arrival, the man it was for in them: won %d, lost %d" % [_contests[0], _contests[1]])
	print("  after the man it was for took it (%.1f s): %s" % [float(AFTER_TICKS) / 60.0, JSON.stringify(_after_counts)])
	for k in _after_by_kind:
		print("    %s: %s" % [k, JSON.stringify(_after_by_kind[k])])
	# Of the missed that came within reach, which gate refused him.
	var in_reach := missed.filter(func(c): return float(c["min_d"]) <= SimConsts.CONTROL_RANGE)
	var gates := {"arc": 0, "ready": 0, "can": 0, "height": 0, "recovery": 0}
	for c in in_reach:
		if int(c["at_min_arc"]) == 0: gates["arc"] += 1
		if int(c["at_min_ready"]) == 0: gates["ready"] += 1
		if int(c["at_min_can"]) == 0: gates["can"] += 1
		if int(c["at_min_height"]) == 0: gates["height"] += 1
		if int(c["at_min_recovery"]) == 1: gates["recovery"] += 1
	print("  not ours though it came within %.1f m of him: %d; gates shut at the closest tick: %s" % [
		SimConsts.CONTROL_RANGE, in_reach.size(), JSON.stringify(gates)])


## The opponent nearest the receiver at the strike: how near, and whether he
## stands ball-side of him -- nearer the passer -- and how far off the line.
static func _marker(ctx: SimContext, r: SimPlayer, from: Vector3) -> Dictionary:
	var best: SimPlayer = null
	for oid in ctx.opponent_ids(r.team):
		var o := ctx.players[oid]
		if o.on_pitch and not o.is_keeper and (best == null or o.dist_to(r.pos) < best.dist_to(r.pos)):
			best = o
	if best == null:
		return {}
	var line := SimConsts.horizontal(r.pos - from)
	var u := line.normalized() if line.length() > 0.1 else Vector3.RIGHT
	var rel := SimConsts.horizontal(best.pos - from)
	return {"d": best.dist_to(r.pos), "ball_side": rel.dot(u) < line.length(),
		"off_line": absf(rel.x * -u.z + rel.z * u.x), "errand": SimMovement.ERRAND_NAMES[best.errand]}
