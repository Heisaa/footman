class_name TestAerialDuel
extends SimTestCase
## A ball in the air is fought for by every man going up for it
## (`SimAerial`, *The duel in the air*): the first head it reaches opens the
## duel, a man of the other side up a moment later is in it by how late he
## is, and the cross's price reads the same law and the same weights.


func run() -> void:
	_the_law()
	_a_man_up_late_is_in_the_duel()
	_further_along_its_way_is_a_moment_later()
	_the_price_reads_how_late_he_is()
	_the_weights_are_the_duels()


func _the_law() -> void:
	check_near(SimAerial.duel_join(0.0), 1.0, 1e-6, "a man on it with the first is in the duel")
	check_near(SimAerial.duel_join(-0.2), 1.0, 1e-6, "and so is one on it before him")
	check_near(SimAerial.duel_join(SimAerial.DUEL_TAU), exp(-1.0), 1e-6, "a man late by the law's tau is in it one time in e")
	check(SimAerial.duel_join(0.1) > SimAerial.duel_join(0.3), "later is less often")


## The attacker has the ball at his head; the defender is 1.3 m off it, the
## attacker's teammate as near. Drawn many times from the same picture: the
## defender is in the duel and sometimes wins it, by the law and the weights;
## the teammate never is; off, the attacker has it alone every time.
func _a_man_up_late_is_in_the_duel() -> void:
	var m := TestClearingHeader._settled_match()
	var ctx := m.ctx
	var d := TestClearingHeader._defender(ctx)
	var a: SimPlayer = null
	var mate: SimPlayer = null
	for p in ctx.players:
		if p.team != d.team and p.on_pitch and not p.is_keeper:
			if a == null:
				a = p
			elif mate == null:
				mate = p
	var n := 0
	for o in ctx.players:
		if o != d and o != a and o != mate:
			o.pos = Vector3(-40.0 + 2.0 * float(n), 0.0, 30.0)
			o.vel = Vector3.ZERO
			n += 1
	var dir := ctx.pitch.attack_dir(d.team)
	var spot := ctx.pitch.own_goal(d.team) + Vector3(11.0 * dir, 0.0, 2.0)
	var trials := 400
	var d_won := 0
	var d_in := 0
	var mate_in := 0
	var late := 0.0
	var expect := 0.0
	for t in trials:
		# A duel can end in a foul, and the fouled man is put on the floor.
		for p in [a, d, mate]:
			p.stand_up()
			p.vel = Vector3.ZERO
			p.touch_cooldown = 0.0
			p.recovery_ticks = 0
			p.strike_at = -1
		a.pos = spot + Vector3(0.0, 0.0, -0.6)
		d.pos = spot + Vector3(0.0, 0.0, 1.3)
		mate.pos = spot + Vector3(1.3 * dir, 0.0, 0.0)
		a.facing = PI * 0.5
		d.facing = -PI * 0.5
		mate.facing = PI if dir > 0.0 else 0.0
		ctx.ball.reset(spot + Vector3(0.0, 2.0, 0.0))
		ctx.ball.vel = Vector3(-3.0 * dir, -3.0, 0.0)
		ctx.ball.last_touch_player = -1
		ctx.ball.last_touch_team = -1
		ctx.invalidate_trajectory()
		if t == 0:
			late = SimAerial.head_late(ctx, d, SimAerial.DUEL_LATE_MAX)
			var w_a := SimDuel.contest_weight(ctx, a, false, false, true, 0.0, 0.6 / SimAerial.HEAD_RANGE, 1.0)
			var w_d := SimDuel.contest_weight(ctx, d, false, false, true, 0.0, 1.0, 1.0)
			expect = SimAerial.duel_join(late) * w_d / (w_a + w_d)
		SimDuel.resolve_contacts(ctx)
		if SimDuel._contenders.has(d):
			d_in += 1
		if SimDuel._contenders.has(mate):
			mate_in += 1
		if ctx.ball.last_touch_player != a.id:
			d_won += 1
	check_between(late, 0.05, SimAerial.DUEL_LATE_MAX, "the defender 1.3 m off it is a moment late to it")
	check_near(float(d_in) / trials, SimAerial.duel_join(late), 0.08,
		"he is up with the attacker as often as the law says for how late he is")
	check_near(float(d_won) / trials, expect, 0.08,
		"and takes it from him as often as the law and the weights say")
	check_equal(mate_in, 0, "the attacker's teammate does not fight him for it")


