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
##       [--force far] [--onto] [--first T]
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
## `--rows` prints `PASS` and `DEC` lines for pooling, a `FAR` line for each
## long ball followed (its price and parts against what happened), a `DUEL`
## line for each contest for the ball and a `TRIAL` line for how each trial
## ended. A `DEC` line is a decision at his feet with the pick's price, its
## onward loss, the press on him and a carry's parts; the trial's next one
## says whether ours kept it. A `PASS` line has the press on the passer, the
## strike's error, the lane by what takes it and who cut it out. `--trace N`
## follows each ground pass every tenth of a second and prints the picked
## pass's lane man by man. `--first T` starts at trial T, so
## batches run side by side. A trial is its seed, so the same trials played
## under two settings are read as pairs: `tools/drill_pair.sh`.
##
## `--force far` has the man on it strike the long ball to the far side at
## his first decision, whatever its price, and reads the act: where it came
## down, who touched it first and how. `--onto` marks that ball to be flighted
## onto its man (`SimTouch.loft_onto`, which it needs on). Without `--force`
## the first long ball to the far side the side picks itself is read the same
## way. `--trace N` or `--draw N` with no `--trials` plays that trial alone
## and prints every touch.

## Where everyone of theirs stood and was going when a pass was picked, for
## `_cut_read` to say of the man who took it where he came from.
static func _pass_picture(ctx: SimContext, from: Vector3, to: Vector3, target: int, other: int, press: float) -> Dictionary:
	var men := {}
	for oid in ctx.opponent_ids(SimConsts.other_team(other)):
		var o := ctx.players[oid]
		if o.on_pitch:
			men[oid] = [o.pos, o.vel]
	var gap := -1.0
	if target >= 0:
		gap = ctx.players[target].dist_to(to)
	var passer := ctx.players[ctx.ball.last_touch_player] if ctx.ball.last_touch_player >= 0 else null
	var near := ctx.nearest_to(from, SimConsts.other_team(other))
	if near != null:
		passer = near
	var line := SimConsts.horizontal(to - from)
	var sig := -1.0
	if passer != null and line.length() > 0.5:
		sig = SimStrikeModel.aim_sigma(ctx, passer, passer.attrs.passing, line.length(),
			SimStrikeModel.GROUND_AIM_BASE, line.normalized())
	return {"from": from, "to": to, "men": men, "tick": ctx.tick_index, "target": target,
		"gap": snappedf(gap, 0.1), "press": snappedf(press, 0.1), "sig": snappedf(sig, 0.0001)}


## A pass in hand, each tick: the aim error as the price would read it at the
## strike (`sig_struck`), the wind-up, the nearest of theirs to the passer
## then, and the angle the ball is off its aimed line once it is 8 m along.
static func _follow_pass(ctx: SimContext, pic: Dictionary, passer_id: int) -> void:
	var b := ctx.ball
	var from: Vector3 = pic["from"]
	var line := SimConsts.horizontal(Vector3(pic["to"]) - from)
	var length := line.length()
	if length < 0.5:
		return
	var d := line / length
	if not pic.has("sig_struck") and b.last_touch_player == passer_id and b.last_touch_tick >= int(pic["tick"]) \
			and SimTelemetry.is_pass_kind(b.last_touch_kind):
		var passer := ctx.players[passer_id]
		pic["sig_struck"] = snappedf(SimStrikeModel.aim_sigma(ctx, passer, passer.attrs.passing, length,
			SimStrikeModel.GROUND_AIM_BASE, d), 0.0001)
		pic["wind"] = snappedf(float(b.last_touch_tick - int(pic["tick"])) * SimConsts.DT, 0.01)
		pic["speed"] = snappedf(SimConsts.horizontal_length(b.vel), 0.1)
		var near := ctx.nearest_to(passer.pos, SimConsts.other_team(passer.team))
		pic["press_struck"] = snappedf(near.dist_to(passer.pos), 0.1) if near != null else 99.0
	if pic.has("sig_struck") and not pic.has("err") and b.last_touch_player == passer_id:
		var rel := SimConsts.horizontal(b.pos - from)
		var along := rel.dot(d)
		if along >= minf(8.0, length * 0.6):
			pic["err"] = snappedf(atan2(rel.x * -d.z + rel.z * d.x, along), 0.0001)


## The picked ground ball's lane on its aimed line, each way it is cut taken
## alone: [the leg in the lane, the foot at the boot, the body on the line,
## the presser in the wind-up], as survival. Priced again to read it.
## The lane entry of the picked ball among those priced to its point: the
## driven ball and the rolled one go to the same grass, so the driven is the
## fastest entry there and the rolled the slowest. Empty if none.
static func _lane_entry(c: Dictionary, to: Vector3) -> Dictionary:
	var out := {}
	var driven := bool(c.get("driven", false))
	for entry in SimPassModel.cut_log:
		if SimConsts.horizontal_length(Vector3(entry["to"]) - to) > 0.05:
			continue
		if out.is_empty() or (float(entry["speed"]) > float(out["speed"])) == driven:
			out = entry
	return out


static func _lane_kinds(ctx: SimContext, p: SimPlayer, c: Dictionary, to: Vector3) -> Array:
	var kept := SimDecision.candidates.duplicate()
	SimPassModel.debug_cuts = true
	SimPassModel.cut_log.clear()
	SimDecision.options_for(ctx, p)
	SimPassModel.debug_cuts = false
	SimDecision.candidates.assign(kept)
	var out := []
	var entry := _lane_entry(c, to)
	if not entry.is_empty():
		for v in entry["kinds"]:
			out.append(snappedf(float(v), 0.01))
		# And the wind-up it was priced with, what the contact rules' own law
		# says the man on him takes in it (`SimDuel.take_chance`), and the
		# speed it was priced leaving the boot at.
		var w := float(entry["windup"])
		out.append(snappedf(w, 0.01))
		out.append(snappedf(SimDuel.take_chance(ctx, p, ctx.nearest_challenger(p), w), 0.001))
		out.append(snappedf(float(entry["speed"]), 0.1))
	SimPassModel.cut_log.clear()
	return out


