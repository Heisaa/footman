class_name TestBoxHandshake
extends SimTestCase
## Timed BOX runs and wide-ball handshake (`SimOffBall.box_handshake`): the
## mechanisms, not match rates.
##
## - `SimOfferPoints.wide_pass_target` and `cross_coming` fire immediately when
##   a ground pass is announced (`SimReceiving`) or a lofted switch is wound up
##   or in flight to a wide final-third target, and ignore central/own-half balls.
## - `SimOffBall.update` wakes off-cadence on a wide pass announcement, excludes
##   the incoming wide receiver from `_box_claims`, lets an attacking far winger
##   abandon `WIDE` for `BOX`, and leaves full-backs holding `WIDE` untouched.
## - With nobody wide (`not cross_coming`), `box_handshake` prices central `BOX`
##   runs via delivery race/lane rather than free header value; once a wide ball
##   is agreed, `BOX` jumps back to aerial + `BOX_CROSS_RUN` pricing.
## - Law 11 onside: when the ball is ahead of the defenders near the byline,
##   `box_point` and `point_for` allow a runner behind the ball to attack the box
##   without pulling him back to the defenders' line.
## - `SimPassOptions.shortlist` guarantees a visible `BOX` runner a slot when
##   `MAX_PASS_TARGETS` binds.


func run() -> void:
	var keep := SimOffBall.box_handshake
	SimOffBall.box_handshake = true
	_wide_pass_target_and_cross_coming_fire_on_agreed_wide_pass()
	_wide_pass_wakes_off_ball_excludes_receiver_and_releases_far_winger()
	_central_box_uses_delivery_pricing_until_wide_ball_agreed()
	_law_11_behind_byline_ball_is_onside_for_box_runs()
	_shortlist_guarantees_visible_box_runner_when_capped()
	_wide_wake_skips_when_already_coming_at_full_box_quota()
	_a_tied_box_point_goes_to_the_man_who_arrives_first()
	_resting_he_still_attacks_the_box_with_the_cross_on()
	SimOffBall.box_handshake = keep


## A striker resting after a run (`offer_ready`) is barred from every new run
## but one: with a ball agreed wide (`cross_coming`), the box run
## (`SimOffBall.box_past_rest`). With the ball played centrally he rests.
func _resting_he_still_attacks_the_box_with_the_cross_on() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var passer := _find_mate(ctx, team, [SimRole.CM, SimRole.DM], [])
	var right_w := _find_mate(ctx, team, [SimRole.WIDE], [passer.id])
	var striker := _find_mate(ctx, team, [SimRole.ST, SimRole.AM], [passer.id, right_w.id])
	var cb := ctx.players[ctx.opponent_ids(team)[1]]
	striker.role = SimRole.ST
	_clear_pitch(ctx, team, [passer.id, right_w.id, striker.id, cb.id])
	var from := Vector3(14.0 * dir, SimConsts.BALL_RADIUS, 0.0)
	passer.pos = Vector3(from.x, 0.0, from.z)
	striker.pos = Vector3(34.0 * dir, 0.0, 2.0)
	cb.pos = Vector3(44.0 * dir, 0.0, 0.0)
	for p in [passer, right_w, striker, cb]:
		p.vel = Vector3.ZERO
	var keep := SimOffBall.box_past_rest
	for wide in [true, false]:
		var to := Vector3(32.0 * dir, 0.0, 24.0) if wide else Vector3(24.0 * dir, 0.0, -6.0)
		right_w.pos = to
		for on in [true, false]:
			if not wide and not on:
				continue
			SimOffBall.box_past_rest = on
			var boxed := 0
			for t in 24:
				_reset_offers(ctx)
				ctx.tick_index = 100
				ctx.ball.reset(from)
				ctx.ball.last_touch_player = passer.id
				ctx.ball.last_touch_team = team
				ctx.possession_team = team
				ctx.possession_player = passer.id
				ctx.possession_ticks = 25
				SimPerception.look_round(ctx)
				var c := {"action": SimDecision.Action.GROUND_PASS, "point": to, "target": right_w.id,
					"planted": ctx.tick_index}
				passer.strike_at = ctx.tick_index + 12
				passer.strike_act = c
				SimReceiving.announce(ctx, passer, c, 0.2)
				ctx.tick_index = 101
				ctx.cross_tick = [-1, -1]
				ctx.cross_until = [-1, -1]
				ctx.box_claim_tick = [-1, -1]
				ctx.offer_ready[striker.id] = ctx.tick_index + 600
				ctx.update_pressure()
				# Off the assignment cadence, so only the wide ball wakes it.
				if not wide:
					ctx.tick_index = 0
				SimOffBall.update(ctx)
				if int(ctx.offer_intent[striker.id]) == SimOffBall.BOX:
					boxed += 1
				check(int(ctx.offer_intent[striker.id]) in [SimOffBall.NONE, SimOffBall.BOX],
					"resting, the box run is the only run he may start")
			if wide and on:
				check(boxed > 0, "resting, he still attacks the box with the cross on (%d of 24)" % boxed)
			elif wide:
				check_equal(boxed, 0, "with box_past_rest off the rest bars the box run too")
			else:
				check_equal(boxed, 0, "with the ball played centrally he rests")
	SimOffBall.box_past_rest = keep


