extends SceneTree
## The flank, set: both sides in their shape for a ball at our full-back's
## feet on the touchline, the nearest of theirs `--press` metres off him and
## closing, and play runs until the ball is out of there, theirs, dead, or
## `--seconds` pass. What is read is whether a side gets out of pressure, and
## by which way: one long ball to the free side, back and round, or forward
## (`docs/PLAN_MATCH.md`, gap 1).
##
##   godot --headless --script res://tools/_flank_drill.gd -- [--trials 40] [--press 4]
##       [--closing 3] [--x 0] [--inset 4] [--att 0.6] [--def 0.6] [--seconds 10]
##       [--exp Class.var=v,...] [--trace N] [--draw N] [--rows]
##       [--force far] [--onto]
##
## Per run: the picture as it was set (so the drill does not measure its own
## placement unseen); how each trial ended; and, at every decision of ours
## with the ball at his feet while it was still in there, where the chain to
## each way out broke -- was the ball to the far side on the list, what it was
## priced, what share the softmax gave it, was it played; the same for the
## ball back; and what our men on the far side were doing. Then every pass of
## ours, price against kept. A pass is kept when the next man to decide on
## the ball is ours, which is what its price says.
##
## With `--exp SimDecision.debug_explore_pass=0.35` it plays passes the side
## would not choose, for the price of the far ball against what the act does.
## `--rows` prints `PASS` and `DEC` lines for pooling.
##
## `--force far` has the man on it strike the long ball to the far side at
## his first decision, whatever its price, and reads the act: where it came
## down, who touched it first and how. `--onto` marks that ball to be flighted
## onto its man (`SimTouch.loft_onto`, which it needs on).

## Past the middle of the pitch's width by this much is the far side.
const FAR := 4.0
## This far up the pitch from where it began is out forward.
const FORWARD := 20.0
## A ball this far toward his own goal is a ball back.
const BACK := 4.0
## A pass that crosses this much of the width is the long ball.
const LONG_ACROSS := 25.0

var _press := 4.0
var _closing := 3.0
var _x := 0.0
var _inset := 4.0
var _trace := -1
var _draw := -1
var _rows := false
var _force := ""
var _onto := false
## The forced ball's state for the trial in hand.
var _armed := false
var _forced_pick := -1
var _team := 0
var _far_sign := 1.0
## Per forced ball: [first touch ours 1 / theirs 0 / nobody -1, its kind,
## seconds from the strike, metres from its aim it came down, its man's
## metres from it then, the nearest of theirs at our first touch, the ball's
## height at the first touch].
var _forced: Array = []

var _ends := {}
var _lost_after := {}
## Per trial that got out to the far side: [passes, seconds, nearest of theirs
## to the man it got to, by the long ball 1 / round 0].
var _outs: Array = []
## Per trial: [theirs within 15 m, within 25 m, ours within 15 m, ours on the
## far side, the nearest of theirs to those].
var _picture: Array = []
var _decisions := 0
var _picked := {}
## [decisions listed at, sum of the best's price, sum of the class's share,
## times played, sum of the best's gain]
var _far := [0, 0.0, 0.0, 0, 0.0]
var _back := [0, 0.0, 0.0, 0, 0.0]
var _far_kind := {}
var _far_parts := [0.0, 0.0, 0.0, 0.0, 0.0]
var _picked_gain := 0.0
## [decisions, men, sum of the nearest of theirs to each, standing]
var _far_men := [0, 0, 0.0, 0]
var _far_intents := {}
## [class, kind, price, kept, across, length]; class `feet` is an act at his
## feet that is not a pass, kept when the next decision on the ball is ours.
var _passes: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var trials := 40
	var att := 0.6
	var def := 0.6
	var seconds := 10.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--trials": trials = int(v)
			"--press": _press = float(v)
			"--closing": _closing = float(v)
			"--x": _x = float(v)
			"--inset": _inset = float(v)
			"--att": att = float(v)
			"--def": def = float(v)
			"--seconds": seconds = float(v)
			"--exp": ToolExperiments.apply(v)
			"--trace": _trace = int(v)
			"--draw": _draw = int(v)
			"--rows": _rows = true
			"--force": _force = v
			"--onto": _onto = true
	print("flank drill, %d trials, ours %.2f v theirs %.2f, ball %.0f m up from halfway and %.0f m in from the touchline, nearest of theirs %.1f m closing %.1f m/s, %.0f s" % [
		trials, att, def, _x, _inset, _press, _closing, seconds])
	var deciding := [null]
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: deciding[0] = p
	if _force == "far":
		SimDecision.debug_force = _force_far
	for t in trials:
		_trial(t, att, def, seconds, deciding)
	SimDecision.probe = Callable()
	SimDecision.debug_force = Callable()
	_report(trials)
	quit()


