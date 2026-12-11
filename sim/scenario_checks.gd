class_name SimScenarioChecks
extends RefCounted
## What each scenario's football should contain, as code. See `SimScenario.Check`.
##
## One table, beside the scenarios rather than inside them, so the whole list
## of what the engine is expected to do can be read in one place. A check is
## the mechanism the row is about -- a cross struck, a header won, a line
## stepping up -- never a share of outcomes. `wanted` ones are behaviours the
## engine is known not to have yet, named with their `docs/BACKLOG.md` number.

## Where a pull-back or a ball to the byline is played from: this close to the
## goal line.
const BYLINE := 8.0
## A runner "meets" a dropping cross when he is this close as it comes down.
const MEETS := 3.0
## A carry touch this fast is a knock past a man, not a touch at his feet.
const KNOCK := 8.0
## A short pass, for `build-up`: no longer than this.
const SHORT := 25.0
## A ball across the front, for `3v2`: this far across the pitch.
const ACROSS := 8.0


static func for_name(name: String) -> Array[SimScenario.Check]:
	var c: Array[SimScenario.Check] = []
	match name:
		"plant-pass":
			c.append(SimScenario.touched("strikes the pass", [SimTelemetry.Touch.GROUND_PASS]))
			c.append(_pass_reaches("the pass reaches its man"))
		"1v1-clear":
			c.append(SimScenario.touched("shoots", [SimTelemetry.Touch.SHOT]))
			c.append(SimScenario.ended("on target", [SimScenario.GOAL, SimScenario.SAVED]))
		"1v1-onrushing":
			c.append(SimScenario.touched("shoots", [SimTelemetry.Touch.SHOT]))
			c.append(SimScenario.played_rare("chips him or goes round him", ["chip", "round him"], true))
		"1v1-angle":
			c.append(_shot_or_pass("squares it or shoots"))
		"1v1-chased":
			c.append(SimScenario.touched("gets the shot away", [SimTelemetry.Touch.SHOT]))
		"cross-early", "cross-right", "cross-left", "cross-deep":
			c.append(SimScenario.touched("crosses (the offer rate, BACKLOG faults)", [SimTelemetry.Touch.CROSS], true, true))
			c.append(_meets_drop("a runner meets it as it drops (29)", true))
		"cross-loaded":
			c.append(SimScenario.touched("crosses", [SimTelemetry.Touch.CROSS], true, true))
			c.append(_meets_drop("one of the arriving men meets it (29)", true))
		"cross-byline":
			c.append(_near_byline("reaches the byline with the ball", false))
			c.append(_rares(_pullback("cuts it back", false), [SimDecisionTally.RARE_PULLBACK]))
		"cross-pullback":
			c.append(_pullback("pulls it back along the floor", false))
			c.append(_acts(_first_time_shot("struck first time", true), [SimDecision.Action.SHOOT]))
		"cross-open":
			c.append(SimScenario.touched("met in one touch at goal", [SimTelemetry.Touch.SHOT, SimTelemetry.Touch.HEADER]))
			c.append(SimScenario.ended("scores", [SimScenario.GOAL]))
		"through-ball":
			c.append(SimScenario.touched("the through ball is played", [SimTelemetry.Touch.THROUGH_BALL]))
			c.append(SimScenario.never(SimScenario.happened("the runner is flagged offside", SimTelemetry.Ev.OFFSIDE)))
			c.append(_pass_reaches("the runner is found (33)", [SimTelemetry.Touch.THROUGH_BALL]))
		"offside-trap":
			c.append(SimScenario.happened("the defence calls the trap", SimTelemetry.Ev.TRAP, false, true))
			c.append(_line_steps())
		"switch":
			c.append(_acts(_pass_across("a long diagonal to the far side", 25.0, true),
				[SimDecision.Action.LOFTED_PASS, SimDecision.Action.GROUND_PASS]))
		"build-up":
			c.append(_acts(_passes_completed("keeps it with short passes", 2, true, SHORT),
				[SimDecision.Action.GROUND_PASS, SimDecision.Action.DRIBBLE]))
			c.append(SimScenario.ended("reaches the middle third with it", [SimScenario.NONE]))
		"pocket":
			c.append(_forward_pass("plays forward or lays it off", 0.0))
		"shot-edge":
			c.append(_shot_or_wide("shoots or plays it wide"))
		"volley":
			c.append(_acts(_volley("struck first time off the drop (5)", true), [SimDecision.Action.SHOOT]))
			c.append(SimScenario.never(_carried_before_shot("taken down and carried before the shot")))
			c.append(_errand_seen("a defender closes him as it drops", SimMovement.Errand.CLOSE, false))
		"long-range":
			c.append(_acts(_shot_from("shoots from range", 20.0, true), [SimDecision.Action.SHOOT]))
		"off-the-post":
			c.append(SimScenario.happened("the ball comes off the frame", SimTelemetry.Ev.WOODWORK))
		"race":
			c.append(_faster_wins("the faster man gets there first"))
		"aerial":
			c.append(_header_any("somebody heads it or chests it"))
			c.append(SimScenario.never(_bounces_untouched("it bounces between them untouched")))
		"hold-up":
			c.append(_shields("shields it", true))
			c.append(SimScenario.happened("lays it off", SimTelemetry.Ev.PASS_ATTEMPT))
		"take-on":
			c.append(_knock_past("knocks it past him and runs"))
		"curl-blocked":
			c.append(SimScenario.played_rare("bends it", ["bend it", "trivela"], true))
		"curl-wrong":
			c.append(SimScenario.played_rare("the outside of the boot", ["trivela"], true))
		"corner-right", "corner-left":
			c.append(SimScenario.touched("the corner is delivered", [SimTelemetry.Touch.CROSS, SimTelemetry.Touch.LOFTED_PASS, SimTelemetry.Touch.GROUND_PASS]))
			c.append(SimScenario.touched("a header on it from ours (29)", [SimTelemetry.Touch.HEADER], true, true))
			c.append(SimScenario.touched("the defence heads or kicks it clear",
				[SimTelemetry.Touch.HEADER, SimTelemetry.Touch.CLEARANCE, SimTelemetry.Touch.KEEPER_CATCH, SimTelemetry.Touch.KEEPER_PARRY], false))
		"fk-shot":
			c.append(SimScenario.touched("goes for goal", [SimTelemetry.Touch.SHOT]))
		"fk-wide":
			c.append(SimScenario.touched("a ball into the box", [SimTelemetry.Touch.CROSS, SimTelemetry.Touch.LOFTED_PASS]))
			c.append(SimScenario.touched("met with a header", [SimTelemetry.Touch.HEADER]))
		"penalty":
			c.append(SimScenario.touched("takes it", [SimTelemetry.Touch.SHOT]))
			c.append(SimScenario.ended("on target", [SimScenario.GOAL, SimScenario.SAVED]))
		"throw-in":
			c.append(_thrown_and_kept("thrown and the next touch is ours", true))
		"goal-kick":
			c.append(_short_restart("played short", 30.0))
			c.append(SimScenario.ended("out to the middle third", [SimScenario.NONE]))
		# The drills.
		"rondo":
			c.append(_acts(_passes_completed("the circle keeps it for five passes", 5, true),
				[SimDecision.Action.GROUND_PASS, SimDecision.Action.DRIBBLE, SimDecision.Action.HOLD]))
			c.append(SimScenario.never(_long_pass("a pass longer than the circle", 18.0)))
			c.append(_they_close("the two in the middle close the ball", 2))
		"2v1":
			c.append(_draws_then_passes("draws the defender and passes to the free man"))
			c.append(SimScenario.touched("a shot at the end of it", [SimTelemetry.Touch.SHOT]))
		"3v2":
			c.append(_acts(_across_before_shot("moves it across the front before shooting", ACROSS, true),
				[SimDecision.Action.GROUND_PASS, SimDecision.Action.DRIBBLE]))
			c.append(SimScenario.touched("a shot", [SimTelemetry.Touch.SHOT], true, true))
		"overlap":
			c.append(_pattern_fired("the full-back starts the overlap", [SimPattern.Kind.OVERLAP_LEFT,
				SimPattern.Kind.OVERLAP_RIGHT]))
			c.append(_acts(_pass_to_overlap("the winger aims ahead and outside for him"),
				[SimDecision.Action.GROUND_PASS, SimDecision.Action.THROUGH_BALL, SimDecision.Action.DRIBBLE]))
			c.append(_pass_to_overlap("he meets that pass outside the winger", true))
		"wall-pass":
			c.append(_acts(_one_two("the one-two is played", true), [SimDecision.Action.GROUND_PASS, SimDecision.Action.DRIBBLE]))
		"third-man":
			c.append(_third_man("the ball reaches the third man in two passes"))
		"counter-press":
			c.append(_they_close("the nearest two close the new carrier", 2, false))
			c.append(SimScenario.ended("wins it back", [SimScenario.NONE], true))
		"jockey":
			c.append(_errand_seen("the defender jockeys him", SimMovement.Errand.JOCKEY, false))
			c.append(_step_in_why(_errand_seen("steps in when he runs at him", SimMovement.Errand.STEP_IN, false)))
		"late-chase":
			c.append(_last_man_above("the side squeezes up: its last man averages above -15 m", -15.0))
	return c


