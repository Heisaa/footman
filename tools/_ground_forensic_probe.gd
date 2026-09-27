extends SceneTree
## Every played ground pass, one row each: what the model said, the world the
## moment the ball was chosen, the strike, and who touched it next. Written as
## CSV for analysis outside the engine (24).
##
##   godot --headless --script res://tools/_ground_forensic_probe.gd -- \
##       --seeds 3,7 --out FILE [--minutes 90]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = [3]
	var out := "user://ground_forensic.csv"
	var minutes := 90.0
	var i := 0
	while i < args.size():
		match args[i]:
			"--seeds":
				seeds = []
				for s in args[i + 1].split(","):
					seeds.append(int(s))
				i += 1
			"--out":
				out = args[i + 1]
				i += 1
			"--minutes":
				minutes = float(args[i + 1])
				i += 1
		i += 1
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_line(",".join(PackedStringArray([
		"seed", "tick", "passer", "target", "said", "space", "in_time", "lane", "struck",
		"dist", "press", "rec_opp", "pt_opp", "lane_min", "lane_n2", "rec_speed", "rec_run",
		"delay", "aim_err", "struck_target", "ok", "resolved_ticks", "toucher", "toucher_is_target",
		"lost_along", "tk_lane_lat", "tk_lane_along", "tk_pt_dist", "tk_rank_lane", "tk_rank_pt",
		"ball_speed_at_touch", "tk_moved", "rec_min_d", "rec_reach_ticks", "rec_arc_ticks",
		"rec_ready_ticks", "rec_min_ball_speed", "rec_min_face_dot", "rec_min_speed", "rec_min_ball_dir_dot",
		"ball_pt_min", "rec_pt_at_ball", "ball_speed_at_pt", "rec_pt_at_strike", "rec_aim_lat",
		"strike_lat", "rec_line_lat", "rec_meet_d",
		"arrive_margin", "rec_v_to_pt", "rec_v_perp_pt", "primary_share", "flight_est", "other_primary", "other_is_passer", "rec_rank_time", "no_primary",
		"m_meet", "m_beyond", "m_at_point", "m_margin"])))
	for sd in seeds:
		_run(int(sd), minutes, f)
	f.close()
	# Every kind's calibration, pooled, as `n said got` per kind: one line a
	# kind, summed across workers by whoever reads them.
	for kind in [SimDecision.Action.GROUND_PASS, SimDecision.Action.LOFTED_PASS,
			SimDecision.Action.THROUGH_BALL, SimDecision.Action.CROSS]:
		var nb := SimDecision.CALIB_BUCKETS.size() + 1
		var line := "CALIB %s" % SimDecision.Action.keys()[kind]
		for b in nb:
			var base: int = (kind * nb + b) * SimDecision.CAL_SLOTS
			line += " %d %.3f %d" % [int(_calib[base + SimDecision.CAL_N]),
				_calib[base + SimDecision.CAL_SAID], int(_calib[base + SimDecision.CAL_OK])]
		print(line)
	quit()


var _calib := PackedFloat32Array()


func _run(sd: int, minutes: float, f: FileAccess) -> void:
	SimDecision.calib_logging = true
	SimDecision.calib_claims = []
	var opts := SimRunner.Options.new()
	opts.seed_value = sd
	opts.minutes = minutes
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var seen_claims := 0
	var open := {}   # passer -> the claim in flight
	var seen_ev := 0
	while not m.finished:
		m.tick()
		# Claims first: a ball chosen and struck in the same tick is filed in
		# that order. A man with a ball in flight is not choosing another.
		while seen_claims < SimDecision.calib_claims.size():
			var cl: Array = SimDecision.calib_claims[seen_claims]
			seen_claims += 1
			if int(cl[1]) != SimDecision.Action.GROUND_PASS:
				open.erase(int(cl[0]))
				continue
			open[int(cl[0])] = _snapshot(ctx, cl)
		while seen_ev < ctx.telemetry.events.size():
			var e: Dictionary = ctx.telemetry.events[seen_ev]
			seen_ev += 1
			var ev := int(e["ev"])
			if ev == SimTelemetry.Ev.PASS_ATTEMPT:
				var p := int(e["p"])
				if open.has(p) and not open[p].has("strike_tick"):
					var c: Dictionary = open[p]
					if int(e.get("kind", -1)) != SimTelemetry.Touch.GROUND_PASS:
						open.erase(p)
						continue
					c["strike_tick"] = int(e["t"]) if e.has("t") else ctx.tick_index
					c["strike_from"] = e["from"]
					c["strike_to"] = e["to"]
					c["struck_target"] = int(e.get("target", -1))
			elif ev == SimTelemetry.Ev.PASS_OUTCOME:
				var p := int(e["p"])
				if not open.has(p) or not open[p].has("strike_tick"):
					continue
				if int(e.get("kind", -1)) != SimTelemetry.Touch.GROUND_PASS:
					continue
				var c: Dictionary = open[p]
				open.erase(p)
				_write(f, sd, ctx, c, e)
		for p in open:
			if open[p].has("strike_tick"):
				_track(ctx, open[p])
	var shots := 0
	var passes := 0
	for e in ctx.telemetry.events:
		if int(e["ev"]) == SimTelemetry.Ev.TOUCH and int(e.get("kind", -1)) == SimTelemetry.Touch.SHOT:
			shots += 1
		elif int(e["ev"]) == SimTelemetry.Ev.PASS_ATTEMPT:
			passes += 1
	print("MATCH %d goals %d shots %d passes %d" % [sd, ctx.score[0] + ctx.score[1], shots, passes])
	if _calib.size() != SimDecision.calib.size():
		_calib.resize(SimDecision.calib.size())
	for k in _calib.size():
		_calib[k] += SimDecision.calib[k]