## The long ball to the far side, played at the first decision at his feet:
## of the lofted balls there, the one furthest across.
func _force_far(ctx: SimContext, player: SimPlayer) -> int:
	if not _armed or player.team != _team or SimDecision._uncontrolled:
		return -1
	var best := -1
	var best_z := FAR
	for ci in SimDecision.candidates.size():
		var cc: Dictionary = SimDecision.candidates[ci]
		if int(cc["action"]) != SimDecision.Action.LOFTED_PASS:
			continue
		var z: float = Vector3(cc["point"]).z * _far_sign
		if z >= best_z:
			best_z = z
			best = ci
	_armed = false
	if best >= 0 and _onto:
		SimDecision.candidates[best]["onto"] = true
	_forced_pick = best
	return best


func _trial(t: int, att: float, def: float, seconds: float, deciding: Array) -> void:
	var sc := _make()
	var opts := SimRunner.Options.new()
	opts.seed_value = 8001 + t
	opts.minutes = 90.0
	opts.home_quality = att
	opts.away_quality = def
	opts.scenario = sc
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var team := sc.attacking_team
	var other := SimConsts.other_team(team)
	var dir := ctx.pitch.attack_dir(team)
	var far_sign := -signf(ctx.ball.pos.z)
	_team = team
	_far_sign = far_sign
	_armed = _force == "far"
	_forced_pick = -1
	# The forced ball: its man, its aim, the strike's tick, where it came
	# down and who touched it first.
	var fb := {}
	var start := ctx.tick_index
	var start_x := ctx.ball.pos.x * dir
	_picture.append(_read_picture(ctx, team, far_sign))
	var end_ticks := int(seconds / SimConsts.DT)
	var outcome := ""
	var last_act := "none"
	var passes_made := 0
	var long_ball := false
	# The pass of ours in hand: [passer, class, kind, price, across, length].
	var pending: Array = []
	# The act at his feet in hand that is not a pass: [kind, price].
	var act: Array = []
	var ev: Array[Dictionary] = ctx.telemetry.events
	var frames := []
	if t == _trace:
		print("  trial %d" % t)
	while ctx.tick_index - start < end_ticks and outcome == "":
		deciding[0] = null
		var before := ev.size()
		m.tick()
		if t == _draw and (ctx.tick_index - start) % 30 == 0:
			frames.append(ToolBoard.snapshot(ctx, -1))
		var b := ctx.ball
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			if not fb.is_empty() and int(e["ev"]) == SimTelemetry.Ev.TOUCH:
				if not fb.has("struck"):
					if int(e["p"]) == int(fb["passer"]) and int(e["kind"]) == SimTelemetry.Touch.LOFTED_PASS:
						fb["struck"] = ctx.tick_index
						fb["up"] = false
						# Where the ball as struck comes down if nobody touches it.
						var g := SimBall.new()
						g.reset(Vector3(e["from"]))
						g.launch(Vector3(e["vel"]), Vector3(e["spin"]))
						var risen := false
						for _i in int(5.0 / SimConsts.DT):
							g.integrate(SimConsts.DT, ctx.env)
							if g.pos.y >= 0.3:
								risen = true
							elif risen:
								break
						var man := ctx.players[int(fb["target"])]
						var marker := ctx.nearest_to(g.pos, other)
						fb["land_pos"] = g.pos
						fb["land"] = [SimConsts.horizontal_length(g.pos - Vector3(fb["aim"])), man.dist_to(g.pos),
							marker.dist_to(g.pos) if marker != null else 99.0,
							SimConsts.horizontal_length(Vector3(fb["aim"]) - Vector3(e["from"])),
							SimConsts.horizontal_length(g.pos - Vector3(e["from"]))]
						if t == _trace:
							print("      as struck it lands %.1f m from the point asked for (asked %.1f m, struck %.1f m); its man %.1f m and the nearest of theirs %.1f m from there" % [
								fb["land"][0], fb["land"][3], fb["land"][4], fb["land"][1], fb["land"][2]])
				elif not fb.has("first"):
					var who := ctx.players[int(e["p"])]
					var near := ctx.nearest_to(b.pos, other)
					fb["first"] = [1 if who.team == team else 0, SimTelemetry.touch_name(int(e["kind"])),
						float(ctx.tick_index - int(fb["struck"])) * SimConsts.DT,
						near.dist_to(b.pos) if near != null else 99.0, Vector3(e["from"]).y,
						ctx.players[int(fb["target"])].dist_to(Vector3(e["from"]))]
				if t == _trace and fb.has("struck"):
					var w := ctx.players[int(e["p"])]
					print("      t%.2f touch #%d %s %s: %s, the ball %.1f m up, %.1f m from the aim" % [
						float(ctx.tick_index - start) * SimConsts.DT, w.id, "ours" if w.team == team else "theirs",
						SimRole.name_of(w.role), SimTelemetry.touch_name(int(e["kind"])), Vector3(e["from"]).y,
						SimConsts.horizontal_length(Vector3(e["from"]) - Vector3(fb["aim"]))])
			if int(e["ev"]) == SimTelemetry.Ev.PASS_ATTEMPT and int(e["team"]) == team:
				passes_made += 1
				var from: Vector3 = e.get("from", b.pos)
				var to: Vector3 = e.get("to", b.pos)
				if (to.z - from.z) * far_sign >= LONG_ACROSS:
					long_ball = true
		if t == _trace and fb.has("struck") and not fb.has("first") \
				and (ctx.tick_index - int(fb["struck"])) % 30 == 0:
			var lp: Vector3 = fb["land_pos"]
			var man := ctx.players[int(fb["target"])]
			var rival := ctx.nearest_to(lp, other)
			print("      t%.2f its man #%d on %s at %.1f m/s, %.1f m from where it lands; theirs #%d on %s at %.1f m/s, %.1f m from it; the ball %.1f m up" % [
				float(ctx.tick_index - start) * SimConsts.DT, man.id, SimMovement.ERRAND_NAMES[man.errand],
				SimConsts.horizontal(man.vel).length(), man.dist_to(lp), rival.id,
				SimMovement.ERRAND_NAMES[rival.errand], SimConsts.horizontal(rival.vel).length(),
				rival.dist_to(lp), b.pos.y])
		if fb.has("struck") and not fb.has("down"):
			if b.pos.y >= 0.3:
				fb["up"] = true
			elif bool(fb["up"]) or fb.has("first"):
				fb["down"] = [SimConsts.horizontal_length(b.pos - Vector3(fb["aim"])),
					ctx.players[int(fb["target"])].dist_to(b.pos)]
				if t == _trace:
					print("      t%.2f down %.1f m from its aim, its man %.1f m from it" % [
						float(ctx.tick_index - start) * SimConsts.DT, fb["down"][0], fb["down"][1]])
		var p: SimPlayer = deciding[0]
		var theirs_now := p != null and p.team != team
		if b.last_touch_player >= 0 and ctx.players[b.last_touch_player].is_keeper \
				and ctx.players[b.last_touch_player].team != team:
			theirs_now = true
		var gone := theirs_now or not ctx.in_play
		if not pending.is_empty() and (gone or (p != null and p.id != int(pending[0]))):
			_passes.append([pending[1], pending[2], pending[3], 0.0 if gone else 1.0, pending[4], pending[5]])
			if _rows:
				print("PASS " + JSON.stringify({"trial": t, "class": pending[1], "kind": pending[2],
					"p": snappedf(pending[3], 0.001), "ok": 0 if gone else 1,
					"across": snappedf(pending[4], 0.1), "len": snappedf(pending[5], 0.1),
					"x": int(pending[6]), "parts": pending[7]}))
			pending = []
		if not act.is_empty() and (gone or p != null):
			_passes.append(["feet", act[0], act[1], 0.0 if gone else 1.0, 0.0, 0.0])
			act = []
		var secs := float(ctx.tick_index - start) * SimConsts.DT
		if not ctx.in_play:
			outcome = "dead"
			continue
		if theirs_now:
			outcome = "lost"
			if t == _trace:
				print("    t%.2f theirs (#%d)" % [secs, b.last_touch_player])
			continue
		if p == null or SimDecision._last_pick < 0 or SimDecision._last_pick >= SimDecision.candidates.size():
			continue
		# One of ours is on the ball. Is it out of there?
		var opp := ctx.nearest_to(b.pos, other)
		var press := opp.dist_to(b.pos) if opp != null else 99.0
		if b.pos.z * far_sign >= FAR:
			outcome = "out"
			_outs.append([passes_made, secs, press, 1 if long_ball else 0])
			if t == _trace:
				print("    t%.2f out to #%d, the nearest of theirs %.1f m" % [secs, p.id, press])
			continue
		if b.pos.x * dir - start_x >= FORWARD:
			outcome = "forward"
			if t == _trace:
				print("    t%.2f forward with #%d" % [secs, p.id])
			continue
		var c: Dictionary = SimDecision.candidates[SimDecision._last_pick]
		var a := int(c["action"])
		var name: String = SimDecision.Action.keys()[a]
		last_act = name.to_lower()
		if _forced_pick >= 0 and fb.is_empty() and SimDecision._last_pick == _forced_pick:
			fb = {"passer": p.id, "target": int(c["target"]), "aim": c["point"]}
		var read := _read_list(ctx, p, team, dir, far_sign, not SimDecision._uncontrolled, t)
		if SimDecision.is_pass(a):
			var pt: Vector3 = c.get("point", b.pos)
			pending = [p.id, _class_of(pt, b.pos, dir, far_sign), name.to_lower(), float(c["success"]),
				(pt.z - b.pos.z) * far_sign, SimConsts.horizontal_length(pt - b.pos),
				SimDecision.debug_explored, _parts_of(SimDecision._last_pick)]
		elif not SimDecision._uncontrolled:
			act = [name.to_lower(), float(c["success"])]
		if t == _trace:
			_print_decision(ctx, p, secs, press, read)
	if outcome == "":
		outcome = "kept"
	if fb.has("struck"):
		var first: Array = fb.get("first", [-1, "none", 0.0, 99.0, 0.0, 99.0])
		var down: Array = fb.get("down", [-1.0, -1.0])
		var land: Array = fb.get("land", [0.0, 0.0, 0.0, 0.0, 0.0])
		_forced.append([first[0], first[1], first[2], down[0], down[1], first[3], first[4], outcome,
			land[0], land[1], land[2], land[3], land[4], first[5]])
	_ends[outcome] = int(_ends.get(outcome, 0)) + 1
	if outcome == "lost" or outcome == "dead":
		var key := "%s after a %s" % [outcome, last_act]
		_lost_after[key] = int(_lost_after.get(key, 0)) + 1
	if t == _trace:
		print("    ended: %s" % outcome)
	if t == _draw:
		frames.append(ToolBoard.snapshot(ctx, -1))
		ToolBoard.view_center = Vector2.ZERO
		ToolBoard.view_half = Vector2(52.5, 34.0)
		ToolBoard.px = 6.0
		var path := "res://runs/story/flank_t%d.png" % t
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://runs/story"))
		ToolBoard.sheet(ctx, frames, path)
		print("    drew %s" % ProjectSettings.globalize_path(path))


