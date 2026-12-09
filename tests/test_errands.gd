class_name TestErrands
extends SimTestCase
## Errands and their latches, out of possession: the mechanisms, not match
## rates.
##
## - `SimPlayer.making_run` ends with his side's ball
##   (`SimMovement.run_ends_with_ball`).
## - From square behind a carrier the chaser goes round on the side his own
##   goal is on, whichever way the carrier runs (`SimMovement.recover_inside`).
## - Two support pressers do not latch the same side of the ball
##   (`SimDefending.press_sides_apart`).
## - The press's lanes hold while their man has the ball with our first man
##   on him (`SimDefending.press_lane_holds`).
## - A man off his feet is ranked for the chase from when he is back on them
##   (`SimChase.down_waits`).


func run() -> void:
	_a_run_ends_with_the_ball()
	_the_recovery_run_goes_round_inside_both_ways()
	_two_support_pressers_take_a_side_each()
	_the_lanes_hold_with_the_first_presser_on_him()
	_a_man_on_the_floor_is_ranked_from_when_he_is_up()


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


static func _outfielder(ctx: SimContext, team: int, roles: Array, exclude: Array) -> SimPlayer:
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if p.is_keeper or not p.on_pitch or pid in exclude:
			continue
		if roles.is_empty() or p.role in roles:
			return p
	return null


## Everyone but `keep` stood still out of the way, deep in his own half, with
## no chase role; the ball at rest at `ball` and nobody's.
static func _clear(ctx: SimContext, keep: Array, ball: Vector3) -> void:
	for p in ctx.players:
		p.vel = Vector3.ZERO
		p.recovery_ticks = 0
		p.commit_ticks = 0
		p.down = false
		p.strike_at = -1
		p.strike_act = {}
		ctx.chase_role[p.id] = SimMovement.CHASE_NONE
		ctx.press_side[p.id] = 0.0
		ctx.press_lane[p.id] = -1
		if p.id in keep or not p.on_pitch:
			continue
		var own := ctx.pitch.own_goal(p.team)
		p.pos = Vector3(own.x * 0.9, 0.0, 0.0 if p.is_keeper else (-28.0 if p.id % 2 == 0 else 28.0))
	ctx.ball.reset(Vector3(ball.x, SimConsts.BALL_RADIUS, ball.z))
	ctx.ball.last_touch_player = -1
	ctx.ball.last_touch_team = -1
	ctx.ball.intended_target = -1
	ctx.receive_for = -1
	ctx.receive_from = -1
	ctx.possession_team = -1
	ctx.possession_player = -1
	ctx.invalidate_trajectory()


func _a_run_ends_with_the_ball() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var them := SimConsts.other_team(team)
	var st := _outfielder(ctx, team, [SimRole.ST, SimRole.WIDE], [])
	var holder := _outfielder(ctx, them, [SimRole.CB], [])
	_clear(ctx, [st.id, holder.id], Vector3.ZERO)
	# Their centre-half has it deep in his own half; our forward is a long way
	# from it, on no errand but his station.
	var their_goal := ctx.pitch.own_goal(them)
	holder.pos = Vector3(their_goal.x * 0.7, 0.0, 6.0)
	ctx.ball.reset(Vector3(holder.pos.x, SimConsts.BALL_RADIUS, holder.pos.z + 0.4))
	ctx.ball.last_touch_player = holder.id
	ctx.ball.last_touch_team = them
	ctx.possession_team = them
	ctx.possession_player = holder.id
	st.pos = Vector3(0.0, 0.0, -20.0)
	ctx.invalidate_trajectory()
	for on in [true, false]:
		SimMovement.run_ends_with_ball = on
		st.making_run = true
		SimMovement.recompute_target(ctx, st)
		var holding: bool = st.errand == SimMovement.Errand.STATION or st.errand == SimMovement.Errand.MARK
		check(holding, "the forward is holding a defending station (errand %d)" % st.errand)
		if on:
			check(not st.making_run, "a run in behind does not outlive his side's ball")
		else:
			check(st.making_run, "with run_ends_with_ball off, the latch stays set out of possession")
	SimMovement.run_ends_with_ball = true


