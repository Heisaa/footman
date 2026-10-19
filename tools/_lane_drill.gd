extends SceneTree
## The lane, set: one passer with the ball, the man it is for, one defender
## near the line, nobody else but the keepers. The passer plays the ground
## ball the engine offers him to that man -- its price recorded off the
## candidate -- and the drill runs until somebody else touches it. Price
## against what happened, per geometry, and how the lost ones went.
##
##   godot --headless --script res://tools/_lane_drill.gd -- [--trials 30] [--att 1.0] [--def 0.6]
##       [--lengths 10,15,20] [--along 0.3,0.5,0.7] [--off 0.5,1,2,3,4] [--facing passer|receiver|across]
##       [--moving 0] [--exp Class.var=v,...] [--rows]
##
## `--moving S` starts the defender walking into the lane at S m/s.

var _att := 1.0
var _def := 0.6
var _facing := "passer"
var _moving := 0.0
var _rows := false
var _parts_once := false
var _heights: Array = []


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
			"--lengths": lengths = _floats(v)
			"--along": alongs = _floats(v)
			"--off": offs = _floats(v)
			"--facing": _facing = v
			"--moving": _moving = float(v)
			"--exp": ToolExperiments.apply(v)
			"--rows": _rows = true
	print("lane drill, %d trials a cell, passer and receiver %.2f, defender %.2f facing the %s, moving %.1f m/s" % [
		trials, _att, _def, _facing, _moving])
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
	var options := SimDecision.options_for(ctx, passer)
	var best := {}
	var parts := PackedFloat32Array()
	for ci in options.size():
		var c: Dictionary = options[ci]
		if int(c["action"]) == SimDecision.Action.GROUND_PASS and int(c.get("target", -1)) == int(ids["r"]) \
				and (best.is_empty() or float(c["success"]) > float(best["success"])):
			best = c
			parts = SimDecision.cand_parts.slice(ci * SimDecision.PARTS, (ci + 1) * SimDecision.PARTS)
	if _parts_once and not best.is_empty():
		_parts_once = false
		print("      parts: space %.2f in time %.2f lane %.2f struck %.2f  -> %.2f  (driven %s, pace %.1f, point %.1f m from him)" % [
			parts[SimDecision.PART_SPACE], parts[SimDecision.PART_IN_TIME], parts[SimDecision.PART_LANE],
			parts[SimDecision.PART_STRUCK], float(best["success"]), str(best.get("driven", false)), float(best.get("pace", 0.0)),
			SimConsts.horizontal_length(best["point"] - ctx.players[int(ids["r"])].pos)])
	if best.is_empty():
		return {}
	SimExecution.execute(ctx, passer, best, false)
	var ev: Array[Dictionary] = ctx.telemetry.events
	var start := ctx.tick_index
	var struck := false
	var how := ""
	var ours := false
	var body := false
	var near_d := INF
	var near_y := 0.0
	var dman := ctx.players[int(ids["d"])]
	while ctx.tick_index - start < 300:
		var before := ev.size()
		m.tick()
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
			if _rows:
				print("      seed %d %s" % [seed_value, "ours" if ours else how])
			return {"said": float(best["success"]), "ours": ours, "how": how}
		if ctx.ball.vel.length() < 0.05 and struck and ctx.tick_index - start > 30:
			break
	return {"said": float(best["success"]), "ours": false, "how": "nobody"}
