extends SceneTree
## The moments of a match that bear on one question, for a clip reel: every
## through ball (its price, whether struck to feet, who got it) and every shot (how far out, how it ended), by
## tick. `--bookmarks` writes each as `bookmarks/reel/seedN-tT.md` for
## `./run.sh clip --from-bookmark res://bookmarks/reel/seedN-tT --exp ...`; the clip starts
## `MARK_PRELUDE` (5 s) before the tick.
##
##   godot --headless --script res://tools/_moments.gd -- [--seed 2] [--minutes 30]
##       [--home 1.0] [--away 1.0] [--exp Class.var=v,...] [--urgency U] [--bookmarks]
##       [--turns]: the turns instead -- a man within `TURN_NEAR` of the ball
##       going from `TURN_FROM` or faster to running the other way, 120
##       degrees or more, inside `TURN_WITHIN`
##       [--pressed]: the passes instead that were wound up with an opponent
##       within `PRESS_NEAR` of the ball closing on it at `PRESS_CLOSING` or
##       more, their price and who touched the ball next: theirs in the
##       wind-up is a pass that did not arrive
##       [--long]: with `--pressed`'s fate, every ground pass of `LONG` metres
##       or more instead of the pressed ones, forward or back and from where
##       [--lofted]: with `--long`, the lofted passes of `LONG_LOFTED` metres
##       or more instead of the ground ones
##       [--carries]: the carries instead played with an opponent within
##       `PRESS_NEAR` of the ball closing at `PRESS_CLOSING` or more, their
##       price and who touched the ball next
##       [--one-twos]: every one-two the pattern fired instead: whether the
##       wall gave it back to the runner and how, and who had it next
##       [--waits]: the strikes instead whose wind-up was stretched for him to
##       come round the ball (`SimExecution.plant_wait`), by how much
##       [--lay-offs]: the short ground balls instead struck across the
##       body (`SimExecution.lay_off_arc`), how far round, the nearest of
##       theirs, and who touched the ball next
##       [--across]: the footed balls instead sent more than `ACROSS_DEG`
##       off his facing the tick before (`SimStrikeModel.swing_reach`): the
##       kind, how far off, the pace, and whether met first time
##       [--take-downs]: the arriving balls instead a man took down with
##       nobody of theirs within `FREE_NEAR` of him (`SimDecision.hold_expected`)
##       [--received]: the passes of `PASS_FROM` or more instead that their
##       man took with one of theirs within `TIGHT` of him, and what that man
##       was doing
##       [--cuts]: the cuts instead -- a man within `TURN_NEAR` of the ball
##       whose run, at `CUT_FROM` or faster, is 60-120 degrees off where it
##       was `CUT_OVER` before, the tick listed where the cut began


const TURN_NEAR := 4.0
const TURN_FROM := 4.5
const TURN_WITHIN := 1.2
const PRESS_NEAR := 2.0
const LONG := 20.0
## `--lofted`: a lofted ball this long or more, the second ball's own threshold
## (`SimPassOptions.SECOND_BALL_FROM`).
const LONG_LOFTED := 30.0
const PRESS_CLOSING := 3.0
const CUT_FROM := 3.0
const CUT_OVER := 0.6
const ACROSS_DEG := 70.0
const FREE_NEAR := 6.0
const TIGHT := 3.0
const PASS_FROM := 8.0
const ACROSS_KINDS := [
	SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS, SimTelemetry.Touch.THROUGH_BALL,
	SimTelemetry.Touch.CROSS, SimTelemetry.Touch.SHOT,
]


