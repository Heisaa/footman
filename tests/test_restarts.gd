class_name TestRestarts
extends SimTestCase
## Rules at a restart: the mechanisms, not match rates.
##
## - Law 11: nobody is offside from a throw-in, a goal kick or a corner; from
##   a free kick and in open play he still is (`SimReferee.restart_exempt`).
## - A man put on his restart spot is on his feet there
##   (`SimSetPiece.cut_stands_up`).


func run() -> void:
	_no_offside_from_a_throw_or_a_goal_kick()
	_the_cut_stands_a_man_up()


## A taker and a mate of the home side; everyone of theirs but the keeper on a
## line five metres into their own half, so the mate beyond it is offside.
static func _beyond_their_line(kind: int) -> Array:
	var opts := SimRunner.Options.new()
	opts.trace = false
	var m := SimRunner.build(opts)
	var ctx := m.ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var taker: SimPlayer = ctx.players[ctx.team_players[team][5]]
	var mate: SimPlayer = ctx.players[ctx.team_players[team][9]]
	for q in ctx.players:
		if q.team != team and not q.is_keeper:
			q.pos = Vector3(5.0 * dir, 0.0, -10.0 + float(q.id % 11) * 2.0)
		elif q.team == team and q != taker and q != mate:
			q.pos = Vector3(-30.0 * dir, 0.0, -20.0)
	var from := Vector3(20.0 * dir, 0.0, 30.0)
	if kind == SimSetPiece.Kind.GOAL_KICK:
		from = Vector3(-47.0 * dir, 0.0, 3.0)
	taker.pos = from
	mate.pos = Vector3(maxf(from.x * dir + 10.0, 15.0) * dir, 0.0, from.z - 6.0)
	ctx.ball.reset(Vector3(from.x, SimConsts.BALL_RADIUS, from.z))
	ctx.restart_kind = kind
	# As `SimSetPiece.release` has it at the strike: in play, the kind still set.
	ctx.in_play = true
	ctx.offside_pending = -1
	return [ctx, taker, mate]


func _no_offside_from_a_throw_or_a_goal_kick() -> void:
	var names := {
		SimSetPiece.Kind.THROW_IN: "a throw-in", SimSetPiece.Kind.GOAL_KICK: "a goal kick",
		SimSetPiece.Kind.FREE_KICK: "a free kick", -1: "open play",
	}
	for kind in names:
		var set_up := _beyond_their_line(kind)
		var ctx: SimContext = set_up[0]
		var taker: SimPlayer = set_up[1]
		var mate: SimPlayer = set_up[2]
		check(SimReferee.would_be_offside(ctx, taker.team, mate.pos), "the man is in an offside position (%s)" % names[kind])
		SimReferee.on_pass(ctx, taker, mate.id)
		var exempt: bool = kind == SimSetPiece.Kind.THROW_IN or kind == SimSetPiece.Kind.GOAL_KICK
		if exempt:
			check_equal(ctx.offside_pending, -1, "nobody is offside from %s" % names[kind])
			SimReferee.restart_exempt = false
			SimReferee.on_pass(ctx, taker, mate.id)
			check_equal(ctx.offside_pending, mate.id, "with restart_exempt off, he is flagged from %s" % names[kind])
			SimReferee.restart_exempt = true
		else:
			check_equal(ctx.offside_pending, mate.id, "he is offside from %s" % names[kind])


func _the_cut_stands_a_man_up() -> void:
	var m := SimRunner.build(SimRunner.Options.new())
	var ctx := m.ctx
	for on in [true, false]:
		SimSetPiece.cut_stands_up = on
		var p: SimPlayer = ctx.players[ctx.team_players[SimConsts.TEAM_HOME][6]]
		# Fouled: a fall, then floor time longer than the wait before the cut.
		p.pos = Vector3(10.0, 0.0, 5.0)
		p.commit_move(Vector3(2.0, 0.0, 0.0), 0.3, false, 1.4)
		for i in 30:
			p.locomote(SimConsts.DT)
		check(p.down and p.recovery_ticks > 0, "the fouled man is on the floor before the cut")
		var spot := Vector3(-12.0, 0.0, -8.0)
		ctx.restart_pos = Vector3.ZERO
		ctx.restart_spots.clear()
		ctx.restart_spots[p.id] = spot
		SimSetPiece._snap_everyone(ctx, true)
		check_less(p.pos.distance_to(spot), 0.01, "the cut puts him on his spot")
		if on:
			check(not p.down and p.recovery_ticks == 0 and p.commit_ticks == 0, "and on his feet there")
		else:
			check(p.down and p.recovery_ticks > 0, "with cut_stands_up off, he is moved lying down")
			p.stand_up()
	SimSetPiece.cut_stands_up = true
	ctx.restart_spots.clear()
