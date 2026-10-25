extends SceneTree
## The lane, set: one passer with the ball, the man it is for, one defender
## near the line, nobody else but the keepers. The passer plays the ground
## ball the engine offers him to that man -- its price recorded off the
## candidate -- and the drill runs until somebody else touches it. Price
## against what happened, per geometry, and how the lost ones went.
##
##   godot --headless --script res://tools/_lane_drill.gd -- [--trials 30] [--att 1.0] [--def 0.6]
##       [--lengths 10,15,20] [--along 0.3,0.5,0.7] [--off 0.5,1,2,3,4] [--facing passer|receiver|across]
##       [--moving 0] [--exp Class.var=v,...] [--rows] [--def-set positioning=0.3,...]
##
## `--moving S` starts the defender walking into the lane at S m/s.

var _att := 1.0
var _def := 0.6
## `--def-set positioning=0.3,...`: the defender's attributes, after `--def`.
var _def_sets := {}
var _facing := "passer"
var _moving := 0.0
var _rows := false
var _parts_once := false
var _heights: Array = []
var _why := false
var _settle := 0.0
var _random := 0
var _replays := 0
var _feat := {}
var _reseed := -1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var trials := 30
	var lengths := [10.0, 15.0, 20.0]
	var alongs := [0.3, 0.5, 0.7]
	var offs := [0.5, 1.0, 2.0, 3.0, 4.0]
	for i in args.size():
		var a := args[i]
		var v := args[i + 1] if i + 1 < args.size() else ""
		match a:
			"--trials": trials = int(v)
			"--att": _att = float(v)
			"--def": _def = float(v)
			"--def-set":
				for kv in v.split(","):
					var pair := kv.split("=")
					_def_sets[pair[0]] = float(pair[1])
			"--lengths": lengths = _floats(v)
			"--along": alongs = _floats(v)
			"--off": offs = _floats(v)
			"--facing": _facing = v
			"--moving": _moving = float(v)
			"--exp": ToolExperiments.apply(v)
			"--rows": _rows = true
			"--why": _why = true
			"--settle": _settle = float(v)
			"--random": _random = int(v)
			"--replays": _replays = int(v)
	print("lane drill, %d trials a cell, passer and receiver %.2f, defender %.2f facing the %s, moving %.1f m/s" % [
		trials, _att, _def, _facing, _moving])
	if _random > 0:
		_random_run(_random)
		quit()
		return
	print("  len  along   off   n   priced  arrived   gap   lost by")
	var all_said := 0.0
	var all_got := 0.0
	var all_n := 0
	for length in lengths:
		for along in alongs:
			for off in offs:
				var r := _cell(float(length), float(along), float(off), trials)
				all_said += r["said"] * r["n"]
				all_got += r["got"] * r["n"]
				all_n += r["n"]
	print("  all: priced %.2f, arrived %.2f over %d balls" % [all_said / maxf(all_n, 1), all_got / maxf(all_n, 1), all_n])
	quit()


static func _floats(s: String) -> Array:
	var out := []
	for x in s.split(","):
		out.append(float(x))
	return out


func _cell(length: float, along: float, off: float, trials: int) -> Dictionary:
	var said := 0.0
	var got := 0
	var n := 0
	var how := {}
	_parts_once = true
	for t in trials:
		var res := _trial(length, along, off, 9001 + t)
		if res.is_empty():
			continue
		n += 1
		said += float(res["said"])
		if res["ours"]:
			got += 1
		else:
			how[res["how"]] = int(how.get(res["how"], 0)) + 1
	var hmax := 0.0
	for h in _heights:
		hmax = maxf(hmax, float(h))
	_heights.clear()
	var hl := "(ball height passing him up to %.2f m)" % hmax
	for k in how:
		hl += " %s %d," % [k, how[k]]
	var s := said / maxf(n, 1)
	var g := float(got) / maxf(n, 1)
	var flag := "  <<" if absf(s - g) >= 0.15 else ""
	print("  %3.0f   %.1f   %4.1f  %3d   %.2f    %.2f   %+.2f %s%s" % [length, along, off, n, s, g, g - s, hl, flag])
	return {"said": s, "got": g, "n": n}