# --- Helpers ----------------------------------------------------------------


static func _ours(sc: SimScenario, e: Dictionary) -> bool:
	return int(e.get("team", -1)) == sc.attacking_team


static func _is(e: Dictionary, kind: int) -> bool:
	return int(e["ev"]) == kind


static func _touch_of(e: Dictionary, kinds: Array) -> bool:
	return _is(e, SimTelemetry.Ev.TOUCH) and kinds.has(int(e.get("kind", -1)))


## Metres toward the goal `sc`'s side attacks, from `a` to `b`.
static func _gain(sc: SimScenario, ctx: SimContext, a: Vector3, b: Vector3) -> float:
	return (b.x - a.x) * ctx.pitch.attack_dir(sc.attacking_team)


static func _pass_reaches(label: String, kinds: Array = []) -> SimScenario.Check:
	return SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		return _is(e, SimTelemetry.Ev.PASS_OUTCOME) and _ours(sc, e) and bool(e.get("ok", false)) \
			and (kinds.is_empty() or kinds.has(int(e.get("kind", -1)))))


## `n` of ours arrive, each no longer than `longest` as it was struck. The
## outcome carries no length, so the attempt's is held until it resolves.
static func _passes_completed(label: String, n: int, wanted := false, longest := INF) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if not _ours(sc, e):
			return false
		if _is(e, SimTelemetry.Ev.PASS_ATTEMPT):
			st["len"] = SimConsts.horizontal_length((e.get("to", Vector3.ZERO) as Vector3) - (e.get("from", Vector3.ZERO) as Vector3))
		elif _is(e, SimTelemetry.Ev.PASS_OUTCOME) and bool(e.get("ok", false)) \
				and float(st.get("len", 0.0)) <= longest:
			st["n"] = int(st.get("n", 0)) + 1
		return int(st.get("n", 0)) >= n))