## The picked pass's lane as it was priced: each of theirs with a margin on
## any struck line (the seconds he is at the ball's road before the ball, his
## best over the road; the chance he is charged).
static func _print_lane(ctx: SimContext, p: SimPlayer, c: Dictionary) -> void:
	var to: Vector3 = c.get("point", ctx.ball.pos)
	SimPassModel.debug_cuts = true
	SimPassModel.cut_log.clear()
	SimDecision.options_for(ctx, p)
	SimPassModel.debug_cuts = false
	for entry in [_lane_entry(c, to)]:
		if entry.is_empty():
			continue
		print("        its lane as priced: %s, the ball at %.1f m/s after a wind-up of %.2f s, the strike's error %.1f deg, the road priced to %.1f m" % [
			"driven" if bool(c.get("driven", false)) else "rolled",
			float(entry["speed"]), float(entry["windup"]), rad_to_deg(float(entry["sigma"])), float(entry["journey"])])
		for oid in entry["men"]:
			var o := ctx.players[oid]
			var out := "          #%d %s:" % [oid, SimRole.name_of(o.role)]
			for node in entry["men"][oid]:
				var r: Array = entry["men"][oid][node]
				out += "  line %d margin %+.2f s, charged %.2f" % [node, r[1], r[0]]
			print(out)
			# And on the aimed line, his best station part by part: where his
			# run has carried him when he can first go for it, when the ball is
			# at the station, and what he pays to have a leg on it.
			var from := ctx.ball.pos
			var line := SimConsts.horizontal(to - from)
			var length := line.length()
			if length < 1.0:
				continue
			var dir := line / length
			var windup := float(entry["windup"])
			var speed := float(entry["speed"])
			var journey := float(entry["journey"])
			var head := SimReceiving.defence_head(ctx, p, o, windup) + SimDuel.read_head(o)
			var drift := maxf(SimValueField.reaction_of(o) - head, 0.0)
			var at := SimPassModel.carried(o, windup + drift)
			var going := SimPassModel._carry_vel
			var best := [-INF, 0.0, 0.0, 0.0, 0.0]
			for st in SimPassModel.LANE_STATIONS:
				var along := lerpf(0.5, journey, (float(st) + 0.5) / float(SimPassModel.LANE_STATIONS))
				var bt := ctx.ballistics.ground_travel_time(along, speed, ctx.env)
				var pt := from + dir * along
				var reach := SimPassModel.station_reach(ctx, p, o, at, pt,
					ctx.ballistics.ground_height_at(speed, along, ctx.env), drift, drift, going)
				if bt - reach > float(best[0]):
					best = [bt - reach, along, bt, reach, SimPassModel.facing_cost(ctx, p, o, at, pt)]
			var rel := SimConsts.horizontal(at - from)
			print("            aimed line: his reaction %.2f s less %.2f read ahead, carried to %.1f along %+.1f off; best at %.1f m along: the ball there %.2f s after the strike, he %.2f s (of it the turn or the look %.2f s)" % [
				SimValueField.reaction_of(o), head, rel.dot(dir), rel.x * -dir.z + rel.z * dir.x,
				float(best[1]), float(best[2]), float(best[3]), float(best[4])])
	SimPassModel.cut_log.clear()


## A traced pass, every tenth of a second: the ball along its line, its man
## against the point asked, and each of theirs within 7 m of the line.
static func _print_pass_step(ctx: SimContext, pic: Dictionary, other: int, start: int) -> void:
	var b := ctx.ball
	var from: Vector3 = pic["from"]
	var line := SimConsts.horizontal(Vector3(pic["to"]) - from)
	var length := maxf(line.length(), 0.1)
	var d := line / length
	var br := SimConsts.horizontal(b.pos - from)
	var out := "      t%.2f ball %.1f of %.1f m, %+.1f off its line, at %.1f m/s" % [
		float(ctx.tick_index - start) * SimConsts.DT, br.dot(d), length, br.x * -d.z + br.z * d.x,
		SimConsts.horizontal_length(b.vel)]
	var tid := int(pic["target"])
	if tid >= 0:
		var m := ctx.players[tid]
		var mr := SimConsts.horizontal(m.pos - from)
		out += "; its man #%d %.1f along %+.1f off on %s at %.1f m/s" % [tid, mr.dot(d), mr.x * -d.z + mr.z * d.x,
			SimMovement.ERRAND_NAMES[m.errand], SimConsts.horizontal_length(m.vel)]
	for oid in pic["men"]:
		var o := ctx.players[oid]
		var rel := SimConsts.horizontal(o.pos - from)
		var along := rel.dot(d)
		var off := rel.x * -d.z + rel.z * d.x
		if absf(off) > 7.0 or along < 2.0 or along > length + 3.0:
			continue
		out += "; #%d %s %.1f along %+.1f off on %s at %.1f m/s" % [oid, SimRole.name_of(o.role), along, off,
			SimMovement.ERRAND_NAMES[o.errand], SimConsts.horizontal_length(o.vel)]
	print(out)


