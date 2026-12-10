class_name ClipFinder
extends RefCounted
## `diagnose`'s last block: the moments of the match most worth watching,
## found in the trace, so the owner watches seconds instead of nine minutes.
##
## Each detector is a picture an eye would call wrong -- a ball nobody goes for,
## the whole pitch round the ball, a carry the ball runs away from -- and ranks
## its moments by how bad they were. `--bookmarks` writes the worst of each as a
## bookmark (`ClipBookmark`), which `./run.sh view3d --from-bookmark` opens
## paused on the tick. Nothing here is a verdict; it is a list of places to look.

## Seconds without a touch, with the ball in play, before a loose ball counts.
const LOOSE_SECONDS := 3.0
## Outfielders of both sides inside `CROWD_RADIUS` of the ball.
const CROWD := 14
const CROWD_RADIUS := 12.0
## How far the ball gets from the man who last carried it, with nobody else
## touching it, inside `RUNAWAY_SECONDS` of his touch.
const RUNAWAY := 4.0
const RUNAWAY_SECONDS := 1.5
## A formation station moving faster than a sprinter can follow.
const STATION_SPEED := 8.0
## Two of one side standing within this of each other for `STACKED_SECONDS`.
const STACKED := 1.0
const STACKED_SECONDS := 2.0
## Moments of one kind closer than this are one moment.
const SAME_MOMENT := 10.0
## Moments kept per kind.
const KEEP := 3
## Jitter / dithering: outfielder near play reversing velocity twice quickly.
const DITHER_NEAR := 16.0
const DITHER_MIN_SPEED := 1.5
const DITHER_ANGLE_DEG := 115.0
const DITHER_WINDOW_S := 1.6
## Synchronized flock snap: teammates changing velocity together on one step
## outside post-turnover transitions and above smooth high-speed turning grip.
const FLOCK_MIN_DV := 2.2
const FLOCK_MIN_MEN := 4
const FLOCK_COS := 0.85
const FLOCK_FLIP_GRACE_S := 1.5
## Off-ball statue near live play.
const STATUE_MIN_D := 5.0
const STATUE_MAX_D := 15.0
const STATUE_SPEED := 0.35
const STATUE_SECONDS := 2.6


static func report(m: SimMatch, seed_value: int, flags: String, write: bool) -> void:
	var ctx := m.ctx
	var dead := _dead_ticks(ctx)
	var found := {
		"a loose ball nobody goes for": _loose_ball(ctx, dead),
		"everyone round the ball": _crowd(ctx, dead),
		"the ball runs away from its carrier": _runaway(ctx, dead),
		"a station outruns a sprinter": _station_jumps(ctx, dead),
		"two teammates on one spot": _stacked(ctx, dead),
		"a player dithers near the ball": _dither(ctx, dead),
		"a side snaps together like a flock": _flock(ctx, dead),
		"an off-ball statue near play": _statues(ctx, dead),
		"a teammate blocks his own ball": _self_interference(ctx),
		"a keeper uncanny moment": _keeper_uncanny(ctx, dead),
	}
	print("")
	print("Moments to watch  (worst %d of each; --bookmarks writes them for view3d --from-bookmark)" % KEEP)
	for kind in found:
		var moments: Array = _collapse(found[kind])
		print("  %-38s %d" % [kind, (found[kind] as Array).size()])
		for moment in moments:
			var tick: int = moment[0]
			var line := "    t%-7d %s  %s" % [tick, SimDebug.clock_text(float(tick) * SimConsts.DT
				* ctx.config.clock_rate), moment[2]]
			if write:
				var stem := ClipBookmark.write(seed_value, tick, "%s: %s" % [kind, moment[2]], flags)
				line += "   ./run.sh view3d --from-bookmark %s" % stem
			print(line)


## Ticks the ball was dead, as a set of [from, to) spans: from the whistle
## (ball out, a goal, a foul, a period) to the next touch.
static func _dead_ticks(ctx: SimContext) -> Array:
	var spans := []
	var since := -1
	for e in ctx.telemetry.events:
		var kind: int = e["ev"]
		var t := int(e["t"])
		if kind in [SimTelemetry.Ev.OUT_OF_PLAY, SimTelemetry.Ev.GOAL, SimTelemetry.Ev.FOUL,
				SimTelemetry.Ev.OFFSIDE, SimTelemetry.Ev.PERIOD, SimTelemetry.Ev.SET_PIECE]:
			if since < 0:
				since = t
		elif kind == SimTelemetry.Ev.TOUCH and since >= 0:
			spans.append(Vector2i(since, t))
			since = -1
	if since >= 0:
		spans.append(Vector2i(since, 1 << 30))
	return spans


