extends SceneTree
## The keeper, set: a man with the ball, the keeper, nobody else, and a shot
## struck at a drawn point of the goal mouth -- not the shot the engine would
## choose, so what is read is the keeper and not the striker's taste. Each
## row is a kind of chance (`ROWS`); the drill runs until the keeper has it,
## it is out or it is in.
##
## The keeper is one value for every keeper attribute (`--gk`), and `--set`
## moves one at a time, so what an attribute does is read off two runs that
## differ in it alone. His height is fixed (`--height`). The format's fit is
## off (`--urgency 0`) unless asked for: the keeper read is the model.
##
## Per row: on target, of those kept out, held and parried (wide, over, in
## front), beaten for reach and beaten within it; where he was at the strike
## -- off his line, off the line that halves the angle the posts make from
## the ball, on the move or set; and the save curve: kept out by how far from his hands the ball
## passed, in reach space (`SimKeeper._closest_approach`).
##
##   godot --headless --script res://tools/_keeper_drill.gd -- [--rows close,box,...|all]
##       [--trials 200] [--gk 0.75] [--set reflexes=1.0,handling=0.4] [--att 1.0]
##       [--height 1.88] [--urgency 0] [--exp Class.var=v,...] [--list] [--chosen] [--trace N]
##       [--keeper-off M]
##
## `--list` prints every trial: where it was struck from and at, where the
## keeper was, and how it ended.

## [near, far, smallest and largest angle off the goal's normal in degrees].
const ROWS := {
	"close": [6.0, 10.0, 0.0, 25.0],
	"box": [11.0, 17.0, 0.0, 35.0],
	"edge": [17.0, 23.0, 0.0, 30.0],
	"long": [24.0, 32.0, 0.0, 25.0],
	"angle": [7.0, 13.0, 50.0, 70.0],
}
## The keeper attributes `--gk` sets.
const KEEPER_ATTRS := ["reflexes", "handling", "agility", "positioning", "command",
	"awareness", "composure", "decisions", "jumping"]
## Seconds he has to take up his position before the strike.
const SETTLE := 2.0
## The save curve's edges, in reach-space metres from his hands.
const CURVE := [0.45, 1.0, 1.5, 2.0, 2.5, 3.0]

