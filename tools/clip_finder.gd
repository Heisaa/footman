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


static func report(m: SimMatch, seed_value: int, flags: String, write: bool) -> void:
	var ctx := m.ctx
	var dead := _dead_ticks(ctx)
	var found := {
		"a loose ball nobody goes for": _loose_ball(ctx, dead),
		"everyone round the ball": _crowd(ctx, dead),
		"the ball runs away from its carrier": _runaway(ctx),
		"a station outruns a sprinter": _station_jumps(ctx, dead),
		"two teammates on one spot": _stacked(ctx, dead),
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
## ball more than `RUNAWAY` from the man in the trace.
static func _runaway(ctx: SimContext) -> Array:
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
			if i >= trace.size() or pid + 1 >= trace[i].size():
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
