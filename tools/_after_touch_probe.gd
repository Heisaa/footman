extends SceneTree
## What taking an arriving ball down was priced on, against what he has once
## it is down. The take-down is worth the best option as it would be played
## after the touch (`SimDecision.hold_score`): a pass on the list priced as
## struck after the touch (`set_success`), or a long ball only the touch buys
## (`SimPassOptions._after_touch_only`). Each take-down that deferred to a
## pass is followed to his next decision, if it comes within `NEXT` seconds
## and nobody else's comes first: that ball on his list then and its price,
## his hips off it at both moments, and what he played; the parts of the
## two prices (`SimDecision.PARTS`) and the men of theirs about the ball at
## each, so the part that falls between them is named.
##
##   godot --headless --script res://tools/_after_touch_probe.gd -- [--seeds 1,2] [--minutes 90]
##       [--exp Class.var=v,...] [--rows]


const NEXT := 0.6

var _last := -1
## The take-down being followed: {passer, team, mate, price, tick, off, after}.
var _follow := {}
var _rows_out := false
## Per group ("listed", "after"): [priced, next price or -1, off then, off at the next, picked it]
var _rows := {"listed": [], "after": []}
var _taken := 0
var _lost_first := 0
var _late := 0
## The presser read at each decision on an arriving ball: per opponent his
## time to the ball as `SimPassModel.press_cut` prices it, and without the
## reaction a man not yet closing is given; followed after a take-down for
## `TRACK` seconds to when he got there (`_track`).
const TRACK := 1.5
var _snap := {}
var _track := {}
## [priced, priced without the reaction, actual or INF]
var _arrivals: Array = []
## Per take-down followed to his next decision, in score units:
## [best after the touch, expected after the touch, expected as he picks next, best next]
var _values: Array = []
## Every mate's ball on the list at the take-down, not only the one it
## deferred to (selection-free): [mate, action, price, parts] per mate.
## Rows as `_parts_rows`, in `_all_rows`.
var _all_rows: Array = []
## Rows with both prices' parts: [parts then, parts next, nearest then, nearest next, within 3 m then, next]
var _parts_rows: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := [1]
	var minutes := 90.0
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seeds":
				seeds = []
				for s in v.split(","):
					seeds.append(int(s))
			"--minutes": minutes = float(v)
			"--exp": ToolExperiments.apply(v)
			"--rows": _rows_out = true
	SimDecision.probe = _probe
	SimDecision.debug_set_parts = true
	SimPassModel.debug_lane = true
	for sd in seeds:
		var opts := SimRunner.Options.new()
		opts.seed_value = int(sd)
		opts.minutes = minutes
		var m := SimRunner.build(opts)
		_last = -1
		_follow = {}
		while not m.finished:
			m.tick()
			_step_track(m.ctx)
	SimDecision.probe = Callable()
	_report()
	quit()


func _probe(ctx: SimContext, player: SimPlayer) -> void:
	if _last >= 0:
		_read_last(ctx)
	_snap = {}
	if ctx.ball.vel.length() > 5.0 and ctx.ball.last_touch_player != player.id:
		var rows := []
		for o in ctx.players:
			if o.team == player.team or not o.on_pitch:
				continue
			var ball := ctx.ball.pos
			var to_ball := SimConsts.horizontal(ball - o.pos)
			var d := to_ball.length()
			var closing := SimConsts.horizontal(o.vel).dot(to_ball / maxf(d, 1e-3))
			var re := 0.0 if closing > SimPassModel.PRESS_CLOSING else SimValueField.reaction_of(o)
			var up := float(maxi(o.recovery_ticks, o.commit_ticks if o.down or o.commit_airborne else 0)) * SimConsts.DT
			var at := Vector3(ball.x, 0.0, ball.z)
			rows.append([o.id, up + SimValueField.time_to_reach(o, at, re), up + SimValueField.time_to_reach(o, at, 0.0)])
		_snap = {"pid": player.id, "tick": ctx.tick_index, "rows": rows}
	if not _follow.is_empty() and player.id != int(_follow["passer"]):
		_lost_first += 1
		_follow = {}
	_last = player.id


## The nearest of theirs to the ball, and how many within 3 m.
func _press(ctx: SimContext, team: int) -> Vector2:
	var near := INF
	var n := 0
	for o in ctx.players:
		if o.team == team or not o.on_pitch:
			continue
		var d := SimConsts.horizontal_length(o.pos - ctx.ball.pos)
		near = minf(near, d)
		n += 1 if d <= 3.0 else 0
	return Vector2(near, n)


func _step_track(ctx: SimContext) -> void:
	if _track.is_empty():
		return
	var dt := float(ctx.tick_index - int(_track["tick"])) * SimConsts.DT
	var got: Dictionary = _track["got"]
	for r in _track["rows"]:
		var o := ctx.players[int(r[0])]
		if not got.has(o.id) and SimConsts.horizontal_length(o.pos - ctx.ball.pos) <= SimConsts.CONTROL_RANGE:
			got[o.id] = dt
	if dt < TRACK:
		return
	for r in _track["rows"]:
		var actual := float(got.get(int(r[0]), INF))
		if minf(float(r[1]), actual) <= 1.0 or float(r[2]) <= 1.0:
			_arrivals.append([float(r[1]), float(r[2]), actual])
	_track = {}