static func _is_dead(dead: Array, tick: int) -> bool:
	for span in dead:
		if tick >= span.x and tick < span.y:
			return true
	return false


## Whether the ball was over a line at any trace sample between two ticks. A
## ball rolling out for a goal kick is untouched and not loose.
static func _went_out(ctx: SimContext, from: int, to: int) -> bool:
	var trace := ctx.telemetry.trace
	for i in range(from / SimConsts.TRACE_TICKS, mini(to / SimConsts.TRACE_TICKS + 1, trace.size())):
		var ball: Vector3 = trace[i][0]
		if absf(ball.x) > ctx.pitch.half_length or absf(ball.z) > ctx.pitch.half_width:
			return true
	return false


static func _tick_of(sample: int) -> int:
	return sample * SimConsts.TRACE_TICKS


static func _touch_ticks(ctx: SimContext) -> PackedInt32Array:
	var out := PackedInt32Array()
	for e in ctx.telemetry.events:
		if e["ev"] == SimTelemetry.Ev.TOUCH:
			out.append(int(e["t"]))
	return out


## In play, untouched and nearly still for `LOOSE_SECONDS` or more: a ball
## sitting on the grass with nobody going to it. A long ball in the air is
## untouched for as long and is not loose, so the time counted is time the
## ball was moving under 2 m/s. Scored in those seconds.
static func _loose_ball(ctx: SimContext, dead: Array) -> Array:
	var out := []
	var touches := _touch_ticks(ctx)
	var trace := ctx.telemetry.trace
	var step := float(SimConsts.TRACE_TICKS) * SimConsts.DT
	for i in range(1, touches.size()):
		if float(touches[i] - touches[i - 1]) * SimConsts.DT < LOOSE_SECONDS:
			continue
		var mid := (touches[i] + touches[i - 1]) / 2
		if _is_dead(dead, mid) or _went_out(ctx, touches[i - 1], touches[i]):
			continue
		var still := 0.0
		var first := -1
		for k in range(touches[i - 1] / SimConsts.TRACE_TICKS + 1, mini(touches[i] / SimConsts.TRACE_TICKS, trace.size())):
			if SimConsts.horizontal_length(trace[k][0] - trace[k - 1][0]) / step < 2.0:
				still += step
				if first < 0:
					first = _tick_of(k)
		if still >= LOOSE_SECONDS:
			out.append([first, still, "the ball sits %.1f s with nobody going to it" % still])
	return out


static func _crowd(ctx: SimContext, dead: Array) -> Array:
	var out := []
	var trace := ctx.telemetry.trace
	for i in trace.size():
		var tick := _tick_of(i)
		if _is_dead(dead, tick):
			continue
		var sample := trace[i]
		var ball := sample[0]
		var near := 0
		for pid in ctx.players.size():
			var p := ctx.players[pid]
			if p.is_keeper or pid + 1 >= sample.size():
				continue
			if SimConsts.horizontal_length(sample[pid + 1] - ball) <= CROWD_RADIUS:
				near += 1
		if near >= CROWD:
			out.append([tick, float(near), "%d outfielders within %.0f m of the ball" % [near, CROWD_RADIUS]])
	return out


## A carry touch, nothing else touching the ball for a while after it, and the
## ball more than `RUNAWAY` from the man in the trace. Measured while the ball
## is live: a whistle inside the window moves the ball to a restart, and the
## half-time one put it "27 m from its carrier" in most matches.
static func _runaway(ctx: SimContext, dead: Array = []) -> Array:
	var out := []
	var events := ctx.telemetry.events
	var trace := ctx.telemetry.trace
	var touches := []
	for e in events:
		if e["ev"] == SimTelemetry.Ev.TOUCH:
			touches.append(e)
	for k in touches.size():
		var e: Dictionary = touches[k]
		if int(e.get("kind", -1)) != SimTelemetry.Touch.DRIBBLE:
			continue
		var t := int(e["t"])
		var until := t + int(RUNAWAY_SECONDS / SimConsts.DT)
		if k + 1 < touches.size():
			until = mini(until, int(touches[k + 1]["t"]))
		var pid := int(e.get("p", -1))
		if pid < 0:
			continue
		var worst := 0.0
		for i in range(t / SimConsts.TRACE_TICKS + 1, until / SimConsts.TRACE_TICKS + 1):
			if i >= trace.size() or pid + 1 >= trace[i].size() or _is_dead(dead, _tick_of(i)):
				break
			worst = maxf(worst, SimConsts.horizontal_length(trace[i][0] - trace[i][pid + 1]))
		if worst > RUNAWAY:
			out.append([t, worst, "#%d is %.1f m from his own ball" % [ctx.players[pid].shirt, worst]])
	return out