## The man the ball is for, against the ball, every tick of the flight: how
## near it came to him, and on how many ticks each of the contact rule's gates
## was open.
func _track(ctx: SimContext, c: Dictionary) -> void:
	var t := int(c["target"])
	if t < 0:
		return
	var r := ctx.players[t]
	var ball := ctx.ball
	var d := r.dist_to(ball.pos)
	if d < float(c.get("min_d", INF)):
		c["min_d"] = d
		c["meet_d"] = SimConsts.horizontal(ball.pos).distance_to(SimConsts.horizontal(c["strike_to"]))
		c["min_ball_speed"] = SimConsts.horizontal(ball.vel).length()
		c["min_speed"] = SimConsts.horizontal(r.vel).length()
		var to_ball := SimConsts.horizontal(ball.pos - r.pos)
		var face := SimConsts.horizontal(r.heading_dir())
		c["min_face_dot"] = face.normalized().dot(to_ball.normalized()) if to_ball.length() > 0.05 and face.length() > 1e-3 else 1.0
		var bv := SimConsts.horizontal(ball.vel)
		var rv := SimConsts.horizontal(r.vel)
		c["min_dir_dot"] = bv.normalized().dot(rv.normalized()) if bv.length() > 0.1 and rv.length() > 0.3 else 0.0
	# The ball against the point it was aimed at, and where he was when it
	# got there: the two halves of a ball to feet that nobody met.
	var aim: Vector3 = SimConsts.horizontal(c["strike_to"])
	var bd := SimConsts.horizontal(ball.pos).distance_to(aim)
	var from: Vector3 = SimConsts.horizontal(c["strike_from"])
	var aim_line := aim - from
	if not c.has("rec_pt_at_strike"):
		c["rec_pt_at_strike"] = SimConsts.horizontal(r.pos).distance_to(aim)
		# The strike's own error: how far off the aimed line its first
		# direction would put it at the aim point's distance.
		var bv0 := SimConsts.horizontal(ball.vel)
		# Could he be at the point when the ball is, and which way was he
		# running relative to it.
		var flight := ctx.ballistics.ground_travel_time(aim_line.length(), bv0.length(), ctx.env) \
			if bv0.length() > 0.5 else 0.0
		c["flight_est"] = flight
		c["arrive_margin"] = flight - SimValueField.time_to_arrive(r, aim, r.reaction)
		var to_pt := aim - SimConsts.horizontal(r.pos)
		if to_pt.length() > 0.1:
			var u := to_pt.normalized()
			var rv0 := SimConsts.horizontal(r.vel)
			c["v_to_pt"] = rv0.dot(u)
			c["v_perp_pt"] = absf(rv0.x * -u.z + rv0.z * u.x)
		if bv0.length() > 0.5 and aim_line.length() > 0.5:
			var a := aim_line.normalized()
			var b := bv0.normalized()
			c["strike_lat"] = aim_line.length() * absf(a.x * b.z - a.z * b.x)
	if bd < float(c.get("ball_pt_min", INF)):
		c["ball_pt_min"] = bd
		c["rec_pt_at_ball"] = SimConsts.horizontal(r.pos).distance_to(aim)
		c["ball_speed_at_pt"] = SimConsts.horizontal(ball.vel).length()
		if aim_line.length() > 0.5:
			var a2 := aim_line.normalized()
			var relr := SimConsts.horizontal(r.pos) - from
			c["rec_line_lat"] = absf(relr.x * -a2.z + relr.z * a2.x)
		# His offset from the ball's actual line there, across it.
		var bv := SimConsts.horizontal(ball.vel)
		if bv.length() > 0.1:
			var n := bv.normalized()
			var rel := SimConsts.horizontal(r.pos - ball.pos)
			c["rec_aim_lat"] = absf(rel.x * -n.z + rel.z * n.x)
	c["flight_ticks"] = int(c.get("flight_ticks", 0)) + 1
	if SimMovement._chase_role.size() > t and SimMovement._chase_role[t] == SimMovement.CHASE_PRIMARY:
		c["primary"] = int(c.get("primary", 0)) + 1
	elif SimMovement._chase_role.size() > t:
		# Who went instead, and how his time to the ball stood against the
		# receiver's.
		var other := -1
		for pid in ctx.team_players[r.team]:
			if SimMovement._chase_role[pid] == SimMovement.CHASE_PRIMARY:
				other = pid
		if other < 0:
			c["no_primary"] = int(c.get("no_primary", 0)) + 1
		else:
			c["other_primary"] = int(c.get("other_primary", 0)) + 1
			if other == int(c["passer"]):
				c["other_is_passer"] = int(c.get("other_is_passer", 0)) + 1
			if SimMovement._chase_time[t] < INF and SimMovement._chase_time[other] < INF:
				c["rank_time"] = float(c.get("rank_time", 0.0)) + SimMovement._chase_time[t] - SimMovement._chase_time[other]
				c["rank_n"] = int(c.get("rank_n", 0)) + 1
	if d <= SimConsts.CONTROL_RANGE:
		c["reach"] = int(c.get("reach", 0)) + 1
		if SimDuel.in_reach_arc(r, ball.pos):
			c["arc"] = int(c.get("arc", 0)) + 1
			if r.can_touch() and r.strike_at < 0:
				c["ready"] = int(c.get("ready", 0)) + 1


