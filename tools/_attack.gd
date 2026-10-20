extends SceneTree
## The final third, set: attacking situations run until a shot, a loss or the
## clock, many trials each. Scored on what a good attack is judged on --
## not whether a shot came, but whether it came at the moment:
##
## - how it ended: goal, saved, missed, blocked, lost, nothing;
## - the chance taken: the engine's own price of the shot struck (`success` on
##   the SHOOT candidate, a goal probability), against the best shot it had
##   been offered in the move -- `let go` is a move that ended without a shot
##   after one priced at `LET_GO` or more was on, `late` a shot taken at under
##   `LATE` of the best one seen;
## - the keeper at the strike: metres off his line, and whether he was already
##   committed (diving) when the ball was struck, and when his dive began;
## - how far out the shots were struck from: the mean, and how many from `FAR`
##   or further;
## - a man in behind: a touch of ours, before any shot, by a man deeper than
##   every outfield player of theirs (onside, or the touch is a free kick).
##
##   godot --headless --script res://tools/_attack.gd -- [--rows 2v1,3v2,...|all] [--trials 40]
##       [--att 1.0] [--def 0.6] [--exp Class.var=v,...] [--trace N --row NAME]
##       [--list]: each trial's end; [--draw N]: trial N of each row as a contact sheet (`tools/board.gd`)

const LET_GO := 0.25
const LATE := 0.6
## A shot from this far out or further is counted as a long one (`far`).
const FAR := 22.0
## Lines of each traced decision printed.
const TRACE_LINES := 16
const ROWS := ["2v1", "3v2", "4v3", "1v1-clear", "1v1-chased", "shot-edge", "pocket", "through-ball", "cross-pullback", "block"]

var _att := 1.0
var _def := 0.6
var _trace := -1
var _draw := -1
var _list := false
## Over a row: why each man was refused a run in behind (`BEHIND_WHY`), and
## the ticks with a man of ours on one, of all ticks.
var _why := PackedInt64Array()
var _run_ticks := 0
## Off-ball choices of ours with the run in behind on the list: [count, its
## weight share, its score over holding, the kind that won] by role.
var _listed := {}
## Over a row: the through ball's gates (`SimDecisionTally.BEHIND_GATES`), and
## the same for decisions made while a man of ours was on a run in behind.
var _gates := PackedInt64Array()
var _gates_run := PackedInt64Array()
## Decisions of ours with a through ball on the list: [count, its success, its
## weight] and what was played instead, by action name.
var _thr := [0, 0.0, 0.0]
var _thr_won := {}
var _ticks := 0
var _pending: SimPlayer = null
## Every shot of the run by how far out it was struck: [n, priced, goals,
## then the price's parts summed -- on, beat, through the bodies -- and the
## act's: unblocked, on target of those, goals of those].
const BANDS := [12.0, 16.0, 20.0, 24.0, 28.0]
var _by_range := {}
## Every pass of ours, through balls apart: [said, arrived, space, lane, struck].
var _passes := {"through": [], "other": []}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var rows: Array = ROWS
	var trials := 40
	var trace_row := ""
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--rows":
				if v != "all":
					rows = Array(v.split(","))
			"--trials": trials = int(v)
			"--att": _att = float(v)
			"--def": _def = float(v)
			"--exp": ToolExperiments.apply(v)
			"--trace": _trace = int(v)
			"--draw": _draw = int(v)
			"--list": _list = true
			"--row": trace_row = v
	if trace_row != "":
		rows = [trace_row]
	SimShotOptions.keep_parts = true
	SimOffBall.choice_probe = func(_ctx: SimContext, p: SimPlayer, scores: PackedFloat32Array,
			weights: PackedFloat32Array, kind: int) -> void:
		if p.team != SimConsts.TEAM_HOME or is_inf(scores[SimOffBall.BEHIND]):
			return
		var total := 0.0
		for w in weights:
			total += w
		var role: String = SimRole.NAMES[p.role]
		var acc: Dictionary = _listed.get(role, {"n": 0, "share": 0.0, "behind": 0.0, "none": 0.0, "box": 0.0, "box_n": 0, "won": {}})
		acc["n"] += 1
		acc["share"] += weights[SimOffBall.BEHIND] / maxf(total, 1e-9)
		acc["behind"] += scores[SimOffBall.BEHIND]
		acc["none"] += scores[SimOffBall.NONE]
		if not is_inf(scores[SimOffBall.BOX]):
			acc["box"] += scores[SimOffBall.BOX]
			acc["box_n"] += 1
		var kn: String = SimOffBall.KIND_NAMES[kind]
		acc["won"][kn] = int(acc["won"].get(kn, 0)) + 1
		_listed[role] = acc
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: _pending = p
	print("attack, %d trials, ours %.2f v theirs %.2f" % [trials, _att, _def])
	print("  row             goal saved missed block  lost  none | shots priced scored best  let-go late |  dist  far | keeper off-line  committed  dive-strike")
	var tot := {"goal": 0, "n": 0}
	for r in rows:
		var res := _row(String(r), trials)
		tot["goal"] += res["goal"]
		tot["n"] += trials
	print("  all: goals %.0f%%" % [100.0 * tot["goal"] / maxf(tot["n"], 1)])
	_report_passes()
	print("  by range, every row:   shots  priced  scored | said: bodies  on  beat | did: bodies  on  beat")
	for b in BANDS.size() + 1:
		if not _by_range.has(b):
			continue
		var r: Array = _by_range[b]
		var lo: String = "0" if b == 0 else str(int(BANDS[b - 1]))
		var hi: String = "+" if b == BANDS.size() else "-%d" % int(BANDS[b])
		var np := maxf(r[9], 1)
		print("    %5s m             %5d   %.2f    %.2f  |        %.2f  %.2f  %.2f |       %.2f  %.2f  %.2f" % [lo + hi, r[0], r[1] / r[0], r[2] / r[0],
			r[5] / np, r[3] / np, r[4] / np,
			float(r[6]) / r[0], float(r[7]) / maxf(r[6], 1), float(r[8]) / maxf(r[7], 1)])
	quit()


