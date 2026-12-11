class_name TestContinuity
extends SimTestCase
## What changes an attacking run or the depth of a defender's step.


func run() -> void:
	_rebound()
	_restart()
	_trap()
	_overlap()
	_overlap_check()


func _rebound() -> void:
	for kind in [SimTelemetry.Touch.DEFLECTION, SimTelemetry.Touch.BLOCK,
			SimTelemetry.Touch.POKE, SimTelemetry.Touch.KEEPER_PARRY]:
		var ctx := TestBoxHandshake._settled_match().ctx
		TestBoxHandshake._reset_offers(ctx)
		var team := SimConsts.TEAM_HOME
		var runner := TestBoxHandshake._find_mate(ctx, team, [SimRole.ST], [])
		var defender := TestBoxHandshake._find_mate(ctx, 1 - team, [SimRole.CB], [])
		ctx.possession_team = team
		ctx.tick_index = 100
		SimOffBall.plant(ctx, runner, SimOffBall.BOX, Vector3(44, 0, 3), 2.0)
		ctx.ball.last_touch_kind = kind
		ctx.ball.last_touch_player = defender.id
		ctx.ball.last_touch_team = defender.team
		ctx.ball.intended_target = -1
		ctx.tick_index += 5
		ctx.update_possession()
		SimOffBall.update(ctx)
		check_equal(ctx.possession_team, defender.team, "the opposition touch still counts")
		check_equal(SimOffBall.intent_of(ctx, runner), SimOffBall.BOX, "he carries on through a rebound")
		check_equal(ctx.offer_ready[runner.id], 0, "no rest charged while the ball is loose")
		ctx.chase_role[runner.id] = SimMovement.CHASE_NONE
		SimMovement.recompute_target(ctx, runner)
		check_equal(runner.errand, SimMovement.Errand.OFFER, "his feet follow the surviving run")
		for id in ctx.team_players[defender.team]:
			check_equal(ctx.offer_intent[id], SimOffBall.NONE, "nobody shows for the deflection")
		ctx.tick_index += 1
		match kind:
			SimTelemetry.Touch.DEFLECTION:
				ctx.ball.last_touch_player = TestBoxHandshake._find_mate(ctx, team, [SimRole.CM], []).id
				ctx.ball.last_touch_team = team
				ctx.ball.last_touch_kind = SimTelemetry.Touch.FIRST_TOUCH
			SimTelemetry.Touch.BLOCK:
				ctx.ball.last_touch_kind = SimTelemetry.Touch.GROUND_PASS
			SimTelemetry.Touch.KEEPER_PARRY:
				ctx.ball.last_touch_kind = SimTelemetry.Touch.KEEPER_CATCH
			SimTelemetry.Touch.POKE:
				var deadline := ctx.rebound_until
				ctx.ball.last_touch_team = team
				ctx.ball.last_touch_player = runner.id
				ctx.update_possession()
				SimOffBall.update(ctx)
				check_equal(ctx.rebound_until, deadline, "a second ricochet buys no more time")
				ctx.ball.last_touch_team = defender.team
				ctx.ball.last_touch_player = defender.id
				ctx.tick_index = ctx.rebound_until
		ctx.update_possession()
		SimOffBall.update(ctx)
		check_equal(ctx.rebound_until, -1, "control or the deadline settles it")
		if kind == SimTelemetry.Touch.DEFLECTION:
			check_equal(ctx.offer_since[runner.id], 100, "our recovery keeps the original run")
			check_equal(ctx.offer_intent[runner.id], SimOffBall.BOX, "the runner is still available")
		else:
			check_equal(ctx.offer_intent[runner.id], SimOffBall.NONE, "a real turnover ends it promptly")


func _restart() -> void:
	var ctx := TestBoxHandshake._settled_match().ctx
	TestBoxHandshake._reset_offers(ctx)
	var runner := TestBoxHandshake._find_mate(ctx, 0, [SimRole.ST], [])
	SimOffBall.plant(ctx, runner, SimOffBall.BOX, Vector3(44, 0, 3), 2.0)
	ctx.rebound_until = ctx.tick_index + 20
	ctx.trap_line[1] = 24.0
	SimSetPiece._begin(ctx, SimSetPiece.Kind.THROW_IN, 0, Vector3(34, 0, ctx.pitch.half_width))
	check_equal(ctx.rebound_until, -1, "a dead ball settles the rebound")
	check_equal(ctx.offer_intent[runner.id], SimOffBall.NONE, "nobody keeps running into the restart")
	check(is_inf(ctx.trap_line[1]), "the trap goes with the whistle")


