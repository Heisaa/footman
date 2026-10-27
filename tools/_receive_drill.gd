extends SceneTree
## The receive, set: both sides in their shape, our deep midfielder plays a
## ground ball of about sixteen metres to a central midfielder, the nearest
## of theirs `--press` metres from him, and play runs until they touch it,
## it goes out, or `--seconds` pass. What a footballer does with that ball
## is what is read: a free man takes it down and looks, a pressed one plays
## it first time or lays it off, and the side keeps it for a spell of
## several passes rather than handing it over in one or two.
##
##   godot --headless --script res://tools/_receive_drill.gd -- [--trials 40] [--press 7]
##       [--closing 0] [--att 1.0] [--def 0.6] [--seconds 12] [--exp Class.var=v,...]
##       [--trace N] [--rows]
##
## Per run: seconds kept and passes completed a trial; the first receive's
## pick and the share the softmax gave taking it down; every decision of ours
## on a ball still arriving, by the press on him, played first time or taken
## down; every pass of ours, price against kept, first time or set, and the
## ball played when a safer one was on the list.
##
## `--rows` prints `RECV`, `PASS` and `ACT` lines for pooling. A pass is kept
## when the next man to decide on the ball is ours, which is what its price
## says. So is every act of ours on a ball at his feet (`ACT`): its price
## against whose decision came next, with the best pass on the list beside it.

var _press := 7.0
var _closing := 0.0
var _trace := -1
var _rows := false
var _draw := -1

## [press metres, first-time pass 1 / taken down 0 / other -1, hold share]
var _arrivals: Array = []
## [price, kept, first time, best price on the list, its share]
var _passes: Array = []
## [price, kept, press] for every ball taken down.
var _holds: Array = []
## [action, price, kept, press, seconds to the next decision, best pass price,
## its share, the act's share, challenge on him] for every act at his feet.
var _acts: Array = []
var _first_picks := {}
var _first_hold := 0.0
var _first_n := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var trials := 40
	var att := 1.0
	var def := 0.6
	var seconds := 12.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--trials": trials = int(v)
			"--press": _press = float(v)
			"--closing": _closing = float(v)
			"--att": att = float(v)
			"--def": def = float(v)
			"--seconds": seconds = float(v)
			"--exp": ToolExperiments.apply(v)
			"--trace": _trace = int(v)
			"--rows": _rows = true
			"--draw": _draw = int(v)
	print("receive drill, %d trials, ours %.2f v theirs %.2f, nearest of theirs %.1f m closing %.1f m/s, %.0f s" % [
		trials, att, def, _press, _closing, seconds])
	var deciding := [null]
	SimDecision.probe = func(_ctx: SimContext, p: SimPlayer) -> void: deciding[0] = p
	var kept_secs := 0.0
	var kept_all := 0
	var completed := 0
	for t in trials:
		var r := _trial(t, att, def, seconds, deciding)
		kept_secs += r[0]
		completed += r[1]
		if r[0] >= seconds - 0.01:
			kept_all += 1
	print("  kept to the clock %d%%, seconds kept %.1f, passes completed %.1f a trial" % [
		100 * kept_all / trials, kept_secs / trials, float(completed) / trials])
	_report()
	SimDecision.probe = Callable()
	quit()


