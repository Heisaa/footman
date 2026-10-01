extends SceneTree
## Every pass the decision layer claims, played or forced, one CSV row each:
## what the model said, the world the moment it was chosen, and what became
## of the ball -- by the first touch after the strike, not only by the
## resolution `SimDuel._resolve_pass_outcome` files, which never sees a ball
## that goes out, is deflected, or is gathered by a keeper (24).
##
## `--explore P` plays a random pass off the list in a share P of decisions
## that have one (`SimDecision.debug_explore_pass`). Those rows (`explored` 1)
## are the model read against balls it did not choose: selection-free, so a
## term that under-prices a ball the engine never plays shows up there and
## nowhere else. The match is changed by it; that is the point, and it is an
## instrument run, never the football.
##
##   godot --headless --script res://tools/_pass_explore_probe.gd -- \
##       --seeds 3,7 --out FILE [--minutes 90] [--explore 0.3]
##
## `tools/_pass_explore_report.py FILE...` reads the rows: outcomes by kind,
## the calibration by bucket for played and explored balls, and which factor
## separated the balls that arrived. Beside FILE, `FILE.cuts.csv` has one row
## per opponent the lane charged on a ground ball: `SimPassModel.cut_chance`
## averaged over the struck ball, against whether he touched it (`passed` is
## the ball getting level with him untouched -- condition on it, or the men
## beyond an earlier interception read as misses). `ld_*` follows the
## opponent nearest the line through the flight: how near the ball came, and
## the contact rule's gates at that moment.


const TIMEOUT_TICKS := 600


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = [3]
	var out := "user://pass_explore.csv"
	var minutes := 90.0
	var explore := 0.0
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
			"--explore":
				explore = float(args[i + 1])
				i += 1
		i += 1
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_line(",".join(PackedStringArray(COLUMNS)))
	_cuts_file = FileAccess.open(out.get_basename() + ".cuts.csv", FileAccess.WRITE)
	_cuts_file.store_line("seed,tick,kind,explored,oid,cut,lat,along,speed,face,first,touched,arr,passed")
	SimDecisionTally.calib_logging = true
	SimDecision.debug_explore_pass = explore
	for sd in seeds:
		_run(int(sd), minutes, f)
	f.close()
	_cuts_file.close()
	quit()


## One row per opponent the lane model charged on a ground ball: what
## `SimPassModel.cut_chance` said about him, against whether he was the first
## to touch it.
var _cuts_file: FileAccess


const COLUMNS := [
	"seed", "tick", "explored", "share", "kind", "passer", "target", "first_time",
	"said", "space", "in_time", "lane", "control", "struck", "success", "gain", "score",
	"dist", "press", "lane_min", "lane_n1", "lane_n2", "lane_n4", "pt_opp", "rec_opp", "rec_run",
	"rec_speed", "face_dot", "rec_face_dot", "x_up", "delay",
	"ok", "resolved", "outcome", "first_team", "first_kind", "first_along", "first_lat",
	"first_pt_d", "first_is_target", "deflected", "flight_s", "rec_min_d", "rec_pt_at_arrival",
	"ball_pt_min", "strike_lat",
	"ld", "ld_min_d", "ld_arc", "ld_ready", "ld_can", "ld_rec", "ld_primary", "ld_speed", "ld_face",
	"ld_touched", "ld_lat_strike", "ld_near_ticks", "ld_height",
	"ld_errand", "ld_toward", "ball_dev",
	"ld_primary_share", "ld_t6", "rec_t6",
	"rec_primary_share", "drop_rec_d", "drop_opp_d", "drop_aim_d", "drop_rec_speed", "drop_t", "rec_errand_mid",
	"pt_byline", "pt_touch", "rec_speed_to_pt", "rec_along_at_arrival", "rec_lat_at_arrival", "ball_speed_at_aim",
	"redirect", "ball_speed", "ld_ranked", "sp_point", "sp_escape", "sp_run_on",
]