## A pass of ours struck `metres` or more across the pitch, arriving, before
## the first shot.
static func _across_before_shot(label: String, metres: float, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if not _ours(sc, e) or st.has("shot"):
			return false
		if _is(e, SimTelemetry.Ev.SHOT):
			st["shot"] = true
			return false
		if _is(e, SimTelemetry.Ev.PASS_ATTEMPT):
			var from: Vector3 = e.get("from", Vector3.ZERO)
			var to: Vector3 = e.get("to", Vector3.ZERO)
			st["across"] = absf(to.z - from.z) >= metres
			return false
		return _is(e, SimTelemetry.Ev.PASS_OUTCOME) and bool(e.get("ok", false)) and bool(st.get("across", false))))


static func _shot_or_pass(label: String) -> SimScenario.Check:
	return SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		return _ours(sc, e) and (_touch_of(e, [SimTelemetry.Touch.SHOT]) or _is(e, SimTelemetry.Ev.PASS_ATTEMPT)))


static func _shot_or_wide(label: String) -> SimScenario.Check:
	return SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		if not _ours(sc, e):
			return false
		if _touch_of(e, [SimTelemetry.Touch.SHOT]):
			return true
		return _is(e, SimTelemetry.Ev.PASS_ATTEMPT) and absf((e.get("to", Vector3.ZERO) as Vector3).z) > 14.0)