## Two men inside `BOX_WINDOW` of a box point are worth the same there
## (`SimOfferPoints.box_reach` is 1.0 for both), so the claim is a tie, and it
## goes to the one who gets there first, not to the lower squad number
## (`SimOfferPoints.claim_by_arrival`).
func _a_tied_box_point_goes_to_the_man_who_arrives_first() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var winger := _find_mate(ctx, team, [SimRole.WIDE], [])
	var one := _find_mate(ctx, team, [SimRole.ST, SimRole.AM, SimRole.WIDE], [winger.id])
	var two := _find_mate(ctx, team, [SimRole.ST, SimRole.AM, SimRole.WIDE, SimRole.CM], [winger.id, one.id])
	# The lower squad number stands further from the box.
	var far := one if one.id < two.id else two
	var near := two if one.id < two.id else one
	var cb := ctx.players[ctx.opponent_ids(team)[1]]
	_clear_pitch(ctx, team, [winger.id, far.id, near.id, cb.id])
	_reset_offers(ctx)
	var hl := ctx.pitch.half_length
	winger.pos = Vector3((hl - 14.0) * dir, 0.0, 27.0)
	winger.vel = Vector3.ZERO
	ctx.ball.reset(Vector3(winger.pos.x, SimConsts.BALL_RADIUS, winger.pos.z - 0.5))
	ctx.ball.last_touch_player = winger.id
	ctx.ball.last_touch_team = team
	ctx.possession_team = team
	ctx.possession_player = winger.id
	cb.pos = Vector3((hl - 3.0) * dir, 0.0, 0.0)
	cb.vel = Vector3.ZERO
	near.pos = Vector3((hl - 15.0) * dir, 0.0, 2.0)
	near.vel = Vector3.ZERO
	far.pos = Vector3((hl - 18.5) * dir, 0.0, -2.0)
	far.vel = Vector3.ZERO
	SimPerception.look_round(ctx)
	var ball := ctx.ball.ground_pos()
	var targets := SimOfferPoints.box_targets(ctx, team, ball)
	# The point worth most, which the ranking settles first.
	var best := 0
	for i in targets.size():
		if ctx.value.xt_at(team, targets[i], ctx.pitch) > ctx.value.xt_at(team, targets[best], ctx.pitch):
			best = i
	check_near(SimOfferPoints.box_reach(near, targets[best]), 1.0, 1e-6, "the nearer man is inside the window of the best point")
	check_near(SimOfferPoints.box_reach(far, targets[best]), 1.0, 1e-6, "and so is the further one: a tie on worth")
	check_less(SimValueField.time_to_arrive(near, targets[best], 0.0),
		SimValueField.time_to_arrive(far, targets[best], 0.0) - 0.3, "the nearer man arrives clearly first")
	var keep := SimOfferPoints.claim_by_arrival
	for on in [true, false]:
		SimOfferPoints.claim_by_arrival = on
		ctx.box_claim_tick = [-1, -1]
		var holder := SimOfferPoints.box_claimant(ctx, team, ball, best)
		if on:
			check_equal(holder, near.id, "the tied point goes to the man who arrives first")
		else:
			check_equal(holder, far.id, "with claim_by_arrival off, it goes to the lower squad number")
	SimOfferPoints.claim_by_arrival = keep
	ctx.box_claim_tick = [-1, -1]