func _trap() -> void:
	var ctx := TestBoxHandshake._settled_match().ctx
	for team in 2:
		var dir := ctx.pitch.attack_dir(team)
		var cb := TestBoxHandshake._find_mate(ctx, team, [SimRole.CB], [])
		var fb := TestBoxHandshake._find_mate(ctx, team, [SimRole.FB], [])
		ctx.possession_team = 1 - team
		ctx.trap_tick[team] = ctx.tick_index
		ctx.trap_line[team] = -24.0 * dir
		ctx.tick_index += 30
		var lift := SimDefending.trap_lift(ctx, team)
		for p in [cb, fb]:
			p.pos.x = -24.0 * dir
			var station := Vector3((-30.0 if p == cb else -23.0) * dir, 0, p.pos.z)
			var to := SimDefending.trap_point(ctx, p, station, lift)
			check_near(to.x * dir, -24.0 + SimDefending.TRAP_STEP, 0.01, "one depth despite different marks")
			check_equal(to.z, station.z, "the step keeps his width")
			ctx.chase_role[p.id] = SimMovement.CHASE_NONE
			SimMovement.recompute_target(ctx, p)
			check_less(p.move_deadband, 1.0, "a station's tolerance cannot swallow the step")
		ctx.ball.last_touch_tick = ctx.tick_index
		ctx.ball.last_touch_team = 1 - team
		ctx.ball.last_touch_kind = SimTelemetry.Touch.GROUND_PASS
		ctx.ball.pos = Vector3(0, SimConsts.BALL_RADIUS, 0)
		ctx.ball.vel = Vector3(-dir, 0, 10)
		ctx.invalidate_trajectory()
		SimDefending.consider_trap(ctx, team)
		check_greater(SimDefending.trap_lift(ctx, team), 0.0, "a square pass in midfield leaves the trap on")
		ctx.ball.last_touch_kind = SimTelemetry.Touch.THROUGH_BALL
		ctx.ball.vel.x = -10.0 * dir
		SimDefending.consider_trap(ctx, team)
		check_equal(SimDefending.trap_lift(ctx, team), 0.0, "once it goes through they can recover")