static func _shot_from(label: String, metres: float, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_event(label, func(sc: SimScenario, ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		if not (_is(e, SimTelemetry.Ev.SHOT) and _ours(sc, e)):
			return false
		var goal := ctx.pitch.target_goal(sc.attacking_team)
		return SimConsts.horizontal_length(goal - (e.get("from", goal) as Vector3)) >= metres))


static func _first_time_shot(label: String, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		return _is(e, SimTelemetry.Ev.SHOT) and _ours(sc, e) and bool(e.get("first_time", false))))


## A shot struck off a ball still above the grass.
static func _volley(label: String, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		return _touch_of(e, [SimTelemetry.Touch.SHOT]) and _ours(sc, e) \
			and (e.get("from", Vector3.ZERO) as Vector3).y > 0.35))


static func _carried_before_shot(label: String, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if not _ours(sc, e):
			return false
		if _touch_of(e, [SimTelemetry.Touch.SHOT]):
			st["shot"] = true
		return not st.has("shot") and _touch_of(e, [SimTelemetry.Touch.DRIBBLE])))


## Nearest of ours within `MEETS` of the ball as the first cross comes down.
static func _meets_drop(label: String, wanted: bool) -> SimScenario.Check:
	return SimScenario.at_end(label, func(_sc: SimScenario, _ctx: SimContext, r: SimScenario.Result) -> bool:
		return r.drop_gap >= 0.0 and r.drop_gap <= MEETS, wanted)


static func _near_byline(label: String, wanted: bool) -> SimScenario.Check:
	return SimScenario.on_tick(label, func(sc: SimScenario, ctx: SimContext, _st: Dictionary) -> bool:
		if ctx.possession_team != sc.attacking_team:
			return false
		var ball := ctx.ball.ground_pos()
		return ctx.pitch.half_length - ctx.pitch.orient(sc.attacking_team, ball).x <= BYLINE, wanted)


## A ground pass by ours from within `BYLINE` of the goal line, played back.
static func _pullback(label: String, wanted: bool) -> SimScenario.Check:
	return SimScenario.on_event(label, func(sc: SimScenario, ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		if not (_is(e, SimTelemetry.Ev.PASS_ATTEMPT) and _ours(sc, e)):
			return false
		if int(e.get("kind", -1)) != SimTelemetry.Touch.GROUND_PASS:
			return false
		var from: Vector3 = e.get("from", Vector3.ZERO)
		var to: Vector3 = e.get("to", Vector3.ZERO)
		var near := ctx.pitch.half_length - ctx.pitch.orient(sc.attacking_team, from).x <= BYLINE
		return near and _gain(sc, ctx, from, to) < 0.0, wanted)


static func _pass_across(label: String, metres: float, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		if not (_is(e, SimTelemetry.Ev.PASS_ATTEMPT) and _ours(sc, e)):
			return false
		var from: Vector3 = e.get("from", Vector3.ZERO)
		var to: Vector3 = e.get("to", Vector3.ZERO)
		return absf(to.z - from.z) >= metres))


static func _long_pass(label: String, metres: float) -> SimScenario.Check:
	return SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		if not (_is(e, SimTelemetry.Ev.PASS_ATTEMPT) and _ours(sc, e)):
			return false
		var from: Vector3 = e.get("from", Vector3.ZERO)
		var to: Vector3 = e.get("to", Vector3.ZERO)
		return SimConsts.horizontal_length(to - from) > metres)


static func _forward_pass(label: String, metres: float) -> SimScenario.Check:
	return SimScenario.on_event(label, func(sc: SimScenario, ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		if not (_is(e, SimTelemetry.Ev.PASS_ATTEMPT) and _ours(sc, e)):
			return false
		return _gain(sc, ctx, e.get("from", Vector3.ZERO), e.get("to", Vector3.ZERO)) >= metres)


static func _short_restart(label: String, metres: float) -> SimScenario.Check:
	return SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if st.has("done") or not (_is(e, SimTelemetry.Ev.PASS_ATTEMPT) and _ours(sc, e)):
			return false
		st["done"] = true
		var from: Vector3 = e.get("from", Vector3.ZERO)
		var to: Vector3 = e.get("to", Vector3.ZERO)
		return SimConsts.horizontal_length(to - from) <= metres)