func _trial(t: int, att: float, def: float, seconds: float, deciding: Array) -> Array:
	var sc := _make()
	var opts := SimRunner.Options.new()
	opts.seed_value = 7001 + t
	opts.minutes = 90.0
	opts.home_quality = att
	opts.away_quality = def
	opts.scenario = sc
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var team := sc.attacking_team
	var receiver_id: int = sc.get_meta("receiver")
	var start := ctx.tick_index
	var end_ticks := int(seconds / SimConsts.DT)
	var lost := false
	var first_done := false
	var completed := 0
	# The ball of ours in hand: [passer, price, first time, best price, best
	# share, kind, parts, press, closing], settled as the price reads it --
	# whose man next decides on the ball. `first` is whose touch came first.
	var pending: Array = []
	# A ball taken down: [man, price, press], settled at the next decision on
	# the ball, his own included -- still his side's is kept.
	var held: Array = []
	# The act at his feet in hand, settled at the next decision on the ball.
	var act: Array = []
	var first := -1
	var first_info := {}
	var struck_at := []
	# The flight of the ball in hand: strike tick, where everyone stood then,
	# its highest, and when it first came back under 0.3 m.
	var fl := {}
	var decided_tick := -1
	var ev: Array[Dictionary] = ctx.telemetry.events
	var frames := []
	while ctx.tick_index - start < end_ticks and not lost:
		deciding[0] = null
		var before := ev.size()
		m.tick()
		if t == _draw and (ctx.tick_index - start) % 15 == 0:
			frames.append(ToolBoard.snapshot(ctx, receiver_id))
		var b := ctx.ball
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			if int(e["ev"]) == SimTelemetry.Ev.PASS_ATTEMPT and int(e["team"]) == team:
				struck_at = [b.pos, e.get("to", b.pos)]
				var where := []
				for q in ctx.players:
					where.append(q.pos)
				fl = {"tick": ctx.tick_index, "at": where, "apex": b.pos.y, "down": -1}
			if int(e["ev"]) == SimTelemetry.Ev.PASS_OUTCOME and int(e["team"]) == team:
				if bool(e.get("ok", false)):
					completed += 1
				if first < 0:
					first = 1 if bool(e.get("ok", false)) else 0
					var won_by := int(e.get("receiver", 0))
					first_info = {"rec": SimRole.name_of(ctx.players[won_by].role),
						"meant": int(e.get("receiver", -1)) == int(pending[9]) if pending.size() > 9 else false,
						"y": snappedf(b.pos.y, 0.01), "off_aim": snappedf(SimConsts.horizontal_length(b.pos - pending[10]), 0.1) if pending.size() > 10 else -1.0}
					if not fl.is_empty():
						first_info["to_strike"] = snappedf(float(fl["tick"] - decided_tick) * SimConsts.DT, 0.01)
						first_info["to_first"] = snappedf(float(ctx.tick_index - int(fl["tick"])) * SimConsts.DT, 0.01)
						first_info["down"] = snappedf(float(int(fl["down"]) - int(fl["tick"])) * SimConsts.DT, 0.01) if int(fl["down"]) >= 0 else -1.0
						first_info["apex"] = snappedf(float(fl["apex"]), 0.01)
						first_info["won_ran"] = snappedf(SimConsts.horizontal_length(b.pos - fl["at"][won_by]), 0.1)
						if pending.size() > 9 and int(pending[9]) >= 0:
							first_info["meant_ran"] = snappedf(SimConsts.horizontal_length(b.pos - fl["at"][int(pending[9])]), 0.1)
					if struck_at.size() == 2:
						var line := SimConsts.horizontal(struck_at[1] - struck_at[0])
						if line.length() > 0.5:
							struck_at.append(SimConsts.horizontal(b.pos - struck_at[0]).dot(line.normalized()) / line.length())
		if not fl.is_empty() and first < 0:
			fl["apex"] = maxf(float(fl["apex"]), b.pos.y)
			if int(fl["down"]) < 0 and float(fl["apex"]) > 0.5 and b.pos.y < 0.3:
				fl["down"] = ctx.tick_index
		var p: SimPlayer = deciding[0]
		var theirs_now := p != null and p.team != team
		if b.last_touch_player >= 0 and ctx.players[b.last_touch_player].is_keeper \
				and ctx.players[b.last_touch_player].team != team:
			theirs_now = true
		if not ctx.in_play:
			theirs_now = true
		var settled := theirs_now or (p != null and not pending.is_empty() and p.id != int(pending[0]))
		if settled and not pending.is_empty():
			var kept := 0.0 if theirs_now else 1.0
			_passes.append([pending[1], kept, pending[2], pending[3], pending[4]])
			if _rows:
				print("PASS " + JSON.stringify({"p": snappedf(pending[1], 0.001), "ok": int(kept), "first": first,
					"ft": int(pending[2]), "best": snappedf(pending[3], 0.001), "kind": pending[5], "parts": pending[6],
					"press": snappedf(pending[7], 0.1), "closing": snappedf(pending[8], 0.1),
					"along": snappedf(struck_at[2], 0.01) if struck_at.size() > 2 else -1.0,
					"len": snappedf(SimConsts.horizontal_length(struck_at[1] - struck_at[0]), 0.1) if struck_at.size() >= 2 else -1.0,
					"raw": pending[11], "after": pending[12], "at_first": first_info, "trial": t, "flight": pending[13], "x": pending[14], "tick": pending[15]}))
			pending = []
		if not held.is_empty() and (theirs_now or p != null):
			_holds.append([held[1], 0.0 if theirs_now else 1.0, held[2]])
			held = []
		if not act.is_empty() and (theirs_now or p != null):
			act[2] = 0.0 if theirs_now else 1.0
			act[4] = float(ctx.tick_index - int(act[4])) * SimConsts.DT
			_acts.append(act)
			if _rows:
				print("ACT " + JSON.stringify({"a": act[0], "p": snappedf(act[1], 0.001), "ok": int(act[2]),
					"press": snappedf(act[3], 0.1), "dt": snappedf(act[4], 0.01), "pass": snappedf(act[5], 0.001),
					"pass_share": snappedf(act[6], 0.001), "share": snappedf(act[7], 0.001),
					"chal": snappedf(act[8], 0.01), "trial": t, "tick": act[14], "bparts": act[9], "best": act[10], "onward": act[11],
					"parts": act[12], "x": int(act[13])}))
			act = []
		if theirs_now:
			lost = true
			if t == _trace:
				print("    t%.2f theirs (#%d)" % [(ctx.tick_index - start) * SimConsts.DT, b.last_touch_player])
			continue
		if p == null or SimDecision._last_pick < 0 or SimDecision._last_pick >= SimDecision.candidates.size():
			continue
		var c: Dictionary = SimDecision.candidates[SimDecision._last_pick]
		var a := int(c["action"])
		var total := 0.0
		for w in SimDecision._weights:
			total += w
		total = maxf(total, 1e-9)
		var opp := ctx.nearest_to(b.pos, SimConsts.other_team(team))
		var press := opp.dist_to(b.pos) if opp != null else 99.0
		if not SimDecision._uncontrolled:
			var bp := -1.0
			var bp_share := 0.0
			var bi := -1
			for ci in SimDecision.candidates.size():
				var cc: Dictionary = SimDecision.candidates[ci]
				if SimDecision.is_pass(int(cc["action"])) and float(cc["success"]) > bp:
					bp = float(cc["success"])
					bp_share = SimDecision._weights[ci] / total if ci < SimDecision._weights.size() else 0.0
					bi = ci
			# The best pass's parts, kind and length, and how many passes were on.
			var bparts := []
			var binfo := {}
			if bi >= 0:
				var bc: Dictionary = SimDecision.candidates[bi]
				if SimDecision.cand_parts.size() >= (bi + 1) * SimDecision.PARTS:
					for j in SimDecision.PARTS:
						bparts.append(snappedf(SimDecision.cand_parts[bi * SimDecision.PARTS + j], 0.001))
				binfo = {"kind": SimDecision.Action.keys()[int(bc["action"])],
					"len": snappedf(SimConsts.horizontal_length(Vector3(bc["point"]) - b.pos), 0.1),
					"onward": snappedf(SimDecision.onward_loss(ctx, p, bc), 0.001),
					"n": SimDecision.candidates.filter(func(x): return SimDecision.is_pass(int(x["action"]))).size()}
			# Every pass on the list of a pressed man: how far its line turns
			# from the man on him (0 straight at him, 180 straight away), its
			# lane and its price.
			if _rows and opp != null and press < 2.5:
				var to_o := SimConsts.horizontal(opp.pos - b.pos).normalized()
				for ci in SimDecision.candidates.size():
					var cc: Dictionary = SimDecision.candidates[ci]
					if not SimDecision.is_pass(int(cc["action"])):
						continue
					var line := SimConsts.horizontal(Vector3(cc["point"]) - b.pos)
					var ang := rad_to_deg(acos(clampf(line.normalized().dot(to_o), -1.0, 1.0))) if line.length() > 0.1 else -1.0
					var pp := _parts_of(ci)
					var wu := SimExecution.windup_of(ctx, p, cc)
					var fc := 0.0
					var pc := 0.0
					if line.length() > 0.1:
						fc = SimPassModel.foot_cut(opp, opp.pos + SimConsts.horizontal(opp.vel) * wu, b.pos, line.normalized(),
							SimPassModel.foot_takes(ctx, p, opp))
						pc = SimPassModel.press_cut(opp, b.pos, wu, SimPassModel.press_takes(ctx, p, opp))
					print("LIST " + JSON.stringify({"fc": snappedf(fc, 0.001), "pc": snappedf(pc, 0.001),
						"wu": snappedf(wu, 0.01), "tick": ctx.tick_index, "to": int(cc.get("target", -1)), "body": snappedf(rad_to_deg(SimConsts.horizontal(b.pos - p.pos).angle_to(line)), 1.0) if SimConsts.horizontal(b.pos - p.pos).length() > 0.05 else -1.0, "bdist": snappedf(SimConsts.horizontal_length(b.pos - p.pos), 0.01), "ft": int(bool(cc.get("first_time", false))), "x": int(SimDecision.debug_explored),"kind": SimDecision.Action.keys()[int(cc["action"])], "ang": snappedf(ang, 1.0),
						"len": snappedf(line.length(), 0.1), "p": snappedf(float(cc["success"]), 0.001), "parts": pp,
						"press": snappedf(press, 0.1), "trial": t, "chosen": int(ci == SimDecision._last_pick),
						"opp_v": snappedf(SimConsts.horizontal(opp.vel).length(), 0.1)}))
			var own := SimDecision._weights[SimDecision._last_pick] / total if SimDecision._last_pick < SimDecision._weights.size() else 0.0
			# His support: the nearest teammate, and how many are within 10 m.
			var mate := 99.0
			var n10 := 0
			for q in ctx.players:
				if q.team != team or q == p or q.is_keeper or not q.on_pitch:
					continue
				var dq := q.dist_to(b.pos)
				mate = minf(mate, dq)
				if dq < 10.0:
					n10 += 1
			# Each teammate within 25 m of a pressed man: his offer, how far,
			# the lane to him, his marker, and the price of the best pass to him.
			if _rows and press < 2.0:
				for q in ctx.players:
					if q.team != team or q == p or q.is_keeper or not q.on_pitch or q.dist_to(b.pos) > 25.0:
						continue
					var qbest := -1.0
					for cc in SimDecision.candidates:
						if SimDecision.is_pass(int(cc["action"])) and int(cc.get("target", -1)) == q.id:
							qbest = maxf(qbest, float(cc["success"]))
					var mk := ctx.nearest_to(q.pos, SimConsts.other_team(team))
					var rel := SimConsts.horizontal(q.pos - b.pos)
					var to_o := SimConsts.horizontal(opp.pos - b.pos) if opp != null else Vector3.ZERO
					print("SUP " + JSON.stringify({"trial": t, "tick": ctx.tick_index, "id": q.id,
						"role": SimRole.name_of(q.role), "kind": SimOffBall.KIND_NAMES[SimOffBall.intent_of(ctx, q)],
						"d": snappedf(rel.length(), 0.1), "fwd": snappedf(rel.x * ctx.pitch.attack_dir(team), 0.1),
						"ang": snappedf(rad_to_deg(rel.normalized().angle_to(to_o.normalized())), 1.0) if to_o.length() > 0.1 else -1.0,
						"lane": snappedf(SimOffBall.lane_open(ctx, b.pos, q.pos, team), 0.01),
						"mk": snappedf(mk.dist_to(q.pos), 0.1) if mk != null else 99.0,
						"p": snappedf(qbest, 0.01), "press": snappedf(press, 0.1)}))
			binfo["mate"] = snappedf(mate, 0.1)
			binfo["n10"] = n10
			act = [SimDecision.Action.keys()[a], float(c["success"]), -1.0, press, ctx.tick_index, bp, bp_share,
				own, ctx.challenge_on(p), bparts, binfo, snappedf(SimDecision.onward_loss(ctx, p, c), 0.001),
				_parts_of(SimDecision._last_pick), SimDecision.debug_explored, ctx.tick_index]
		if SimDecision._uncontrolled:
			var hold_share := 0.0
			for ci in SimDecision.candidates.size():
				if int(SimDecision.candidates[ci]["action"]) == SimDecision.Action.HOLD and ci < SimDecision._weights.size():
					hold_share += SimDecision._weights[ci] / total
			var kind := -1
			if SimDecision.is_pass(a):
				kind = 1
			elif a == SimDecision.Action.HOLD:
				kind = 0
			_arrivals.append([press, kind, hold_share])
			if kind == 0:
				held = [p.id, float(c["success"]), press]
			if _rows:
				print("RECV %.2f %d %.3f %s" % [press, kind, hold_share, SimDecision.Action.keys()[a]])
			if not first_done and p.id == receiver_id:
				first_done = true
				_first_n += 1
				_first_hold += hold_share
				var key: String = SimDecision.Action.keys()[a]
				_first_picks[key] = int(_first_picks.get(key, 0)) + 1
		if SimDecision.is_pass(a):
			var best := -1.0
			var best_share := 0.0
			for ci in SimDecision.candidates.size():
				var cc: Dictionary = SimDecision.candidates[ci]
				if SimDecision.is_pass(int(cc["action"])) and float(cc["success"]) > best:
					best = float(cc["success"])
					best_share = SimDecision._weights[ci] / total if ci < SimDecision._weights.size() else 0.0
			var parts := []
			var at := SimDecision._last_pick * SimDecision.PARTS
			if SimDecision.cand_parts.size() >= at + SimDecision.PARTS:
				for j in SimDecision.PARTS:
					parts.append(snappedf(SimDecision.cand_parts[at + j], 0.001))
			var closing := 0.0
			if opp != null:
				var to_b := SimConsts.horizontal(b.pos - opp.pos)
				closing = SimConsts.horizontal(opp.vel).dot(to_b / maxf(to_b.length(), 1e-3))
			# A lofted ball: how far to the man, and its side's race to the
			# drop that `SimPassOptions.second_ball` adds from 30 m.
			var raw := -1.0
			var after := -1.0
			if a == SimDecision.Action.LOFTED_PASS and int(c.get("target", -1)) >= 0:
				raw = snappedf(SimConsts.horizontal_length(ctx.players[int(c["target"])].pos - b.pos), 0.1)
				after = snappedf(ctx.value.control_at_time(ctx, c["point"], team,
					float(c["flight"]) + SimExecution.windup_of(ctx, p, c) + SimPassOptions.SECOND_BALL_AFTER, p.id), 0.01)
			pending = [p.id, float(c["success"]), bool(c.get("first_time", false)), best, best_share,
				SimDecision.Action.keys()[a], parts, press, closing, int(c.get("target", -1)),
				c.get("point", b.pos), raw, after, float(c.get("flight", -1.0)), int(SimDecision.debug_explored), ctx.tick_index]
			first_info = {}
			# A first-time ball is struck in the tick it is chosen.
			if fl.is_empty() or int(fl["tick"]) != ctx.tick_index:
				fl = {}
			decided_tick = ctx.tick_index
			first = -1
		if t == _trace:
			print("    t%.2f #%d %s %s price %.2f press %.1f" % [(ctx.tick_index - start) * SimConsts.DT, p.id,
				"arriving" if SimDecision._uncontrolled else "at feet", SimDecision.Action.keys()[a],
				float(c["success"]), press])
			# The list as it was scored, best first.
			var order := range(SimDecision.candidates.size())
			order.sort_custom(func(x, y): return float(SimDecision.candidates[x].get("score", -INF)) > float(SimDecision.candidates[y].get("score", -INF)))
			for ci in order.slice(0, 6):
				var cc: Dictionary = SimDecision.candidates[ci]
				print("        %-12s to %3d  succ %.2f set %.2f  gain %+.4f  loss %.4f  bias %.2f  score %+.4f  share %.2f%s" % [
					SimDecision.Action.keys()[int(cc["action"])].to_lower(), int(cc.get("target", -1)),
					float(cc["success"]), float(cc.get("set_success", -1.0)), float(cc["gain"]), float(cc["loss"]),
					float(cc.get("bias", 1.0)), float(cc.get("score", 0.0)),
					SimDecision._weights[ci] / total if ci < SimDecision._weights.size() else 0.0,
					"  look %.2f" % float(cc["scan"]) if cc.has("scan") else ""])
	if t == _draw:
		frames.append(ToolBoard.snapshot(ctx, receiver_id))
		ToolBoard.view_center = Vector2(0.0, 0.0)
		ToolBoard.view_half = Vector2(40.0, 30.0)
		ToolBoard.px = 9.0
		var path := "res://runs/story/receive_t%d.png" % t
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://runs/story"))
		ToolBoard.sheet(ctx, frames, path)
		print("    drew %s" % ProjectSettings.globalize_path(path))
	var secs := float(ctx.tick_index - start) * SimConsts.DT
	return [secs, completed]