## `--carry-next` with `--carries`: the carry's fate at the next touch by
## anyone -- his own next touch kept it -- rather than the next touch by
## anyone else, which also counts what he did with it after.
var _carry_next := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var opts := SimRunner.Options.new()
	opts.seed_value = 2
	opts.minutes = 30.0
	opts.home_quality = 1.0
	opts.away_quality = 1.0
	var bookmarks := false
	var turns := false
	var cuts := false
	var pressed := false
	var long_only := false
	var lofted := false
	var carries := false
	# `--carries`: the carry being played, [tick, line, team, carrier].
	var carry_pending: Array = []
	var waits := false
	var lay_offs := false
	var across := false
	var take_downs := false
	var received := false
	# `--received`: the pass in flight, [team, target, from].
	var in_flight: Array = []
	# `--across`: each man's facing the tick before.
	var faced := {}
	var one_twos := false
	# `--one-twos`: the one-two open since the pattern fired.
	var ot := {}
	# `--pressed`: the pass wound up and then in flight, [tick, line, team,
	# passer, struck] until the touch that settles it.
	var press_pending: Array = []
	for i in args.size():
		var v := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--seed": opts.seed_value = int(v)
			"--minutes": opts.minutes = float(v)
			"--home": opts.home_quality = float(v)
			"--away": opts.away_quality = float(v)
			"--exp": ToolExperiments.apply(v)
			"--urgency": opts.urgency = float(v)
			"--bookmarks": bookmarks = true
			"--turns": turns = true
			"--cuts": cuts = true
			"--pressed": pressed = true
			"--long":
				pressed = true
				long_only = true
			"--lofted": lofted = true
			"--carries": carries = true
			"--carry-next": _carry_next = true
			"--waits": waits = true
			"--lay-offs": lay_offs = true
			"--across": across = true
			"--take-downs": take_downs = true
			"--received": received = true
			"--one-twos": one_twos = true
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var ev: Array[Dictionary] = ctx.telemetry.events
	var through := {}   # tick of the strike -> [team, passer, target]
	var pending := -1
	# Per passer, the choice he is winding up (`strike_act` is gone by the touch).
	var wound := {}
	var rows: Array = []
	# Per man: the last tick he was at pace near the ball, his way then and his
	# pace; and the tick of his last turn listed.
	var fast := {}
	var listed := {}
	# Per man, his velocity over the last `CUT_OVER`, oldest first.
	var runs := {}
	var span := int(round(CUT_OVER * SimConsts.TICK_HZ))
	var decider := [-1]
	if one_twos:
		SimDecision.probe = func(_c: SimContext, p: SimPlayer) -> void:
			decider[0] = p.id
	while not m.finished:
		var before := ev.size()
		decider[0] = -1
		if across:
			for p in ctx.players:
				faced[p.id] = p.facing
		# Saving as it goes, so a reel of these moments seeks from near each one.
		ToolCheckpoints.step(m, opts)
		if one_twos and not ot.is_empty() and not ot.has("chose") and decider[0] == int(ot["wall"]) \
				and SimDecision._last_pick >= 0:
			_one_two_choice(ctx, ot)
		if cuts and not pressed and not waits:
			for p in ctx.players:
				if not p.on_pitch or p.is_keeper:
					continue
				var hist: Array = runs.get(p.id, [])
				hist.append(SimConsts.horizontal(p.vel))
				if hist.size() > span:
					hist.pop_front()
				runs[p.id] = hist
				if hist.size() < span or p.dist_to(ctx.ball.pos) > TURN_NEAR:
					continue
				var was: Vector3 = hist[0]
				var now := SimConsts.horizontal(p.vel)
				if was.length() < CUT_FROM or now.length() < CUT_FROM \
						or ctx.tick_index - int(listed.get(p.id, -100000)) < 3 * SimConsts.TICK_HZ:
					continue
				var angle := rad_to_deg(was.angle_to(now))
				if angle >= 60.0 and angle <= 120.0:
					listed[p.id] = ctx.tick_index
					rows.append([ctx.tick_index - span, "cut, team %d, #%d %.0f degrees from %.1f m/s, out at %.1f m/s, ball %.1f m from him" % [
						p.team, p.id, angle, was.length(), now.length(), p.dist_to(ctx.ball.pos)]])
			continue
		if turns:
			for p in ctx.players:
				if not p.on_pitch or p.is_keeper:
					continue
				var v := SimConsts.horizontal(p.vel)
				var speed := v.length()
				if speed >= TURN_FROM and p.dist_to(ctx.ball.pos) <= TURN_NEAR:
					fast[p.id] = [ctx.tick_index, v / speed, speed]
				elif fast.has(p.id) and speed > 1.5:
					var f: Array = fast[p.id]
					var since := float(ctx.tick_index - int(f[0])) * SimConsts.DT
					if since > TURN_WITHIN:
						fast.erase(p.id)
					elif (v / speed).dot(f[1]) < cos(deg_to_rad(120.0)) \
							and ctx.tick_index - int(listed.get(p.id, -100000)) > 3 * SimConsts.TICK_HZ:
						listed[p.id] = ctx.tick_index
						rows.append([int(f[0]), "turn, team %d, #%d from %.1f m/s, round in %.2f s, ball %.1f m from him" % [
							p.team, p.id, f[2], since, p.dist_to(ctx.ball.pos)]])
						fast.erase(p.id)
			continue
		for k in range(before, ev.size()):
			var e: Dictionary = ev[k]
			if one_twos:
				_one_two_event(ctx, e, ot, rows)
				continue
			match int(e["ev"]):
				SimTelemetry.Ev.WINDUP:
					var wp := ctx.players[int(e["p"])]
					if wp.strike_act.has("c"):
						wound[wp.id] = wp.strike_act["c"]
						var act := int(wp.strike_act["c"]["action"])
						if pressed and press_pending.is_empty() and SimDecision.is_pass(act):
							var o := ctx.nearest_to(ctx.ball.pos, SimConsts.other_team(wp.team))
							if o != null:
								var tb := SimConsts.horizontal(ctx.ball.pos - o.pos)
								var closing := SimConsts.horizontal(o.vel).dot(tb.normalized())
								var length := SimConsts.horizontal_length(wp.strike_act["c"].get("point", ctx.ball.pos) - ctx.ball.pos)
								var wanted := (length >= LONG_LOFTED and act == SimDecision.Action.LOFTED_PASS if lofted
									else length >= LONG and act == SimDecision.Action.GROUND_PASS) if long_only \
									else tb.length() <= PRESS_NEAR and closing >= PRESS_CLOSING
								# Toward their goal, and from where: metres past halfway.
								var dir := ctx.pitch.attack_dir(wp.team)
								var ahead: float = ((wp.strike_act["c"].get("point", ctx.ball.pos) as Vector3).x - ctx.ball.pos.x) * dir
								var head := "%.0f m %s from %+.0f m, " % [length, "forward" if ahead >= 0.0 else "back",
									ctx.ball.pos.x * dir] if long_only else "pressed "
								if wanted:
									# The presser's two charges on the ball, as the price
									# read them: reaching it in the wind-up, and a leg at
									# the boot.
									var secs := float(wp.strike_act["seconds"])
									var line := SimConsts.horizontal((wp.strike_act["c"].get("point", ctx.ball.pos) as Vector3) - ctx.ball.pos)
									var line_dir := line.normalized() if line.length() > 0.1 else Vector3(dir, 0.0, 0.0)
									var charges := " (press %.2f, foot %.2f)" % [SimPassModel.press_cut(o, ctx.ball.pos, secs, SimPassModel.press_takes(ctx, wp, o)),
										SimPassModel.foot_cut(o, o.pos + SimConsts.horizontal(o.vel) * secs, ctx.ball.pos, line_dir)]
									press_pending = [ctx.tick_index, head + "%s, team %d, #%d, #%d %.1f m off closing %.1f m/s, wind-up %.2f s, said %.2f%s" % [
										SimDecision.Action.keys()[act].to_lower(), wp.team, wp.id, o.id, tb.length(), closing,
										secs, float(wp.strike_act["c"].get("success", -1.0)), charges], wp.team, wp.id, false]
						if lay_offs and press_pending.is_empty():
							var lc: Dictionary = wp.strike_act["c"]
							var lline := SimConsts.horizontal(SimExecution.strike_target(lc) - ctx.ball.pos)
							if lline.length() > 0.1 and SimExecution._lays_off(ctx, wp, lc, ctx.ball.pos, lline.normalized()):
								var lo := ctx.nearest_to(ctx.ball.pos, SimConsts.other_team(wp.team))
								var round_deg := rad_to_deg(SimConsts.horizontal(ctx.ball.pos - wp.pos).angle_to(lline))
								press_pending = [ctx.tick_index, "lay-off, team %d, #%d %.0f m, %.0f degrees round, wind-up %.2f s, nearest of theirs %.1f m, said %.2f" % [
									wp.team, wp.id, lline.length(), round_deg, float(wp.strike_act["seconds"]),
									lo.dist_to(ctx.ball.pos) if lo != null else 99.0, float(lc.get("success", -1.0))], wp.team, wp.id, false]
						var stretched := float(wp.strike_act["seconds"]) - SimExecution._windup_for(ctx, wp.strike_act["c"])
						if waits and stretched > 0.15:
							rows.append([ctx.tick_index, "wait, team %d, #%d winds up %.2f s, %.2f s of it to come round the ball" % [
								wp.team, wp.id, float(wp.strike_act["seconds"]), stretched]])
				SimTelemetry.Ev.TOUCH:
					var kind := int(e.get("kind", -1))
					var by := ctx.players[int(e["p"])]
					if received:
						if not in_flight.is_empty() and by.id == int(in_flight[1]) \
								and SimConsts.horizontal_length(by.pos - (in_flight[2] as Vector3)) >= PASS_FROM:
							var o := ctx.nearest_to(by.pos, SimConsts.other_team(by.team))
							if o != null and o.dist_to(by.pos) < TIGHT:
								rows.append([ctx.tick_index, "received, team %d, #%d, #%d of theirs %.1f m off (%s)" % [
									by.team, by.id, o.id, o.dist_to(by.pos), SimMovement.ERRAND_NAMES[o.errand]]])
						in_flight = []
						if SimTelemetry.is_pass_kind(kind) and ctx.ball.intended_target >= 0:
							in_flight = [by.team, ctx.ball.intended_target, SimConsts.horizontal(by.pos)]
						continue
					if take_downs:
						if kind == SimTelemetry.Touch.FIRST_TOUCH and not by.is_keeper:
							var o := ctx.nearest_to(by.pos, SimConsts.other_team(by.team))
							var near := o.dist_to(by.pos) if o != null else 99.0
							if near >= FREE_NEAR:
								rows.append([ctx.tick_index, "take-down, team %d, #%d, nearest of theirs %.1f m" % [by.team, by.id, near]])
						continue
					if across:
						var v := SimConsts.horizontal(e["vel"] as Vector3)
						var face := Vector3(cos(float(faced.get(by.id, by.facing))), 0.0, sin(float(faced.get(by.id, by.facing))))
						if ACROSS_KINDS.has(kind) and not by.is_keeper and v.length() > 1.0 \
								and rad_to_deg(face.angle_to(v)) > ACROSS_DEG:
							var c: Dictionary = wound.get(by.id, {})
							rows.append([ctx.tick_index, "across, team %d, #%d %s %.0f degrees off his hips, %.1f m/s (%.1f up)%s" % [
								by.team, by.id, SimTelemetry.touch_name(kind), rad_to_deg(face.angle_to(v)),
								(e["vel"] as Vector3).length(), (e["vel"] as Vector3).y,
								", first time" if c.is_empty() else ""]])
						wound.erase(by.id)
						continue
					if carries:
						if not carry_pending.is_empty() and (_carry_next or by.id != int(carry_pending[3])):
							rows.append([carry_pending[0], "%s: %s" % [carry_pending[1],
								"ours" if by.team == int(carry_pending[2]) else "theirs, " + SimTelemetry.touch_name(kind)]])
							carry_pending = []
						if kind == SimTelemetry.Touch.DRIBBLE and carry_pending.is_empty():
							var o := ctx.nearest_to(e["from"] as Vector3, SimConsts.other_team(by.team))
							var c: Dictionary = SimDecision.candidates[SimDecision._last_pick] \
								if SimDecision._last_pick >= 0 and SimDecision._last_pick < SimDecision.candidates.size() else {}
							if o != null and int(c.get("action", -1)) == SimDecision.Action.DRIBBLE:
								var tb := SimConsts.horizontal((e["from"] as Vector3) - o.pos)
								var closing := SimConsts.horizontal(o.vel).dot(tb.normalized())
								if tb.length() <= PRESS_NEAR and closing >= PRESS_CLOSING:
									carry_pending = [ctx.tick_index, "pressed carry, team %d, #%d, #%d %.1f m off closing %.1f m/s, said %.2f" % [
										by.team, by.id, o.id, tb.length(), closing, float(c.get("success", -1.0))], by.team, by.id]
						continue
					if (pressed or lay_offs) and not press_pending.is_empty():
						var mine := by.team == int(press_pending[2])
						if not bool(press_pending[4]):
							if by.id == int(press_pending[3]) and SimTelemetry.is_pass_kind(kind):
								press_pending[4] = true
							elif not mine:
								rows.append([press_pending[0], "%s: theirs in the wind-up, %s" % [press_pending[1], SimTelemetry.touch_name(kind)]])
								press_pending = []
							else:
								press_pending = []  # let go: not the pass it was priced as
						else:
							rows.append([press_pending[0], "%s: %s" % [press_pending[1], "ours" if mine else "theirs, " + SimTelemetry.touch_name(kind)]])
							press_pending = []
					if pressed or waits or carries or lay_offs:
						continue
					if pending >= 0 and kind != SimTelemetry.Touch.THROUGH_BALL:
						var th: Array = through[pending]
						var got := "theirs"
						if by.team == int(th[0]):
							got = "his" if by.id == int(th[2]) else "ours"
						if by.is_keeper and by.team != int(th[0]):
							got = "their keeper"
						rows.append([pending, "through ball, team %d, #%d to #%d%s, said %.2f: %s" % [th[0], th[1], th[2],
							" to feet" if th[3] else "", th[4], got]])
						pending = -1
					if kind == SimTelemetry.Touch.THROUGH_BALL:
						pending = ctx.tick_index
						var c: Dictionary = wound.get(by.id, {})
						through[pending] = [by.team, by.id, ctx.ball.intended_target,
							bool(c.get("to_feet", false)), float(c.get("success", -1.0))]
				SimTelemetry.Ev.FOUL:
					# A foul ends the act: the side fouled keeps the ball.
					var fouled := SimConsts.other_team(int(e["team"]))
					if carries and not carry_pending.is_empty():
						rows.append([carry_pending[0], "%s: %s" % [carry_pending[1],
							"ours, free kick won" if fouled == int(carry_pending[2]) else "theirs, free kick given away"]])
						carry_pending = []
					if (pressed or lay_offs) and not press_pending.is_empty():
						rows.append([press_pending[0], "%s: %s" % [press_pending[1],
							"ours, free kick won" if fouled == int(press_pending[2]) else "theirs, free kick given away"]])
						press_pending = []
				SimTelemetry.Ev.SHOT:
					if pressed or waits or carries or lay_offs or across or take_downs or received:
						continue
					rows.append([ctx.tick_index, "shot, team %d, #%d from %.0f m, their keeper %.0f m off his line" % [
						int(e["team"]), int(e["p"]), float(e["dist"]), float(e.get("k_off", -1.0))]])
					rows[-1].append(e)
	for r in rows:
		var line := "t%-6d %s" % [r[0], r[1]]
		if r.size() > 2:
			var e: Dictionary = r[2]
			line += ": %s" % ("goal" if e.get("goal", false) else e.get("fate", "on target" if e.get("on_target", false) else "off"))
		print(line)
		if bookmarks:
			_write_bookmark(opts, int(r[0]), line)
	SimDecision.probe = Callable()
	quit()