static func _settled_match() -> SimMatch:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	for i in 600:
		m.tick()
		if m.ctx.in_play and m.ctx.possession_player >= 0:
			break
	return m


static func _clear_pitch(ctx: SimContext, team: int, keep_ids: Array[int]) -> void:
	var dir := ctx.pitch.attack_dir(team)
	for p in ctx.players:
		if not p.on_pitch or p.id in keep_ids:
			continue
		p.vel = Vector3.ZERO
		p.recovery_ticks = 0
		p.commit_ticks = 0
		p.strike_at = -1
		p.strike_act = {}
		if p.is_keeper:
			var gx := (ctx.pitch.half_length - 1.5) * (dir if p.team != team else -dir)
			p.pos = Vector3(gx, 0.0, 0.0)
		else:
			p.pos = Vector3(-40.0 * dir, 0.0, -30.0 if p.id % 2 == 0 else 30.0)


static func _reset_offers(ctx: SimContext) -> void:
	SimOffBall._clear(ctx)
	ctx.receive_for = -1
	ctx.receive_from = -1
	ctx.receive_planted = -1
	ctx.receive_struck = -1


static func _find_mate(ctx: SimContext, team: int, roles: Array, exclude: Array[int]) -> SimPlayer:
	for pid in ctx.teammate_ids(team):
		if pid in exclude:
			continue
		var p := ctx.players[pid]
		if p.is_keeper or not p.on_pitch:
			continue
		if p.role in roles:
			return p
	for pid in ctx.teammate_ids(team):
		if pid in exclude:
			continue
		var p := ctx.players[pid]
		if not p.is_keeper and p.on_pitch:
			return p
	return null