func _class_of(pt: Vector3, ball: Vector3, dir: float, far_sign: float) -> String:
	if pt.z * far_sign >= FAR:
		return "far"
	if (pt.x - ball.x) * dir <= -BACK:
		return "back"
	return "other"


## The list he chose from, read for the two ways out. Tallied when the ball
## is at his feet; handed back either way for the trace.
func _read_list(ctx: SimContext, p: SimPlayer, team: int, dir: float, far_sign: float,
		at_feet: bool, t: int) -> Dictionary:
	var b := ctx.ball
	var total := 0.0
	for w in SimDecision._weights:
		total += w
	total = maxf(total, 1e-9)
	var best := {"far": -1, "back": -1}
	var share := {"far": 0.0, "back": 0.0}
	for ci in SimDecision.candidates.size():
		var cc: Dictionary = SimDecision.candidates[ci]
		if not SimDecision.is_pass(int(cc["action"])):
			continue
		var cls := _class_of(cc.get("point", b.pos), b.pos, dir, far_sign)
		if cls == "other":
			continue
		if ci < SimDecision._weights.size():
			share[cls] += SimDecision._weights[ci] / total
		var bi: int = best[cls]
		if bi < 0 or float(cc["success"]) > float(SimDecision.candidates[bi]["success"]):
			best[cls] = ci
	var pick: Dictionary = SimDecision.candidates[SimDecision._last_pick]
	var pick_class := "other"
	if SimDecision.is_pass(int(pick["action"])):
		pick_class = _class_of(pick.get("point", b.pos), b.pos, dir, far_sign)
	# Ours on the far side: how many, how free, moving or not, on what errand.
	var men := 0
	var free := 0.0
	var standing := 0
	var intents := {}
	for q in ctx.players:
		if q.team != team or q == p or q.is_keeper or not q.on_pitch or q.pos.z * far_sign < FAR:
			continue
		men += 1
		var mk := ctx.nearest_to(q.pos, SimConsts.other_team(team))
		free += mk.dist_to(q.pos) if mk != null else 99.0
		if SimConsts.horizontal(q.vel).length() < 1.0:
			standing += 1
		var kind: String = SimOffBall.KIND_NAMES[SimOffBall.intent_of(ctx, q)]
		intents[kind] = int(intents.get(kind, 0)) + 1
	if at_feet:
		_decisions += 1
		var name: String = SimDecision.Action.keys()[int(pick["action"])]
		_picked[name.to_lower()] = int(_picked.get(name.to_lower(), 0)) + 1
		_picked_gain += float(pick["gain"])
		for cls in ["far", "back"]:
			var bi: int = best[cls]
			if bi < 0:
				continue
			var tally: Array = _far if cls == "far" else _back
			var bc: Dictionary = SimDecision.candidates[bi]
			tally[0] += 1
			tally[1] += float(bc["success"])
			tally[2] += float(share[cls])
			tally[4] += float(bc["gain"])
			if pick_class == cls:
				tally[3] += 1
			if cls == "far":
				var kn: String = SimDecision.Action.keys()[int(bc["action"])]
				_far_kind[kn.to_lower()] = int(_far_kind.get(kn.to_lower(), 0)) + 1
				var parts := _parts_of(bi)
				for j in parts.size():
					_far_parts[j] += float(parts[j])
		_far_men[0] += 1
		_far_men[1] += men
		_far_men[2] += free
		_far_men[3] += standing
		for k in intents:
			_far_intents[k] = int(_far_intents.get(k, 0)) + int(intents[k])
		if _rows:
			var fb: int = best["far"]
			var bb: int = best["back"]
			print("DEC " + JSON.stringify({"trial": t, "tick": ctx.tick_index, "role": SimRole.name_of(p.role),
				"pick": name.to_lower(), "pick_class": pick_class,
				"far": snappedf(float(SimDecision.candidates[fb]["success"]), 0.001) if fb >= 0 else -1.0,
				"far_gain": snappedf(float(SimDecision.candidates[fb]["gain"]), 0.0001) if fb >= 0 else 0.0,
				"far_share": snappedf(float(share["far"]), 0.001), "far_parts": _parts_of(fb),
				"back": snappedf(float(SimDecision.candidates[bb]["success"]), 0.001) if bb >= 0 else -1.0,
				"back_share": snappedf(float(share["back"]), 0.001), "men": men}))
	return {"best": best, "share": share, "total": total, "men": men,
		"free": free / maxf(men, 1.0), "standing": standing, "at_feet": at_feet}