static func make(name: String) -> SimScenario:
	if name == "4v3":
		return _four_v_three()
	if name == "block":
		return _block()
	return SimScenarios.by_name(name)


## Four of ours against three and the keeper, from thirty metres: a carrier in
## the middle, a man either side, one in the hole; their back three flat.
static func _four_v_three() -> SimScenario:
	var sc := SimScenario.new()
	sc.name = "4v3"
	sc.seconds = 9.0
	sc.attacking_team = SimConsts.TEAM_HOME
	sc.place = func(s: SimScenario, ctx: SimContext) -> void:
		var team := s.attacking_team
		var dir := ctx.pitch.attack_dir(team)
		var at := Vector3((ctx.pitch.half_length - 30.0) * dir, 0.0, 0.0)
		var ours := (SimScenarios._of_role(ctx, team, SimRole.AM) + SimScenarios._of_role(ctx, team, SimRole.CM)
			+ SimScenarios._of_role(ctx, team, SimRole.ST) + SimScenarios._of_role(ctx, team, SimRole.WIDE)).slice(0, 4)
		s.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), ours[0])
		ours[0].pos = at
		var spots := [Vector3(dir * 4.0, 0.0, -12.0), Vector3(dir * 4.0, 0.0, 12.0), Vector3(dir * 9.0, 0.0, 2.0)]
		for i in range(1, ours.size()):
			var p: SimPlayer = ours[i]
			p.pos = at + spots[i - 1]
			p.vel = Vector3(dir * 3.0, 0.0, 0.0)
			SimScenarios._face(p, ctx.pitch.target_goal(team))
		SimScenarios._face(ours[0], ctx.pitch.target_goal(team))
		var opp := SimConsts.other_team(team)
		var backs := (SimScenarios._of_role(ctx, opp, SimRole.CB) + SimScenarios._of_role(ctx, opp, SimRole.FB)).slice(0, 3)
		for i in backs.size():
			var q: SimPlayer = backs[i]
			q.pos = at + Vector3(dir * 13.0, 0.0, -8.0 + 8.0 * float(i))
			SimScenarios._face(q, at)
		SimScenarios._only(ctx, ours + backs)
		ctx.update_possession()
	return sc