## A traced knock, every tenth of a second: the ball and its carrier along
## the knock's line from where it was struck, against where and when it was
## priced to be his again, and each of theirs within 8 m of the ball.
static func _print_knock_step(ctx: SimContext, k: Dictionary, start: int) -> void:
	var b := ctx.ball
	var from: Vector3 = k["from"]
	var d: Vector3 = k["dir"]
	var c := ctx.players[int(k["carrier"])]
	var rb := SimConsts.horizontal(b.pos - from)
	var rc := SimConsts.horizontal(c.pos - from)
	var out := "      t%.2f ball %.1f of %.1f m (his in %.2f s), %+.1f off its line, at %.1f m/s; he %.1f along %+.1f off at %.1f m/s on %s, %.1f m from it" % [
		float(ctx.tick_index - start) * SimConsts.DT, rb.dot(d), float(k["travel"]),
		float(k["seconds"]) - float(ctx.tick_index - int(k["tick"])) * SimConsts.DT,
		rb.x * -d.z + rb.z * d.x, SimConsts.horizontal_length(b.vel),
		rc.dot(d), rc.x * -d.z + rc.z * d.x, SimConsts.horizontal_length(c.vel),
		SimMovement.ERRAND_NAMES[c.errand], c.dist_to(b.pos)]
	for oid in ctx.opponent_ids(c.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.dist_to(b.pos) > 8.0:
			continue
		var ro := SimConsts.horizontal(o.pos - from)
		out += "; #%d %s %.1f along %+.1f off on %s at %.1f m/s, %.1f m from it" % [oid, SimRole.name_of(o.role),
			ro.dot(d), ro.x * -d.z + ro.z * d.x, SimMovement.ERRAND_NAMES[o.errand],
			SimConsts.horizontal_length(o.vel), o.dist_to(b.pos)]
	print(out)


## A pass that went to them: who took it, where he stood against its line at
## the pick (metres along it and off it), the pace he had toward the line,
## how far along the ball was taken and how long after the pick, and how far
## its man was from the point asked.
static func _cut_read(ctx: SimContext, pic: Dictionary, other: int) -> Dictionary:
	var b := ctx.ball
	var who := b.last_touch_player
	if who < 0 or ctx.players[who].team != other or not pic["men"].has(who):
		return {"by": "none"}
	var o := ctx.players[who]
	var from: Vector3 = pic["from"]
	var line := SimConsts.horizontal(Vector3(pic["to"]) - from)
	var length := maxf(line.length(), 0.1)
	var d := line / length
	var was: Vector3 = pic["men"][who][0]
	var vel: Vector3 = SimConsts.horizontal(pic["men"][who][1])
	var rel := SimConsts.horizontal(was - from)
	var along := rel.dot(d)
	var side := rel.x * -d.z + rel.z * d.x
	var to_line := -signf(side) * (vel.x * -d.z + vel.z * d.x)
	var taken := SimConsts.horizontal(o.pos - from).dot(d)
	return {"by": SimRole.name_of(o.role), "keeper": 1 if o.is_keeper else 0,
		"along": snappedf(along, 0.1), "off": snappedf(absf(side), 0.1),
		"pace": snappedf(vel.length(), 0.1), "to_line": snappedf(to_line, 0.1),
		"taken": snappedf(taken, 0.1), "len": snappedf(length, 0.1),
		"after": snappedf(float(ctx.tick_index - int(pic["tick"])) * SimConsts.DT, 0.01),
		"kind": SimTelemetry.touch_name(b.last_touch_kind), "man_gap": pic["gap"]}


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
## `--tempo`, `--directness`: ours' plan for the drill (-1 leaves the balanced plan's).
var _tempo := -1.0
var _directness := -1.0
var _rows := false
var _force := ""
var _onto := false
## `--list`: the trace prints the whole list at each decision, not its top five.
var _list_all := false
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
## Unforced, each followed long ball's [price, hung onto its man].
var _picked_far: Array = []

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
	# `--first T` starts at trial T, so batches can run side by side.
	var first := 0
	# `--trace N` or `--draw N` with no `--trials` plays that trial alone.
	var lone := true
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--trials":
				trials = int(v)
				lone = false
			"--first": first = int(v)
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
			"--tempo": _tempo = float(v)
			"--directness": _directness = float(v)
			"--rows":
				_rows = true
				SimCarryOptions.debug_parts = true
			"--force": _force = v
			"--onto": _onto = true
			"--list": _list_all = true
	print("flank drill, %d trials, ours %.2f v theirs %.2f, ball %.0f m up from halfway and %.0f m in from the touchline, nearest of theirs %.1f m closing %.1f m/s, %.0f s" % [
		trials, att, def, _x, _inset, _press, _closing, seconds])
	var deciding := [null]
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: deciding[0] = p
	if _force == "far":
		SimDecision.debug_force = _force_far
	elif _force == "round":
		SimDecision.debug_force = _force_round
	var only := maxi(_trace, _draw) if lone else -1
	for t in range(first if only < 0 else 0, first + trials if only < 0 else only + 1):
		if only < 0 or t == only:
			_trial(t, att, def, seconds, deciding)
	SimDecision.probe = Callable()
	SimDecision.debug_force = Callable()
	if only < 0:
		_report(trials)
	quit()


## The long ball to the far side, played at the first decision at his feet:
## of the lofted balls there, the one furthest across.
## Our side's share of the weight in the contest just resolved
## (`SimDuel._contenders`): 1 or 0 when one side was in it alone, -1 with nobody.
func _duel_share(team: int) -> float:
	var ours := 0.0
	var all := 0.0
	for i in SimDuel._contenders.size():
		if i >= SimDuel._weights.size():
			break
		all += SimDuel._weights[i]
		if SimDuel._contenders[i].team == team:
			ours += SimDuel._weights[i]
	return ours / all if all > 0.0 else -1.0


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


## `--force round`: at every decision of ours at his feet, the best-priced
## ground ball to a man round from the ball (`_read_round`'s men), when it is
## priced `ROUND_OPEN` or more. The way round insisted on wherever it is open,
## to read what it ends as against what the side picks.
const ROUND_OPEN := 0.8
var _round_forced := 0


func _force_round(ctx: SimContext, player: SimPlayer) -> int:
	if player.team != _team or SimDecision._uncontrolled:
		return -1
	var b := ctx.ball.pos
	var dir := ctx.pitch.attack_dir(_team)
	var best := -1
	for ci in SimDecision.candidates.size():
		var cc: Dictionary = SimDecision.candidates[ci]
		if int(cc["action"]) != SimDecision.Action.GROUND_PASS or int(cc.get("target", -1)) < 0:
			continue
		var q := ctx.players[int(cc["target"])]
		if (q.pos.x - b.x) * dir > ROUND_AHEAD or (q.pos.z - b.z) * _far_sign < ROUND_ACROSS:
			continue
		if float(cc["success"]) >= ROUND_OPEN and (best < 0 or float(cc["success"]) > float(SimDecision.candidates[best]["success"])):
			best = ci
	if best >= 0:
		_round_forced += 1
	return best


func _trial(t: int, att: float, def: float, seconds: float, deciding: Array) -> void:
	_round_forced = 0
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
	if _tempo >= 0.0:
		ctx.tactics(team).tempo = _tempo
	if _directness >= 0.0:
		ctx.tactics(team).directness = _directness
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
	# Their last touch, for how a ball lost was taken.
	var took := "none"
	# The knock in hand, traced: where it was struck, its line, and where
	# and when it was priced to be his again.
	var knock := {}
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
			if int(e["ev"]) == SimTelemetry.Ev.TOUCH and ctx.players[int(e["p"])].team != team:
				took = SimTelemetry.touch_name(int(e["kind"]))
			if int(e["ev"]) == SimTelemetry.Ev.FOUL or int(e["ev"]) == SimTelemetry.Ev.OUT_OF_PLAY:
				took = "foul by %s" % ("theirs" if int(e.get("team", -1)) != team else "ours") \
					if int(e["ev"]) == SimTelemetry.Ev.FOUL else "out of play"
			if _rows and int(e["ev"]) == SimTelemetry.Ev.DUEL:
				print("DUEL " + JSON.stringify({"trial": t, "tick": ctx.tick_index,
					"ours": 1 if int(e["team"]) == team else 0, "challenge": 1 if bool(e["challenge"]) else 0,
					"share": snappedf(_duel_share(team), 0.01)}))
			if not fb.is_empty() and int(e["ev"]) == SimTelemetry.Ev.TOUCH:
				if not fb.has("struck"):
					if int(e["p"]) == int(fb["passer"]) and int(e["kind"]) == SimTelemetry.Touch.LOFTED_PASS:
						_note_strike(ctx, fb, e, other, t)
				elif not fb.has("first"):
					var who := ctx.players[int(e["p"])]
					var near := ctx.nearest_to(b.pos, other)
					fb["first"] = [1 if who.team == team else 0, SimTelemetry.touch_name(int(e["kind"])),
						float(ctx.tick_index - int(fb["struck"])) * SimConsts.DT,
						near.dist_to(b.pos) if near != null else 99.0, Vector3(e["from"]).y,
						ctx.players[int(fb["target"])].dist_to(Vector3(e["from"])), _duel_share(team),
						Vector3(e["from"]).y - SimAerial.leap_reach(ctx.players[int(fb["target"])]),
						SimAerial.leap_reach(who) - SimAerial.leap_reach(ctx.players[int(fb["target"])])]
					var rel := SimConsts.horizontal(who.pos - Vector3(fb["line_from"]))
					var ld: Vector3 = fb["line_dir"]
					fb["first_at"] = [rel.dot(ld), absf(rel.x * -ld.z + rel.z * ld.x), SimConsts.horizontal_length(who.vel)]
			if t == _trace and int(e["ev"]) == SimTelemetry.Ev.TOUCH:
				var w := ctx.players[int(e["p"])]
				print("      t%.2f touch #%d %s %s: %s, the ball %.1f m up%s" % [
					float(ctx.tick_index - start) * SimConsts.DT, w.id, "ours" if w.team == team else "theirs",
					SimRole.name_of(w.role), SimTelemetry.touch_name(int(e["kind"])), Vector3(e["from"]).y,
					"" if fb.is_empty() else ", %.1f m from the aim" % SimConsts.horizontal_length(Vector3(e["from"]) - Vector3(fb["aim"]))])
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
			var mi := SimMovement.intercept_at(ctx, man)
			var ri := SimMovement.intercept_at(ctx, rival)
			print("        he is going to a point %.1f m short of where it lands, to meet it in %.2f s (his target %.1f m from him); theirs to %.1f m short of it in %.2f s" % [
				SimConsts.horizontal_length(Vector3(mi.x, 0.0, mi.z) - Vector3(lp.x, 0.0, lp.z)), mi.w,
				man.dist_to(man.move_target),
				SimConsts.horizontal_length(Vector3(ri.x, 0.0, ri.z) - Vector3(lp.x, 0.0, lp.z)), ri.w])
		if fb.has("struck") and not fb.has("down"):
			if b.pos.y >= 0.3:
				fb["up"] = true
			elif bool(fb["up"]) or fb.has("first"):
				fb["down"] = [SimConsts.horizontal_length(b.pos - Vector3(fb["aim"])),
					ctx.players[int(fb["target"])].dist_to(b.pos)]
				if t == _trace:
					print("      t%.2f down %.1f m from its aim, its man %.1f m from it" % [
						float(ctx.tick_index - start) * SimConsts.DT, fb["down"][0], fb["down"][1]])
		if not knock.is_empty() and (ctx.tick_index - int(knock["tick"])) % 6 == 0:
			if ctx.tick_index - int(knock["tick"]) > 180:
				knock = {}
			else:
				_print_knock_step(ctx, knock, start)
		if not pending.is_empty():
			_follow_pass(ctx, pending[8], int(pending[0]))
		if t == _trace and not pending.is_empty() and (ctx.tick_index - int(pending[8]["tick"])) % 6 == 0:
			_print_pass_step(ctx, pending[8], other, start)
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
					"x": int(pending[6]), "parts": pending[7], "press": pending[8]["press"],
					"sig": pending[8]["sig"], "sig_struck": pending[8].get("sig_struck", -1.0),
					"err": pending[8].get("err", 99.0), "wind": pending[8].get("wind", -1.0),
					"press_struck": pending[8].get("press_struck", -1.0), "kinds": pending[8].get("kinds", []),
					"driven": pending[8].get("driven", 0), "speed": pending[8].get("speed", -1.0),
					"ft": pending[8].get("ft", 0),
					"cut": _cut_read(ctx, pending[8], other) if gone else {}}))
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
			fb = _followed(ctx, p, c)
		# Unforced, the first long ball to the far side he picks himself.
		elif _force == "" and fb.is_empty() and a == SimDecision.Action.LOFTED_PASS \
				and Vector3(c.get("point", b.pos)).z * far_sign >= FAR:
			fb = _followed(ctx, p, c)
			_picked_far.append([float(c["success"]), 1.0 if bool(c.get("onto", false)) else 0.0, 1.0 if SimDecision._uncontrolled else 0.0])
			# Struck first time, the strike is this tick's and already behind us.
			for k in range(before, ev.size()):
				var e: Dictionary = ev[k]
				if int(e["ev"]) == SimTelemetry.Ev.TOUCH and int(e["p"]) == p.id and int(e["kind"]) == SimTelemetry.Touch.LOFTED_PASS:
					_note_strike(ctx, fb, e, other, t)
		var read := _read_list(ctx, p, team, dir, far_sign, not SimDecision._uncontrolled, t)
		if SimDecision.is_pass(a):
			var pt: Vector3 = c.get("point", b.pos)
			pending = [p.id, _class_of(pt, b.pos, dir, far_sign), name.to_lower(), float(c["success"]),
				(pt.z - b.pos.z) * far_sign, SimConsts.horizontal_length(pt - b.pos),
				SimDecision.debug_explored, _parts_of(SimDecision._last_pick),
				_pass_picture(ctx, b.pos, pt, int(c.get("target", -1)), other, press)]
			pending[8]["ft"] = 1 if SimDecision._uncontrolled else 0
			if _rows and a != SimDecision.Action.LOFTED_PASS:
				pending[8]["kinds"] = _lane_kinds(ctx, p, c, pt)
				pending[8]["driven"] = 1 if bool(c.get("driven", false)) else 0
		elif not SimDecision._uncontrolled:
			act = [name.to_lower(), float(c["success"])]
		if t == _trace:
			knock = {}
			if a == SimDecision.Action.DRIBBLE and c.has("push"):
				knock = {"tick": ctx.tick_index, "from": b.ground_pos(), "dir": c["dir"], "carrier": p.id,
					"travel": SimConsts.horizontal_length(Vector3(c["end"]) - b.ground_pos()),
					"seconds": float(c.get("seconds", 0.0))}
			_print_decision(ctx, p, secs, press, read)
			if _list_all:
				_print_round_men(ctx, p, team, dir, far_sign)
			if SimDecision.is_pass(a) and a != SimDecision.Action.LOFTED_PASS:
				_print_lane(ctx, p, c)
	if outcome == "":
		outcome = "kept"
	if fb.has("struck"):
		var first: Array = fb.get("first", [-1, "none", 0.0, 99.0, 0.0, 99.0, -1.0, 0.0, 0.0])
		var down: Array = fb.get("down", [-1.0, -1.0])
		var land: Array = fb.get("land", [0.0, 0.0, 0.0, 0.0, 0.0])
		_forced.append([first[0], first[1], first[2], down[0], down[1], first[3], first[4], outcome,
			land[0], land[1], land[2], land[3], land[4], first[5], first[6], first[7], first[8],
				1.0 if bool(fb.get("first_time", false)) else 0.0])
		if _rows:
			print("FAR " + JSON.stringify({"trial": t, "p": snappedf(float(fb["price"]), 0.001), "parts": fb["parts"],
				"up": snappedf(float(fb["way_up"]), 0.001), "down": snappedf(float(fb["way_down"]), 0.001),
				"onto": 1 if bool(fb["onto"]) else 0, "ft": 1 if bool(fb["first_time"]) else 0,
				"press": snappedf(float(fb["press"]), 0.1), "early": snappedf(float(fb["early"]), 0.01),
				"first": int(first[0]), "kind": first[1], "after": snappedf(float(first[2]), 0.01),
				"off": snappedf(float(land[0]), 0.1), "man": snappedf(float(land[1]), 0.1), "opp": snappedf(float(land[2]), 0.1),
				"asked": snappedf(float(land[3]), 0.1), "struck": snappedf(float(land[4]), 0.1), "end": outcome,
				"up_m": snappedf(float(first[4]), 0.01), "intent": fb["intent"], "role": fb["role"], "by": fb["by"], "run": snappedf(float(fb["run"]), 0.1),
				"goal": snappedf(float(fb["goal"]), 0.1), "man_aim": snappedf(float(fb["man_aim"]), 0.1),
				"across": snappedf(float(fb["across"]), 0.1), "ahead": snappedf(float(fb["ahead"]), 0.1), "up_by": fb["up_by"], "windup": snappedf(float(fb["windup"]), 0.01), "at": fb.get("first_at", [0.0, 0.0, 0.0])}))
	_ends[outcome] = int(_ends.get(outcome, 0)) + 1
	if _rows:
		print("TRIAL " + JSON.stringify({"trial": t, "end": outcome,
			"secs": snappedf(float(ctx.tick_index - start) * SimConsts.DT, 0.01), "passes": passes_made,
			"long": 1 if long_ball else 0, "far": 1 if fb.has("struck") else 0, "round_forced": _round_forced,
			"far_p": snappedf(float(fb["price"]), 0.001) if not fb.is_empty() else -1.0, "last": last_act,
				"took": took}))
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


