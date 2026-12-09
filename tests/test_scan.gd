class_name TestScan
extends SimTestCase
## The scan (`SimPerception._consider_scan`): a look over the shoulder finds
## the man behind him, a good scanner looks more often than a poor one, and
## nobody looks away from a ball about to arrive at him.


func run() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	for i in 300:
		m.tick()
	var ctx := m.ctx
	SimPerception.ensure_storage(ctx)
	var mates := ctx.teammate_ids(SimConsts.TEAM_HOME)
	var me := ctx.players[mates[3]]
	# A man of another line than his: a back line knows where its own stand
	# without a look (`SimPerception.line_known`, `tests/test_round.gd`).
	var behind: SimPlayer = null
	for id in mates:
		var q := ctx.players[id]
		if q.id != me.id and not q.is_keeper and SimPerception._back_line(q) != SimPerception._back_line(me):
			behind = q
			break
	me.pos = Vector3(0.0, 0.0, 0.0)
	me.facing = 0.0
	behind.pos = Vector3(-15.0, 0.0, 3.0)
	var n := ctx.players.size()
	ctx.seen_ticks[me.id * n + behind.id] = -1000
	check(not SimPerception.can_see(ctx, me, behind), "a man fifteen metres behind him is not seen before a look")
	ctx.ball.intended_target = -1
	ctx.ball.last_touch_player = -1
	me.strike_at = -1
	# Both shoulders: the first look may go to the other side.
	for k in 2:
		me.next_scan_tick = 0
		SimPerception._consider_scan(ctx, me)
	check(SimPerception.can_see(ctx, me, behind), "after a look over his shoulder he is")

	# A ball about to arrive at him: he watches it in.
	var before := me.scan_tick
	me.next_scan_tick = 0
	ctx.tick_index += 1
	ctx.ball.intended_target = me.id
	ctx.ball.pos = me.pos + Vector3(2.0, 0.2, 0.0)
	ctx.ball.vel = Vector3(-10.0, 0.0, 0.0)
	SimPerception._consider_scan(ctx, me)
	check_equal(me.scan_tick, before, "no look away from a ball arriving at him")

	# How often: a good scanner's next look comes sooner than a poor one's.
	ctx.ball.intended_target = -1
	var gaps := []
	for aw in [0.1, 0.95]:
		me.attrs.awareness = aw
		var total := 0
		for k in 40:
			me.next_scan_tick = 0
			SimPerception._consider_scan(ctx, me)
			total += me.next_scan_tick - ctx.tick_index
		gaps.append(total)
	check_less(float(gaps[1]), float(gaps[0]) * 0.7, "a good scanner looks more often than a poor one")

	# Far teammates (> 38 m, e.g. a switch to the far flank) refresh cleanly and
	# stale extrapolation stays bounded inside the pitch (`SimPerception.far_beliefs`).
	var far := behind
	me.pos = Vector3(-24.0, 0.0, -15.0)
	me.facing = 0.0
	far.pos = Vector3(24.0, 0.0, 15.0)
	far.vel = Vector3(6.0, 0.0, 0.0)
	var idx := me.id * n + far.id
	ctx.tick_index = maxi(ctx.tick_index, 1500)
	ctx.beliefs[idx] = Vector3(45.0, 0.0, 15.0)
	ctx.belief_ticks[idx] = ctx.tick_index - 1200  # 20 s stale
	var bp := SimPerception.believed_pos(ctx, me, far)
	check(ctx.pitch.in_bounds(bp), "a stale believed position stays inside the pitch")
	check_less(SimConsts.horizontal_length(bp - ctx.beliefs[idx]), 6.0 * SimPerception.EXTRAP_MAX * 0.6 + 0.05,
		"velocity extrapolation is capped at EXTRAP_MAX")
	for step in 40:
		ctx.tick_index += 1
		SimPerception.update(ctx)
	check_less(SimPerception.staleness(ctx, me, far), 0.7,
		"a teammate past 38 m still refreshes instead of going permanently stale")