func _wide_pass_target_and_cross_coming_fire_on_agreed_wide_pass() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var passer := _find_mate(ctx, team, [SimRole.CM, SimRole.DM], [])
	var winger := _find_mate(ctx, team, [SimRole.WIDE, SimRole.ST], [passer.id])
	_clear_pitch(ctx, team, [passer.id, winger.id])
	_reset_offers(ctx)
	var from := Vector3(12.0 * dir, SimConsts.BALL_RADIUS, 0.0)
	var wide_pt := Vector3(28.0 * dir, 0.0, 24.0)
	passer.pos = Vector3(from.x, 0.0, from.z)
	passer.vel = Vector3.ZERO
	passer.facing = atan2(wide_pt.z - from.z, wide_pt.x - from.x)
	winger.pos = wide_pt
	winger.vel = Vector3.ZERO
	winger.facing = atan2(from.z - wide_pt.z, from.x - wide_pt.x)
	ctx.ball.reset(from)
	ctx.ball.last_touch_player = passer.id
	ctx.ball.last_touch_team = team
	ctx.possession_team = team
	ctx.possession_player = passer.id
	SimPerception.look_round(ctx)

	# 1. Ground pass announced to a wide final-third target fires immediately at plant.
	var c_wide := {
		"action": SimDecision.Action.GROUND_PASS,
		"point": wide_pt,
		"target": winger.id,
		"planted": ctx.tick_index,
	}
	passer.strike_at = ctx.tick_index + 10
	passer.strike_act = c_wide
	SimReceiving.announce(ctx, passer, c_wide, 0.2)
	var wt := SimOfferPoints.wide_pass_target(ctx, team)
	check(not is_inf((wt[0] as Vector3).x), "agreed wide final-third ground pass resolves wide_pass_target")
	check_equal(int(wt[1]), winger.id, "wide_pass_target identifies the incoming wide receiver")
	ctx.cross_tick = [-1, -1]
	ctx.cross_until = [-1, -1]
	check(SimOfferPoints.cross_coming(ctx, team), "cross_coming fires at plant before the wide ball arrives")
	SimOffBall.box_handshake = false
	ctx.cross_tick = [-1, -1]
	ctx.cross_until = [-1, -1]
	check(not SimOfferPoints.cross_coming(ctx, team), "with box_handshake off, a central passer does not trigger cross_coming")
	SimOffBall.box_handshake = true

	# 2. Central final-third pass and own-half wide pass do NOT trigger wide_pass_target.
	for bad_pt in [Vector3(28.0 * dir, 0.0, 3.0), Vector3(-10.0 * dir, 0.0, 26.0)]:
		winger.pos = bad_pt
		var c_bad := {
			"action": SimDecision.Action.GROUND_PASS,
			"point": bad_pt,
			"target": winger.id,
			"planted": ctx.tick_index,
		}
		passer.strike_act = c_bad
		SimReceiving.announce(ctx, passer, c_bad, 0.2)
		ctx.cross_tick = [-1, -1]
		ctx.cross_until = [-1, -1]
		check(is_inf((SimOfferPoints.wide_pass_target(ctx, team)[0] as Vector3).x),
			"central or own-half pass does not trigger wide_pass_target")
		check(not SimOfferPoints.cross_coming(ctx, team),
			"central or own-half pass does not trigger cross_coming")

	# 3. Lofted switch wound up by a teammate and in flight both trigger wide_pass_target.
	# Wound up by the engine's own writer (`SimExecution.wind_up`): the act
	# sits under `strike_act["c"]`, and a `strike_act` set by hand in another
	# shape is how a branch that never fired in a match passed here.
	_reset_offers(ctx)
	winger.pos = wide_pt
	passer.strike_at = -1
	passer.strike_act = {}
	var c_loft := {
		"action": SimDecision.Action.LOFTED_PASS,
		"point": wide_pt,
		"flight": 1.6,
		"target": winger.id,
		"first_time": false,
	}
	SimExecution.wind_up(ctx, passer, c_loft, 0.4)
	check(passer.strike_at >= 0 and passer.strike_act.has("c"), "the wind-up queues the act under strike_act[\"c\"]")
	var wt_loft := SimOfferPoints.wide_pass_target(ctx, team)
	check(not is_inf((wt_loft[0] as Vector3).x), "lofted switch in wind-up triggers wide_pass_target")
	check_equal(int(wt_loft[1]), winger.id, "lofted switch wind-up reports target id")
	var keep_seen := SimOfferPoints.windup_seen
	SimOfferPoints.windup_seen = false
	check(is_inf((SimOfferPoints.wide_pass_target(ctx, team)[0] as Vector3).x),
		"with windup_seen off, the wind-up is read off strike_act itself and missed")
	SimOfferPoints.windup_seen = keep_seen
	SimExecution.cancel_windup(ctx, passer)
	ctx.ball.last_touch_kind = SimTelemetry.Touch.LOFTED_PASS
	ctx.ball.intended_target = winger.id
	var wt_air := SimOfferPoints.wide_pass_target(ctx, team)
	check(not is_inf((wt_air[0] as Vector3).x), "in-flight lofted switch keeps wide_pass_target active")
	check_equal(int(wt_air[1]), winger.id, "in-flight lofted switch reports target id")