func _parts_of(i: int) -> Array:
	var out := []
	if i >= 0 and SimDecision.cand_parts.size() >= (i + 1) * SimDecision.PARTS:
		for j in SimDecision.PARTS:
			out.append(snappedf(SimDecision.cand_parts[i * SimDecision.PARTS + j], 0.001))
	return out


## Our deep midfielder on the ball at -18 m, the central midfielder sixteen
## metres ahead of him and across, the nearest of theirs put `_press` metres
## off the receiver on the side of their goal. Everyone else where the shape
## had them.
func _make() -> SimScenario:
	var press := _press
	var closing := _closing
	var sc := SimScenarios._make("receive", "a ball into midfield, the receiver %.0f m from the nearest man" % press,
		"Free, he takes it down and looks; pressed, he plays it first time or lays it off.", 12.0,
		func(s: SimScenario, ctx: SimContext) -> void:
			var team := s.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var passer := SimScenarios._one(ctx, team, [SimRole.DM, SimRole.CB])
			var receiver: SimPlayer = null
			for q in SimScenarios._of_role(ctx, team, SimRole.CM) + SimScenarios._of_role(ctx, team, SimRole.AM):
				if q != passer:
					receiver = q
					break
			var at := Vector3(-18.0 * dir, 0.0, -4.0)
			s.settle(ctx, at + Vector3(0.6 * dir, 0.0, 0.0), passer)
			passer.pos = at
			receiver.pos = at + Vector3(14.0 * dir, 0.0, 8.0)
			SimScenarios._face(passer, receiver.pos)
			SimScenarios._face(receiver, passer.pos)
			var marker := SimScenarios._nearest_outfielder(ctx, SimConsts.other_team(team), receiver.pos)
			if marker != null:
				marker.pos = receiver.pos + Vector3(press * 0.8 * dir, 0.0, press * 0.6)
				SimScenarios._face(marker, receiver.pos)
				marker.vel = SimConsts.horizontal(receiver.pos - marker.pos).normalized() * closing
			# The ball in is not the question: nobody else of theirs within 7 m
			# of its line, and the marker the nearest man to the receiver.
			var lane := SimConsts.horizontal(receiver.pos - at)
			var u := lane.normalized()
			for q in ctx.players:
				if q.team == team or q.is_keeper or q == marker:
					continue
				var r := SimConsts.horizontal(q.pos - at)
				var along := clampf(r.dot(u), 0.0, lane.length())
				var off := r - u * along
				if off.length() < 7.0:
					q.pos = at + u * along + (off.normalized() if off.length() > 0.1 else Vector3(-u.z, 0.0, u.x)) * 7.0
				var to_r := SimConsts.horizontal(q.pos - receiver.pos)
				if to_r.length() < press + 1.5:
					q.pos = receiver.pos + to_r.normalized() * (press + 1.5)
			s.set_meta("receiver", receiver.id)
			ctx.update_possession()
			var c := {"action": SimDecision.Action.GROUND_PASS, "point": receiver.pos,
				"target": receiver.id, "pace": 0.55, "first_time": false}
			SimExecution.wind_up(ctx, passer, c, SimExecution.windup_of(ctx, passer, c)))
	return sc