func _run(sd: int, minutes: float, f: FileAccess) -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = sd
	opts.minutes = minutes
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var seen_claims := 0
	var seen_ev := 0
	var waiting := {}   # passer -> claim not yet struck
	var flying: Array = []   # struck claims being followed
	while not m.finished:
		# The ball as the decision saw it: by the end of the tick a first-time
		# ball has already been struck.
		var ball_vel := ctx.ball.vel
		m.tick()
		while seen_claims < ctx.tallies.decision.calib_claims.size():
			var cl: Array = ctx.tallies.decision.calib_claims[seen_claims]
			seen_claims += 1
			waiting[int(cl[0])] = _snapshot(ctx, sd, cl, ball_vel)
		while seen_ev < ctx.telemetry.events.size():
			var e: Dictionary = ctx.telemetry.events[seen_ev]
			seen_ev += 1
			var ev := int(e["ev"])
			if ev == SimTelemetry.Ev.PASS_ATTEMPT:
				var p := int(e["p"])
				if waiting.has(p) and int(e.get("kind", -1)) == int(SimDecisionTally.PASS_TOUCH.get(int(waiting[p]["action"]), -2)):
					var c: Dictionary = waiting[p]
					waiting.erase(p)
					c["strike_tick"] = int(e["t"])
					c["strike_from"] = SimConsts.horizontal(e["from"])
					c["strike_to"] = SimConsts.horizontal(e["to"])
					flying.append(c)
				continue
			for c in flying:
				if c.has("done"):
					continue
				_follow(ctx, c, e)
		# A man who decided again without striking dropped his claim.
		for p in waiting.keys():
			if ctx.tick_index - int(waiting[p]["tick"]) > 120:
				waiting.erase(p)
		for c in flying:
			if c.has("done"):
				continue
			_track(ctx, c)
			if ctx.tick_index - int(c["strike_tick"]) > TIMEOUT_TICKS:
				c["done"] = "none"
		var keep: Array = []
		for c in flying:
			if c.has("done"):
				_write(f, c)
			else:
				keep.append(c)
		flying = keep
	var shots := 0
	var passes := 0
	var resolved := 0
	var completed := 0
	for e in ctx.telemetry.events:
		var ev := int(e["ev"])
		if ev == SimTelemetry.Ev.TOUCH and int(e.get("kind", -1)) == SimTelemetry.Touch.SHOT:
			shots += 1
		elif ev == SimTelemetry.Ev.PASS_ATTEMPT:
			passes += 1
		elif ev == SimTelemetry.Ev.PASS_OUTCOME:
			resolved += 1
			if bool(e.get("ok", false)):
				completed += 1
	print("MATCH %d claims %d goals %d shots %d passes %d resolved %d completed %d" % [sd, seen_claims,
		ctx.score[0] + ctx.score[1], shots, passes, resolved, completed])


func _follow(ctx: SimContext, c: Dictionary, e: Dictionary) -> void:
	var ev := int(e["ev"])
	var passer := int(c["passer"])
	var team := int(c["team"])
	match ev:
		SimTelemetry.Ev.PASS_OUTCOME:
			if int(e["p"]) == passer:
				c["ok"] = 1 if bool(e.get("ok", false)) else 0
		SimTelemetry.Ev.TOUCH:
			var p := int(e["p"])
			var kind := int(e.get("kind", -1))
			# The strike's own touch.
			if p == passer and int(e["t"]) <= int(c["strike_tick"]) + 1:
				return
			if not c.has("touchers"):
				c["touchers"] = {}
			c["touchers"][p] = true
			if kind == SimTelemetry.Touch.DEFLECTION:
				c["deflected"] = int(c.get("deflected", 0)) + 1
				if not c.has("first_team"):
					_first(ctx, c, e)
				return
			_first(ctx, c, e)
			var tteam := int(e.get("team", -1))
			var keeper := kind == SimTelemetry.Touch.KEEPER_CATCH or kind == SimTelemetry.Touch.KEEPER_PARRY
			if tteam == team:
				c["done"] = "target" if p == int(c["target"]) else "mate"
			elif keeper:
				c["done"] = "keeper"
			else:
				c["done"] = "theirs"
			c["settle_kind"] = kind
		SimTelemetry.Ev.SET_PIECE:
			c["done"] = "out_ours" if int(e.get("team", -1)) == team else "out_theirs"
		SimTelemetry.Ev.OFFSIDE:
			c["done"] = "offside"
		SimTelemetry.Ev.FOUL:
			c["done"] = "foul"
		SimTelemetry.Ev.GOAL:
			c["done"] = "goal"