func _wide_pass_wakes_off_ball_excludes_receiver_and_releases_far_winger() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var passer := _find_mate(ctx, team, [SimRole.CM, SimRole.DM], [])
	var right_w := _find_mate(ctx, team, [SimRole.WIDE], [passer.id])
	var far_w := _find_mate(ctx, team, [SimRole.WIDE, SimRole.AM, SimRole.ST], [passer.id, right_w.id])
	var striker := _find_mate(ctx, team, [SimRole.ST, SimRole.AM], [passer.id, right_w.id, far_w.id])
	var far_fb := _find_mate(ctx, team, [SimRole.FB], [passer.id, right_w.id, far_w.id, striker.id])
	var cb := ctx.players[ctx.opponent_ids(team)[1]]
	far_w.role = SimRole.WIDE
	far_fb.role = SimRole.FB
	striker.role = SimRole.ST
	_clear_pitch(ctx, team, [passer.id, right_w.id, far_w.id, striker.id, far_fb.id, cb.id])
	_reset_offers(ctx)

	var from := Vector3(14.0 * dir, SimConsts.BALL_RADIUS, 0.0)
	var wide_pt := Vector3(32.0 * dir, 0.0, 24.0)
	passer.pos = Vector3(from.x, 0.0, from.z)
	passer.vel = Vector3.ZERO
	right_w.pos = wide_pt
	right_w.vel = Vector3.ZERO
	# Far winger and far FB are both holding WIDE on the opposite flank; striker central.
	far_w.pos = Vector3(36.0 * dir, 0.0, -18.0)
	far_w.vel = Vector3.ZERO
	far_fb.pos = Vector3(26.0 * dir, 0.0, -24.0)
	far_fb.vel = Vector3.ZERO
	striker.pos = Vector3(34.0 * dir, 0.0, 2.0)
	striker.vel = Vector3.ZERO
	cb.pos = Vector3(44.0 * dir, 0.0, 0.0)
	cb.vel = Vector3.ZERO

	# Plant wide pass on tick 100, then advance to tick 101 (off ASSIGN_TICKS=12 cadence).
	ctx.tick_index = 100
	ctx.ball.reset(from)
	ctx.ball.last_touch_player = passer.id
	ctx.ball.last_touch_team = team
	ctx.possession_team = team
	ctx.possession_player = passer.id
	ctx.possession_ticks = 25
	SimPerception.look_round(ctx)
	var c_wide := {
		"action": SimDecision.Action.GROUND_PASS,
		"point": wide_pt,
		"target": right_w.id,
		"planted": ctx.tick_index,
	}
	passer.strike_at = ctx.tick_index + 12
	passer.strike_act = c_wide
	SimReceiving.announce(ctx, passer, c_wide, 0.2)

	# Put far winger and far FB onto live WIDE commitments.
	SimOffBall.plant(ctx, far_w, SimOffBall.WIDE, Vector3(38.0 * dir, 0.0, -26.0), 4.0)
	SimOffBall.plant(ctx, far_fb, SimOffBall.WIDE, Vector3(30.0 * dir, 0.0, -28.0), 4.0)
	ctx.tick_index = 101
	ctx.cross_tick = [-1, -1]
	ctx.cross_until = [-1, -1]
	ctx.box_claim_tick = [-1, -1]
	ctx.update_pressure()

	# _box_claims must exclude the incoming wide receiver.
	var claims := SimOfferPoints._box_claims(ctx, team, from)
	check(not claims.has(right_w.id), "incoming wide receiver is excluded from claiming a box post")
	check(claims.has(striker.id) and claims.has(far_w.id),
		"striker and far winger claim box posts for the incoming wide ball")

	# SimOffBall.update wakes on tick 101 (101 % 12 != 0, possession_ticks = 25).
	SimOffBall.update(ctx)
	check(int(ctx.offer_intent[right_w.id]) != SimOffBall.BOX,
		"incoming wide receiver is never assigned a BOX run")
	check_equal(int(ctx.offer_intent[far_fb.id]), SimOffBall.WIDE,
		"full-back holding WIDE is left untouched when cross_coming wakes assign")
	check(int(ctx.offer_intent[striker.id]) == SimOffBall.BOX
		or int(ctx.offer_intent[far_w.id]) == SimOffBall.BOX,
		"wide pass wakes SimOffBall.update off-cadence and launches BOX run(s)")
	if int(ctx.offer_intent[striker.id]) == SimOffBall.BOX:
		check_equal(int(ctx.offer_since[striker.id]), 101,
			"BOX run stamps offer_since on the wake tick so movement wakes immediately")