func _report() -> void:
	if _first_n > 0:
		var picks := ""
		for k in _first_picks:
			picks += " %s %d," % [k.to_lower(), _first_picks[k]]
		print("  the first receive (%d): softmax share for taking it down %.2f; picked%s" % [
			_first_n, _first_hold / _first_n, picks])
	print("  every ball of ours still arriving, by the nearest of theirs:")
	for band in [[0.0, 2.0], [2.0, 4.0], [4.0, 7.0], [7.0, 99.0]]:
		var n := 0
		var ft := 0
		var down := 0
		var share := 0.0
		for r in _arrivals:
			if float(r[0]) >= band[0] and float(r[0]) < band[1]:
				n += 1
				share += float(r[2])
				if int(r[1]) == 1:
					ft += 1
				elif int(r[1]) == 0:
					down += 1
		if n > 0:
			print("    %2.0f-%2.0f m  n %4d  first-time pass %3.0f%%  taken down %3.0f%%  other %3.0f%%  share to take it down %.2f" % [
				band[0], minf(band[1], 99.0), n, 100.0 * ft / n, 100.0 * down / n, 100.0 * (n - ft - down) / n, share / n])
	for band in [[0.0, 2.0], [2.0, 4.0], [4.0, 7.0], [7.0, 99.0]]:
		var hs := _holds.filter(func(r): return float(r[2]) >= band[0] and float(r[2]) < band[1])
		if not hs.is_empty():
			var said := 0.0
			var got := 0.0
			for r in hs:
				said += float(r[0])
				got += float(r[1])
			print("  taken down, %2.0f-%2.0f m: %d, priced %.2f, his side's at the next decision %.2f" % [
				band[0], minf(band[1], 99.0), hs.size(), said / hs.size(), got / hs.size()])
	for ft in [true, false]:
		var n := 0
		var said := 0.0
		var got := 0.0
		for r in _passes:
			if bool(r[2]) == ft:
				n += 1
				said += float(r[0])
				got += float(r[1])
		if n > 0:
			print("  passes %s: %d, priced %.2f, kept %.2f" % ["first time" if ft else "set", n, said / n, got / n])
	print("  every act of ours at his feet, by the nearest of theirs: n, priced, his side's at the next decision, seconds to it, best pass on the list (price, share):")
	var kinds := {}
	for r in _acts:
		kinds[r[0]] = true
	for k in kinds:
		for band in [[0.0, 2.0], [2.0, 4.0], [4.0, 7.0], [7.0, 99.0]]:
			var rs := _acts.filter(func(r): return r[0] == k and float(r[3]) >= band[0] and float(r[3]) < band[1])
			if rs.size() < 3:
				continue
			var said := 0.0
			var got := 0.0
			var dt := 0.0
			var bp := 0.0
			var bs := 0.0
			for r in rs:
				said += float(r[1])
				got += float(r[2])
				dt += float(r[4])
				bp += maxf(float(r[5]), 0.0)
				bs += float(r[6])
			var m := float(rs.size())
			print("    %-14s %2.0f-%2.0f m  n %4d  priced %.2f  kept %.2f  %.2f s  pass %.2f at %.2f" % [
				String(k).to_lower(), band[0], minf(band[1], 99.0), rs.size(), said / m, got / m, dt / m, bp / m, bs / m])
	var n_all := _passes.size()
	if n_all > 0:
		var risky := 0
		var risky_kept := 0.0
		for r in _passes:
			# A ball under 0.9 chosen with one over 0.95 on the list.
			if float(r[0]) < 0.9 and float(r[3]) >= 0.95:
				risky += 1
				risky_kept += float(r[1])
		print("  first-time share of passes %.0f%%; a ball under 0.9 played with one over 0.95 on: %d of %d, kept %.2f" % [
			100.0 * _passes.filter(func(r): return bool(r[2])).size() / n_all, risky, n_all,
			risky_kept / maxf(risky, 1)])