static func _station_jumps(ctx: SimContext, dead: Array) -> Array:
	var out := []
	var shapes := ctx.telemetry.shape_trace
	var dt := float(SimConsts.TRACE_TICKS) * SimConsts.DT
	for i in range(1, shapes.size()):
		var tick := _tick_of(i)
		if _is_dead(dead, tick) or _is_dead(dead, _tick_of(i - 1)):
			continue
		var worst := 0.0
		var who := -1
		for pid in mini(shapes[i].size(), shapes[i - 1].size()):
			# The keeper's entry is an outfielder's shape he never takes
			# (`SimMatch._record_trace`).
			if ctx.players[pid].is_keeper:
				continue
			var speed := SimConsts.horizontal_length(shapes[i][pid] - shapes[i - 1][pid]) / dt
			if speed > worst:
				worst = speed
				who = pid
		if worst > STATION_SPEED and who >= 0:
			out.append([tick, worst, "#%d's station moves at %.1f m/s" % [ctx.players[who].shirt, worst]])
	return out


## Two of one side within `STACKED` of each other for `STACKED_SECONDS`: one
## body drawn through another.
static func _stacked(ctx: SimContext, dead: Array) -> Array:
	var out := []
	var trace := ctx.telemetry.trace
	var need := int(STACKED_SECONDS / (float(SimConsts.TRACE_TICKS) * SimConsts.DT))
	var run := {}
	for i in trace.size():
		var tick := _tick_of(i)
		var sample := trace[i]
		var seen := {}
		if not _is_dead(dead, tick):
			for team in 2:
				var ids: PackedInt32Array = ctx.team_players[team]
				for a in ids.size():
					for b in range(a + 1, ids.size()):
						var pa: int = ids[a]
						var pb: int = ids[b]
						if pb + 1 >= sample.size():
							continue
						if SimConsts.horizontal_length(sample[pa + 1] - sample[pb + 1]) <= STACKED:
							var key := Vector2i(pa, pb)
							seen[key] = true
							run[key] = int(run.get(key, 0)) + 1
							if run[key] == need:
								out.append([tick, float(need), "#%d and #%d of one side on one spot" % [
									ctx.players[pa].shirt, ctx.players[pb].shirt]])
		for key in run.keys():
			if not seen.has(key):
				run.erase(key)
	return out


## Whether `tick` is within `margin` ticks of any dead-ball span (restarts cause
## deliberate formation snaps that are not gameplay glitches).
static func _near_dead(dead: Array, tick: int, margin: int) -> bool:
	for span in dead:
		if tick >= span.x - margin and tick < span.y + margin:
			return true
	return false


## Outfielder near play whose velocity reverses sharply twice within
## `DITHER_WINDOW_S`: indecisive stuttering / target flip-flopping.
static func _dither(ctx: SimContext, dead: Array) -> Array:
	var out := []
	var trace := ctx.telemetry.trace
	if trace.size() < 4:
		return out
	var dt := float(SimConsts.TRACE_TICKS) * SimConsts.DT
	var cos_lim := cos(deg_to_rad(DITHER_ANGLE_DEG))
	var win_samples := int(ceil(DITHER_WINDOW_S / dt))
	var last_dir := {}     # pid -> Vector3
	var flips := {}        # pid -> Array of sample indices
	for i in range(1, trace.size()):
		var tick := _tick_of(i)
		if _near_dead(dead, tick, SimConsts.TICK_HZ):
			last_dir.clear()
			flips.clear()
			continue
		var cur := trace[i]
		var prev := trace[i - 1]
		var ball := cur[0]
		for p in ctx.players:
			if p.is_keeper or p.id + 1 >= cur.size() or p.id + 1 >= prev.size():
				continue
			var d_ball := SimConsts.horizontal_length(cur[p.id + 1] - ball)
			if d_ball > DITHER_NEAR:
				last_dir.erase(p.id)
				continue
			var v := SimConsts.horizontal(cur[p.id + 1] - prev[p.id + 1]) / dt
			var spd := v.length()
			if spd < DITHER_MIN_SPEED:
				continue
			var u := v / spd
			if last_dir.has(p.id) and u.dot(last_dir[p.id] as Vector3) <= cos_lim:
				var arr: Array = flips.get(p.id, [])
				arr.append(i)
				while not arr.is_empty() and i - int(arr[0]) > win_samples:
					arr.pop_front()
				flips[p.id] = arr
				if arr.size() >= 2:
					var span_s := float(i - int(arr[0])) * dt
					out.append([tick, float(arr.size()) / maxf(span_s, 0.2),
						"#%d reverses direction %d times in %.1f s (%.1f m from ball)" % [p.shirt, arr.size(), span_s, d_ball]])
			last_dir[p.id] = u
	return out