static func _thrown_and_kept(label: String, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if not _is(e, SimTelemetry.Ev.TOUCH):
			return false
		if not st.has("thrown"):
			if _touch_of(e, [SimTelemetry.Touch.THROW_IN]) and _ours(sc, e):
				st["thrown"] = true
			return false
		if st.has("next"):
			return false
		st["next"] = true
		return _ours(sc, e) and not _touch_of(e, [SimTelemetry.Touch.CLEARANCE])))


## The first of the two men nearest the ball, one a side, to touch it is the
## quicker of them.
static func _faster_wins(label: String, wanted := false) -> SimScenario.Check:
	var c := SimScenario.on_tick(label, func(sc: SimScenario, ctx: SimContext, st: Dictionary) -> bool:
		if not st.has("ours"):
			st["ours"] = _nearest(ctx, sc.attacking_team, ctx.ball.ground_pos())
			st["theirs"] = _nearest(ctx, SimConsts.other_team(sc.attacking_team), ctx.ball.ground_pos())
		return false)
	c.on_event = func(_sc: SimScenario, ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if st.has("done") or not _is(e, SimTelemetry.Ev.TOUCH) or not st.has("ours"):
			return false
		var who := int(e.get("p", -1))
		var a: int = st["ours"]
		var b: int = st["theirs"]
		if who != a and who != b:
			return false
		st["done"] = true
		var other := b if who == a else a
		return ctx.players[who].max_speed() >= ctx.players[other].max_speed() - 0.1
	c.wanted = wanted
	return c


static func _nearest(ctx: SimContext, team: int, at: Vector3) -> int:
	var best := -1
	var best_d := INF
	for p in ctx.players:
		if p.team != team or p.is_keeper or not p.on_pitch:
			continue
		var d := p.dist_to(at)
		if d < best_d:
			best_d = d
			best = p.id
	return best


static func _header_any(label: String) -> SimScenario.Check:
	return SimScenario.on_event(label, func(_sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		return _touch_of(e, [SimTelemetry.Touch.HEADER, SimTelemetry.Touch.CHEST]))


## The ball reaches the grass before anybody has touched it.
static func _bounces_untouched(label: String) -> SimScenario.Check:
	var c := SimScenario.on_tick(label, func(_sc: SimScenario, ctx: SimContext, st: Dictionary) -> bool:
		return not st.has("touched") and ctx.ball.pos.y <= SimConsts.BALL_RADIUS + 0.05 \
			and ctx.ball.vel.y <= 0.0)
	c.on_event = func(_sc: SimScenario, _ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if _is(e, SimTelemetry.Ev.TOUCH):
			st["touched"] = true
		return false
	return c


static func _shields(label: String, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_tick(label, func(sc: SimScenario, ctx: SimContext, _st: Dictionary) -> bool:
		for p in ctx.players:
			if p.team == sc.attacking_team and p.shielding:
				return true
		return false))


## A carry touch that sends the ball well ahead of him: the knock past a man.
static func _knock_past(label: String) -> SimScenario.Check:
	return SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		return _touch_of(e, [SimTelemetry.Touch.DRIBBLE]) and _ours(sc, e) \
			and (e.get("vel", Vector3.ZERO) as Vector3).length() >= KNOCK)


static func _pattern_fired(label: String, kinds: Array) -> SimScenario.Check:
	return SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, _st: Dictionary) -> bool:
		return _is(e, SimTelemetry.Ev.PATTERN) and _ours(sc, e) and kinds.has(int(e.get("kind", -1))) \
			and String(e.get("phase", "")) == "fired")