## Six of ours against a settled back four and two holding midfielders, the
## ball with a midfielder 35 m out: a striker on the line, a man between the
## lines, the wide men high and wide, a second midfielder behind the ball.
## Nobody is running. What a patient side does with it is the question:
## does a man get in behind, does a shot come.
static func _block() -> SimScenario:
	var sc := SimScenario.new()
	sc.name = "block"
	sc.seconds = 12.0
	sc.attacking_team = SimConsts.TEAM_HOME
	sc.place = func(s: SimScenario, ctx: SimContext) -> void:
		var team := s.attacking_team
		var dir := ctx.pitch.attack_dir(team)
		var gx := ctx.pitch.target_goal(team).x
		var at := func(out: float, z: float) -> Vector3: return Vector3(gx - dir * out, 0.0, z)
		var cms := SimScenarios._of_role(ctx, team, SimRole.CM) + SimScenarios._of_role(ctx, team, SimRole.DM)
		var carrier: SimPlayer = cms[0]
		var ours := [carrier, cms[1], SimScenarios._of_role(ctx, team, SimRole.ST)[0]]
		var am := SimScenarios._of_role(ctx, team, SimRole.AM)
		ours.append(am[0] if not am.is_empty() else cms[2])
		ours += SimScenarios._of_role(ctx, team, SimRole.WIDE).slice(0, 2)
		var spots := [at.call(35.0, 0.0), at.call(38.0, 12.0), at.call(19.0, 2.0), at.call(27.0, -5.0),
			at.call(22.0, -24.0), at.call(22.0, 24.0)]
		s.settle(ctx, spots[0] + Vector3(dir * 0.6, 0.0, 0.0), carrier)
		for i in ours.size():
			var p: SimPlayer = ours[i]
			p.pos = spots[i]
			p.vel = Vector3.ZERO
			SimScenarios._face(p, ctx.pitch.target_goal(team))
		var opp := SimConsts.other_team(team)
		var backs := SimScenarios._of_role(ctx, opp, SimRole.CB).slice(0, 2) + SimScenarios._of_role(ctx, opp, SimRole.FB).slice(0, 2)
		var mids := (SimScenarios._of_role(ctx, opp, SimRole.DM) + SimScenarios._of_role(ctx, opp, SimRole.CM)).slice(0, 2)
		var theirs := backs + mids
		var their_spots := [at.call(18.0, -5.0), at.call(18.0, 5.0), at.call(18.5, -16.0), at.call(18.5, 16.0),
			at.call(28.0, -6.0), at.call(28.0, 6.0)]
		for i in theirs.size():
			var q: SimPlayer = theirs[i]
			q.pos = their_spots[i]
			q.vel = Vector3.ZERO
			SimScenarios._face(q, spots[0])
		SimScenarios._only(ctx, ours + theirs)
		ctx.update_possession()
	return sc