var _gk := 0.75
var _sets := {}
var _att := 1.0
var _height := 1.88
var _list := false
## `--keeper-off M`: he stands M m off his line toward the ball at the strike's
## start, not where he settled.
var _keeper_off := 0.0
## `--chosen`: the shot the engine offers him instead of the drawn one, so a
## keeper out of position is shot past where he is not.
var _chosen := false
## `--trace N`: trial N of each row, the ball and the keeper every 6 ticks.
var _trace := -1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var trials := 200
	var rows: Array = ROWS.keys()
	var urgency := 0.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--trials": trials = int(v)
			"--rows": rows = ROWS.keys() if v == "all" else Array(v.split(","))
			"--gk": _gk = float(v)
			"--att": _att = float(v)
			"--height": _height = float(v)
			"--keeper-off": _keeper_off = float(v)
			"--urgency": urgency = float(v)
			"--exp": ToolExperiments.apply(v)
			"--list": _list = true
			"--chosen": _chosen = true
			"--trace": _trace = int(v)
			"--set":
				for kv in v.split(","):
					var pair := kv.split("=")
					_sets[pair[0]] = float(pair[1])
	SimShotOptions.keep_parts = true
	print("keeper drill: keeper %.2f%s, %.2f m; striker %.2f%s; urgency %.2f; %d trials a row" % [_gk,
		"" if _sets.is_empty() else " " + str(_sets), _height, _att, ", the shot he chooses" if _chosen else "",
		urgency, trials])
	print("  row     on | kept  held  wide  over front | beaten: reach  within | off line  off angle  moving | kept by margin %s" % str(CURVE))
	for row in rows:
		var t0 := Time.get_ticks_msec()
		var acc := {"n": 0, "on": 0, "kept": 0, "held": 0, "wide": 0, "over": 0, "front": 0,
			"out_reach": 0, "within": 0, "off": 0.0, "angle": 0.0, "moving": 0,
			"said": 0.0, "goals": 0, "beat": 0.0, "beat_n": 0, "p_on": 0.0, "rest": 0.0, "p_played_on": 0, "p_kept": 0,
			"curve_n": PackedInt32Array(), "curve_k": PackedInt32Array()}
		acc["curve_n"].resize(CURVE.size() + 1)
		acc["curve_k"].resize(CURVE.size() + 1)
		for t in trials:
			var r := _trial(String(row), t, urgency)
			if r.is_empty():
				continue
			acc["n"] += 1
			acc["off"] += float(r["off"])
			acc["angle"] += float(r["angle"])
			acc["moving"] += 1 if float(r["speed"]) > 0.5 else 0
			# Driven shots only: the chip is priced by its own model.
			if r.has("said") and not is_nan(float(r["beat"])):
				acc["said"] += float(r["said"])
				acc["goals"] += 1 if r["end"] == "goal" else 0
				acc["p_played_on"] += 1 if r["on"] else 0
				acc["p_kept"] += 1 if bool(r["on"]) and r["end"] != "goal" else 0
				if true:
					acc["beat_n"] += 1
					acc["beat"] += float(r["beat"])
					acc["p_on"] += float(r["p_on"])
					acc["rest"] += float(r["rest"])
			if not bool(r["on"]):
				continue
			acc["on"] += 1
			var kept: bool = r["end"] != "goal"
			if kept:
				acc["kept"] += 1
			match String(r["end"]):
				"held": acc["held"] += 1
				"wide", "over", "front": acc[String(r["end"])] += 1
			if r.has("margin"):
				if not bool(r["reached"]):
					acc["out_reach"] += 1
				elif not kept:
					acc["within"] += 1
				var b := CURVE.size()
				for i in CURVE.size():
					if float(r["margin"]) < CURVE[i]:
						b = i
						break
				acc["curve_n"][b] += 1
				acc["curve_k"][b] += 1 if kept else 0
		var n := maxf(float(acc["n"]), 1.0)
		var on := maxf(float(acc["on"]), 1.0)
		var curve := ""
		for i in CURVE.size() + 1:
			var cn: int = acc["curve_n"][i]
			curve += (" %4.2f/%-3d" % [float(acc["curve_k"][i]) / cn, cn]) if cn > 0 else "    -    "
		print("  %-6s %4.2f | %4.2f  %4.2f  %4.2f  %4.2f  %4.2f |         %4.2f    %4.2f |  %5.1f m    %5.2f m    %4.2f |%s   (%d s)" % [
			row, acc["on"] / n, acc["kept"] / on, acc["held"] / on, acc["wide"] / on, acc["over"] / on,
			acc["front"] / on, acc["out_reach"] / on, acc["within"] / on, acc["off"] / n, acc["angle"] / n,
			acc["moving"] / n, curve, (Time.get_ticks_msec() - t0) / 1000])
		if _chosen:
			# The price against the act: goals a shot, and the keeper beaten on
			# target, as priced and as played.
			var pn := maxf(float(acc["beat_n"]), 1.0)
			var played := 1.0 - float(acc["p_kept"]) / maxf(float(acc["p_played_on"]), 1.0)
			print("         driven %d: priced %.2f a shot, scored %.2f | on target: priced %.2f, played %.2f | keeper beaten: priced %.2f, played %.2f | bodies %.2f" % [
				acc["beat_n"], acc["said"] / pn, acc["goals"] / pn, acc["p_on"] / pn, acc["p_played_on"] / pn,
				acc["beat"] / pn, played, acc["rest"] / pn])
	quit()


