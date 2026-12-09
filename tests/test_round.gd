class_name TestRound
extends SimTestCase
## The ball back and round: what makes the square ball along the back there
## to be played.
##
## A defender who would be met as the ball arrived drops off his station to
## be free for it (`SimOfferPoints.drop_point`), a back line knows where its
## own men stand without a look (`SimPerception.line_known`), and a man with
## a leg already on the ball's road has no run to make to it
## (`SimPassModel.reach_stands`).


func run() -> void:
	_a_defender_who_would_be_met_drops_off()
	_a_back_line_knows_where_its_own_stand()
	_a_man_within_reach_of_the_road_has_no_run_to_make()
	_pressure_support_cone_drop_and_flip_wake()
	_keeper_as_way_round()


func _of_role(ctx: SimContext, team: int, role: int, skip := -1) -> SimPlayer:
	for id in ctx.teammate_ids(team):
		var q := ctx.players[id]
		if q.role == role and q.on_pitch and q.id != skip:
			return q
	return null


## Everybody of theirs away in a corner, standing, and known to be there.
func _clear(ctx: SimContext, p: SimPlayer) -> void:
	var dir := ctx.pitch.attack_dir(p.team)
	for oid in ctx.opponent_ids(p.team):
		var o := ctx.players[oid]
		o.pos = Vector3(dir * (ctx.pitch.half_length - 2.0), 0.0, ctx.pitch.half_width - 2.0)
		o.vel = Vector3.ZERO
		o.recovery_ticks = 0
		ctx.belief_ticks[p.id * ctx.players.size() + o.id] = -1


func _a_defender_who_would_be_met_drops_off() -> void:
	var m := TestWindup._settled_match()
	var ctx := m.ctx
	var cb := _of_role(ctx, 0, SimRole.CB)
	if cb == null:
		return
	var dir := ctx.pitch.attack_dir(cb.team)
	_clear(ctx, cb)
	# The ball on the flank at halfway, his station fifteen metres square of it.
	var ball := Vector3(0.0, 0.0, -20.0)
	var base := Vector3(0.0, 0.0, -5.0)
	cb.pos = base
	cb.vel = Vector3.ZERO
	check_equal(SimOfferPoints.drop_point(ctx, cb, cb.team, ball, base), Vector3.INF,
		"a defender with time on the ball at his station holds it")
	# One of theirs two metres from his station: a ball there is met.
	var man: SimPlayer = null
	for oid in ctx.opponent_ids(cb.team):
		if not ctx.players[oid].is_keeper:
			man = ctx.players[oid]
			break
	man.pos = base + Vector3(2.0 * dir, 0.0, 0.0)
	var drop := SimOfferPoints.drop_point(ctx, cb, cb.team, ball, base)
	check_equal(drop != Vector3.INF, true, "a defender who would be met at his station is offered a way off it")
	if drop != Vector3.INF:
		check_less(drop.x * dir, base.x * dir, "and it is behind his station")
		check_greater(SimOfferPoints.time_on_it(ctx, cb, cb.team, ball, drop),
			SimOfferPoints.time_on_it(ctx, cb, cb.team, ball, base), "where he has longer on the ball")
	# A man ahead of the ball is not a way back.
	check_equal(SimOfferPoints.drop_point(ctx, cb, cb.team, ball, base + Vector3(10.0 * dir, 0.0, 0.0)),
		Vector3.INF, "a man stationed ahead of the ball does not drop")


func _a_back_line_knows_where_its_own_stand() -> void:
	var m := TestWindup._settled_match()
	var ctx := m.ctx
	var cb := _of_role(ctx, 0, SimRole.CB)
	if cb == null:
		return
	var partner := _of_role(ctx, 0, SimRole.CB, cb.id)
	if partner == null:
		partner = _of_role(ctx, 0, SimRole.FB)
	var other: SimPlayer = null
	for id in ctx.teammate_ids(cb.team):
		var q := ctx.players[id]
		if q.on_pitch and not q.is_keeper and q.role != SimRole.CB and q.role != SimRole.FB:
			other = q
			break
	if partner == null or other == null:
		return
	# Both twenty metres behind his back, neither looked at for ten seconds.
	cb.pos = Vector3.ZERO
	cb.vel = Vector3.ZERO
	cb.facing = 0.0
	var n := ctx.players.size()
	for q in [partner, other]:
		q.pos = Vector3(-20.0, 0.0, 0.0)
		ctx.seen_ticks[cb.id * n + q.id] = ctx.tick_index - 600
	var keep := SimPerception.line_known
	SimPerception.line_known = false
	var blind := SimPerception.can_see(ctx, cb, partner, 0.0)
	SimPerception.line_known = true
	var known := SimPerception.can_see(ctx, cb, partner, 0.0)
	var mid := SimPerception.can_see(ctx, cb, other, 0.0)
	SimPerception.line_known = keep
	check_equal(blind, false, "a man behind him and not looked at is not seen")
	check_equal(known, true, "his partner in the back line is known where he stands")
	check_equal(mid, false, "a man of another line behind him is still not seen")