func _snapshot(ctx: SimContext, cl: Array) -> Dictionary:
	var passer := ctx.players[int(cl[0])]
	var target := int(cl[2])
	var point: Vector3 = cl[3]
	var parts := []
	for k in SimDecision.PARTS:
		parts.append(SimDecision._flight[passer.id * SimDecision.PARTS + k])
	var pos := {}
	var vel := {}
	for p in ctx.players:
		pos[p.id] = p.pos
		vel[p.id] = p.vel
	# The run-on term's pieces, recomputed as the model would have for this
	# ball: its flight, his race to the point, and the contest past it.
	var m := {}
	if target >= 0:
		var r := ctx.players[target]
		var from := ctx.ball.pos
		var dist := SimConsts.horizontal_length(point - from)
		var pace := SimDecision.arrival_pace(ctx, dist, passer.team)
		var travel := ctx.ballistics.ground_travel_time(dist, ctx.ballistics.ground_pass_speed(dist, pace, ctx.env), ctx.env)
		var bt := travel + SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, dist, 0.0, false)
		m["margin"] = bt - SimValueField.time_to_arrive(r, point, r.reaction)
		m["meet"] = SimDecision._in_time(m["margin"], SimConsts.horizontal_length(point - r.pos))
		var at := ctx.value.control_at_pass(ctx, point, passer.team, bt, r.id, passer.id, true)
		m["at"] = at
		var line := SimConsts.horizontal(point - from)
		if line.length_squared() > 1e-6:
			var past := SimDecision._keep_in_play(ctx, point + line.normalized() * pace * SimDecision.RUN_ON)
			m["beyond"] = ctx.value.control_at_time(ctx, past, passer.team, bt + SimDecision.RUN_ON, passer.id)
	return {
		"m": m,
		"tick": ctx.tick_index, "passer": passer.id, "target": target, "point": point,
		"from": ctx.ball.ground_pos(), "parts": parts, "pos": pos, "vel": vel, "team": passer.team,
	}