## The long ball followed: who struck it, for whom, and the price it was
## picked at, part by part, with its way up and way down as solved.
func _followed(ctx: SimContext, p: SimPlayer, c: Dictionary) -> Dictionary:
	var from := ctx.ball.pos
	var aim: Vector3 = c["point"]
	var onto := bool(c.get("onto", false)) and SimTouch.loft_onto
	var to := SimTouch.loft_down(from, aim, onto)
	var flight := SimTouch.loft_hang(SimConsts.horizontal_length(aim - from), onto)
	var windup := SimExecution.windup_of(ctx, p, c)
	var mate := ctx.players[int(c["target"])]
	# The way up by what takes it: a body in the rising ball's way, a leg on
	# it off the boot, the presser there inside the wind-up.
	var whole := SimConsts.horizontal(to - from)
	var dir := whole.normalized()
	var vx := whole.length() / flight
	var vy := 9.81 * flight * 0.5
	var disc := vy * vy - 2.0 * 9.81 * SimPassModel.RISING_CLEAR
	var low := minf(vx * (vy - sqrt(disc)) / 9.81, whole.length()) if disc > 0.0 else whole.length()
	var by := [1.0, 1.0, 1.0]
	for oid in ctx.opponent_ids(p.team):
		var o := ctx.players[oid]
		if not o.on_pitch:
			continue
		by[0] *= 1.0 - SimPassModel.body_block(ctx, o, from, dir, low, 0.0, windup, SimPassModel.RISING_WIDTH, vx)
		by[1] *= 1.0 - SimPassModel.foot_cut(o, o.pos + SimConsts.horizontal(o.vel) * windup, from, dir, SimPassModel.foot_takes(ctx, p, o))
		if SimPassModel.press_windup and windup > 0.0:
			by[2] *= 1.0 - SimPassModel.press_cut(o, from, windup, SimPassModel.press_takes(ctx, p, o), ctx, p)
	return {"passer": p.id, "target": int(c["target"]), "aim": aim, "first_time": SimDecision._uncontrolled,
		"price": float(c["success"]), "parts": _parts_of(SimDecision._last_pick), "onto": onto,
		"way_up": SimPassModel._rising_survival(ctx, p, to, flight, windup), "up_by": by, "windup": windup,
		"way_down": SimPassModel._drop_survival(ctx, p, to, flight, windup, mate),
		"press": ctx.nearest_to(from, SimConsts.other_team(p.team)).dist_to(from),
		"intent": SimOffBall.KIND_NAMES[SimOffBall.intent_of(ctx, mate)], "role": SimRole.name_of(mate.role),
		"by": SimRole.name_of(p.role), "run": SimConsts.horizontal_length(mate.vel),
		"goal": SimConsts.horizontal_length(ctx.pitch.target_goal(p.team) - aim), "man_aim": mate.dist_to(aim),
		"across": absf(aim.z - from.z), "ahead": (aim.x - from.x) * ctx.pitch.attack_dir(p.team),
		"early": flight + windup - SimValueField.time_to_arrive(mate, Vector3(to.x, 0.0, to.z), 0.0)}