## Where the first touch after the strike was, against the line and the point.
func _first(ctx: SimContext, c: Dictionary, e: Dictionary) -> void:
	c["first_team"] = int(e.get("team", -1))
	c["first_id"] = int(e["p"])
	if int(e["p"]) == int(c["ld"]):
		c["ld_touched"] = 1
	c["first_kind"] = int(e.get("kind", -1))
	c["first_is_target"] = 1 if int(e["p"]) == int(c["target"]) else 0
	c["flight_s"] = float(int(e["t"]) - int(c["strike_tick"])) / 60.0
	var at := SimConsts.horizontal(ctx.ball.pos)
	if e.has("from"):
		at = SimConsts.horizontal(e["from"])
	var sf: Vector3 = c["strike_from"]
	var st: Vector3 = c["strike_to"]
	var line := st - sf
	var l := maxf(line.length(), 0.1)
	var dir := line / l
	var rel := at - sf
	c["first_along"] = rel.dot(dir) / l
	c["first_lat"] = absf(rel.x * -dir.z + rel.z * dir.x)
	c["first_pt_d"] = at.distance_to(st)


## The man it was for against the ball, every tick of the flight; and the
## opponent nearest the line when it was chosen, with the contact rule's gates
## at the moment the ball came nearest him.
func _track(ctx: SimContext, c: Dictionary) -> void:
	# Each charged defender: did the ball get level with him untouched?
	var sfa: Vector3 = c["strike_from"]
	var lna: Vector3 = c["strike_to"] - sfa
	if lna.length() > 0.5:
		var bal := (SimConsts.horizontal(ctx.ball.pos) - sfa).dot(lna.normalized()) / lna.length()
		for cu in c["cuts"]:
			if cu.size() == 6 and bal >= float(cu[3]):
				cu.append(1)
	var ld := int(c["ld"])
	if ld >= 0:
		var o := ctx.players[ld]
		var ball := ctx.ball
		var dd := SimConsts.horizontal(o.pos).distance_to(SimConsts.horizontal(ball.pos))
		if not c.has("ld_lat_strike"):
			var sf: Vector3 = c["strike_from"]
			var line: Vector3 = c["strike_to"] - sf
			if line.length() > 0.1:
				var dir := line.normalized()
				var rel := SimConsts.horizontal(o.pos) - sf
				c["ld_lat_strike"] = absf(rel.x * -dir.z + rel.z * dir.x)
		c["ld_ticks"] = int(c.get("ld_ticks", 0)) + 1
		if ctx.chase_role.size() > ld and ctx.chase_role[ld] == SimMovement.CHASE_PRIMARY:
			c["ld_prim_ticks"] = int(c.get("ld_prim_ticks", 0)) + 1
		# Read a few ticks after the strike: the assignment at the strike tick
		# still predates the ball leaving the foot.
		if ctx.tick_index - int(c["strike_tick"]) == 6:
			c["ld_t6"] = ctx.chase_time[ld]
			var tgt := int(c["target"])
			if tgt >= 0:
				c["rec_t6"] = ctx.chase_time[tgt]
			# Was he among the men the chase ranked at all
			# (`SimChase.CHASE_CANDIDATES`, nearest the forecast first)?
			c["ld_ranked"] = 1 if not is_inf(ctx.chase_time[ld]) else 0
		if dd <= SimConsts.CONTROL_RANGE:
			c["ld_near_ticks"] = int(c.get("ld_near_ticks", 0)) + 1
		if dd < float(c.get("ld_min_d", INF)):
			c["ld_min_d"] = dd
			c["ld_arc"] = 1 if SimDuel.in_reach_arc(o, ball.pos) else 0
			# `ball_news_age` stamps `ball_seen_tick`; asking must not move it.
			var seen_tick := o.ball_seen_tick
			c["ld_ready"] = 1 if SimDuel._ready_for(ctx, o) else 0
			o.ball_seen_tick = seen_tick
			c["ld_can"] = 1 if o.can_touch() else 0
			c["ld_rec"] = 1 if o.recovery_ticks > 0 else 0
			c["ld_primary"] = 1 if ctx.chase_role.size() > ld and ctx.chase_role[ld] == SimMovement.CHASE_PRIMARY else 0
			c["ld_speed"] = SimConsts.horizontal(o.vel).length()
			var to_b := SimConsts.horizontal(ball.pos - o.pos)
			var fc := SimConsts.horizontal(o.heading_dir())
			c["ld_face"] = fc.normalized().dot(to_b.normalized()) if to_b.length() > 0.05 and fc.length() > 1e-3 else 1.0
			c["ld_height"] = ball.pos.y
			c["ld_errand"] = o.errand
			# His pace toward the ball's own line where it passes him, and the
			# ball's miss of the aimed line there.
			var bvh := SimConsts.horizontal(ball.vel)
			if bvh.length() > 0.3:
				var nrm := Vector3(-bvh.z, 0.0, bvh.x).normalized()
				var off := (SimConsts.horizontal(o.pos) - SimConsts.horizontal(ball.pos)).dot(nrm)
				c["ld_toward"] = -signf(off) * SimConsts.horizontal(o.vel).dot(nrm)
			var sf2: Vector3 = c["strike_from"]
			var ln: Vector3 = c["strike_to"] - sf2
			if ln.length() > 0.5:
				var dd2 := ln.normalized()
				var rb := SimConsts.horizontal(ball.pos) - sf2
				c["ball_dev"] = absf(rb.x * -dd2.z + rb.z * dd2.x)
	var t := int(c["target"])
	if t < 0:
		return
	var r := ctx.players[t]
	var ball := ctx.ball
	c["rec_ticks"] = int(c.get("rec_ticks", 0)) + 1
	if ctx.chase_role.size() > t and ctx.chase_role[t] == SimMovement.CHASE_PRIMARY:
		c["rec_prim"] = int(c.get("rec_prim", 0)) + 1
	if int(c["rec_ticks"]) == 30:
		c["rec_errand_mid"] = r.errand
	# The drop: the first tick a ball that has been up comes below knee height.
	if ball.pos.y > 1.5:
		c["was_up"] = true
	elif c.has("was_up") and not c.has("drop_rec_d") and ball.pos.y < 0.5:
		var bp := SimConsts.horizontal(ball.pos)
		c["drop_rec_d"] = SimConsts.horizontal(r.pos).distance_to(bp)
		c["drop_aim_d"] = bp.distance_to(c["strike_to"])
		c["drop_rec_speed"] = SimConsts.horizontal(r.vel).length()
		c["drop_t"] = float(ctx.tick_index - int(c["strike_tick"])) / 60.0
		var od := 99.0
		for oid in ctx.opponent_ids(r.team):
			if ctx.players[oid].on_pitch:
				od = minf(od, SimConsts.horizontal(ctx.players[oid].pos).distance_to(bp))
		c["drop_opp_d"] = od
	var d := SimConsts.horizontal(r.pos).distance_to(SimConsts.horizontal(ball.pos))
	if d < float(c.get("rec_min_d", INF)):
		c["rec_min_d"] = d
	var aim: Vector3 = c["strike_to"]
	var bd := SimConsts.horizontal(ball.pos).distance_to(aim)
	if bd < float(c.get("ball_pt_min", INF)):
		c["ball_pt_min"] = bd
		c["rec_pt_at_arrival"] = SimConsts.horizontal(r.pos).distance_to(aim)
		# Signed along the pass: positive is the runner past the aim point.
		var ln2: Vector3 = aim - c["strike_from"]
		if ln2.length() > 0.5:
			var u2 := ln2.normalized()
			var rr := SimConsts.horizontal(r.pos) - aim
			c["rec_along_at_arrival"] = rr.dot(u2)
			c["rec_lat_at_arrival"] = absf(rr.x * -u2.z + rr.z * u2.x)
		c["ball_speed_at_aim"] = SimConsts.horizontal(ball.vel).length()
	if not c.has("strike_lat"):
		var bv := SimConsts.horizontal(ball.vel)
		var line: Vector3 = aim - c["strike_from"]
		if bv.length() > 0.5 and line.length() > 0.5:
			var a := line.normalized()
			var b := bv.normalized()
			c["strike_lat"] = line.length() * absf(a.x * b.z - a.z * b.x)