func _write(f: FileAccess, sd: int, ctx: SimContext, c: Dictionary, e: Dictionary) -> void:
	var parts: Array = c["parts"]
	var said := 1.0
	for v in parts:
		said *= float(v)
	var from: Vector3 = SimConsts.horizontal(c["from"])
	var point: Vector3 = SimConsts.horizontal(c["point"])
	var line := point - from
	var length := maxf(line.length(), 0.1)
	var dir := line / length
	var pos: Dictionary = c["pos"]
	var team := int(c["team"])
	var press := INF
	var rec_opp := INF
	var pt_opp := INF
	var lane_min := INF
	var lane_n2 := 0
	var target := int(c["target"])
	var rec_pos: Vector3 = SimConsts.horizontal(pos[target]) if target >= 0 else point
	# Every opponent's place against the lane and the point, for ranking the
	# man who took it among the men who could have.
	var lane_d := {}
	var pt_d := {}
	for pid in pos:
		var p := ctx.players[pid]
		if p.team == team or not p.on_pitch:
			continue
		var at: Vector3 = SimConsts.horizontal(pos[pid])
		press = minf(press, at.distance_to(from))
		rec_opp = minf(rec_opp, at.distance_to(rec_pos))
		pt_opp = minf(pt_opp, at.distance_to(point))
		pt_d[pid] = at.distance_to(point)
		var rel := at - from
		var along := rel.dot(dir)
		var lat := absf(rel.x * -dir.z + rel.z * dir.x)
		if along > 0.5 and along < length - 1.0:
			lane_min = minf(lane_min, lat)
			lane_d[pid] = lat
			if lat < 2.0:
				lane_n2 += 1
	var rec_speed := 0.0
	var rec_run := 0.0
	if target >= 0:
		rec_speed = SimConsts.horizontal(c["vel"][target]).length()
		rec_run = rec_pos.distance_to(point)
	var delay := int(c["strike_tick"]) - int(c["tick"])
	var aim_err := SimConsts.horizontal(c["strike_to"]).distance_to(point)
	var ok := bool(e.get("ok", false))
	var toucher := int(e.get("receiver", -1))
	var lost_along := -1.0
	var tk_lat := -1.0
	var tk_along := -1.0
	var tk_pt := -1.0
	var tk_rank_lane := -1
	var tk_rank_pt := -1
	var tk_moved := -1.0
	var ball_speed := ctx.ball.vel.length()
	if not ok and toucher >= 0 and pos.has(toucher):
		var sf: Vector3 = SimConsts.horizontal(c["strike_from"])
		var st: Vector3 = SimConsts.horizontal(c["strike_to"])
		var sl := st - sf
		if sl.length() > 1.0:
			lost_along = SimConsts.horizontal(ctx.ball.pos - sf).dot(sl) / sl.length_squared()
		var at: Vector3 = SimConsts.horizontal(pos[toucher])
		var rel := at - from
		tk_along = rel.dot(dir) / length
		tk_lat = absf(rel.x * -dir.z + rel.z * dir.x)
		tk_pt = at.distance_to(point)
		tk_rank_lane = _rank(lane_d, toucher)
		tk_rank_pt = _rank(pt_d, toucher)
		tk_moved = at.distance_to(SimConsts.horizontal(ctx.players[toucher].pos))
	var row := [sd, c["tick"], c["passer"], target, said, parts[SimDecision.PART_SPACE],
		parts[SimDecision.PART_IN_TIME], parts[SimDecision.PART_LANE], parts[SimDecision.PART_STRUCK],
		length, press, rec_opp, pt_opp, lane_min, lane_n2, rec_speed, rec_run,
		delay, aim_err, int(c["struck_target"]), int(ok), ctx.tick_index - int(c["strike_tick"]),
		toucher, int(toucher == target), lost_along, tk_lat, tk_along, tk_pt, tk_rank_lane, tk_rank_pt,
		ball_speed, tk_moved, float(c.get("min_d", 99.0)), int(c.get("reach", 0)), int(c.get("arc", 0)),
		int(c.get("ready", 0)), float(c.get("min_ball_speed", -1.0)), float(c.get("min_face_dot", -2.0)),
		float(c.get("min_speed", -1.0)), float(c.get("min_dir_dot", -2.0)),
		float(c.get("ball_pt_min", -1.0)), float(c.get("rec_pt_at_ball", -1.0)),
		float(c.get("ball_speed_at_pt", -1.0)), float(c.get("rec_pt_at_strike", -1.0)),
		float(c.get("rec_aim_lat", -1.0)), float(c.get("strike_lat", -1.0)),
		float(c.get("rec_line_lat", -1.0)), float(c.get("meet_d", -1.0)),
		float(c.get("arrive_margin", -99.0)), float(c.get("v_to_pt", -99.0)), float(c.get("v_perp_pt", -99.0)),
		float(c.get("primary", 0)) / maxf(float(c.get("flight_ticks", 0)), 1.0), float(c.get("flight_est", -1.0)),
		int(c.get("other_primary", 0)), int(c.get("other_is_passer", 0)),
		float(c.get("rank_time", 0.0)) / maxf(float(c.get("rank_n", 0)), 1.0), int(c.get("no_primary", 0)),
		float(c["m"].get("meet", -1.0)), float(c["m"].get("beyond", -1.0)), float(c["m"].get("at", -1.0)),
		float(c["m"].get("margin", -99.0))]
	var cells := PackedStringArray()
	for v in row:
		if v is float:
			cells.append("%.4f" % v if not is_inf(v) else "99")
		else:
			cells.append(str(v))
	f.store_line(",".join(cells))


## 0 is the nearest; -1 if he was not in the table (not in the lane, say).
func _rank(d: Dictionary, pid: int) -> int:
	if not d.has(pid):
		return -1
	var mine: float = d[pid]
	var r := 0
	for k in d:
		if float(d[k]) < mine:
			r += 1
	return r