func _row(name: String, trials: int) -> Dictionary:
	var ends := {"goal": 0, "saved": 0, "missed": 0, "blocked": 0, "lost": 0, "none": 0}
	var shots := 0
	var taken_sum := 0.0
	var best_sum := 0.0
	var let_go := 0
	var late := 0
	var k_off := 0.0
	var k_committed := 0
	var k_dive_sum := 0.0
	var k_dive_n := 0
	var dist_sum := 0.0
	var far := 0
	var behind := 0
	var behind_shot := 0
	_why.resize(SimOffBallTally.BEHIND_WHY.size())
	_why.fill(0)
	_gates.resize(SimDecisionTally.BEHIND_GATES.size())
	_gates.fill(0)
	_gates_run.resize(SimDecisionTally.BEHIND_GATES.size())
	_gates_run.fill(0)
	_run_ticks = 0
	_ticks = 0
	for t in trials:
		var r := _trial(name, t)
		ends[r["end"]] += 1
		behind += 1 if r.has("behind") else 0
		if _list:
			print("    t%d %s%s%s" % [t, r["end"], " shot %.0f m" % r["dist"] if r["shot"] else "",
				" behind at %.1f s" % r["behind"] if r.has("behind") else ""])
		behind_shot += 1 if r.has("behind") and r["shot"] else 0
		if r["shot"]:
			var band := BANDS.size()
			for b in BANDS.size():
				if r["dist"] < BANDS[b]:
					band = b
					break
			var acc: Array = _by_range.get(band, [0, 0.0, 0.0, 0.0, 0.0, 0.0, 0, 0, 0, 0])
			acc[0] += 1
			acc[1] += r["taken"]
			acc[2] += 1.0 if r["end"] == "goal" else 0.0
			var pp: Dictionary = r.get("parts", {})
			if not pp.is_empty():
				acc[9] += 1
				acc[3] += pp["on"]
				acc[4] += pp["beat"]
				acc[5] += pp["lunge"] * pp["corridor"]
			var through: bool = r["end"] != "blocked" and r["end"] != "lost"
			var on: bool = through and r["end"] != "missed"
			acc[6] += 1 if through else 0
			acc[7] += 1 if on else 0
			acc[8] += 1 if r["end"] == "goal" else 0
			_by_range[band] = acc
			shots += 1
			taken_sum += r["taken"]
			best_sum += r["best"]
			if r["taken"] < LATE * r["best"]:
				late += 1
			k_off += r["k_off"]
			dist_sum += r["dist"]
			far += 1 if r["dist"] >= FAR else 0
			k_committed += 1 if r["k_committed"] else 0
			if r.has("k_dive"):
				k_dive_sum += r["k_dive"]
				k_dive_n += 1
		elif r["best"] >= LET_GO:
			let_go += 1
	var pct := func(k: String) -> String: return "%4.0f%%" % (100.0 * ends[k] / trials)
	print("  %-14s %s %s %s %s %s %s | %4d   %.2f  %.2f  %.2f  %3d  %3d  | %4.1f m %3d |   %.1f m      %3d%%     %+.2f s" % [name,
		pct.call("goal"), pct.call("saved"), pct.call("missed"), pct.call("blocked"), pct.call("lost"), pct.call("none"),
		shots, taken_sum / maxf(shots, 1), float(ends["goal"]) / maxf(shots, 1), best_sum / maxf(shots, 1), let_go, late,
		dist_sum / maxf(shots, 1), far,
		k_off / maxf(shots, 1), int(100.0 * k_committed / maxf(shots, 1)), k_dive_sum / maxf(k_dive_n, 1)])
	if behind > 0 or name == "block":
		print("  %-14s   a man in behind in %d of %d trials, %d of them ending in a shot; a man of ours on a run in behind %.0f%% of ticks" % [
			"", behind, trials, behind_shot, 100.0 * _run_ticks / maxf(_ticks, 1)])
		for role in _listed:
			var a: Dictionary = _listed[role]
			print("  %-14s   %s: run in behind listed %d times, weight %.0f%%, scored %.4f against holding %.4f and the box run %.4f (%d listed); chosen: %s" % [
				"", role, a["n"], 100.0 * a["share"] / a["n"], a["behind"] / a["n"], a["none"] / a["n"],
				a["box"] / maxf(a["box_n"], 1), a["box_n"], str(a["won"])])
		_listed.clear()
		if _thr[0] > 0:
			print("  %-14s   a through ball on the list at %d decisions, its success %.2f, its weight %.0f%%; played: %s" % [
				"", _thr[0], _thr[1] / _thr[0], 100.0 * _thr[2] / _thr[0], str(_thr_won)])
		_thr = [0, 0.0, 0.0]
		_thr_won = {}
		var g := "  %-14s   the through ball's gates (while a man was running in behind):" % ""
		for i in _gates.size():
			g += "  %s %d (%d)" % [SimDecisionTally.BEHIND_GATES[i], _gates[i], _gates_run[i]]
		print(g)
		var why := "  %-14s   runs in behind refused:" % ""
		for i in _why.size():
			why += "  %s %d" % [SimOffBallTally.BEHIND_WHY[i], _why[i]]
		print(why)
	return ends