func _trial(length: float, along: float, off: float, seed_value: int) -> Dictionary:
	var sc := SimScenario.new()
	sc.name = "lane"
	sc.attacking_team = SimConsts.TEAM_HOME
	var ids := {}
	sc.place = func(s: SimScenario, ctx: SimContext) -> void:
		var team := s.attacking_team
		var dir := ctx.pitch.attack_dir(team)
		var mids := SimScenarios._of_role(ctx, team, SimRole.CM) + SimScenarios._of_role(ctx, team, SimRole.DM)
		var passer: SimPlayer = mids[0]
		var mate: SimPlayer = mids[1]
		var opp: SimPlayer = (SimScenarios._of_role(ctx, SimConsts.other_team(team), SimRole.CM))[0]
		var from := Vector3(-10.0 * dir, 0.0, 0.0)
		s.settle(ctx, from, passer)
		passer.pos = from - Vector3(dir * 0.5, 0.0, 0.0)
		# He has had it a while: the beat is not the question here.
		passer.spell_prep_seconds = 2.0
		var to := from + Vector3(dir * length, 0.0, 0.0)
		mate.pos = to
		SimScenarios._face(passer, to)
		SimScenarios._face(mate, from)
		opp.pos = from + Vector3(dir * length * along, 0.0, off)
		match _facing:
			"receiver": SimScenarios._face(opp, to)
			"across": SimScenarios._face(opp, opp.pos + Vector3(0.0, 0.0, -1.0))
			_: SimScenarios._face(opp, from)
		if _moving > 0.0:
			opp.vel = Vector3(0.0, 0.0, -_moving * signf(off))
		SimScenarios._only(ctx, [passer, mate, opp])
		ctx.offside_on = false
		ctx.update_possession()
		ids["p"] = passer.id
		ids["r"] = mate.id
		ids["d"] = opp.id
	var opts := SimRunner.Options.new()
	opts.seed_value = seed_value
	opts.home_quality = _att
	opts.away_quality = _def
	opts.scenario = sc
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var passer := ctx.players[int(ids["p"])]
	if not _def_sets.is_empty():
		var d := ctx.players[int(ids["d"])]
		for a in _def_sets:
			d.attrs.set(a, _def_sets[a])
		d.refresh_caps()
	if _reseed >= 0:
		ctx.rng.set_seed(_reseed)
	if _settle > 0.0:
		# He keeps it a moment, so the man in the lane is already on the move
		# when the ball is chosen, as he is in a match.
		var hold_ticks := int(_settle / SimConsts.DT)
		for i in hold_ticks:
			passer.touch_cooldown = maxf(passer.touch_cooldown, SimConsts.DT * 2.0)
			passer.next_decision_tick = ctx.tick_index + 2
			m.tick()
		ctx.ball.vel = Vector3.ZERO
		ctx.ball.pos = passer.pos + passer.heading_dir() * 0.5
		ctx.ball.pos.y = SimConsts.BALL_RADIUS
		passer.touch_cooldown = 0.0
	var options := SimDecision.options_for(ctx, passer)
	var best := {}
	var parts := PackedFloat32Array()
	for ci in options.size():
		var c: Dictionary = options[ci]
		if int(c["action"]) == SimDecision.Action.GROUND_PASS and int(c.get("target", -1)) == int(ids["r"]) \
				and (best.is_empty() or float(c["success"]) > float(best["success"])):
			best = c
			parts = SimDecision.cand_parts.slice(ci * SimDecision.PARTS, (ci + 1) * SimDecision.PARTS)
	if _why:
		for ci in options.size():
			var c: Dictionary = options[ci]
			if SimDecision.is_pass(int(c["action"])) and int(c.get("target", -1)) == int(ids["r"]):
				var pp := SimDecision.cand_parts.slice(ci * SimDecision.PARTS, (ci + 1) * SimDecision.PARTS)
				print("      cand %s succ %.2f  driven %s trivela %s curl %s  parts %.2f %.2f %.2f %.2f %.2f  set %s" % [
					["hold","dribble","ground","lofted","through","cross"][mini(int(c["action"]), 5)], float(c["success"]),
					str(c.get("driven", false)), str(c.get("trivela", false)), str(c.get("curl", "-")),
					pp[0], pp[1], pp[2], pp[3], pp[4], str(c.get("set", "-"))])
	if _parts_once and not best.is_empty():
		_parts_once = false
		print("      parts: space %.2f in time %.2f lane %.2f struck %.2f  -> %.2f  (driven %s, pace %.1f, point %.1f m from him)" % [
			parts[SimDecision.PART_SPACE], parts[SimDecision.PART_IN_TIME], parts[SimDecision.PART_LANE],
			parts[SimDecision.PART_STRUCK], float(best["success"]), str(best.get("driven", false)), float(best.get("pace", 0.0)),
			SimConsts.horizontal_length(best["point"] - ctx.players[int(ids["r"])].pos)])
	if best.is_empty():
		return {}
	# The situation as he chooses: the defender against the planned line.
	var dman0 := ctx.players[int(ids["d"])]
	var line_from := SimConsts.horizontal(ctx.ball.pos)
	var line: Vector3 = SimConsts.horizontal(best["point"] - ctx.ball.pos)
	var line_len := line.length()
	var ldir := line / maxf(line_len, 0.01)
	var lat := Vector3(-ldir.z, 0.0, ldir.x)
	var drel := SimConsts.horizontal(dman0.pos - line_from)
	var dside := drel.dot(lat)
	var bi := options.find(best)
	var bp := SimDecision.cand_parts.slice(bi * SimDecision.PARTS, (bi + 1) * SimDecision.PARTS)
	var rman0 := ctx.players[int(ids["r"])]
	_feat = {"parts": [bp[0], bp[1], bp[2], bp[3], bp[4]], "set": float(best.get("set", 1.0)),
		"d_point": SimConsts.horizontal_length(best["point"] - dman0.pos),
		"r_point": SimConsts.horizontal_length(best["point"] - rman0.pos),
		"r_speed": SimConsts.horizontal_length(rman0.vel), "r_errand": SimMovement.ERRAND_NAMES[rman0.errand],
		"d_react": dman0.reaction,
		"len": line_len, "d_along": drel.dot(ldir) / maxf(line_len, 0.01), "d_off": absf(dside),
		"v_toward": -signf(dside) * SimConsts.horizontal(dman0.vel).dot(lat),
		"v_back": -SimConsts.horizontal(dman0.vel).dot(ldir),
		"faces_ball": SimConsts.horizontal(dman0.heading_dir()).dot(-drel.normalized()) if drel.length() > 0.1 else 1.0,
		"errand": SimMovement.ERRAND_NAMES[dman0.errand], "react": SimValueField.reaction_of(dman0),
		"driven": bool(best.get("driven", false)), "into_space": bool(best.get("into_space", false)), "runs_on": bool(best.get("runs_on", true)), "sp": Array(best.get("sp_dbg", PackedFloat32Array())), "pace": float(best.get("pace", 0.0)),
		"windup": SimExecution.windup_of(ctx, passer, best)}
	SimExecution.execute(ctx, passer, best, false)
	var ev: Array[Dictionary] = ctx.telemetry.events
	var start := ctx.tick_index
	var struck := false
	var how := ""
	var ours := false
	var body := false
	var strike_tick := -1
	var near_d := INF
	var near_y := 0.0
	var dman := ctx.players[int(ids["d"])]
	while ctx.tick_index - start < 300:
		var before := ev.size()
		m.tick()
		if struck and _why and (ctx.tick_index - strike_tick) % 3 == 0 and ctx.tick_index - strike_tick <= 24:
			var rel := SimConsts.horizontal(dman.pos - _why_from)
			print("        +%.2f s  him %.2f along %.2f off, vel %.1f m/s (%.1f toward the line), errand %s; ball %.2f along, %.2f from him" % [
				float(ctx.tick_index - strike_tick) * SimConsts.DT, rel.dot(_why_dir), rel.x * -_why_dir.z + rel.z * _why_dir.x,
				SimConsts.horizontal_length(dman.vel),
				-signf(rel.x * -_why_dir.z + rel.z * _why_dir.x) * (dman.vel.x * -_why_dir.z + dman.vel.z * _why_dir.x),
				SimMovement.ERRAND_NAMES[dman.errand], SimConsts.horizontal(ctx.ball.pos - _why_from).dot(_why_dir),
				dman.dist_to(ctx.ball.pos)])
			var tg := SimConsts.horizontal(dman.move_target - _why_from)
			print("                 aiming %.2f along %.2f off, cap %.1f m/s" % [tg.dot(_why_dir),
				tg.x * -_why_dir.z + tg.z * _why_dir.x, dman.move_speed_cap])
		if struck:
			var dd := SimConsts.horizontal_length(ctx.ball.pos - dman.pos)
			if dd < near_d:
				near_d = dd
				near_y = ctx.ball.pos.y
				_heights.append(near_y)
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			if int(e["ev"]) != SimTelemetry.Ev.TOUCH:
				continue
			var by := int(e["p"])
			if by == int(ids["p"]) and not struck:
				struck = true
				strike_tick = ctx.tick_index
				if _why:
					_explain(ctx, passer, dman, e)
				continue
			if by == int(ids["d"]):
				var kind := int(e.get("kind", -1))
				how = "body" if kind == SimTelemetry.Touch.DEFLECTION else ("at the foot" if \
					SimConsts.horizontal_length(ctx.ball.pos - passer.pos) < 2.0 else "leg")
				ours = false
				body = true
			elif by == int(ids["r"]):
				ours = true
			else:
				continue
			if _rows or _why:
				var from: Vector3 = _why_from
				print("      seed %d %s at %.2f s after the strike, %.1f m along" % [seed_value, "ours" if ours else how,
					float(ctx.tick_index - strike_tick) * SimConsts.DT,
					SimConsts.horizontal(ctx.ball.pos - from).dot(_why_dir)])
			return {"said": float(best["success"]), "ours": ours, "how": how}
		if ctx.ball.vel.length() < 0.05 and struck and ctx.tick_index - start > 30:
			break
	return {"said": float(best["success"]), "ours": false, "how": "nobody"}