## True if `tick` falls within `grace` ticks after any recorded possession flip.
static func _after_flip(flips: PackedInt32Array, tick: int, grace: int) -> bool:
	for ft in flips:
		if ft > tick:
			break
		if tick - ft <= grace:
			return true
	return false


## Four or more teammates changing velocity in lockstep on a live frame:
## catches robotic mid-possession lurches while ignoring post-turnover transitions.
static func _flock(ctx: SimContext, dead: Array) -> Array:
	var out := []
	var trace := ctx.telemetry.trace
	if trace.size() < 3:
		return out
	var flips := PackedInt32Array()
	for e in ctx.telemetry.events:
		var ev := int(e["ev"])
		if ev == SimTelemetry.Ev.POSSESSION_END or ev == SimTelemetry.Ev.RECOVERY:
			flips.append(int(e["t"]))
	var flip_grace := int(round(FLOCK_FLIP_GRACE_S * float(SimConsts.TICK_HZ)))
	var dt := float(SimConsts.TRACE_TICKS) * SimConsts.DT
	for i in range(2, trace.size()):
		var tick := _tick_of(i)
		if _near_dead(dead, tick, SimConsts.TICK_HZ) or _after_flip(flips, tick, flip_grace):
			continue
		var s0 := trace[i - 2]
		var s1 := trace[i - 1]
		var s2 := trace[i]
		for team in 2:
			var dvs: Array[Vector3] = []
			for pid in ctx.team_players[team]:
				var p := ctx.players[pid]
				if p.is_keeper or pid + 1 >= s2.size() or pid + 1 >= s0.size():
					continue
				var v1 := SimConsts.horizontal(s1[pid + 1] - s0[pid + 1]) / dt
				var v2 := SimConsts.horizontal(s2[pid + 1] - s1[pid + 1]) / dt
				var dv := v2 - v1
				if dv.length() >= FLOCK_MIN_DV:
					dvs.append(dv.normalized())
			if dvs.size() < FLOCK_MIN_MEN:
				continue
			var cos_sum := 0.0
			var pairs := 0
			for a in dvs.size():
				for b in range(a + 1, dvs.size()):
					cos_sum += dvs[a].dot(dvs[b])
					pairs += 1
			var align := cos_sum / float(maxi(pairs, 1))
			if align >= FLOCK_COS:
				out.append([tick, float(dvs.size()) * align,
					"%s: %d outfielders snap together (align %.2f)" % [ctx.teams[team].short_name, dvs.size(), align]])
	return out


## Outfielder standing nearly motionless near active play for `STATUE_SECONDS`.
static func _statues(ctx: SimContext, dead: Array) -> Array:
	var out := []
	var trace := ctx.telemetry.trace
	if trace.size() < 4:
		return out
	var dt := float(SimConsts.TRACE_TICKS) * SimConsts.DT
	var need := int(ceil(STATUE_SECONDS / dt))
	var streak := {}
	for i in range(1, trace.size()):
		var tick := _tick_of(i)
		if _near_dead(dead, tick, SimConsts.TICK_HZ):
			streak.clear()
			continue
		var cur := trace[i]
		var prev := trace[i - 1]
		var ball_spd := SimConsts.horizontal_length(cur[0] - prev[0]) / dt
		if ball_spd < 0.5:
			continue
		for p in ctx.players:
			if p.is_keeper or p.id + 1 >= cur.size() or p.id + 1 >= prev.size():
				continue
			var d_ball := SimConsts.horizontal_length(cur[p.id + 1] - cur[0])
			var spd := SimConsts.horizontal_length(cur[p.id + 1] - prev[p.id + 1]) / dt
			if d_ball >= STATUE_MIN_D and d_ball <= STATUE_MAX_D and spd <= STATUE_SPEED:
				var c := int(streak.get(p.id, 0)) + 1
				streak[p.id] = c
				if c == need:
					out.append([tick, float(c) * dt,
						"#%d stands still for %.1f s (%.1f m from play)" % [p.shirt, float(c) * dt, d_ball]])
			else:
				streak.erase(p.id)
	return out