func _trial(name: String, t: int) -> Dictionary:
	var sc := make(name)
	var opts := SimRunner.Options.new()
	opts.seed_value = 5001 + t
	opts.home_quality = _att
	opts.away_quality = _def
	opts.scenario = sc
	if t == _trace:
		SimDebug.enabled = true
		SimDebug.reset()
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var team := sc.attacking_team
	var keeper := SimScenarios._keeper_of(ctx, SimConsts.other_team(team))
	var ev: Array[Dictionary] = ctx.telemetry.events
	var start := ctx.tick_index
	var best := 0.0
	var res := {"end": "none", "shot": false, "taken": 0.0, "best": 0.0}
	var shot_tick := -1
	var said := -1.0
	var parts := {}
	var shot_rec := {}
	var said_pass := {}
	var flying: Array = []
	var limit := int(maxf(sc.seconds, 8.0) / SimConsts.DT)
	var frames := []
	while ctx.tick_index - start < limit:
		if t == _draw and (ctx.tick_index - start) % 15 == 0:
			frames.append(ToolBoard.snapshot(ctx, ctx.ball.intended_target))
		_pending = null
		var before := ev.size()
		m.tick()
		_ticks += 1
		for p in ctx.players:
			if p.on_pitch and p.team == team and SimOffBall.is_running_in_behind(ctx, p):
				_run_ticks += 1
				break
		# A through ball on the list: what it read and what beat it.
		if _pending != null and _pending.team == team:
			var bt := -1
			for ci in SimDecision.candidates.size():
				var c: Dictionary = SimDecision.candidates[ci]
				if int(c["action"]) == SimDecision.Action.THROUGH_BALL and (bt < 0 or float(c["success"]) > float(SimDecision.candidates[bt]["success"])):
					bt = ci
			if bt >= 0:
				_thr[0] += 1
				_thr[1] += float(SimDecision.candidates[bt]["success"])
				_thr[2] += float(SimDecision._weights[bt]) if bt < SimDecision._weights.size() else 0.0
				var pick := SimDecision._last_pick
				var nm: String = SimDecision.Action.keys()[int(SimDecision.candidates[pick]["action"])] \
					if pick >= 0 and pick < SimDecision.candidates.size() else "?"
				_thr_won[nm] = int(_thr_won.get(nm, 0)) + 1
		# The best shot on offer at any decision of ours so far.
		if _pending != null and _pending.team == team and shot_tick < 0:
			for c in SimDecision.candidates:
				if int(c["action"]) == SimDecision.Action.SHOOT:
					best = maxf(best, float(c["success"]))
					if SimDecision._last_pick >= 0 and SimDecision._last_pick < SimDecision.candidates.size() \
							and SimDecision.candidates[SimDecision._last_pick] == c:
						said = float(c["success"])
		# When the keeper's dive began, against the strike.
		if shot_tick >= 0 and not res.has("k_dive") and keeper.commit_ticks > 0 and keeper.commit_airborne:
			res["k_dive"] = float(ctx.tick_index - shot_tick) * SimConsts.DT
		var done := ""
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			var kind := int(e["ev"])
			if t == _trace and kind == SimTelemetry.Ev.TOUCH:
				print("    t%.2f #%d %s %s" % [(ctx.tick_index - start) * SimConsts.DT, int(e["p"]),
					"ours" if ctx.players[int(e["p"])].team == team else "THEIRS", SimTelemetry.touch_name(int(e.get("kind", -1)))])
			match kind:
				SimTelemetry.Ev.WINDUP:
					var wp := ctx.players[int(e["p"])]
					if wp.team == team and wp.strike_act.has("c") and SimDecision.is_pass(int(wp.strike_act["c"]["action"])):
						var c: Dictionary = wp.strike_act["c"]
						var ci := SimDecision.candidates.find(c)
						var pp := SimDecision.cand_parts.slice(ci * SimDecision.PARTS, (ci + 1) * SimDecision.PARTS) \
							if ci >= 0 else PackedFloat32Array([-1, -1, -1, -1, -1])
						said_pass[wp.id] = [float(c.get("success", 0.0)), int(c["action"]) == SimDecision.Action.THROUGH_BALL,
							pp[SimDecision.PART_SPACE], pp[SimDecision.PART_LANE], pp[SimDecision.PART_STRUCK]]
					if wp.team == team and wp.strike_act.has("c") and int(wp.strike_act["c"]["action"]) == SimDecision.Action.SHOOT:
						said = float(wp.strike_act["c"].get("success", 0.0))
						parts = wp.strike_act["c"].get("parts", {})
				SimTelemetry.Ev.SHOT:
					if int(e["team"]) == team and shot_tick < 0:
						shot_tick = ctx.tick_index
						res["shot"] = true
						res["taken"] = maxf(said, 0.0)
						best = maxf(best, res["taken"])
						var gx := ctx.pitch.target_goal(team).x
						res["k_off"] = absf(keeper.pos.x - gx)
						res["dist"] = float(e["dist"])
						res["parts"] = parts
						shot_rec = e
						res["k_committed"] = keeper.commit_ticks > 0 and keeper.commit_airborne
						if res["k_committed"]:
							res["k_dive"] = 0.0
				SimTelemetry.Ev.PASS_ATTEMPT:
					if int(e["team"]) == team:
						flying = said_pass.get(int(e["p"]), [])
						said_pass.erase(int(e["p"]))
				SimTelemetry.Ev.GOAL:
					done = "goal" if int(e["team"]) == team else "lost"
				SimTelemetry.Ev.SAVE:
					if shot_tick >= 0 and done == "":
						done = "saved"
				SimTelemetry.Ev.SET_PIECE:
					# The ball went out (the engine logs no out-of-play event):
					# after a shot, the shot's own record says how.
					if done == "":
						if shot_tick < 0:
							done = "lost"
						elif bool(shot_rec.get("blocked", false)):
							done = "blocked"
						else:
							done = "saved" if bool(shot_rec.get("on_target", false)) else "missed"
				SimTelemetry.Ev.TOUCH:
					var by := ctx.players[int(e["p"])]
					var tk := int(e.get("kind", -1))
					if by.team == team and shot_tick < 0 and not res.has("behind") \
							and not SimTelemetry.is_pass_kind(tk) and tk != SimTelemetry.Touch.SHOT:
						var deepest := -INF
						var dir := ctx.pitch.attack_dir(team)
						for oid in ctx.opponent_ids(team):
							var o := ctx.players[oid]
							if o.on_pitch and not o.is_keeper:
								deepest = maxf(deepest, o.pos.x * dir)
						if by.pos.x * dir > deepest:
							res["behind"] = (ctx.tick_index - start) * SimConsts.DT
					if not flying.is_empty() and (by.team != team or not SimTelemetry.is_pass_kind(tk)):
						_passes["through" if flying[1] else "other"].append(
							[flying[0], 1.0 if by.team == team else 0.0, flying[2], flying[3], flying[4]])
						flying = []
					if by.team != team and done == "":
						if shot_tick >= 0:
							done = "saved" if by.is_keeper else "blocked"
						else:
							done = "lost"
		if t == _trace:
			for rec in SimDebug.between(ctx.tick_index - 1, ctx.tick_index):
				print("    t%.2f decision" % ((ctx.tick_index - start) * SimConsts.DT))
				for line in SimDebug.describe(rec).slice(0, TRACE_LINES):
					print("      " + line)
		if done != "":
			res["end"] = done
			break
	SimDebug.enabled = false
	for i in _why.size():
		_why[i] += int(ctx.tallies.off_ball.behind_why[i])
	for i in _gates.size():
		_gates[i] += int(ctx.tallies.decision.behind_gate[i])
		_gates_run[i] += int(ctx.tallies.decision.behind_gate_run[i])
	# Run out of clock after a shot nobody touched: the record says whether
	# it was ever on target.
	if res["end"] == "none" and shot_tick >= 0:
		res["end"] = "saved" if bool(shot_rec.get("on_target", false)) else "missed"
	res["best"] = best
	if t == _draw:
		frames.append(ToolBoard.snapshot(ctx, ctx.ball.intended_target))
		var gx := ctx.pitch.target_goal(team).x * ctx.pitch.attack_dir(0)
		ToolBoard.view_center = Vector2(gx - 20.0 * signf(gx), 0.0)
		ToolBoard.view_half = Vector2(24.0, 20.0)
		ToolBoard.px = 12.0
		var path := "res://runs/story/attack_%s_t%d.png" % [name, t]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://runs/story"))
		ToolBoard.sheet(ctx, frames, path)
		print("    drew %s (%s)" % [ProjectSettings.globalize_path(path), res["end"]])
	return res


## Price against arrival for every pass of ours: arrived is the next touch
## being ours. By price, with the parts' means.
func _report_passes() -> void:
	for kind in ["through", "other"]:
		var rows: Array = _passes[kind]
		if rows.is_empty():
			continue
		var brier := 0.0
		var b := {}
		for row in rows:
			brier += (row[0] - row[1]) * (row[0] - row[1])
			var k := mini(int(row[0] * 5.0), 4)
			var acc: Array = b.get(k, [0, 0.0, 0.0, 0.0, 0.0, 0.0])
			for j in 5:
				acc[j + 1] += row[j]
			acc[0] += 1
			b[k] = acc
		print("  %s balls: %d, Brier %.3f   (said, got | space lane struck)" % [kind, rows.size(), brier / rows.size()])
		var keys := b.keys()
		keys.sort()
		for k in keys:
			var a: Array = b[k]
			var n := float(a[0])
			print("    %.1f+  n %3d  %.2f %.2f | %.2f %.2f %.2f" % [k / 5.0, a[0], a[1] / n, a[2] / n, a[3] / n, a[4] / n, a[5] / n])