func _print_decision(ctx: SimContext, p: SimPlayer, secs: float, press: float, read: Dictionary) -> void:
	var c: Dictionary = SimDecision.candidates[SimDecision._last_pick]
	var total: float = read["total"]
	print("    t%.2f #%d %s %s %s price %.2f, the nearest of theirs %.1f m; ours on the far side %d (%.0f m free, %d standing)" % [
		secs, p.id, SimRole.name_of(p.role), "at feet" if read["at_feet"] else "arriving",
		SimDecision.Action.keys()[int(c["action"])], float(c["success"]), press,
		int(read["men"]), float(read["free"]), int(read["standing"])])
	var order := range(SimDecision.candidates.size())
	order.sort_custom(func(x, y): return float(SimDecision.candidates[x].get("score", -INF)) > float(SimDecision.candidates[y].get("score", -INF)))
	var shown := order.slice(0, 5)
	for cls in ["far", "back"]:
		var bi: int = read["best"][cls]
		if bi >= 0 and not shown.has(bi):
			shown.append(bi)
	for ci in shown:
		var cc: Dictionary = SimDecision.candidates[ci]
		var tag := ""
		if ci == int(read["best"]["far"]):
			tag = "  <- the far ball, parts %s" % str(_parts_of(ci))
		elif ci == int(read["best"]["back"]):
			tag = "  <- the ball back, parts %s" % str(_parts_of(ci))
		var pt: Vector3 = cc.get("point", ctx.ball.pos)
		print("        %-12s to %3d  %4.1f m  succ %.2f  gain %+.4f  loss %.4f  bias %.2f  score %+.4f  share %.2f%s" % [
			SimDecision.Action.keys()[int(cc["action"])].to_lower(), int(cc.get("target", -1)),
			SimConsts.horizontal_length(pt - ctx.ball.pos),
			float(cc["success"]), float(cc["gain"]), float(cc["loss"]),
			float(cc.get("bias", 1.0)), float(cc.get("score", 0.0)),
			SimDecision._weights[ci] / total if ci < SimDecision._weights.size() else 0.0, tag])
		if ci == int(read["best"]["far"]) and int(cc["action"]) == SimDecision.Action.LOFTED_PASS:
			_print_flight(ctx, p, cc)