func _the_recovery_run_goes_round_inside_both_ways() -> void:
	var ctx := _settled_match().ctx
	# Each side chasing in turn, so the carrier runs toward +x and toward -x.
	for team in 2:
		var them := SimConsts.other_team(team)
		var chaser := _outfielder(ctx, team, [], [])
		var carrier := _outfielder(ctx, them, [], [])
		var run: float = signf(ctx.pitch.own_goal(team).x)
		for cz in [20.0, -20.0]:
			_clear(ctx, [chaser.id, carrier.id], Vector3.ZERO)
			carrier.pos = Vector3(0.0, 0.0, cz)
			carrier.vel = Vector3(5.0 * run, 0.0, 0.0)
			var at := carrier.pos + Vector3(1.0 * run, 0.0, 0.0)
			ctx.ball.reset(Vector3(at.x, SimConsts.BALL_RADIUS, at.z))
			ctx.ball.last_touch_player = carrier.id
			ctx.ball.last_touch_team = them
			chaser.pos = carrier.pos - Vector3(3.0 * run, 0.0, 0.0)
			chaser.vel = Vector3(5.0 * run, 0.0, 0.0)
			var pt := SimMovement._recovery_point(ctx, chaser, Vector3(at.x, 0.0, at.z))
			check_greater(absf(pt.z - cz), 0.5, "from square behind he steps off the ball's line")
			check((pt.z - cz) * cz < 0.0,
				"and to the inside, his own goal's side (team %d, carrier at z %+.0f)" % [team, cz])


func _two_support_pressers_take_a_side_each() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var a := _outfielder(ctx, team, [], [])
	var b := _outfielder(ctx, team, [], [a.id])
	for on in [true, false]:
		SimDefending.press_sides_apart = on
		_clear(ctx, [a.id, b.id], Vector3.ZERO)
		# Both on the same side of the line from the ball to their own goal.
		var back: float = signf(ctx.pitch.own_goal(team).x)
		a.pos = Vector3(4.0 * back, 0.0, 6.0)
		b.pos = Vector3(9.0 * back, 0.0, 4.0)
		ctx.chase_role[a.id] = SimMovement.CHASE_SUPPORT
		ctx.chase_role[b.id] = SimMovement.CHASE_SUPPORT
		var pa := SimDefending.support_press_point(ctx, a)
		var pb := SimDefending.support_press_point(ctx, b)
		if on:
			check_greater(pa.distance_to(pb), 2.5, "two support pressers are sent to two spots")
			check(ctx.press_side[a.id] * ctx.press_side[b.id] < 0.0, "one to each side of the ball")
		else:
			check_less(pa.distance_to(pb), 0.1, "with press_sides_apart off, both are sent to one spot")
	SimDefending.press_sides_apart = true


func _the_lanes_hold_with_the_first_presser_on_him() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var them := SimConsts.other_team(team)
	var first := _outfielder(ctx, team, [], [])
	var second := _outfielder(ctx, team, [], [first.id])
	var carrier := _outfielder(ctx, them, [], [])
	var outlet := _outfielder(ctx, them, [], [carrier.id])
	_clear(ctx, [first.id, second.id, carrier.id, outlet.id], Vector3.ZERO)
	var fwd: float = ctx.pitch.attack_dir(them)
	carrier.pos = Vector3(0.0, 0.0, 0.0)
	ctx.ball.reset(Vector3(0.5 * fwd, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.last_touch_player = carrier.id
	ctx.ball.last_touch_team = them
	outlet.pos = Vector3(10.0 * fwd, 0.0, 9.0)
	# Our first man is on him, which is what `ctx.possession_player` calls
	# nobody having it.
	first.pos = Vector3(1.9 * fwd, 0.0, 0.0)
	second.pos = Vector3(9.0 * fwd, 0.0, -6.0)
	ctx.chase_role[first.id] = SimMovement.CHASE_PRIMARY
	ctx.chase_role[second.id] = SimMovement.CHASE_SUPPORT
	ctx.update_possession()
	check_equal(ctx.possession_player, -1, "a presser within reach of the ball makes possession contested")
	var ball := ctx.ball.ground_pos()
	for on in [true, false]:
		SimDefending.press_lane_holds = on
		ctx.press_lane[second.id] = -1
		var lane := SimDefending._press_lane_point(ctx, second, ball)
		if on:
			check(lane != Vector3.INF, "the second man keeps a passing lane with the first man on the carrier")
			check_equal(ctx.press_lane[second.id], outlet.id, "the lane to the carrier's outlet")
		else:
			check(lane == Vector3.INF, "with press_lane_holds off, the lane drops as the press lands")
	SimDefending.press_lane_holds = true


func _a_man_on_the_floor_is_ranked_from_when_he_is_up() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var p := _outfielder(ctx, team, [], [])
	_clear(ctx, [p.id], Vector3(0.0, 0.0, 0.0))
	p.pos = Vector3(0.6, 0.0, 0.0)
	p.facing = PI
	var up := SimChase.intercept_time(ctx, p)
	p.recovery_ticks = SimConsts.TICK_HZ
	p.down = true
	var floored := SimChase.intercept_time(ctx, p)
	check_greater(floored, 1.0 - 1e-6, "a man with a second on the floor is not at the ball inside it")
	check_greater(floored, up + 0.5, "and is ranked behind himself on his feet")
	SimChase.down_waits = false
	check_near(SimChase.intercept_time(ctx, p), up, 1e-6,
		"with down_waits off, the floor time is not counted")
	SimChase.down_waits = true