func _a_man_within_reach_of_the_road_has_no_run_to_make() -> void:
	var m := TestWindup._settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return
	var passer := ctx.players[ctx.possession_player]
	var man: SimPlayer = null
	for oid in ctx.opponent_ids(passer.team):
		if not ctx.players[oid].is_keeper and ctx.players[oid].on_pitch:
			man = ctx.players[oid]
			break
	var point := Vector3(0.0, 0.0, 0.0)
	man.vel = Vector3.ZERO
	man.recovery_ticks = 0
	man.facing = PI * 0.5
	var drift := 0.25
	var times := {}
	var keep := SimPassModel.reach_stands
	for on in [true, false]:
		SimPassModel.reach_stands = on
		for gap in [0.8, 1.0]:
			# Stood facing the spot, `gap` from it.
			var at := point - Vector3(0.0, 0.0, gap)
			times[[on, gap]] = SimPassModel.station_reach(ctx, passer, man, at, point, SimConsts.BALL_RADIUS, drift, drift)
	SimPassModel.reach_stands = keep
	check_less(times[[true, 0.8]], times[[false, 0.8]], "a man with a leg on the spot is not charged a run to it")
	check_less(times[[true, 0.8]], times[[true, 1.0]] + 1e-6, "and is there no later than a man a step further off")
	check_near(times[[true, 1.0]], times[[false, 1.0]], 1e-6, "a man beyond his reach reads as he did")