func _central_box_uses_delivery_pricing_until_wide_ball_agreed() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var passer := _find_mate(ctx, team, [SimRole.CM, SimRole.DM], [])
	var striker := _find_mate(ctx, team, [SimRole.ST], [passer.id])
	var winger := _find_mate(ctx, team, [SimRole.WIDE, SimRole.AM], [passer.id, striker.id])
	var cb1 := ctx.players[ctx.opponent_ids(team)[1]]
	var cb2 := ctx.players[ctx.opponent_ids(team)[2]]
	striker.role = SimRole.ST
	_clear_pitch(ctx, team, [passer.id, striker.id, winger.id, cb1.id, cb2.id])
	_reset_offers(ctx)

	var from := Vector3(16.0 * dir, SimConsts.BALL_RADIUS, 0.0)
	passer.pos = Vector3(from.x, 0.0, from.z)
	passer.vel = Vector3.ZERO
	striker.pos = Vector3(31.0 * dir, 0.0, 2.0)
	striker.vel = Vector3.ZERO
	winger.pos = Vector3(30.0 * dir, 0.0, 24.0)
	winger.vel = Vector3.ZERO
	# Two centre-backs sitting right in the box and passing lane.
	cb1.pos = Vector3(39.0 * dir, 0.0, 1.0)
	cb1.vel = Vector3.ZERO
	cb2.pos = Vector3(43.0 * dir, 0.0, -2.0)
	cb2.vel = Vector3.ZERO
	ctx.ball.reset(from)
	ctx.ball.last_touch_player = passer.id
	ctx.ball.last_touch_team = team
	ctx.possession_team = team
	ctx.possession_player = passer.id
	SimPerception.look_round(ctx)
	ctx.update_pressure()

	var captured: Array[float] = [-1.0]
	SimOffBall.choice_probe = func(_c, pl, scores, _w, _k):
		if pl.id == striker.id:
			captured[0] = float(scores[SimOffBall.BOX])

	# Central ball, nobody wide: box_handshake uses delivery pricing (much lower than header price).
	SimOffBall.box_handshake = false
	ctx.cross_tick = [-1, -1]
	ctx.cross_until = [-1, -1]
	ctx.box_claim_tick = [-1, -1]
	ctx.value.begin_local(ctx, from, SimOffBall.LOCAL_RADIUS)
	SimOffBall._consider(ctx, striker, team, passer.id, from, 0.0, SimOffBall.NONE, 0.0)
	var score_off := captured[0]

	SimOffBall.box_handshake = true
	ctx.cross_tick = [-1, -1]
	ctx.cross_until = [-1, -1]
	ctx.box_claim_tick = [-1, -1]
	SimOffBall._consider(ctx, striker, team, passer.id, from, 0.0, SimOffBall.NONE, 0.0)
	var score_central := captured[0]

	# Now announce a wide pass to the winger: cross_coming flips true and BOX price surges.
	var c_wide := {
		"action": SimDecision.Action.GROUND_PASS,
		"point": winger.pos,
		"target": winger.id,
		"planted": ctx.tick_index,
	}
	passer.strike_at = ctx.tick_index + 10
	passer.strike_act = c_wide
	SimReceiving.announce(ctx, passer, c_wide, 0.2)
	ctx.cross_tick = [-1, -1]
	ctx.cross_until = [-1, -1]
	ctx.box_claim_tick = [-1, -1]
	SimOffBall._consider(ctx, striker, team, passer.id, from, 0.0, SimOffBall.NONE, 0.0)
	var score_wide := captured[0]
	SimOffBall.choice_probe = Callable()

	check_greater(score_off, 0.0, "baseline central BOX score is positive")
	check_less(score_central, score_off * 0.5,
		"with nobody wide, box_handshake drops central BOX score via delivery race/lane pricing")
	check_greater(score_wide, score_central * 4.0,
		"announcing a wide pass surges BOX score via aerial + BOX_CROSS_RUN pricing")