## `--one-twos`: a one-two from the pattern firing to the touch after its
## return, or to whatever the wall did instead.
func _one_two_event(ctx: SimContext, e: Dictionary, ot: Dictionary, rows: Array) -> void:
	var ev := int(e["ev"])
	if ev == SimTelemetry.Ev.PATTERN and int(e.get("kind", -1)) == SimPattern.Kind.ONE_TWO \
			and str(e.get("phase", "")) == "fired":
		if not ot.is_empty():
			_one_two_row(ot, rows, "another one-two began")
		var rp := ctx.players[int(e["p"])]
		ot.merge({"tick": ctx.tick_index, "team": int(e["team"]), "runner": rp.id,
			"wall": int(e["with"]), "back": "", "from": rp.pos,
			"sent": SimConsts.horizontal_length(rp.vel),
			"run_past": (Vector3(e["pos"]).x - ctx.players[int(e["with"])].pos.x) * ctx.pitch.attack_dir(rp.team),
			"run_room": _room_at(ctx, rp.team, e["pos"])}, true)
		return
	if ot.is_empty() or ev != SimTelemetry.Ev.TOUCH:
		return
	var by := ctx.players[int(e["p"])]
	var kind := int(e.get("kind", -1))
	if str(ot["back"]) == "":
		if by.team != int(ot["team"]):
			_one_two_row(ot, rows, "theirs before the return, " + SimTelemetry.touch_name(kind))
		elif by.id == int(ot["wall"]):
			if SimTelemetry.is_pass_kind(kind) and ctx.ball.intended_target == int(ot["runner"]):
				# Where the runner is when it is struck back: on from where the
				# pattern sent him, his pace, and past the wall or behind him.
				var rn := ctx.players[int(ot["runner"])]
				var dir := ctx.pitch.attack_dir(rn.team)
				ot["back"] = "%s (%.2f s on, from %.1f m/s: %.1f m on at %.1f m/s, %+.1f m past the wall)" % [
					SimTelemetry.touch_name(kind), float(ctx.tick_index - int(ot["tick"])) * SimConsts.DT,
					float(ot["sent"]), (rn.pos.x - Vector3(ot["from"]).x) * dir,
					SimConsts.horizontal_length(rn.vel), (rn.pos.x - by.pos.x) * dir]
			elif kind != SimTelemetry.Touch.FIRST_TOUCH and kind != SimTelemetry.Touch.CHEST:
				_one_two_row(ot, rows, "the wall kept it, " + SimTelemetry.touch_name(kind))
		elif by.id != int(ot["runner"]):
			_one_two_row(ot, rows, "#%d had it before the wall did" % by.id)
		return
	if ot.has("room"):
		# His, and now what he made of it: his own touches on the ball until
		# he plays it, or whoever has it next.
		var then := ""
		if by.id == int(ot["runner"]):
			if kind == SimTelemetry.Touch.SHOT:
				then = "a shot"
			elif SimTelemetry.is_pass_kind(kind):
				then = "a %s to the wall" % SimTelemetry.touch_name(kind) if ctx.ball.intended_target == int(ot["wall"]) \
					else "a %s to #%d" % [SimTelemetry.touch_name(kind), ctx.ball.intended_target]
			else:
				ot["carried"] = int(ot.get("carried", 0)) + 1
				return
		else:
			then = "#%d had it" % by.id if by.team == int(ot["team"]) else "lost"
		_one_two_row(ot, rows, "back as a %s: his, %.1f m from their nearest, %d touches, then %s" % [
			ot["back"], float(ot["room"]), int(ot.get("carried", 0)), then])
		return
	if by.id == int(ot["wall"]):
		return
	if by.id == int(ot["runner"]):
		var near := ctx.nearest_opponent(by)
		ot["room"] = by.dist_to(near.pos) if near != null else 99.0
		return
	var got := "ours" if by.team == int(ot["team"]) else "theirs"
	_one_two_row(ot, rows, "back as a %s: %s" % [ot["back"], got])