## A call is only a signal. Read the actual second-last defender while
## the opposition still has it, before the step starts easing away.
static func _line_steps() -> SimScenario.Check:
	var c := SimScenario.on_event("the offside line advances a metre", func(sc: SimScenario, _ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if _is(e, SimTelemetry.Ev.TRAP) and not _ours(sc, e):
			st["line"] = e["line"]
			st["tick"] = e["t"]
		return false, true)
	c.on_tick = func(sc: SimScenario, ctx: SimContext, st: Dictionary) -> bool:
		if not st.has("line"):
			return false
		var age := float(ctx.tick_index - int(st["tick"])) * SimConsts.DT
		if age > SimDefending.TRAP_RISE + SimDefending.TRAP_HOLD or not ctx.in_play \
				or ctx.ball.last_touch_team != sc.attacking_team:
			st.clear()
			return false
		var line := SimReferee.offside_line(ctx, sc.attacking_team)
		return (float(st["line"]) - line) * ctx.pitch.attack_dir(sc.attacking_team) >= 1.0
	return c


## Judge the attempt and the very next contact separately. An interception
## or a later recovery cannot turn a missed pass into a completed overlap.
static func _pass_to_overlap(label: String, received := false) -> SimScenario.Check:
	return _mark(true, SimScenario.on_event(label, func(sc: SimScenario, ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if _is(e, SimTelemetry.Ev.TOUCH) and st.has("pass"):
			var attempt: Dictionary = st["pass"]
			st.erase("pass")
			return e["p"] == attempt["target"] and not SimOffBall.loose_touch(e["kind"]) \
				and SimPatterns.outside_ball(ctx, sc.attacking_team, st["side"], attempt["from"], e["from"])
		if not _ours(sc, e):
			return false
		var runs: Dictionary = st.get_or_add("runs", {})
		if _is(e, SimTelemetry.Ev.PATTERN) and SimPatterns.is_overlap(e["kind"]):
			if e["phase"] == "fired":
				runs[e["kind"]] = e
			else:
				runs.erase(e["kind"])
			return false
		if _is(e, SimTelemetry.Ev.PASS_ATTEMPT):
			for kind in runs:
				var run: Dictionary = runs[kind]
				if e["p"] == run["with"] and e["target"] == run["p"] \
						and SimPatterns.outside_ball(ctx, sc.attacking_team, kind, e["from"], e["to"]):
					if received:
						st["pass"] = e
						st["side"] = kind
					return not received
		return false))


## A passes to B and B passes straight back to A.
static func _one_two(label: String, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if not (_is(e, SimTelemetry.Ev.PASS_ATTEMPT) and _ours(sc, e)):
			return false
		var from := int(e.get("p", -1))
		var to := int(e.get("target", -1))
		var back: bool = st.has("last") and st["last"] == Vector2i(to, from)
		st["last"] = Vector2i(from, to)
		return back))


## A's pass reaches B and B's reaches a third man C, one after the other.
static func _third_man(label: String) -> SimScenario.Check:
	return SimScenario.on_event(label, func(sc: SimScenario, _ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		if not (_is(e, SimTelemetry.Ev.PASS_OUTCOME) and _ours(sc, e)):
			return false
		if not bool(e.get("ok", false)):
			st.erase("last")
			return false
		var from := int(e.get("p", -1))
		var to := int(e.get("receiver", -1))
		var third := false
		if st.has("last"):
			var last: Vector2i = st["last"]
			third = last.y == from and to != last.x and to >= 0
		st["last"] = Vector2i(from, to)
		return third)


## The carrier holds it until the defender commits to him -- within six
## metres -- and then passes.
static func _draws_then_passes(label: String, wanted := false) -> SimScenario.Check:
	var c := SimScenario.on_tick(label, func(sc: SimScenario, ctx: SimContext, st: Dictionary) -> bool:
		var holder := ctx.possession_player
		if holder < 0 or ctx.players[holder].team != sc.attacking_team:
			return false
		var d := _nearest(ctx, SimConsts.other_team(sc.attacking_team), ctx.players[holder].pos)
		if d >= 0 and ctx.players[d].dist_to(ctx.players[holder].pos) <= 6.0:
			st["drawn"] = true
		return false)
	c.on_event = func(sc: SimScenario, _ctx: SimContext, e: Dictionary, st: Dictionary) -> bool:
		return _is(e, SimTelemetry.Ev.PASS_ATTEMPT) and _ours(sc, e) and st.has("drawn")
	c.wanted = wanted
	return c


## `n` of the other side within six metres of the ball at once, while ours has
## it -- or, with `ours` false, while theirs has it: the counter-press is ours
## closing their carrier.
static func _they_close(label: String, n: int, ours := true) -> SimScenario.Check:
	return SimScenario.on_tick(label, func(sc: SimScenario, ctx: SimContext, _st: Dictionary) -> bool:
		var holder_team := sc.attacking_team if ours else SimConsts.other_team(sc.attacking_team)
		if ctx.possession_team != holder_team:
			return false
		var closers := 0
		var ball := ctx.ball.ground_pos()
		for p in ctx.players:
			if p.on_pitch and not p.is_keeper and p.team != holder_team and p.dist_to(ball) <= 6.0:
				closers += 1
		return closers >= n)


static func _errand_seen(label: String, errand: int, ours := true, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_tick(label, func(sc: SimScenario, ctx: SimContext, _st: Dictionary) -> bool:
		var team := sc.attacking_team if ours else SimConsts.other_team(sc.attacking_team)
		for p in ctx.players:
			if p.team == team and p.on_pitch and p.errand == errand:
				return true
		return false))


static func _bodies_past_ball(label: String, n: int, wanted: bool) -> SimScenario.Check:
	return SimScenario.on_tick(label, func(sc: SimScenario, ctx: SimContext, _st: Dictionary) -> bool:
		var ball_x := ctx.pitch.orient(sc.attacking_team, ctx.ball.ground_pos()).x
		var past := 0
		for p in ctx.players:
			if p.team == sc.attacking_team and p.on_pitch and not p.is_keeper \
					and ctx.pitch.orient(sc.attacking_team, p.pos).x > ball_x + 2.0:
				past += 1
		return past >= n, wanted)


## Where the chain broke, for the bench (`SimScenario.Check.acts`, `rares`).
static func _acts(c: SimScenario.Check, acts: Array[int]) -> SimScenario.Check:
	c.acts = acts
	return c


static func _rares(c: SimScenario.Check, rares: Array[int]) -> SimScenario.Check:
	c.rares = rares
	return c


## The step-in's refusing gate, asked of the nearest of theirs to our man on
## the ball while he is close enough for it to be the question.
static func _step_in_why(c: SimScenario.Check) -> SimScenario.Check:
	c.gates = SimDefending.STEP_IN_GATES
	c.why = func(sc: SimScenario, ctx: SimContext, _st: Dictionary) -> String:
		var holder_id := ctx.ball.last_touch_player
		if holder_id < 0 or ctx.players[holder_id].team != sc.attacking_team:
			return ""
		var holder: SimPlayer = ctx.players[holder_id]
		var at := ctx.ball.ground_pos()
		if not SimMovement.at_his_feet(ctx, holder):
			return ""
		var d := _nearest(ctx, SimConsts.other_team(sc.attacking_team), at)
		if d < 0 or ctx.players[d].dist_to(at) > SimDefending.JOCKEY_FAR:
			return ""
		return SimDefending.step_in_refusal(ctx, ctx.players[d], holder, at)
	return c


static func _mark(wanted: bool, c: SimScenario.Check) -> SimScenario.Check:
	c.wanted = wanted
	return c


## The deepest outfielder of the side, averaged over the trial once three
## seconds have gone, stands above `x` in the side's own frame (halfway is 0).
static func _last_man_above(label: String, x: float, wanted := false) -> SimScenario.Check:
	return _mark(wanted, SimScenario.on_tick(label, func(sc: SimScenario, ctx: SimContext, st: Dictionary) -> bool:
		var deepest := INF
		for p in ctx.players:
			if p.team == sc.attacking_team and p.on_pitch and not p.is_keeper:
				deepest = minf(deepest, ctx.pitch.orient(sc.attacking_team, p.pos).x)
		st["sum"] = float(st.get("sum", 0.0)) + deepest
		st["n"] = int(st.get("n", 0)) + 1
		return int(st["n"]) >= 3 * SimConsts.TICK_HZ and float(st["sum"]) / float(st["n"]) > x))