func _overlap() -> void:
	var opts := SimRunner.Options.new()
	opts.scenario = SimScenarios.by_name("overlap")
	opts.seed_value = 4008
	var ctx := SimRunner.build(opts).ctx
	var winger := ctx.players[ctx.ball.last_touch_player]
	var team := winger.team
	var pat := SimPattern.new(SimPattern.Kind.OVERLAP_RIGHT)
	ctx.possession_player = -1
	ctx.ball.last_touch_kind = SimTelemetry.Touch.DEFLECTION
	SimPatterns._try_overlap(ctx, team, pat, 1.0)
	check_equal(pat.fired, 0, "the ball bouncing off him is no invitation")
	ctx.ball.last_touch_kind = SimTelemetry.Touch.FIRST_TOUCH
	SimPatterns._try_overlap(ctx, team, pat, 1.0)
	check_equal(pat.fired, 1, "the winger can be under pressure")
	if ctx.pattern_runs.is_empty():
		return
	var fb := ctx.players[ctx.pattern_runs[0]["runner"]]
	var to := SimPatterns.overlap_run(ctx, winger, fb.id)
	check_equal(to, SimPatterns.movement_override(ctx, fb), "the winger reads the full-back's destination")
	check_greater(SimPatterns.pass_bias(ctx, winger, fb.id, to), 1.0, "the outside ball gets the nudge")
	check_equal(SimPatterns.pass_bias(ctx, winger, fb.id, fb.pos), 1.0, "no nudge for playing back")
	check_equal(SimPatterns.pass_bias(ctx, winger, fb.id, to - Vector3(0, 0, 15)), 1.0, "nor for playing inside")
	ctx.pattern_runs.clear()
	ctx.ball.last_touch_kind = SimTelemetry.Touch.GROUND_PASS
	ctx.ball.intended_target = fb.id
	ctx.possession_player = winger.id
	SimPatterns._try_overlap(ctx, team, pat, 1.0)
	check_equal(pat.fired, 1, "no late call once the ball is already travelling back to him")

	# The full-back plays it wide and follows his own pass.
	ctx.tick_index += 1
	ctx.ball.last_touch_player = fb.id
	ctx.ball.intended_target = winger.id
	ctx.receive_from = fb.id
	ctx.receive_for = winger.id
	ctx.receive_planted = ctx.tick_index
	ctx.receive_struck = -1
	fb.strike_at = ctx.tick_index + 10
	fb.strike_act = {"planted": ctx.tick_index}
	ctx.receive_point = Vector3(22, 0, 5)
	SimPatterns._try_overlap(ctx, team, pat, 1.0)
	check_equal(pat.fired, 1, "no overlap for a winger receiving in the centre")
	ctx.receive_point = winger.pos + Vector3(3, 0, 0)
	SimPatterns._try_overlap(ctx, team, pat, 1.0)
	check_equal(pat.fired, 2, "the pass agreed wide is enough warning")
	ctx.tick_index = fb.strike_at
	ctx.receive_struck = ctx.tick_index
	ctx.ball.last_touch_tick = ctx.tick_index
	fb.strike_at = -1
	fb.strike_act = {}
	SimPatterns._resolve_expired(ctx)
	var lead := SimPatterns.overlap_run(ctx, winger, fb.id)
	check_near(lead.x, ctx.receive_point.x + SimPatterns.OVERLAP_AHEAD, 0.01, "he runs past the reception point")
	if not lead.is_finite():
		return
	ctx.tick_index += 10
	ctx.ball.pos = ctx.receive_point
	SimTouch.apply(ctx, winger, SimTelemetry.Touch.GROUND_PASS, Vector3(10, 0, 8), Vector3.ZERO, fb.id)
	SimTouch._log_pass_attempt(ctx, winger, SimTelemetry.Touch.GROUND_PASS, lead, fb.id, 0.0, 13.0, 12.0)
	ctx.tick_index += 20
	ctx.ball.pos = lead
	SimPatterns._resolve_expired(ctx)
	check_equal(pat.succeeded, 0, "the ball reaching the area alone counts for nothing")
	SimTouch.apply(ctx, fb, SimTelemetry.Touch.CROSS, Vector3(5, 5, -12), Vector3.ZERO)
	SimPatterns._resolve_expired(ctx)
	check_equal(pat.succeeded, 1, "he met the ball even if he crossed first time")
	check(ctx.pattern_runs.is_empty(), "the full-back is free to do his next job")


func _overlap_check() -> void:
	var ctx := TestBoxHandshake._settled_match().ctx
	var sc := SimScenarios.by_name("overlap")
	var fired := {"ev": SimTelemetry.Ev.PATTERN, "phase": "fired", "team": sc.attacking_team,
		"p": 4, "with": 10, "kind": SimPattern.Kind.ONE_TWO}
	var pass_event := {"ev": SimTelemetry.Ev.PASS_ATTEMPT, "team": sc.attacking_team,
		"p": 10, "target": 4, "from": Vector3.ZERO, "to": Vector3(5, 0, 3)}
	var state := {}
	var attempt := SimScenarioChecks._pass_to_overlap("attempt").on_event
	attempt.call(sc, ctx, fired, state)
	check(not attempt.call(sc, ctx, pass_event, state), "a one-two is not an overlap")
	fired.kind = SimPattern.Kind.OVERLAP_RIGHT
	attempt.call(sc, ctx, fired, state)
	check(attempt.call(sc, ctx, pass_event, state), "the right men playing it outside count")
	pass_event.to.x = -5
	check(not attempt.call(sc, ctx, pass_event, state), "a back-pass fails the drill")
	pass_event.to.x = 5
	var met := SimScenarioChecks._pass_to_overlap("received", true).on_event
	met.call(sc, ctx, pass_event, state)
	var touch := {"ev": SimTelemetry.Ev.TOUCH, "p": 12, "kind": SimTelemetry.Touch.FIRST_TOUCH,
		"from": pass_event.to}
	check(not met.call(sc, ctx, touch, state), "an interception breaks it")
	touch.p = 4
	check(not met.call(sc, ctx, touch, state), "a later recovery cannot repair it")
	fired.phase = "outcome"
	attempt.call(sc, ctx, fired, state)
	check(not attempt.call(sc, ctx, pass_event, state), "a closed run is forgotten")