func _trial(row: String, t: int, urgency: float) -> Dictionary:
	var spec: Array = ROWS[row]
	var draw := RandomNumberGenerator.new()
	draw.seed = 9100 + t * 7 + row.hash() % 1000
	var d := draw.randf_range(spec[0], spec[1])
	var ang := deg_to_rad(draw.randf_range(spec[2], spec[3])) * (1.0 if draw.randf() < 0.5 else -1.0)
	var aim_z := draw.randf_range(-1.0, 1.0)
	var band := draw.randf()
	var aim_y := draw.randf_range(0.15, 0.6) if band < 0.5 else (draw.randf_range(0.6, 1.6) if band < 0.75
		else draw.randf_range(1.6, 2.2))
	var power := draw.randf_range(0.55, 1.0)
	var sc := SimScenario.new()
	sc.name = "keeper-drill"
	sc.attacking_team = SimConsts.TEAM_HOME
	var ids := {}
	sc.place = func(s: SimScenario, ctx: SimContext) -> void:
		var team := s.attacking_team
		var goal := ctx.pitch.target_goal(team)
		var dir := ctx.pitch.attack_dir(team)
		var from := goal + Vector3(-dir * d * cos(ang), 0.0, d * sin(ang))
		var shooter: SimPlayer = (SimScenarios._of_role(ctx, team, SimRole.ST) + SimScenarios._of_role(ctx, team, SimRole.AM))[0]
		s.settle(ctx, from, shooter)
		shooter.pos = from - Vector3(dir * 0.5, 0.0, 0.0)
		shooter.spell_prep_seconds = 2.0
		SimScenarios._face(shooter, goal)
		var keeper := SimScenarios._keeper_of(ctx, SimConsts.other_team(team))
		SimScenarios._only(ctx, [shooter, keeper])
		ctx.update_possession()
		ids["s"] = shooter.id
		ids["k"] = keeper.id
	var opts := SimRunner.Options.new()
	opts.seed_value = 9100 + t
	opts.home_quality = _att
	opts.away_quality = 0.6
	opts.urgency = urgency
	opts.scenario = sc
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var shooter := ctx.players[int(ids["s"])]
	var keeper := ctx.players[int(ids["k"])]
	for a in KEEPER_ATTRS:
		keeper.attrs.set(a, _gk)
	for a in _sets:
		keeper.attrs.set(a, _sets[a])
	keeper.height = _height
	keeper.refresh_caps()
	for i in int(SETTLE / SimConsts.DT):
		shooter.touch_cooldown = maxf(shooter.touch_cooldown, SimConsts.DT * 2.0)
		shooter.next_decision_tick = ctx.tick_index + 2
		shooter.vel = Vector3.ZERO
		m.tick()
	if _keeper_off > 0.0:
		# Caught off his line, as he is in matches when play was upfield.
		var g := ctx.pitch.target_goal(shooter.team)
		keeper.pos = g + SimConsts.horizontal(shooter.pos - g).normalized() * _keeper_off
		keeper.vel = Vector3.ZERO
	var goal := ctx.pitch.target_goal(shooter.team)
	SimScenarios._face(shooter, goal)
	ctx.ball.vel = Vector3.ZERO
	ctx.ball.pos = shooter.pos + shooter.heading_dir() * 0.5
	ctx.ball.pos.y = SimConsts.BALL_RADIUS
	shooter.touch_cooldown = 0.0
	var aim := Vector3(goal.x, aim_y, goal.z + aim_z * (ctx.pitch.goal_half_width - 0.3))
	var priced := {}
	var priced_why := ""
	var c := {"action": SimDecision.Action.SHOOT, "aim": aim, "power": power, "first_time": false, "success": 0.0}
	if _chosen:
		c = {}
		for o in SimDecision.options_for(ctx, shooter):
			if int(o["action"]) == SimDecision.Action.SHOOT and (c.is_empty() or float(o["success"]) > float(c["success"])):
				c = o
		if c.is_empty():
			return {}
		aim = c["aim"]
		power = float(c["power"])
		var parts: Dictionary = c.get("parts", {})
		if _list and not c.get("chip", false):
			# The price's keeper on the straight ball: where along it he meets
			# it, the dive he has, his reach.
			var from := ctx.ball.pos
			var chord := SimConsts.horizontal(aim - from)
			var u := clampf(SimConsts.horizontal(keeper.pos - from).dot(chord.normalized()) / chord.length(), 0.0, 1.0)
			var dg := SimConsts.horizontal_length(goal - from)
			var speed := SimTouch.shot_speed(shooter, float(c["power"]), aim - from)
			var windup := SimTouch.windup_for(SimTelemetry.Touch.SHOT, dg, float(c["power"]), false)
			var dive := SimKeeper._priced_dive_time(keeper, u * chord.length() / maxf(speed, 1.0), windup)
			var atp := from.lerp(aim, u)
			var fvel := ctx.ballistics.solve_direct(from, aim, speed, ctx.env)
			var fh := ctx.ballistics._height_at_distance(from, fvel, Vector3.ZERO, ctx.env, maxf(u * chord.length(), 0.1)).x
			var side := SimConsts.horizontal_length(atp - keeper.pos)
			var dyp := SimKeeper._lifted(atp.y - 0.85, side)
			var dyf := SimKeeper._lifted(fh - 0.85, side)
			priced_why = " | price: %.1f m/s, windup %.2f, dive %.2f, reach %.2f, across %.2f, margin %.2f, flight height %.2f, flight margin %.2f" % [speed, windup, dive,
				SimKeeper.reach_at(ctx, keeper, dive, dg), side, sqrt(side * side + dyp * dyp), fh, sqrt(side * side + dyf * dyf)]
		priced = {"said": float(c["success"]), "p_on": float(parts.get("on", NAN)), "beat": float(parts.get("beat", NAN)),
			"rest": float(parts.get("lunge", 1.0)) * float(parts.get("corridor", 1.0)), "chip": bool(c.get("chip", false))}
	SimExecution.execute(ctx, shooter, c, false)
	var ev: Array[Dictionary] = ctx.telemetry.events
	var start := ctx.tick_index
	var end := ""
	var shot_rec := {}
	var shot := false
	var at_strike := {}
	while ctx.tick_index - start < 400 and end == "":
		var before := ev.size()
		m.tick()
		if t == _trace and (ctx.tick_index - start) % 6 == 0:
			var st: Dictionary = ctx.keeper_state.get(keeper.id, {})
			print("      +%.2f s ball x %+.1f y %.1f z %+.1f | keeper %.1f off z %+.1f %.1f m/s %s %s" % [
				(ctx.tick_index - start) * SimConsts.DT, absf(goal.x - ctx.ball.pos.x), ctx.ball.pos.y,
				ctx.ball.pos.z - goal.z, absf(goal.x - keeper.pos.x), keeper.pos.z - goal.z,
				SimConsts.horizontal_length(keeper.vel), SimConsts.Anim.keys()[keeper.anim],
				"resolved" if st.get("resolved", false) else ""])
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			match int(e["ev"]):
				SimTelemetry.Ev.SHOT:
					shot = true
					shot_rec = e
					# Where he was as it left the boot.
					var ball := ctx.ball.last_touch_pos
					# Off the line that halves the angle the posts make.
					var near := goal + Vector3(0.0, 0.0, -ctx.pitch.goal_half_width)
					var far := goal + Vector3(0.0, 0.0, ctx.pitch.goal_half_width)
					var a := SimConsts.horizontal_length(near - ball)
					var mid := near.lerp(far, a / (a + SimConsts.horizontal_length(far - ball)))
					var to_ball := SimConsts.horizontal(ball - mid).normalized()
					var rel := SimConsts.horizontal(keeper.pos - mid)
					var sh := ctx.players[ctx.ball.last_touch_player]
					at_strike = {"act": " | act: %.1f m/s, windup %.2f" % [ctx.ball.vel.length(), sh.struck_windup],
						"off": absf(keeper.pos.x - goal.x),
						"angle": absf(rel.x * to_ball.z - rel.z * to_ball.x),
						"speed": SimConsts.horizontal_length(keeper.vel), "k": keeper.pos, "from": ball}
				SimTelemetry.Ev.GOAL:
					end = "goal"
				SimTelemetry.Ev.SET_PIECE:
					if end == "":
						end = "out"
				SimTelemetry.Ev.PARRY:
					if end == "" and int(e["p"]) == keeper.id:
						end = String(e["where"]).replace("spilled", "front")
				SimTelemetry.Ev.TOUCH:
					# A parry is named by its own event, logged after the touch.
					if end == "" and shot and int(e["p"]) == keeper.id \
							and int(e.get("kind", -1)) != SimTelemetry.Touch.KEEPER_PARRY:
						end = "held" if int(e.get("kind", -1)) == SimTelemetry.Touch.KEEPER_CATCH else "touched"
	if not shot:
		return {}
	if end == "":
		end = "none"
	var on: bool = end != "out" and end != "none" or bool(shot_rec.get("on_target", false))
	var r := {"end": end, "on": on, "off": at_strike["off"], "angle": at_strike["angle"], "speed": at_strike["speed"]}
	r.merge(priced)
	if shot_rec.has("k_margin"):
		r["margin"] = float(shot_rec["k_margin"])
		r["reached"] = bool(shot_rec["k_reached"])
	if _list:
		print("    %s t%-3d from %.1f m %+3.0f deg, at z %+.1f y %.1f p %.2f | keeper %.1f off, %.2f off angle, %.1f m/s | %s%s%s" % [
			row, t, d, rad_to_deg(ang), aim.z - goal.z, aim.y, power, at_strike["off"], at_strike["angle"],
			at_strike["speed"], end, (" margin %.2f reach %.2f%s%s" % [r["margin"], float(shot_rec["k_reach"]),
			" saved" if bool(shot_rec.get("k_saved", false)) else "",
			(" misread %.2f" % float(shot_rec["k_misread"])) if float(shot_rec.get("k_misread", 0.0)) > 0.05 else ""]) if r.has("margin") else "",
			(" | priced on %.2f beat %.2f" % [float(r["p_on"]), float(r["beat"])]) if r.has("beat") and not is_nan(float(r["beat"])) else ""]
			+ priced_why + at_strike.get("act", ""))
	return r