func _kind_name(cand: Dictionary, action: int) -> String:
	match action:
		SimDecision.Action.GROUND_PASS:
			if cand.get("pullback", false):
				return "pullback"
			return "driven" if cand.get("driven", false) else "ground"
		SimDecision.Action.LOFTED_PASS:
			return "lofted"
		SimDecision.Action.THROUGH_BALL:
			return "through"
		SimDecision.Action.CROSS:
			return "cross"
	return "other"


func _snapshot(ctx: SimContext, sd: int, cl: Array, ball_vel: Vector3) -> Dictionary:
	var passer := ctx.players[int(cl[0])]
	var action := int(cl[1])
	var target := int(cl[2])
	var point := SimConsts.horizontal(cl[3])
	var cand: Dictionary = cl[4]
	var parts: PackedFloat32Array = cl[5]
	var said := 1.0
	for v in parts:
		said *= v
	var from := SimConsts.horizontal(ctx.ball.pos)
	var line := point - from
	var length := maxf(line.length(), 0.1)
	var dir := line / length
	var press := 99.0
	var lane_min := 99.0
	var n1 := 0
	var n2 := 0
	var n4 := 0
	var pt_opp := 99.0
	var rec_opp := 99.0
	var rec_pos := point
	var rec_speed := 0.0
	var rec_face := 0.0
	var ld := -1
	if target >= 0:
		var r := ctx.players[target]
		rec_pos = SimConsts.horizontal(r.pos)
		rec_speed = SimConsts.horizontal(r.vel).length()
		var to_ball := from - rec_pos
		if to_ball.length() > 0.1:
			rec_face = SimConsts.horizontal(r.heading_dir()).normalized().dot(to_ball.normalized())
	for oid in ctx.opponent_ids(passer.team):
		var o := ctx.players[oid]
		if not o.on_pitch:
			continue
		var at := SimConsts.horizontal(o.pos)
		press = minf(press, at.distance_to(from))
		pt_opp = minf(pt_opp, at.distance_to(point))
		rec_opp = minf(rec_opp, at.distance_to(rec_pos))
		var rel := at - from
		var along := rel.dot(dir)
		var lat := absf(rel.x * -dir.z + rel.z * dir.x)
		if along > 0.5 and along < length - 1.0:
			if lat < lane_min:
				ld = oid
			lane_min = minf(lane_min, lat)
			if lat < 1.0:
				n1 += 1
			if lat < 2.0:
				n2 += 1
			if lat < 4.0:
				n4 += 1
	var cuts: Array = []
	if action == SimDecision.Action.GROUND_PASS and cand.has("pace"):
		var driven := bool(cand.get("driven", false))
		var speed := ctx.ballistics.ground_pass_speed(length, float(cand["pace"]), ctx.env)
		var travel := ctx.ballistics.ground_travel_time(length, speed, ctx.env)
		var windup := SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, length,
			1.0 if driven else 0.0, bool(cand.get("first_time", false)))
		var tail: float = SimPassModel.FEET_TAIL if rec_pos.distance_to(point) <= 2.0 else SimPassModel.LANE_TAIL
		var journey: float = maxf(length - tail, length * 0.5)
		for oid in ctx.opponent_ids(passer.team):
			var o := ctx.players[oid]
			if not o.on_pitch:
				continue
			# Averaged over the struck ball, as `lane_survival` prices it.
			var sig := SimStrikeModel.aim_sigma(ctx, passer, passer.attrs.passing, length,
				SimStrikeModel.GROUND_AIM_BASE, SimStrikeModel.faced_line(passer, dir, windup))
			var cut := 0.0
			for k in SimPassModel.STRUCK_NODES.size():
				cut += float(SimPassModel.STRUCK_WEIGHTS[k]) * SimPassModel.cut_chance(ctx, passer, o, o.pos,
					ctx.ball.pos, dir.rotated(Vector3.UP, sig * float(SimPassModel.STRUCK_NODES[k])), length,
					journey, travel, 0.0, speed)
			if cut > 0.01:
				var rel := SimConsts.horizontal(o.pos) - from
				var fc := SimConsts.horizontal(o.heading_dir())
				cuts.append([oid, cut, absf(rel.x * -dir.z + rel.z * dir.x), rel.dot(dir) / length,
					SimConsts.horizontal(o.vel).length(), fc.normalized().dot(-dir) if fc.length() > 1e-3 else 0.0])
	# The pieces of `space` for a ground ball, asked again a tick later: the
	# contest at the point, the marker at the receiver's feet on the ball's
	# flight capped at 1.8 s (a piece `pass_success` no longer charges, kept to
	# compare against), and the ball running on past a late man.
	var sp := [-1.0, -1.0, -1.0]
	if action == SimDecision.Action.GROUND_PASS and cand.has("pace") and target >= 0:
		var r := ctx.players[target]
		var sp_speed := ctx.ballistics.ground_pass_speed(length, float(cand["pace"]), ctx.env)
		var sp_travel := ctx.ballistics.ground_travel_time(length, sp_speed, ctx.env)
		var sp_windup := SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, length,
			1.0 if bool(cand.get("driven", false)) else 0.0, bool(cand.get("first_time", false)))
		var bt := sp_travel + sp_windup
		var into := rec_pos.distance_to(point) > 2.0
		sp[0] = ctx.value.control_at_pass(ctx, point, passer.team, bt, target, passer.id, into)
		if into:
			sp[1] = ctx.value.control_at_pass(ctx, r.pos, passer.team, minf(bt, 1.8),
				target, passer.id, false)
			sp[2] = SimPassModel.run_on(ctx, passer, from, point, bt, r, minf(sp[0], sp[1]))
	var face := SimConsts.horizontal(passer.heading_dir())
	var face_dot := face.normalized().dot(dir) if face.length() > 1e-3 else 1.0
	return {
		"seed": sd, "tick": ctx.tick_index, "explored": 1 if bool(cl[6]) else 0, "share": float(cl[7]),
		"kind": _kind_name(cand, action), "action": action, "passer": passer.id, "target": target, "team": passer.team,
		"first_time": 1 if cand.get("first_time", false) else 0,
		"said": said, "parts": parts, "success": float(cand.get("success", 0.0)),
		"gain": float(cand.get("gain", 0.0)), "score": float(cand.get("score", 0.0)),
		"dist": length, "press": press, "lane_min": lane_min, "n1": n1, "n2": n2, "n4": n4,
		"pt_opp": pt_opp, "rec_opp": rec_opp, "rec_run": rec_pos.distance_to(point),
		"rec_speed": rec_speed, "face_dot": face_dot, "rec_face_dot": rec_face,
		"x_up": (point.x - from.x) * ctx.pitch.attack_dir(passer.team),
		"point": point, "ld": ld, "cuts": cuts,
		"pt_byline": ctx.pitch.half_length - absf(point.x), "pt_touch": ctx.pitch.half_width - absf(point.z),
		# How far a first-time ball turns the ball arriving: 0 is played back
		# the way it came, 1 turned through `SimTouch.REDIRECT_ARC` or more --
		# the share `SimTouch.first_time_aim` is interpolated over.
		"sp": sp,
		"redirect": SimTouch.redirect_share(ball_vel, point - from),
		"ball_speed": SimConsts.horizontal(ball_vel).length(),
		"rec_speed_to_pt": SimConsts.horizontal(ctx.players[target].vel).dot((point - rec_pos).normalized()) if target >= 0 and rec_pos.distance_to(point) > 0.1 else 0.0,
	}