func _law_11_behind_byline_ball_is_onside_for_box_runs() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var winger := _find_mate(ctx, team, [SimRole.WIDE], [])
	var striker := _find_mate(ctx, team, [SimRole.ST], [winger.id])
	var cb1 := ctx.players[ctx.opponent_ids(team)[1]]
	var cb2 := ctx.players[ctx.opponent_ids(team)[2]]
	striker.role = SimRole.ST
	_clear_pitch(ctx, team, [winger.id, striker.id, cb1.id, cb2.id])
	_reset_offers(ctx)

	# Winger has driven to the byline (x = 50) past the back line (x = 41).
	# Striker at x = 44.5 is ahead of the defenders but BEHIND the ball (onside under Law 11).
	var ball_pt := Vector3(50.0 * dir, SimConsts.BALL_RADIUS, 22.0)
	winger.pos = Vector3(49.5 * dir, 0.0, 22.0)
	winger.vel = Vector3.ZERO
	striker.pos = Vector3(44.5 * dir, 0.0, 4.0)
	striker.vel = Vector3.ZERO
	cb1.pos = Vector3(41.0 * dir, 0.0, -3.0)
	cb1.vel = Vector3.ZERO
	cb2.pos = Vector3(41.0 * dir, 0.0, 8.0)
	cb2.vel = Vector3.ZERO
	ctx.ball.reset(ball_pt)
	ctx.ball.last_touch_player = winger.id
	ctx.ball.last_touch_team = team
	ctx.possession_team = team
	ctx.possession_player = winger.id
	SimPerception.look_round(ctx)

	SimOffBall.box_handshake = true
	ctx.box_claim_tick = [-1, -1]
	var pt_on := SimOfferPoints.box_point(ctx, striker, team, ball_pt)
	check(not is_inf(pt_on.x), "behind a byline ball is legally onside for box_point (Law 11)")

	SimOffBall.box_handshake = false
	ctx.box_claim_tick = [-1, -1]
	var pt_off := SimOfferPoints.box_point(ctx, striker, team, ball_pt)
	check(is_inf(pt_off.x), "without Law 11 fix, the same behind-the-ball runner was rejected as offside")

	# point_for must not drag the behind-the-ball BOX runner back to the defenders' line.
	SimOffBall.box_handshake = true
	var spot := Vector3(46.5 * dir, 0.0, 2.0)
	SimOffBall.plant(ctx, striker, SimOffBall.BOX, spot, 3.5)
	var steer_on := SimOffBall.point_for(ctx, striker)
	check_greater(steer_on.x * dir, 43.0, "point_for keeps deep behind-the-ball BOX runner attacking forward")
	SimOffBall.box_handshake = false
	var steer_off := SimOffBall.point_for(ctx, striker)
	check_less(steer_off.x * dir, 41.5, "without Law 11 fix, point_for dragged the runner back behind defenders")
	SimOffBall.box_handshake = true


func _shortlist_guarantees_visible_box_runner_when_capped() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var mates := ctx.teammate_ids(team)
	var carrier := ctx.players[mates[1]]
	var box_runner := ctx.players[mates[2]]
	_reset_offers(ctx)

	var from := Vector3(5.0 * dir, SimConsts.BALL_RADIUS, 0.0)
	carrier.pos = Vector3(from.x, 0.0, from.z)
	carrier.vel = Vector3.ZERO
	carrier.facing = 0.0 if dir > 0.0 else PI
	ctx.ball.reset(from)
	ctx.ball.last_touch_player = carrier.id
	ctx.ball.last_touch_team = team
	ctx.possession_team = team
	ctx.possession_player = carrier.id
	ctx.player_threat.resize(ctx.players.size())
	ctx.player_threat.fill(0.0)

	# Place all 10 other teammates visible ahead of the carrier so shortlist hits MAX_PASS_TARGETS=9.
	# Give the 9 non-BOX teammates high player_threat and proximity; put box_runner furthest out
	# with low threat so he falls outside the top 9 by raw ranking.
	var k := 0
	for pid in mates:
		if pid == carrier.id:
			continue
		var m := ctx.players[pid]
		m.on_pitch = true
		m.vel = Vector3.ZERO
		if pid == box_runner.id:
			m.pos = Vector3(46.0 * dir, 0.0, -14.0)
			ctx.player_threat[pid] = 0.0
		else:
			m.pos = Vector3((13.0 + float(k % 3) * 3.0) * dir, 0.0, -8.0 + float(k) * 2.0)
			ctx.player_threat[pid] = 0.5
			k += 1
	SimOffBall.plant(ctx, box_runner, SimOffBall.BOX, Vector3(44.0 * dir, 0.0, -12.0), 3.5)
	SimPerception.look_round(ctx)

	SimOffBall.box_handshake = false
	var list_off := SimPassOptions.shortlist(ctx, carrier, from)
	SimOffBall.box_handshake = true
	var list_on := SimPassOptions.shortlist(ctx, carrier, from)
	check(not list_off.has(box_runner.id), "without box_handshake, the 10th-ranked BOX runner is dropped by MAX_PASS_TARGETS")
	check(list_on.has(box_runner.id), "with box_handshake, shortlist guarantees a slot for the visible BOX runner")