## A man the ball comes to further along its way is up with the man it
## reached first by the time it takes to get there.
func _further_along_its_way_is_a_moment_later() -> void:
	var m := TestClearingHeader._settled_match()
	var ctx := m.ctx
	var d := TestClearingHeader._defender(ctx)
	var spot := ctx.pitch.own_goal(d.team) + Vector3(11.0 * ctx.pitch.attack_dir(d.team), 0.0, 0.0)
	ctx.ball.reset(spot + Vector3(0.0, 2.0, 0.0))
	ctx.ball.vel = Vector3(0.0, 0.0, 12.0)
	ctx.invalidate_trajectory()
	d.vel = Vector3.ZERO
	d.pos = spot + Vector3(0.0, 0.0, 0.3)
	check_near(SimAerial.head_late(ctx, d, SimAerial.DUEL_LATE_MAX), 0.0, 1e-6, "a man with it in his reach is on it now")
	d.pos = spot + Vector3(0.0, 0.0, 2.0 + SimAerial.HEAD_RANGE)
	var late := SimAerial.head_late(ctx, d, SimAerial.DUEL_LATE_MAX)
	check_between(late, 0.1, 0.25, "standing 2 m further along its way, the ball comes to his head in about a sixth of a second")
	d.pos = spot + Vector3(0.0, 0.0, -2.0 - SimAerial.HEAD_RANGE)
	check(SimAerial.head_late(ctx, d, SimAerial.DUEL_LATE_MAX) > late,
		"2 m behind where it has been, he has to run after it")


## A cross to a man under it: a defender further off its drop is up with him
## less often, so the cross keeps more of its worth; off, the price gave him
## the whole duel however late he was.
func _the_price_reads_how_late_he_is() -> void:
	var m := TestClearingHeader._settled_match()
	var ctx := m.ctx
	var d := TestClearingHeader._defender(ctx)
	var crosser: SimPlayer = null
	var r: SimPlayer = null
	for p in ctx.players:
		if p.team != d.team and p.on_pitch and not p.is_keeper:
			if crosser == null:
				crosser = p
			elif r == null:
				r = p
	var n := 0
	for o in ctx.players:
		if o != d and o != crosser and o != r:
			o.pos = Vector3(-40.0 + 2.0 * float(n), 0.0, 30.0)
			o.vel = Vector3.ZERO
			n += 1
	var dir := ctx.pitch.attack_dir(d.team)
	var to := ctx.pitch.own_goal(d.team) + Vector3(8.0 * dir, 0.0, 0.0)
	crosser.pos = ctx.pitch.own_goal(d.team) + Vector3(14.0 * dir, 0.0, 28.0)
	ctx.ball.reset(crosser.pos + Vector3(0.0, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.vel = Vector3.ZERO
	r.pos = to
	r.vel = Vector3.ZERO
	d.vel = Vector3.ZERO
	var was := -1.0
	for off in [0.5, 2.5, 4.5]:
		d.pos = to + Vector3(-off * dir, 0.0, 0.0)
		var now := SimPassModel._drop_survival(ctx, crosser, to, 1.4, 0.0, r, SimStrikeModel.CROSS_ARRIVE)
		check(now >= was - 1e-6, "%.1f m off its drop, the defender is up with him no more often than nearer" % off)
		was = now
	# A whole duel against him, by the weights alone, is what a man there in
	# time would cost it; one late to it is in it only by how late he is.
	var whole := SimDuel.air_weight(r) / (SimDuel.air_weight(r) + SimDuel.air_weight(d))
	check(was > whole + 0.05, "4.5 m off, the cross keeps more than a whole duel with him would leave it")


func _the_weights_are_the_duels() -> void:
	var ctx := TestClearingHeader._settled_match().ctx
	var p := TestClearingHeader._defender(ctx)
	check_near(SimDuel.contest_weight(ctx, p, false, false, true, 0.0, 1.0, 1.0),
		SimDuel.air_weight(p) * 0.85, 1e-5,
		"a man arriving at a ball in the air weighs his air weight, at the edge of his reach")