func _write(f: FileAccess, c: Dictionary) -> void:
	var parts: PackedFloat32Array = c["parts"]
	var row := [c["seed"], c["tick"], c["explored"], c["share"], c["kind"], c["passer"], c["target"],
		c["first_time"], c["said"], parts[0], parts[1], parts[2], parts[3], parts[4],
		c["success"], c["gain"], c["score"], c["dist"], c["press"], c["lane_min"], c["n1"], c["n2"],
		c["n4"], c["pt_opp"], c["rec_opp"], c["rec_run"], c["rec_speed"], c["face_dot"],
		c["rec_face_dot"], c["x_up"], int(c["strike_tick"]) - int(c["tick"]),
		int(c.get("ok", -1)), 1 if c.has("ok") else 0, c["done"], int(c.get("first_team", -1)),
		int(c.get("first_kind", -1)), float(c.get("first_along", -1.0)), float(c.get("first_lat", -1.0)),
		float(c.get("first_pt_d", -1.0)), int(c.get("first_is_target", -1)), int(c.get("deflected", 0)),
		float(c.get("flight_s", -1.0)), float(c.get("rec_min_d", -1.0)),
		float(c.get("rec_pt_at_arrival", -1.0)), float(c.get("ball_pt_min", -1.0)),
		float(c.get("strike_lat", -1.0)),
		c["ld"], float(c.get("ld_min_d", -1.0)), int(c.get("ld_arc", -1)), int(c.get("ld_ready", -1)),
		int(c.get("ld_can", -1)), int(c.get("ld_rec", -1)), int(c.get("ld_primary", -1)),
		float(c.get("ld_speed", -1.0)), float(c.get("ld_face", -2.0)), int(c.get("ld_touched", 0)),
		float(c.get("ld_lat_strike", -1.0)), int(c.get("ld_near_ticks", 0)), float(c.get("ld_height", -1.0)),
		int(c.get("ld_errand", -1)), float(c.get("ld_toward", -99.0)), float(c.get("ball_dev", -1.0)),
		float(c.get("ld_prim_ticks", 0)) / maxf(float(c.get("ld_ticks", 0)), 1.0),
		float(c.get("ld_t6", -1.0)), float(c.get("rec_t6", -1.0)),
		float(c.get("rec_prim", 0)) / maxf(float(c.get("rec_ticks", 0)), 1.0),
		float(c.get("drop_rec_d", -1.0)), float(c.get("drop_opp_d", -1.0)), float(c.get("drop_aim_d", -1.0)),
		float(c.get("drop_rec_speed", -1.0)), float(c.get("drop_t", -1.0)), int(c.get("rec_errand_mid", -1)),
		c["pt_byline"], c["pt_touch"], c["rec_speed_to_pt"], float(c.get("rec_along_at_arrival", -99.0)),
		float(c.get("rec_lat_at_arrival", -1.0)), float(c.get("ball_speed_at_aim", -1.0)),
		c["redirect"], c["ball_speed"], int(c.get("ld_ranked", -1)),
		float(c["sp"][0]), float(c["sp"][1]), float(c["sp"][2])]
	var touchers: Dictionary = c.get("touchers", {})
	for cu in c["cuts"]:
		_cuts_file.store_line("%d,%d,%s,%d,%d,%.4f,%.3f,%.3f,%.2f,%.2f,%d,%d,%s,%d" % [c["seed"], c["tick"], c["kind"],
			c["explored"], cu[0], cu[1], cu[2], cu[3], cu[4], cu[5], 1 if int(c.get("first_id", -1)) == int(cu[0]) else 0,
			1 if touchers.has(int(cu[0])) else 0, c["done"], 1 if cu.size() > 6 else 0])
	var cells := PackedStringArray()
	for v in row:
		if v is float:
			cells.append("%.4f" % v if not is_inf(v) else "99")
		else:
			cells.append(str(v))
	f.store_line(",".join(cells))