func _pressure_support_cone_drop_and_flip_wake() -> void:
	var m := TestWindup._settled_match()
	var ctx := m.ctx
	var cb := _of_role(ctx, 0, SimRole.CB)
	if cb == null:
		return
	var dir := ctx.pitch.attack_dir(cb.team)
	_clear(ctx, cb)
	var man: SimPlayer = null
	for oid in ctx.opponent_ids(cb.team):
		if not ctx.players[oid].is_keeper:
			man = ctx.players[oid]
			break
	var from := Vector3(0.0, 0.0, 0.0)
	var to := Vector3(20.0 * dir, 0.0, 0.0)
	var keep := SimOffBall.pressure_support

	# Widening cone in `lane_open`: far along the lane (16 m) a defender 3.5 m
	# off the line is inside the cone (3.96 m) but outside flat LANE_WIDTH (3.0 m).
	man.pos = Vector3(16.0 * dir, 0.0, 3.5)
	man.vel = Vector3.ZERO
	SimOffBall.pressure_support = false
	var far_off := SimOffBall.lane_open(ctx, from, to, cb.team)
	SimOffBall.pressure_support = true
	var far_on := SimOffBall.lane_open(ctx, from, to, cb.team)
	check_near(far_off, 1.0, 1e-6, "flat lane_open ignores a defender 3.5 m wide at 16 m along")
	check_less(far_on, 0.95, "widening cone lane_open sees him at 16 m along")

	# Near the passer (3 m along, 2.2 m wide), the cone (1.88 m) does not
	# false-flag a wide defender who cannot reach the ball in 0.15 s.
	man.pos = Vector3(3.0 * dir, 0.0, 2.2)
	SimOffBall.pressure_support = false
	var near_off := SimOffBall.lane_open(ctx, from, to, cb.team)
	SimOffBall.pressure_support = true
	var near_on := SimOffBall.lane_open(ctx, from, to, cb.team)
	check_less(near_off, 0.9, "flat lane_open flags 2.2 m wide at 3 m along")
	check_near(near_on, 1.0, 1e-6, "widening cone keeps a clear near-boot lane open")

	# Velocity lead: a defender moving toward the lane cuts it more than standing.
	man.pos = Vector3(12.0 * dir, 0.0, 3.6)
	man.vel = Vector3.ZERO
	var still_open := SimOffBall.lane_open(ctx, from, to, cb.team)
	man.vel = Vector3(0.0, 0.0, -5.0)
	var closing_open := SimOffBall.lane_open(ctx, from, to, cb.team)
	check_less(closing_open, still_open - 0.1, "an opponent moving into the lane tightens lane_open")
	man.vel = Vector3.ZERO

	# `drop_point` triggers when the passing lane to his station is shadowed,
	# even while he has time on the ball once it arrives.
	_clear(ctx, cb)
	var ball := Vector3(0.0, 0.0, -20.0)
	var base := Vector3(0.0, 0.0, -4.0)
	cb.pos = base
	cb.vel = Vector3.ZERO
	man.pos = Vector3(0.0, 0.0, -12.0)
	SimOffBall.pressure_support = false
	var drop_off := SimOfferPoints.drop_point(ctx, cb, cb.team, ball, base)
	SimOffBall.pressure_support = true
	var drop_on := SimOfferPoints.drop_point(ctx, cb, cb.team, ball, base)
	check_equal(drop_off, Vector3.INF, "without pressure_support a shadowed defender with time holds station")
	check(drop_on != Vector3.INF, "with pressure_support a shadowed defender drops off into an open lane")
	if drop_on != Vector3.INF:
		check_greater(SimOffBall.lane_open(ctx, ball, drop_on, cb.team), 0.7, "and the drop opens the passing lane")

	# Possession-flip errand wake-up: a teammate stuck on defensive MARK refreshes
	# immediately on possession flip without waiting for `next_decision_tick`.
	ctx.possession_team = cb.team
	ctx.possession_ticks = 0
	cb.errand = SimMovement.Errand.MARK
	cb.next_decision_tick = ctx.tick_index + 30
	SimOffBall.pressure_support = true
	SimMovement.update(ctx)
	check(cb.errand != SimMovement.Errand.MARK, "possession flip wakes a teammate out of defensive MARK immediately")
	SimOffBall.pressure_support = keep