## The followed ball struck: when, and where it comes down if nobody touches it.
func _note_strike(ctx: SimContext, fb: Dictionary, e: Dictionary, other: int, t: int) -> void:
	fb["struck"] = ctx.tick_index
	fb["up"] = false
	fb["line_from"] = Vector3(e["from"])
	fb["line_dir"] = SimConsts.horizontal(Vector3(e["vel"])).normalized()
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
			var opp := ctx.nearest_to(b.pos, SimConsts.other_team(team))
			var closing := 0.0
			if opp != null:
				closing = SimConsts.horizontal(opp.vel - p.vel).dot(SimConsts.horizontal(b.pos - opp.pos).normalized())
			var best_pass := -1.0
			var best_pass_score := -9.0
			for ci in SimDecision.candidates.size():
				var cc: Dictionary = SimDecision.candidates[ci]
				if SimDecision.is_pass(int(cc["action"])) and ci < SimDecision._scores.size() \
						and SimDecision._scores[ci] > best_pass_score:
					best_pass_score = SimDecision._scores[ci]
					best_pass = float(cc["success"])
			print("DEC " + JSON.stringify({"trial": t, "tick": ctx.tick_index, "role": SimRole.name_of(p.role),
				"id": p.id, "press": snappedf(opp.dist_to(b.pos), 0.01) if opp != null else 99.0,
				"closing": snappedf(closing, 0.01),
				"p": snappedf(float(pick["success"]), 0.001),
				"onward": snappedf(SimDecision.onward_loss(ctx, p, pick), 0.001),
				"pressed": snappedf(SimDecision._carry_pressed(ctx, p, pick), 0.001) if pick.has("landing") else -1.0,
				"score": snappedf(SimDecision._scores[SimDecision._last_pick], 0.0001),
				"best_pass": snappedf(best_pass, 0.001), "best_pass_score": snappedf(best_pass_score, 0.0001),
				"len": snappedf(SimConsts.horizontal_length(Vector3(pick.get("end", pick.get("point", b.pos))) - b.pos), 0.1),
				"pick": name.to_lower(), "pick_class": pick_class, "parts": pick.get("parts", {}),
				"far": snappedf(float(SimDecision.candidates[fb]["success"]), 0.001) if fb >= 0 else -1.0,
				"far_gain": snappedf(float(SimDecision.candidates[fb]["gain"]), 0.0001) if fb >= 0 else 0.0,
				"far_share": snappedf(float(share["far"]), 0.001), "far_parts": _parts_of(fb),
				"back": snappedf(float(SimDecision.candidates[bb]["success"]), 0.001) if bb >= 0 else -1.0,
				"back_share": snappedf(float(share["back"]), 0.001), "men": men,
				"round": _read_round(ctx, p, team, dir, far_sign, total)}))
	return {"best": best, "share": share, "total": total, "men": men,
		"free": free / maxf(men, 1.0), "standing": standing, "at_feet": at_feet}