## The wall's first decision in a live one-two: what he chose, and the best
## ball on his list to the runner -- its act, price, score, and how far past
## the wall it goes -- with where the runner was.
func _one_two_choice(ctx: SimContext, ot: Dictionary) -> void:
	var wall := ctx.players[int(ot["wall"])]
	var rn := ctx.players[int(ot["runner"])]
	var dir := ctx.pitch.attack_dir(wall.team)
	var c: Dictionary = SimDecision.candidates[SimDecision._last_pick]
	var chose_score := SimDecision.score_of(ctx, wall, c)
	var best := -1
	var best_score := -INF
	for i in SimDecision.candidates.size():
		var cc: Dictionary = SimDecision.candidates[i]
		if int(cc.get("target", -1)) != rn.id:
			continue
		var sc := SimDecision.score_of(ctx, wall, cc)
		if sc > best_score:
			best_score = sc
			best = i
	var line := "run ends %+.1f m past the wall, %.1f m from their nearest; %.2f s on, runner %+.1f m past the wall at %.1f m/s; chose %s %.3f" % [
		float(ot["run_past"]), float(ot["run_room"]), float(ctx.tick_index - int(ot["tick"])) * SimConsts.DT, (rn.pos.x - wall.pos.x) * dir,
		SimConsts.horizontal_length(rn.vel), SimDecision.Action.keys()[int(c["action"])], chose_score]
	var through := false
	for cc in SimDecision.candidates:
		if int(cc.get("target", -1)) == rn.id and int(cc["action"]) == SimDecision.Action.THROUGH_BALL:
			through = true
	var gate := ctx.tallies.decision.last_behind_gate[rn.id] if rn.id < ctx.tallies.decision.last_behind_gate.size() else -1
	line += "; return %s" % ("listed" if through else "refused: " + (
		SimDecisionTally.BEHIND_GATES[gate] if gate >= 0 else "never reached the gates"))
	if best < 0:
		line += "; nothing to him"
	else:
		var b: Dictionary = SimDecision.candidates[best]
		var pt: Vector3 = b.get("point", rn.pos)
		line += "; to him %s %.3f (said %.2f, gain %.3f, %+.1f m past the wall)%s" % [
			SimDecision.Action.keys()[int(b["action"])], best_score, float(b["success"]), float(b["gain"]),
			(pt.x - wall.pos.x) * dir, " PLAYED" if best == SimDecision._last_pick else ""]
	ot["chose"] = line