var _why_from := Vector3.ZERO
var _why_dir := Vector3.RIGHT


## The lane's own reading of the defender, off the ball as struck.
func _explain(ctx: SimContext, passer: SimPlayer, o: SimPlayer, e: Dictionary) -> void:
	var from := SimConsts.horizontal(ctx.ball.pos)
	var v := SimConsts.horizontal(ctx.ball.vel)
	var speed := v.length()
	var dir := v / maxf(speed, 1e-3)
	_why_from = from
	_why_dir = dir
	var to: Vector3 = e.get("to", from + dir * 10.0)
	var length := SimConsts.horizontal_length(to - from)
	var travel := ctx.ballistics.ground_travel_time(length, speed, ctx.env)
	var cut := SimPassModel.cut_chance(ctx, passer, o, o.pos, from, dir, length, length, travel, 0.0, speed, 0.0)
	var rel := SimConsts.horizontal(o.pos - from)
	var along := rel.dot(dir)
	var off := absf(rel.x * -dir.z + rel.z * dir.x)
	var ball_time := ctx.ballistics.ground_travel_time(along, speed, ctx.env)
	var reach_gap := maxf(off - SimConsts.CONTROL_RANGE, 0.0)
	var point := from + dir * along
	var toward := SimConsts.horizontal(o.pos - point)
	var meet := point + toward.normalized() * minf(SimConsts.CONTROL_RANGE, toward.length()) if toward.length() > 1e-3 else point
	var opp := SimValueField.time_to_arrive_from(o, o.pos, meet, SimValueField.reaction_of(o))
	print("      his velocity at the strike %.1f m/s, errand %s" % [SimConsts.horizontal_length(o.vel), SimMovement.ERRAND_NAMES[o.errand]])
	print("      struck %.1f m/s, ball at his station (%.1f along, %.1f off) in %.2f s; he gets a leg there in %.2f s (reaction %.2f, %.1f m to cover); cut %.2f, ball height %.2f, vy %.1f" % [
		speed, along, off, ball_time, opp, SimValueField.reaction_of(o), reach_gap, cut, ctx.ball.pos.y, ctx.ball.vel.y])