## The way round: each of ours level with the ball or behind it (`ROUND_AHEAD`)
## and `ROUND_ACROSS` or more towards the far side of it, the keeper too. How
## many stand there, how many he has seen, how many are on his list, and the
## best ball to one of them as scored.
const ROUND_AHEAD := 5.0
const ROUND_ACROSS := 8.0


func _read_round(ctx: SimContext, p: SimPlayer, team: int, dir: float, far_sign: float, total: float) -> Dictionary:
	var b := ctx.ball.pos
	var there := 0
	var seen := 0
	var listed := 0
	var best := -1
	var share := 0.0
	var scan := 1.0 - SimTempo.tempo_of(ctx, team)
	for q in ctx.players:
		if q.team != team or q == p or not q.on_pitch:
			continue
		if (q.pos.x - b.x) * dir > ROUND_AHEAD or (q.pos.z - b.z) * far_sign < ROUND_ACROSS:
			continue
		there += 1
		if SimPerception.can_see(ctx, p, q, scan):
			seen += 1
		var on := false
		for ci in SimDecision.candidates.size():
			var cc: Dictionary = SimDecision.candidates[ci]
			if not SimDecision.is_pass(int(cc["action"])) or int(cc.get("target", -1)) != q.id:
				continue
			on = true
			if ci < SimDecision._weights.size():
				share += SimDecision._weights[ci] / total
			if ci < SimDecision._scores.size() and (best < 0 or SimDecision._scores[ci] > SimDecision._scores[best]):
				best = ci
		if on:
			listed += 1
	var out := {"there": there, "seen": seen, "listed": listed, "share": snappedf(share, 0.001)}
	if best >= 0:
		var bc: Dictionary = SimDecision.candidates[best]
		var tm := ctx.players[int(bc["target"])]
		var mk := ctx.nearest_to(tm.pos, SimConsts.other_team(team))
		out["p"] = snappedf(float(bc["success"]), 0.001)
		out["gain"] = snappedf(float(bc["gain"]), 0.0001)
		out["loss"] = snappedf(float(bc["loss"]), 0.0001)
		out["score"] = snappedf(SimDecision._scores[best], 0.0001)
		out["onward"] = snappedf(SimDecision.onward_loss(ctx, p, bc), 0.001)
		out["kind"] = SimDecision.Action.keys()[int(bc["action"])].to_lower()
		out["to"] = SimRole.name_of(tm.role)
		out["len"] = snappedf(SimConsts.horizontal_length(Vector3(bc["point"]) - b), 0.1)
		out["free"] = snappedf(mk.dist_to(tm.pos), 0.1) if mk != null else 99.0
		out["picked"] = 1 if best == SimDecision._last_pick else 0
	return out