## Why a lofted ball's flight reads as it does: the way up and the way down
## apart, and each of theirs the way down counts, as
## `SimPassModel._drop_survival` asks them.
func _print_flight(ctx: SimContext, p: SimPlayer, c: Dictionary) -> void:
	var from := ctx.ball.pos
	var aim: Vector3 = c["point"]
	var whole := SimConsts.horizontal(aim - from)
	var onto := bool(c.get("onto", false)) and SimTouch.loft_onto
	var to := SimTouch.loft_down(from, aim, onto)
	var flight := SimTouch.loft_hang(whole.length(), onto)
	var windup := SimExecution.windup_of(ctx, p, c)
	var mate := ctx.players[int(c["target"])]
	var d := SimConsts.horizontal_length(to - from)
	var dir := SimConsts.horizontal(to - from) / maxf(d, 0.01)
	var vx := d / flight
	var vy := 9.81 * flight * 0.5
	var disc := vy * vy - 2.0 * 9.81 * SimPassModel.DROP_REACH
	var start := vx * (vy + sqrt(disc)) / 9.81 if disc > 0.0 else 0.0
	var r_margin := flight + windup - SimValueField.time_to_arrive(mate, Vector3(to.x, 0.0, to.z), 0.0)
	print("            flight %.2f s after a wind-up of %.2f s, down %.1f m short of the aim, peak %.1f m; the way up %.2f, the way down %.2f; his man %.1f m from the drop, there %.2f s early" % [
		flight, windup, SimConsts.horizontal_length(aim - to), vy * vy / (2.0 * 9.81),
		SimPassModel._rising_survival(ctx, p, to, flight, windup),
		SimPassModel._drop_survival(ctx, p, to, flight, windup, mate), mate.dist_to(to), r_margin])
	for oid in ctx.opponent_ids(p.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper or o.dist_to(to) > d + 10.0:
			continue
		var best := -INF
		var best_x := 0.0
		for k in SimPassModel.DROP_STATIONS:
			var x := lerpf(start, d, (float(k) + 0.5) / float(SimPassModel.DROP_STATIONS))
			var at := from + dir * x
			var margin := x / vx + windup - SimValueField.time_to_arrive(o, Vector3(at.x, 0.0, at.z), SimValueField.reaction_of(o))
			if margin > best:
				best = margin
				best_x = x
		var there := 1.0 / (1.0 + exp(-best / SimPassModel.DROP_TAU))
		if there < 0.02:
			continue
		print("              #%d %s %.1f m from the drop: under it %.2f s early, %.1f m short of the drop (there %.2f, first %.2f)" % [
			o.id, SimRole.name_of(o.role), o.dist_to(to), best, d - best_x, there,
			1.0 / (1.0 + exp(-(best - r_margin) / SimPassModel.DROP_TAU))])


func _parts_of(i: int) -> Array:
	var out := []
	if i >= 0 and SimDecision.cand_parts.size() >= (i + 1) * SimDecision.PARTS:
		for j in SimDecision.PARTS:
			out.append(snappedf(SimDecision.cand_parts[i * SimDecision.PARTS + j], 0.001))
	return out


func _read_picture(ctx: SimContext, team: int, far_sign: float) -> Array:
	var b := ctx.ball.pos
	var theirs15 := 0
	var theirs25 := 0
	var ours15 := 0
	var far := 0
	var free := 0.0
	for q in ctx.players:
		if q.is_keeper or not q.on_pitch:
			continue
		var d := q.dist_to(b)
		if q.team != team:
			theirs15 += 1 if d < 15.0 else 0
			theirs25 += 1 if d < 25.0 else 0
			continue
		if d > 1.5 and d < 15.0:
			ours15 += 1
		if q.pos.z * far_sign >= FAR:
			far += 1
			var mk := ctx.nearest_to(q.pos, SimConsts.other_team(team))
			free += mk.dist_to(q.pos) if mk != null else 99.0
	return [theirs15, theirs25, ours15, far, free / maxf(far, 1.0)]


## Our full-back on the near touchline with the ball, both sides in the shape
## they hold for a ball there, and the nearest of theirs put `_press` metres
## off him on the side of their goal, closing. Everyone else where the shape
## had them: how far their block comes across is the engine's own answer.
func _make() -> SimScenario:
	var press := _press
	var closing := _closing
	var x0 := _x
	var inset := _inset
	return SimScenarios._make("flank", "the full-back on the touchline with the ball, a man closing him",
		"He gets it out of there: back and round, or one long ball to the free side.", 10.0,
		func(s: SimScenario, ctx: SimContext) -> void:
			var team := s.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3(x0 * dir, 0.0, -(ctx.pitch.half_width - inset))
			var holder: SimPlayer = null
			var best_z := INF
			for q in SimScenarios._of_role(ctx, team, SimRole.FB):
				var z: float = SimShape.shape_position(ctx, q, at).z
				if z < best_z:
					best_z = z
					holder = q
			if holder == null:
				holder = SimScenarios._widest(ctx, team, -1.0, at)
			s.settle(ctx, at + Vector3(0.6 * dir, 0.0, 0.0), holder)
			holder.pos = at
			SimScenarios._face(holder, ctx.pitch.target_goal(team))
			var marker := SimScenarios._nearest_outfielder(ctx, SimConsts.other_team(team), at)
			if marker != null and press > 0.0:
				marker.pos = at + Vector3(press * 0.8 * dir, 0.0, press * 0.6)
				SimScenarios._face(marker, at)
				marker.vel = SimConsts.horizontal(at - marker.pos).normalized() * closing
			ctx.update_possession())


func _mean(rows: Array, col: int) -> float:
	var s := 0.0
	for r in rows:
		s += float(r[col])
	return s / maxf(rows.size(), 1.0)


func _counts(d: Dictionary, of: int) -> String:
	var keys := d.keys()
	keys.sort_custom(func(x, y): return int(d[x]) > int(d[y]))
	var out := PackedStringArray()
	for k in keys:
		out.append("%s %d%%" % [k, roundi(100.0 * int(d[k]) / maxf(of, 1.0))] if of > 0 else "%s %d" % [k, int(d[k])])
	return ", ".join(out)


func _report(trials: int) -> void:
	print("  the picture as set: theirs within 15 m of the ball %.1f, within 25 m %.1f; ours within 15 m %.1f; ours on the far side %.1f, the nearest of theirs %.1f m off them" % [
		_mean(_picture, 0), _mean(_picture, 1), _mean(_picture, 2), _mean(_picture, 3), _mean(_picture, 4)])
	var line := PackedStringArray()
	for k in ["out", "forward", "kept", "lost", "dead"]:
		line.append("%s %d%%" % [k, roundi(100.0 * int(_ends.get(k, 0)) / trials)])
	print("  how it ended (out: one of ours on the ball on the far side; forward: %.0f m up the pitch with it):" % FORWARD)
	print("    " + ", ".join(line))
	if not _outs.is_empty():
		var by_long := 0
		for r in _outs:
			by_long += int(r[3])
		print("    out after %.1f passes and %.1f s, the nearest of theirs %.1f m off him; by one long ball %d, round %d" % [
			_mean(_outs, 0), _mean(_outs, 1), _mean(_outs, 2), by_long, _outs.size() - by_long])
	if not _lost_after.is_empty():
		print("    " + _counts(_lost_after, 0))
	if not _forced.is_empty():
		var n := _forced.size()
		var ours := []
		var kinds := {}
		var theirs := 0
		var nobody := 0
		var ends := {}
		for r in _forced:
			ends[r[7]] = int(ends.get(r[7], 0)) + 1
			if int(r[0]) == 1:
				ours.append(r)
				kinds[r[1]] = int(kinds.get(r[1], 0)) + 1
			elif int(r[0]) == 0:
				theirs += 1
			else:
				nobody += 1
		print("  the long ball struck at the first decision (%d): asked %.1f m and struck %.1f m; untouched it lands %.1f m from the point asked for, its man %.1f m and the nearest of theirs %.1f m from there at the strike" % [
			n, _mean(_forced, 11), _mean(_forced, 12), _mean(_forced, 8), _mean(_forced, 9), _mean(_forced, 10)])
		print("    first touched by ours %d%% (%s; %.1f s after the strike, the ball %.1f m up, the nearest of theirs %.1f m), theirs %d%%, nobody %d%%" % [
			roundi(100.0 * ours.size() / n), _counts(kinds, 0), _mean(ours, 2), _mean(ours, 6), _mean(ours, 5),
			roundi(100.0 * theirs / n), roundi(100.0 * nobody / n)])
		print("    and those trials ended: %s" % _counts(ends, n))
		var blocked := _forced.filter(func(r): return int(r[0]) == 0 and float(r[2]) < 1.0)
		var block_kinds := {}
		for r in blocked:
			block_kinds[r[1]] = int(block_kinds.get(r[1], 0)) + 1
		print("    cut out on its way up (theirs within a second of the strike): %d%% (%s; %.2f s after it, the ball %.1f m up)" % [
			roundi(100.0 * blocked.size() / n), _counts(block_kinds, 0),
			_mean(blocked, 2) if not blocked.is_empty() else 0.0, _mean(blocked, 6) if not blocked.is_empty() else 0.0])
		_forced = _forced.filter(func(r): return not (int(r[0]) == 0 and float(r[2]) < 1.0))
		print("    of those that got up (%d):" % _forced.size())
		# Whose ball it was at the strike, and whose it became: the strike's
		# miss against the race under it.
		for band in [["its man the nearer to where it lands", true], ["one of theirs the nearer", false]]:
			var rows := _forced.filter(func(r): return (float(r[9]) <= float(r[10])) == bool(band[1]))
			if rows.is_empty():
				continue
			var won := rows.filter(func(r): return int(r[0]) == 1)
			var lost := rows.filter(func(r): return int(r[0]) == 0)
			print("    %s (%d): his by %.1f m at the strike, landing %.1f m from the point asked; first touch ours %d%%" % [
				band[0], rows.size(), _mean(rows, 10) - _mean(rows, 9), _mean(rows, 8),
				roundi(100.0 * won.size() / rows.size())])
			if not lost.is_empty():
				print("      when theirs took it (%d): %.1f s after the strike, the ball %.1f m up, its man %.1f m from the ball; he had been %.1f m and theirs %.1f m from where it lands" % [
					lost.size(), _mean(lost, 2), _mean(lost, 6), _mean(lost, 13), _mean(lost, 9), _mean(lost, 10)])
	if _decisions == 0:
		return
	print("  while it was in there, the ball at his feet (%d decisions): picked %s; the pick's gain %.4f" % [
		_decisions, _counts(_picked, _decisions), _picked_gain / _decisions])
	for cls in ["far", "back"]:
		var tally: Array = _far if cls == "far" else _back
		var n := int(tally[0])
		var label := "the ball to the far side" if cls == "far" else "the ball back            "
		if n == 0:
			print("    %s: never on the list" % label)
			continue
		print("    %s: on the list %d%%, the best priced %.2f at a gain of %.4f, the softmax's share %.3f, played %d" % [
			label, roundi(100.0 * n / _decisions), float(tally[1]) / n, float(tally[4]) / n,
			float(tally[2]) / _decisions, int(tally[3])])
		if cls == "far":
			print("      the best was: %s; its parts: space %.2f, in time %.2f, lane %.2f, control %.2f, struck %.2f" % [
				_counts(_far_kind, n), _far_parts[0] / n, _far_parts[1] / n, _far_parts[2] / n,
				_far_parts[3] / n, _far_parts[4] / n])
	var fm := float(maxi(int(_far_men[1]), 1))
	print("    ours on the far side: %.1f a decision, the nearest of theirs %.1f m off, %d%% standing; on: %s" % [
		float(_far_men[1]) / _decisions, float(_far_men[2]) / fm, roundi(100.0 * int(_far_men[3]) / fm),
		_counts(_far_intents, int(_far_men[1]))])
	print("  every pass of ours and every other act at his feet, price against kept:")
	print("    %-6s %-13s %4s  %5s  %5s  %6s" % ["", "", "n", "price", "kept", "length"])
	var groups := {}
	for r in _passes:
		var key := "%-6s %-13s" % [r[0], r[1]]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(r)
	var keys := groups.keys()
	keys.sort()
	for k in keys:
		var rows: Array = groups[k]
		print("    %s %4d  %5.2f  %5.2f  %5.1f m" % [k, rows.size(), _mean(rows, 2), _mean(rows, 3), _mean(rows, 5)])