## How far `point` is from the nearest outfield man against `team`.
func _room_at(ctx: SimContext, team: int, point: Vector3) -> float:
	var room := 99.0
	for oid in ctx.opponent_ids(team):
		var o := ctx.players[oid]
		if o.on_pitch and not o.is_keeper:
			room = minf(room, SimConsts.horizontal_length(o.pos - point))
	return room


func _one_two_row(ot: Dictionary, rows: Array, what: String) -> void:
	rows.append([int(ot["tick"]), "one-two, team %d, #%d off #%d: %s%s" % [ot["team"], ot["runner"], ot["wall"], what,
		" [%s]" % ot["chose"] if ot.has("chose") else ""]])
	ot.clear()


func _write_bookmark(opts: SimRunner.Options, tick: int, what: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://bookmarks/reel"))
	var path := "res://bookmarks/reel/seed%d-t%d.md" % [opts.seed_value, tick]
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("# seed %d, tick %d: %s\n\n    ./run.sh replay --seed %d --tick %d --around 6 --clock-rate %s --home %s --away %s --minutes %s%s\n" % [
		opts.seed_value, tick, what, opts.seed_value, tick, str(opts.clock_rate), str(opts.home_quality), str(opts.away_quality),
		str(opts.minutes),
		" --urgency %s" % str(opts.urgency) if opts.urgency >= 0.0 else ""])