## Each of ours round from the ball (`_read_round`'s men): where he stands
## against his station, what he is on, how open the line from the ball to him
## is as the off-ball layer reads it, and what that layer scores his standing
## still, his coming short and his best move into space.
func _print_round_men(ctx: SimContext, p: SimPlayer, team: int, dir: float, far_sign: float) -> void:
	var b := ctx.ball.ground_pos()
	ctx.value.begin_local(ctx, b, SimOffBall.LOCAL_RADIUS)
	for q in ctx.players:
		if q.team != team or q == p or not q.on_pitch or q.is_keeper:
			continue
		if (q.pos.x - b.x) * dir > ROUND_AHEAD or (q.pos.z - b.z) * far_sign < ROUND_ACROSS:
			continue
		var base := SimShape.shape_position(ctx, q)
		var none := SimOffBall.value_of(ctx, q, team, b, base, 0.5, SimOffBall.lane_power(q)) * SimOffBall.hold_margin(q)
		var show := SimOfferPoints.show_point(ctx, q, team, b)
		var space := SimOfferPoints.space_point(ctx, q, team, b, base)
		print("          round #%d %s on %s (ready in %.1f s): at %+.1f up %+.1f across, station %+.1f %+.1f; lane to him %.2f, to his station %.2f; still %.4f, show %s, space %s" % [
			q.id, SimRole.name_of(q.role), SimOffBall.KIND_NAMES[SimOffBall.intent_of(ctx, q)],
			maxf(float(ctx.offer_ready[q.id] - ctx.tick_index) * SimConsts.DT, 0.0),
			q.pos.x * dir, q.pos.z * far_sign, base.x * dir, base.z * far_sign,
			SimOffBall.lane_open(ctx, b, q.pos, team), SimOffBall.lane_open(ctx, b, base, team), none,
			"-" if is_inf(show.x) else "%.4f at %+.1f %+.1f" % [
				SimOffBall.value_of(ctx, q, team, b, show, 1.0) * ctx.tactics(team).retention_bias(), show.x * dir, show.z * far_sign],
			"-" if is_inf(space.x) else "%.4f by %+.1f %+.1f" % [
				SimOffBall.value_of(ctx, q, team, b, base + space, 0.5, SimOffBall.lane_power(q)), space.x * dir, space.z * far_sign]])
		# The best-priced ground ball to him: its lane as priced, and each of
		# theirs near its line.
		var bi := -1
		for ci in SimDecision.candidates.size():
			var cc: Dictionary = SimDecision.candidates[ci]
			if int(cc["action"]) == SimDecision.Action.GROUND_PASS and int(cc.get("target", -1)) == q.id \
					and (bi < 0 or float(cc["success"]) > float(SimDecision.candidates[bi]["success"])):
				bi = ci
		if bi < 0:
			continue
		var bc: Dictionary = SimDecision.candidates[bi]
		var kept := SimDecision.candidates.duplicate()
		_print_lane(ctx, p, bc)
		SimDecision.candidates.assign(kept)
		var line := SimConsts.horizontal(Vector3(bc["point"]) - b)
		var length := maxf(line.length(), 0.1)
		var d := line / length
		for oid in ctx.opponent_ids(team):
			var o := ctx.players[oid]
			var rel := SimConsts.horizontal(o.pos - b)
			var along := rel.dot(d)
			var off := rel.x * -d.z + rel.z * d.x
			if absf(off) > 9.0 or along < -2.0 or along > length + 4.0 or o.is_keeper:
				continue
			print("            #%d %s %.1f along %+.1f off its %.1f m line, on %s at %.1f m/s (%.1f toward the line)" % [oid, SimRole.name_of(o.role),
				along, off, length, SimMovement.ERRAND_NAMES[o.errand], SimConsts.horizontal_length(o.vel),
				-signf(off) * (o.vel.x * -d.z + o.vel.z * d.x)])