func _wide_wake_skips_when_already_coming_at_full_box_quota() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var passer := _find_mate(ctx, team, [SimRole.WIDE], [])
	var wide_mate := _find_mate(ctx, team, [SimRole.FB], [passer.id])
	var r1 := _find_mate(ctx, team, [SimRole.ST], [passer.id, wide_mate.id])
	var r2 := _find_mate(ctx, team, [SimRole.WIDE, SimRole.AM], [passer.id, wide_mate.id, r1.id])
	var r3 := _find_mate(ctx, team, [SimRole.CM, SimRole.AM], [passer.id, wide_mate.id, r1.id, r2.id])
	_clear_pitch(ctx, team, [passer.id, wide_mate.id, r1.id, r2.id, r3.id])
	_reset_offers(ctx)

	var from := Vector3(32.0 * dir, SimConsts.BALL_RADIUS, 25.0)
	var to_wide := Vector3(36.0 * dir, 0.0, 28.0)
	passer.pos = Vector3(from.x, 0.0, from.z)
	wide_mate.pos = to_wide
	r1.pos = Vector3(36.0 * dir, 0.0, 3.0)
	r2.pos = Vector3(36.0 * dir, 0.0, -3.0)
	r3.pos = Vector3(30.0 * dir, 0.0, 0.0)
	ctx.tick_index = 100
	ctx.ball.reset(from)
	ctx.ball.last_touch_player = passer.id
	ctx.ball.last_touch_team = team
	ctx.possession_team = team
	ctx.possession_player = passer.id
	ctx.possession_ticks = 30
	SimPerception.look_round(ctx)

	# Already wide (cross_coming latched) and all 3 BOX quota slots already filled.
	ctx.cross_tick[team] = 100
	ctx.cross_until[team] = 160
	var spots := SimOfferPoints.box_targets(ctx, team, from)
	SimOffBall.plant(ctx, r1, SimOffBall.BOX, spots[0], 3.5)
	SimOffBall.plant(ctx, r2, SimOffBall.BOX, spots[1], 3.5)
	SimOffBall.plant(ctx, r3, SimOffBall.BOX, spots[2], 3.5)

	# Announce a short wide pass on tick 100, then check tick 101 (off ASSIGN_TICKS cadence).
	var c_wide := {
		"action": SimDecision.Action.GROUND_PASS,
		"point": to_wide,
		"target": wide_mate.id,
		"planted": 100,
	}
	passer.strike_at = 110
	passer.strike_act = c_wide
	SimReceiving.announce(ctx, passer, c_wide, 0.2)
	ctx.tick_index = 101
	var called := [0]
	SimOffBall.choice_probe = func(_c, _p, _s, _w, _k):
		called[0] += 1
	SimOffBall.update(ctx)
	SimOffBall.choice_probe = Callable()
	check_equal(called[0], 0,
		"when cross_coming is already active and BOX quota is full, a same-phase wide pass does not wake assign off-cadence")