func _off(ctx: SimContext, p: SimPlayer, mate_id: int) -> float:
	var line := SimConsts.horizontal(ctx.players[mate_id].pos - ctx.ball.pos)
	return rad_to_deg(p.heading_dir().angle_to(line)) if line.length() > 0.1 else 0.0


## The decision just made, read off `SimDecision` before the next one.
func _read_last(ctx: SimContext) -> void:
	var pid := _last
	_last = -1
	var idx := SimDecision._last_pick
	if idx < 0 or idx >= SimDecision.candidates.size():
		return
	var picked: Dictionary = SimDecision.candidates[idx]
	var action := int(picked["action"])
	var p := ctx.players[pid]
	if not _follow.is_empty() and pid == int(_follow["passer"]):
		var f := _follow
		_follow = {}
		if float(ctx.tick_index - int(f["tick"])) * SimConsts.DT > NEXT:
			_late += 1
			return
		var mate := int(f["mate"])
		var best := -1.0
		var best_i := -1
		for i in SimDecision.candidates.size():
			var c: Dictionary = SimDecision.candidates[i]
			if not SimDecision.is_pass(int(c["action"])) or int(c.get("target", -1)) != mate:
				continue
			# The same kind of ball if it is there, else the best to him.
			var same := int(c["action"]) == int(f["action"])
			if best_i < 0 or same and int(SimDecision.candidates[best_i]["action"]) != int(f["action"]) \
					or (same == (int(SimDecision.candidates[best_i]["action"]) == int(f["action"])) and float(c["success"]) > best):
				best = float(c["success"])
				best_i = i
		var pr := _press(ctx, int(f["team"]))
		var wsum := 0.0
		var e2 := 0.0
		var b2 := -INF
		for i in SimDecision._weights.size():
			wsum += SimDecision._weights[i]
			e2 += SimDecision._weights[i] * SimDecision._scores[i]
			b2 = maxf(b2, SimDecision._scores[i])
		if wsum > 0.0 and not is_inf(float(f["v_best"])):
			_values.append([float(f["v_best"]), float(f["v_exp"]), e2 / wsum, b2])
		var every: Dictionary = f["every"]
		for t in every:
			var e: Dictionary = every[t]
			var bi := -1
			for i in SimDecision.candidates.size():
				var c: Dictionary = SimDecision.candidates[i]
				if int(c.get("target", -1)) == int(t) and int(c["action"]) == int(e["action"]) and c.has("lane_kinds") \
						and (bi < 0 or float(c["success"]) > float(SimDecision.candidates[bi]["success"])):
					bi = i
			if bi < 0 or SimDecision.cand_parts.size() < (bi + 1) * SimDecision.PARTS:
				continue
			var now2 := SimDecision.cand_parts.slice(bi * SimDecision.PARTS, (bi + 1) * SimDecision.PARTS)
			now2.append_array(SimDecision.candidates[bi]["lane_kinds"])
			_all_rows.append([e["parts"], now2, 0.0, 0.0, 0.0, 0.0, float(e["price"]),
				float(SimDecision.candidates[bi]["success"])])
		var then_parts: PackedFloat32Array = f["parts"]
		if best_i >= 0 and then_parts.size() == SimDecision.PARTS + 4 \
				and SimDecision.cand_parts.size() >= (best_i + 1) * SimDecision.PARTS \
				and SimDecision.candidates[best_i].has("lane_kinds"):
			var now := SimDecision.cand_parts.slice(best_i * SimDecision.PARTS, (best_i + 1) * SimDecision.PARTS)
			now.append_array(SimDecision.candidates[best_i]["lane_kinds"])
			_parts_rows.append([then_parts, now, (f["press"] as Vector2).x, pr.x, (f["press"] as Vector2).y, pr.y,
				float(f["price"]), best])
		var played := SimDecision.is_pass(action) and int(picked.get("target", -1)) == mate
		var row := [float(f["price"]), best, float(f["off"]), _off(ctx, p, mate), played]
		(_rows["after" if bool(f["after"]) else "listed"] as Array).append(row)
		if _rows_out:
			print("ROW %s t%d priced %.2f next %.2f off %.0f -> %.0f played %s" % [
				"after" if bool(f["after"]) else "listed", int(f["tick"]), row[0], row[1], row[2], row[3], played])
		return
	if not SimDecision._uncontrolled or action != SimDecision.Action.HOLD:
		return
	if _track.is_empty() and not _snap.is_empty() and int(_snap["pid"]) == pid:
		_track = {"tick": int(_snap["tick"]), "rows": _snap["rows"], "got": {}}
	var cont: Dictionary = SimDecision._continuation
	var after := not cont.is_empty()
	if not after:
		var b := SimDecision.hold_best
		if b < 0 or b >= SimDecision.candidates.size():
			return
		cont = SimDecision.as_controlled(SimDecision.candidates[b])
	if not SimDecision.is_pass(int(cont["action"])):
		return
	_taken += 1
	var mate_id := int(cont.get("target", -1))
	if mate_id < 0:
		return
	var every := {}
	for c in SimDecision.candidates:
		var t := int(c.get("target", -1))
		if t < 0 or not SimDecision.is_pass(int(c["action"])) or not c.has("set_parts"):
			continue
		var cc := SimDecision.as_controlled(c)
		if not every.has(t) or float(cc["success"]) > float(every[t]["price"]):
			every[t] = {"action": int(c["action"]), "price": float(cc["success"]), "parts": c["set_parts"]}
	var v_best := -INF
	var v_exp := 0.0
	for i in SimDecision._hold_scores.size():
		v_best = maxf(v_best, SimDecision._hold_scores[i])
		v_exp += SimDecision._hold_weights[i] * SimDecision._hold_scores[i]
	_follow = {"v_best": v_best, "v_exp": v_exp, "every": every, "passer": pid, "team": p.team, "mate": mate_id, "price": float(cont["success"]),
		"tick": ctx.tick_index, "off": _off(ctx, p, mate_id), "after": after,
		"action": int(cont["action"]), "parts": cont.get("set_parts", PackedFloat32Array()),
		"press": _press(ctx, p.team)}