## `--random N`: N trials over drawn geometries -- 8-28 m, the defender anywhere
## from 15% to 85% of the way and up to 4 m off, on either side, facing either
## man, the passer holding it 0-0.5 s first so the defender may be moving.
## Scored as the Brier score of price against arrival, with the table beside it.
func _random_run(n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var brier := 0.0
	var count := 0
	var buckets := {}
	var facings := ["passer", "receiver", "across"]
	var noise_sum := 0.0
	var noise_n := 0
	var price_sum := 0.0
	for i in n:
		var length := rng.randf_range(8.0, 28.0)
		var along := rng.randf_range(0.15, 0.85)
		var off := rng.randf_range(0.0, 4.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		_facing = facings[rng.randi() % 3]
		_settle = rng.randf_range(0.0, 0.5)
		if _replays > 0:
			var outs := 0.0
			var said := 0.0
			var k := 0
			for r in _replays:
				_reseed = 777 + r
				var rr := _trial(length, along, off, 20000 + i)
				if rr.is_empty():
					continue
				outs += 1.0 if rr["ours"] else 0.0
				said += float(rr["said"])
				k += 1
			_reseed = -1
			if k > 1:
				var q := outs / k
				# The unbiased within-geometry variance: what no price could predict.
				noise_sum += q * (1.0 - q) * k / (k - 1)
				price_sum += said / k
				noise_n += 1
			continue
		var res := _trial(length, along, off, 20000 + i)
		if res.is_empty():
			continue
		var p := float(res["said"])
		var y := 1.0 if res["ours"] else 0.0
		if _rows:
			print("FEAT " + JSON.stringify({"p": p, "y": y, "f": _feat}))
		brier += (p - y) * (p - y)
		count += 1
		var b := mini(int(p * 10.0), 9)
		var row: Array = buckets.get(b, [0, 0.0, 0.0])
		row[0] += 1
		row[1] += p
		row[2] += y
		buckets[b] = row
	if noise_n > 0:
		print("replayed geometries %d: irreducible Brier (outcome variance within a geometry) %.4f" % [noise_n, noise_sum / noise_n])
		return
	print("random lane drill: %d balls, Brier %.4f" % [count, brier / maxf(count, 1)])
	var keys := buckets.keys()
	keys.sort()
	for b in keys:
		var row: Array = buckets[b]
		print("  priced %.1f-%.1f  n %3d  said %.2f  arrived %.2f" % [b / 10.0, (b + 1) / 10.0, row[0], row[1] / row[0], row[2] / row[0]])