func _keeper_as_way_round() -> void:
	var m := TestWindup._settled_match()
	var ctx := m.ctx
	var k := ctx.teams[0].keeper()
	var cb := _of_role(ctx, 0, SimRole.CB)
	if k == null or cb == null:
		return
	var dir := ctx.pitch.attack_dir(k.team)
	var goal := ctx.pitch.own_goal(k.team)
	_clear(ctx, cb)
	var keep_wr := SimKeeper.way_round

	# In possession, support station steps further off the line than defending
	# station and angles outside the near post when the ball is wide.
	ctx.in_play = true
	ctx.possession_team = k.team
	var wide_ball := Vector3(goal.x + dir * 28.0, 0.0, -24.0)
	k.pos = goal + Vector3(dir * 6.0, 0.0, 0.0)
	SimKeeper.way_round = true
	var sup := SimKeeper.station(ctx, k, wide_ball)
	var def_st := SimKeeper.station(ctx, k, wide_ball, true)
	check_greater((sup.x - goal.x) * dir, (def_st.x - goal.x) * dir + 1.5,
		"in possession the keeper steps further off his line than when defending")
	check_less(sup.z, -ctx.pitch.goal_half_width,
		"and angles outside the near post when the ball is wide")

	# Cover-shadow step-out: an opponent standing on the direct lane to `sup`
	# shifts the support station laterally into an open lane.
	var opp: SimPlayer = null
	for oid in ctx.opponent_ids(k.team):
		if not ctx.players[oid].is_keeper:
			opp = ctx.players[oid]
			break
	opp.pos = wide_ball.lerp(sup, 0.5)
	opp.vel = Vector3.ZERO
	var shifted := SimKeeper.station(ctx, k, wide_ball)
	check_greater(absf(shifted.z - sup.z), 1.0,
		"when a presser shadows the lane, the keeper's support station steps laterally")
	check_greater(SimOffBall.lane_open(ctx, wide_ball, shifted, k.team),
		SimOffBall.lane_open(ctx, wide_ball, sup, k.team) + 0.15,
		"and the stepped-out station has a cleaner passing lane")
	_clear(ctx, cb)

	# Own-area `turnover_stretch` includes the keeper and `score_of` caps
	# turnover loss to <= 1.0 goal.
	var box_pt := goal + Vector3(dir * 8.0, 0.0, -4.0)
	k.pos = box_pt
	k.vel = Vector3.ZERO
	for pid in ctx.teammate_ids(k.team):
		if pid != k.id:
			ctx.players[pid].pos = Vector3(dir * 10.0, 0.0, 20.0)
			ctx.players[pid].vel = Vector3.ZERO
	SimKeeper.way_round = false
	var stretch_off := SimPossessionValue.turnover_stretch(ctx, k.team, box_pt)
	SimKeeper.way_round = true
	var stretch_on := SimPossessionValue.turnover_stretch(ctx, k.team, box_pt)
	check_greater(stretch_off, 1.8, "without way_round, own-box turnover_stretch ignores the keeper")
	check_near(stretch_on, 1.0, 0.05, "with way_round, own-box turnover_stretch counts the keeper at the spot")
	k.pos = goal + Vector3(dir * 2.0, 0.0, 12.0)
	var bp_cand := {"action": SimDecision.Action.GROUND_PASS, "target": k.id,
		"point": box_pt, "end": box_pt, "success": 0.9, "seconds": 0.6,
		"gain": 0.01, "loss": 0.85, "bias": 1.0}
	var keep_dbg := SimDecision.debug_score
	SimDecision.debug_score = true
	SimKeeper.way_round = false
	SimDecision.score_of(ctx, cb, bp_cand, 1.0, SimAblation.T_RISK)
	var uncapped_loss: float = float(SimDecision.score_read.get("loss", 0.0))
	SimKeeper.way_round = true
	SimDecision.score_of(ctx, cb, bp_cand, 1.0, SimAblation.T_RISK)
	var capped_loss: float = float(SimDecision.score_read.get("loss", 0.0))
	SimDecision.debug_score = keep_dbg
	check_greater(uncapped_loss, 1.05, "without way_round, own-box turnover loss exceeds one goal")
	check(capped_loss <= 1.0 + 1e-4, "with way_round, own-box turnover loss is capped at <= 1.0 goal")

	# Own-half `shortlist` guarantees a visible keeper a slot even when all
	# ten teammates are visible and ranked above him by xT/proximity.
	cb.pos = Vector3(goal.x + dir * 24.0, 0.0, -18.0)
	cb.facing = PI if dir > 0.0 else 0.0
	k.pos = goal + Vector3(dir * 7.0, 0.0, -5.0)
	var n := ctx.players.size()
	var idx := 0
	for pid in ctx.teammate_ids(k.team):
		var mate := ctx.players[pid]
		ctx.seen_ticks[cb.id * n + pid] = ctx.tick_index
		if pid != cb.id and pid != k.id:
			mate.pos = Vector3(goal.x + dir * (36.0 + float(idx) * 2.5), 0.0, -10.0 + float(idx) * 2.5)
			idx += 1
	SimKeeper.way_round = true
	var list := SimPassOptions.shortlist(ctx, cb, cb.pos)
	check(list.has(k.id), "own-half shortlist retains the visible keeper despite MAX_PASS_TARGETS")

	# Own keeper is offered a ground pass, not a lofted back-pass (Law 12).
	cb.pos = Vector3(0.0, 0.0, -10.0)
	cb.facing = PI if dir > 0.0 else 0.0
	k.pos = goal + Vector3(dir * 16.0, 0.0, -3.0)
	ctx.ball.reset(cb.pos + Vector3(0.0, SimConsts.BALL_RADIUS, 0.0))
	ctx.seen_ticks[cb.id * n + k.id] = ctx.tick_index
	SimDecision.options_for(ctx, cb)
	var gk_loft := false
	for c in SimDecision.candidates:
		if int(c.get("target", -1)) == k.id and int(c["action"]) == SimDecision.Action.LOFTED_PASS:
			gk_loft = true
	check(not gk_loft, "with way_round on, no lofted back-pass is offered to own keeper")
	SimKeeper.way_round = keep_wr