func _report() -> void:
	if not _values.is_empty():
		var t := Vector4.ZERO
		for v in _values:
			t += Vector4(v[0], v[1], v[2], v[3])
		t /= float(_values.size())
		print("== the take-down's worth, score units, n %d: best after the touch %.4f, expected %.4f; at his next decision as he picks %.4f, best %.4f" % [
			_values.size(), t.x, t.y, t.z, t.w])
	print("== men of theirs to the ball after a take-down, n %d" % _arrivals.size())
	for w in [0.4, 0.6, 0.8, 1.0]:
		var pred := 0
		var pred0 := 0
		var real := 0
		var both := 0
		for a in _arrivals:
			pred += 1 if float(a[0]) <= w else 0
			pred0 += 1 if float(a[1]) <= w else 0
			real += 1 if float(a[2]) <= w else 0
			both += 1 if float(a[0]) <= w and float(a[2]) <= w else 0
		print("  within %.1f s: priced %d, priced without the reaction %d, got there %d (both %d)" % [w, pred, pred0, real, both])
	print("== the ball deferred to")
	_report_parts(_parts_rows)
	print("== every ball on the list at the take-down")
	_report_parts(_all_rows)
	_report_groups()


func _report_parts(rows: Array) -> void:
	if not rows.is_empty():
		var names := ["space", "in_time", "lane", "control", "struck",
			"lane: intercept", "lane: boot", "lane: body", "lane: presser"]
		var then := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
		var next := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
		var near := Vector4.ZERO
		var priced := 0.0
		var listed := 0.0
		for r in rows:
			for k in names.size():
				then[k] += float((r[0] as PackedFloat32Array)[k])
				next[k] += float((r[1] as PackedFloat32Array)[k])
			near += Vector4(float(r[2]), float(r[3]), float(r[4]), float(r[5]))
			priced += float(r[6])
			listed += float(r[7])
		var n := float(rows.size())
		print("parts, n %d: priced %.2f -> next %.2f" % [rows.size(), priced / n, listed / n])
		for k in names.size():
			print("  %-16s %.2f -> %.2f" % [names[k], then[k] / n, next[k] / n])
		print("  nearest of theirs %.1f -> %.1f m; within 3 m %.2f -> %.2f" % [near.x / n, near.y / n, near.z / n, near.w / n])


func _report_groups() -> void:
	print("take-downs deferring to a pass %d; someone else's decision first %d; his next past %.1f s %d" % [
		_taken, _lost_first, NEXT, _late])
	for g in _rows:
		var rows: Array = _rows[g]
		if rows.is_empty():
			continue
		var priced := 0.0
		var next := 0.0
		var on := 0
		var played := 0
		var behind := []
		for r in rows:
			priced += float(r[0])
			if float(r[1]) >= 0.0:
				next += float(r[1])
				on += 1
			played += 1 if r[4] else 0
		print("%-7s n %d: priced %.2f; on his list next %d, there %.2f (missing counted 0: %.2f); played %d" % [
			g, rows.size(), priced / rows.size(), on, next / maxf(on, 1), next / rows.size(), played])
		# By how far round he was when it was priced.
		for band in [[0.0, 60.0], [60.0, 110.0], [110.0, 181.0]]:
			var sub := rows.filter(func(r: Array) -> bool: return float(r[2]) >= band[0] and float(r[2]) < band[1])
			if sub.is_empty():
				continue
			var sp := 0.0
			var sn := 0.0
			for r in sub:
				sp += float(r[0])
				sn += maxf(float(r[1]), 0.0)
			print("    hips %3.0f-%3.0f off: n %3d, priced %.2f, next %.2f" % [band[0], band[1], sub.size(),
				sp / sub.size(), sn / sub.size()])