## A pass or shot inadvertently deflected/intercepted by a teammate who was not
## the intended receiver.
static func _self_interference(ctx: SimContext) -> Array:
	var out := []
	var events := ctx.telemetry.events
	for i in events.size():
		var e: Dictionary = events[i]
		var kind := int(e["ev"])
		if kind == SimTelemetry.Ev.SHOT and str(e.get("fate", "")) == "own player":
			var p := ctx.players[int(e["p"])]
			out.append([int(e["t"]), 2.0, "#%d's shot blocked by his own teammate" % p.shirt])
		elif kind == SimTelemetry.Ev.PASS_ATTEMPT:
			var passer := int(e["p"])
			var team := int(e["team"])
			var target := int(e.get("target", -1))
			var t0 := int(e["t"])
			for j in range(i + 1, mini(i + 24, events.size())):
				var nx: Dictionary = events[j]
				if int(nx["t"]) - t0 > int(1.5 * SimConsts.TICK_HZ):
					break
				if int(nx["ev"]) != SimTelemetry.Ev.TOUCH:
					continue
				if int(nx["t"]) == t0 and int(nx["p"]) == passer:
					continue
				var by := int(nx["p"])
				var tk := int(nx["kind"])
				if int(nx["team"]) == team and by != target and by != passer \
						and (tk == SimTelemetry.Touch.DEFLECTION or tk == SimTelemetry.Touch.BLOCK):
					out.append([int(nx["t"]), 1.5, "#%d's pass hits teammate #%d (%s)" % [
						ctx.players[passer].shirt, ctx.players[by].shirt, SimTelemetry.touch_name(tk)]])
				break
	return out


## Keeper frozen during a slow loose ball inside his 6-yard box, or a spill /
## parry into the central danger area that an opponent finishes or collects.
static func _keeper_uncanny(ctx: SimContext, dead: Array) -> Array:
	var out := []
	var trace := ctx.telemetry.trace
	var dt := float(SimConsts.TRACE_TICKS) * SimConsts.DT
	var need := int(ceil(1.0 / dt))
	var frozen := [0, 0]
	for i in range(1, trace.size()):
		var tick := _tick_of(i)
		if _is_dead(dead, tick):
			frozen = [0, 0]
			continue
		var cur := trace[i]
		var prev := trace[i - 1]
		var ball := cur[0]
		var bspd := SimConsts.horizontal_length(ball - prev[0]) / dt
		for team in 2:
			var k := ctx.teams[team].keeper()
			if k == null or k.id + 1 >= cur.size() or k.id + 1 >= prev.size():
				continue
			var goal := ctx.pitch.own_goal(team)
			var in_six := absf(ball.x - goal.x) <= SimConsts.GOAL_AREA_DEPTH \
				and absf(ball.z) <= SimConsts.GOAL_AREA_HALF_WIDTH and ball.y < 1.5
			var kpos := cur[k.id + 1]
			var kspd := SimConsts.horizontal_length(kpos - prev[k.id + 1]) / dt
			var kdist := SimConsts.horizontal_length(kpos - ball)
			if in_six and bspd < 2.0 and kdist > 1.8 and kspd < 1.0:
				frozen[team] += 1
				if frozen[team] == need:
					out.append([tick, kdist, "%s keeper #%d still while loose ball sits in 6-yd box (%.1f m off)" % [
						ctx.teams[team].short_name, k.shirt, kdist]])
			else:
				frozen[team] = 0
	var events := ctx.telemetry.events
	for i in events.size():
		var e: Dictionary = events[i]
		if int(e["ev"]) != SimTelemetry.Ev.PARRY:
			continue
		var where := str(e.get("where", ""))
		if where != "spilled" and where != "front":
			continue
		var kteam := int(e["team"])
		var t0 := int(e["t"])
		for j in range(i + 1, mini(i + 20, events.size())):
			var nx: Dictionary = events[j]
			if int(nx["t"]) - t0 > int(2.0 * SimConsts.TICK_HZ):
				break
			if int(nx["ev"]) == SimTelemetry.Ev.TOUCH and int(nx["team"]) != kteam:
				out.append([t0, 2.0, "%s keeper parry (%s) falls straight to opponent #%d" % [
					ctx.teams[kteam].short_name, where, ctx.players[int(nx["p"])].shirt]])
				break
	return out


## The worst `KEEP`, with moments of one kind within `SAME_MOMENT` merged into
## the worst of them.
static func _collapse(moments: Array) -> Array:
	var sorted := moments.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var out := []
	var apart := int(SAME_MOMENT / SimConsts.DT)
	for m in sorted:
		var near := false
		for kept in out:
			if absi(int(m[0]) - int(kept[0])) < apart:
				near = true
				break
		if not near:
			out.append(m)
		if out.size() >= KEEP:
			break
	return out
