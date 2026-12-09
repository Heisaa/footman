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