func _print_decision(ctx: SimContext, p: SimPlayer, secs: float, press: float, read: Dictionary) -> void:
	var c: Dictionary = SimDecision.candidates[SimDecision._last_pick]
	var total: float = read["total"]
	print("    t%.2f #%d %s %s %s price %.2f, the nearest of theirs %.1f m; ours on the far side %d (%.0f m free, %d standing)" % [
		secs, p.id, SimRole.name_of(p.role), "at feet" if read["at_feet"] else "arriving",
		SimDecision.Action.keys()[int(c["action"])], float(c["success"]), press,
		int(read["men"]), float(read["free"]), int(read["standing"])])
	var order := range(SimDecision.candidates.size())
	order.sort_custom(func(x, y): return float(SimDecision.candidates[x].get("score", -INF)) > float(SimDecision.candidates[y].get("score", -INF)))
	var shown := order.slice(0, 5) if not _list_all else order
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
		var tid := int(cc.get("target", -1))
		var who := "      "
		if tid >= 0:
			# Its man: his role, how far up the pitch and across to the far side
			# he stands, and the nearest of theirs to him.
			var tm := ctx.players[tid]
			var mk := ctx.nearest_to(tm.pos, SimConsts.other_team(p.team))
			who = "%-2s at %+5.1f up %+5.1f across, theirs %4.1f m off him" % [SimRole.name_of(tm.role),
				tm.pos.x * ctx.pitch.attack_dir(p.team), tm.pos.z * _far_sign, mk.dist_to(tm.pos) if mk != null else 99.0]
		var worth := ""
		if _list_all:
			# The score as it was made: kept x worth less lost x cost, and the
			# time the man on it has where it ends.
			SimDecision.debug_score = true
			SimDecision.score_of(ctx, p, cc)
			SimDecision.debug_score = false
			var sr := SimDecision.score_read
			if not sr.is_empty():
				worth = "  [kept %.2f x %.4f, lost x %.4f, free %.1f s, ends %+.1f up]" % [float(sr["success"]), float(sr["gain"]),
					float(sr["loss"]), minf(float(sr["free"]), 9.9), Vector3(cc["end"]).x * ctx.pitch.attack_dir(p.team)]
				SimDecision.score_read = {}
		tag = worth + tag
		print("        %-12s to %3d %s  %4.1f m  succ %.2f  onward %.2f  gain %+.4f  loss %.4f  bias %.2f  score %+.4f  share %.2f%s" % [
			SimDecision.Action.keys()[int(cc["action"])].to_lower(), tid, who,
			SimConsts.horizontal_length(pt - ctx.ball.pos),
			float(cc["success"]), SimDecision.onward_loss(ctx, p, cc), float(cc["gain"]), float(cc["loss"]),
			float(cc.get("bias", 1.0)), float(cc.get("score", 0.0)),
			SimDecision._weights[ci] / total if ci < SimDecision._weights.size() else 0.0,
			tag if not _list_all or tid < 0 else tag + "  parts %s" % str(_parts_of(ci))])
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
	# The men under it run from the strike (`SimPassModel.drop_from_strike`).
	var lead := 0.0 if SimPassModel.drop_from_strike else windup
	var r_margin := flight + lead - SimValueField.time_to_arrive(mate, Vector3(to.x, 0.0, to.z), 0.0)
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
			var margin := x / vx + lead - SimValueField.time_to_arrive(o, Vector3(at.x, 0.0, at.z), SimValueField.reaction_of(o))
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
		if not _picked_far.is_empty():
			print("  the first long ball to the far side he picked himself, followed (%d picked, priced %.2f, %d%% of them hung onto the man, %d%% struck first time):" % [
				_picked_far.size(), _mean(_picked_far, 0), roundi(100.0 * _mean(_picked_far, 1)), roundi(100.0 * _mean(_picked_far, 2))])
		print("  the long ball %s (%d): asked %.1f m and struck %.1f m; untouched it lands %.1f m from the point asked for, its man %.1f m and the nearest of theirs %.1f m from there at the strike" % [
			"struck at the first decision" if _force != "" else "as struck",
			n,_mean(_forced, 11), _mean(_forced, 12), _mean(_forced, 8), _mean(_forced, 9), _mean(_forced, 10)])
		print("    first touched by ours %d%% (%s; %.1f s after the strike, the ball %.1f m up, the nearest of theirs %.1f m), theirs %d%%, nobody %d%%" % [
			roundi(100.0 * ours.size() / n), _counts(kinds, 0), _mean(ours, 2), _mean(ours, 6), _mean(ours, 5),
			roundi(100.0 * theirs / n), roundi(100.0 * nobody / n)])
		print("    and those trials ended: %s" % _counts(ends, n))
		var blocked := _forced.filter(func(r): return int(r[0]) == 0 and float(r[2]) < 1.0)
		var block_kinds := {}
		for r in blocked:
			block_kinds[r[1]] = int(block_kinds.get(r[1], 0)) + 1
		# How each kind of first touch ended, and the contest it came out of.
		var by_first := {}
		for r in _forced:
			var key := "nobody" if int(r[0]) < 0 else ("%s %s" % ["ours" if int(r[0]) == 1 else "theirs", r[1]])
			if not by_first.has(key):
				by_first[key] = {}
			by_first[key][r[7]] = int(by_first[key].get(r[7], 0)) + 1
		for key in by_first:
			var total := 0
			for v in by_first[key].values():
				total += int(v)
			print("    after %-22s (%3d): %s" % [key, total, _counts(by_first[key], total)])
		var duels := _forced.filter(func(r): return float(r[14]) > 0.0 and float(r[14]) < 1.0)
		var duels_won := duels.filter(func(r): return int(r[0]) == 1)
		print("    the first touch a contest between the sides in %d: ours had %.2f of the weight and won %d%%" % [
			duels.size(), _mean(duels, 14) if not duels.is_empty() else 0.0,
			roundi(100.0 * duels_won.size() / maxi(duels.size(), 1))])
		# Theirs first at the far end: how they came to be first.
		var far_theirs := _forced.filter(func(r): return int(r[0]) == 0 and float(r[2]) >= 1.0)
		var how := {"a contest lost": 0, "over his reach, in theirs": 0, "he was not in reach of it": 0, "in his reach and not his": 0}
		for r in far_theirs:
			if float(r[14]) > 0.0 and float(r[14]) < 1.0:
				how["a contest lost"] += 1
			elif float(r[13]) > SimAerial.AERIAL_RANGE:
				how["he was not in reach of it"] += 1
			elif float(r[15]) > 0.0:
				how["over his reach, in theirs"] += 1
			else:
				how["in his reach and not his"] += 1
		print("    theirs first at the far end (%d): %s; their man's reach %.2f m over his" % [
			far_theirs.size(), _counts(how, 0), _mean(far_theirs, 16) if not far_theirs.is_empty() else 0.0])
		# How free the landing was at the strike, of the balls that got up.
		var up := _forced.filter(func(r): return not (int(r[0]) == 0 and float(r[2]) < 1.0))
		for band in [[0.0, 8.0], [8.0, 12.0], [12.0, 16.0], [16.0, 20.0], [20.0, 99.0]]:
			var rows := up.filter(func(r): return float(r[10]) >= float(band[0]) and float(r[10]) < float(band[1]))
			if rows.is_empty():
				continue
			var outs := rows.filter(func(r): return String(r[7]) == "out").size()
			var first_ours := rows.filter(func(r): return int(r[0]) == 1).size()
			var chested := rows.filter(func(r): return int(r[0]) == 1 and String(r[1]) == "chest").size()
			print("    the nearest of theirs %2.0f-%2.0f m from where it lands (%2d): first touch ours %3d%% (on the chest %d), out %3d%%; its man %.1f m from there" % [
				band[0], band[1], rows.size(), roundi(100.0 * first_ours / rows.size()), chested,
				roundi(100.0 * outs / rows.size()), _mean(rows, 9)])
		var headed := _forced.filter(func(r): return int(r[0]) == 1 and String(r[1]) == "header")
		if not headed.is_empty():
			var bands := [0, 0, 0, 0]
			var outs := [0, 0, 0, 0]
			for r in headed:
				var d := float(r[5])
				var k := 0 if d < 1.5 else (1 if d < 2.5 else (2 if d < 4.5 else 3))
				bands[k] += 1
				outs[k] += 1 if String(r[7]) == "out" else 0
			print("    ours headed it (%d) with the nearest of theirs under 1.5 m %d (out %d), 1.5-2.5 m %d (out %d), 2.5-4.5 m %d (out %d), further %d (out %d); the ball %.1f m up" % [
				headed.size(), bands[0], outs[0], bands[1], outs[1], bands[2], outs[2], bands[3], outs[3], _mean(headed, 6)])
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
