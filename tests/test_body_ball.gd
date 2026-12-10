class_name TestBodyBall
extends SimTestCase
## The body against the ball: the mechanisms, not match rates.
##
## - A ball about to pass within his reach is met where he stands
##   (`SimReceiving.stays_set`).
## - The man a pass straight up the pitch is for opens side-on to it
##   (`SimMovement.opens_side_on`).
## - A pass at the feet of the man it is for is his whichever way his hips
##   point (`SimDuel.receiver_at_feet`).
## - A ball is uncontrolled by the pace it meets him at
##   (`SimDecision.closing_uncontrolled`).
## - The wind-up's turn stops where the ball would leave his leg's arc
##   (`SimExecution.turn_keeps_ball`).
## - A wound-up strike needs the ball in reach of the hips he strikes with
##   (`SimExecution.strike_in_reach`).
## - A ball a teammate has just taken for himself is his
##   (`SimDuel.mate_keeps_ball`).
## - The shot's pace is priced on the hips after the turn
##   (`SimShotOptions.pace_on_turn`).
## - A throw-in is thrown, not kicked (`SimTouch.throw_from_hands`).


func run() -> void:
	_a_ball_on_him_is_met_where_he_stands()
	_a_ball_straight_up_the_pitch_opens_him_side_on()
	_the_pass_at_his_feet_is_his_from_behind()
	_a_ball_he_runs_onto_is_not_under_control()
	_the_turn_stops_where_the_ball_leaves_his_reach()
	_a_ball_behind_the_struck_hips_is_not_struck()
	_a_mates_carry_is_left_to_him()
	_the_shot_is_priced_at_the_pace_it_is_struck()
	_a_throw_is_lobbed_from_the_hands()


## One home outfielder at the centre spot and a mate of his, everyone else
## away, the ball at rest and nobody's.
static func _pair() -> Array:
	var ctx := TestErrands._settled_match().ctx
	var p := TestErrands._outfielder(ctx, SimConsts.TEAM_HOME, [], [])
	var mate := TestErrands._outfielder(ctx, SimConsts.TEAM_HOME, [], [p.id])
	TestErrands._clear(ctx, [p.id, mate.id], Vector3(0.6, 0.0, 0.0))
	for q in [p, mate]:
		q.vel = Vector3.ZERO
		q.touch_cooldown = 0.0
		q.look_target = Vector3.INF
		q.plant_face = INF
	p.pos = Vector3.ZERO
	p.facing = 0.0
	mate.pos = Vector3(-20.0, 0.0, 0.0)
	ctx.update_pressure()
	return [ctx, p, mate]


## A pass of `kind` from `mate`, struck a second ago, now at `at` with `vel`.
static func _pass_from(ctx: SimContext, mate: SimPlayer, to: SimPlayer, kind: int, at: Vector3, vel: Vector3) -> void:
	ctx.ball.reset(Vector3(at.x, SimConsts.BALL_RADIUS, at.z))
	ctx.ball.vel = vel
	ctx.ball.last_touch_player = mate.id
	ctx.ball.last_touch_team = mate.team
	ctx.ball.last_touch_kind = kind
	ctx.ball.last_touch_tick = ctx.tick_index - SimConsts.TICK_HZ
	ctx.ball.last_touch_pos = mate.pos
	ctx.ball.intended_target = to.id
	ctx.invalidate_trajectory()


## A road that passes 0.4 m beside a standing man with the ball nearly on it:
## he cannot be set anywhere on it in time, and the first sample he could
## reach at all is where the ball has slowed, metres past him.
func _a_ball_on_him_is_met_where_he_stands() -> void:
	var set_up := _pair()
	var ctx: SimContext = set_up[0]
	var p: SimPlayer = set_up[1]
	var road := PackedVector4Array()
	var near_k := -1
	for i in 26:
		var x := -2.0 / 3.0 + float(i) * 2.0 / 3.0
		var t: float = (x + 0.8) / 12.0 if x <= 2.0 else 2.8 / 12.0 + (x - 2.0) / 3.5
		if absf(x) < 1e-3:
			near_k = i
		road.append(Vector4(x, 0.0, 0.4, t))
	var beside := Vector3(road[near_k].x, 0.0, road[near_k].z)
	check_less(road[near_k].w, SimValueField.time_to_arrive(p, beside),
		"the ball is beside him before he could step onto its road")
	check_less(p.dist_to(beside), SimConsts.CONTROL_RANGE, "and it passes inside his reach")
	for on in [true, false]:
		SimReceiving.stays_set = on
		SimReceiving._path = road.duplicate()
		SimReceiving._aim_k = near_k
		var at := SimReceiving.meet(ctx, p, 0.0, false)
		var gap := p.dist_to(Vector3(at.x, 0.0, at.z))
		if on:
			check_less(gap, SimConsts.CONTROL_RANGE, "he takes it where he stands")
		else:
			check_greater(gap, 3.0, "with stays_set off, he is sent down the road after it")
	SimReceiving.stays_set = true
	SimReceiving._path.clear()


func _a_ball_straight_up_the_pitch_opens_him_side_on() -> void:
	var set_up := _pair()
	var ctx: SimContext = set_up[0]
	var p: SimPlayer = set_up[1]
	var mate: SimPlayer = set_up[2]
	# The ball on the far side of him from the goal he attacks, on one line.
	p.pos = Vector3(0.0, 0.0, 10.0)
	var to_goal := SimConsts.horizontal(ctx.pitch.target_goal(p.team) - p.pos).normalized()
	mate.pos = p.pos - to_goal * 22.0
	_pass_from(ctx, mate, p, SimTelemetry.Touch.GROUND_PASS, p.pos - to_goal * 15.0, to_goal * 10.0)
	ctx.update_pressure()
	var across := Vector3(-to_goal.z, 0.0, to_goal.x)
	for on in [true, false]:
		SimMovement.opens_side_on = on
		for side: float in [1.0, -1.0]:
			# Hips half-turned to one side of the ball's line.
			var hips: Vector3 = (across * side - to_goal * 0.5).normalized()
			p.facing = atan2(hips.z, hips.x)
			p.look_target = Vector3.INF
			SimMovement.orient_receiver(ctx, p)
			if not on:
				check(is_inf(p.look_target.x), "with opens_side_on off, he is given no look")
				continue
			check(not is_inf(p.look_target.x), "he is given a look")
			var look := SimConsts.horizontal(p.look_target - p.pos).normalized()
			check_near(look.dot(to_goal), 0.0, 1e-3, "side-on to the ball's line")
			check_greater(look.dot(across) * side, 0.9, "to the side his hips are already nearer")
		if on:
			# Square to it: the middle of the pitch's side.
			p.facing = atan2(-to_goal.z, -to_goal.x)
			p.look_target = Vector3.INF
			SimMovement.orient_receiver(ctx, p)
			check_less(SimConsts.horizontal(p.look_target - p.pos).z * p.pos.z, 0.0,
				"and square to it, he opens toward the middle of the pitch")
	SimMovement.opens_side_on = true


## A through ball catching a runner up from straight behind his hips.
func _the_pass_at_his_feet_is_his_from_behind() -> void:
	for on in [true, false]:
		SimDuel.receiver_at_feet = on
		var set_up := _pair()
		var ctx: SimContext = set_up[0]
		var p: SimPlayer = set_up[1]
		var mate: SimPlayer = set_up[2]
		var ahead := p.heading_dir()
		p.vel = ahead * 5.0
		_pass_from(ctx, mate, p, SimTelemetry.Touch.THROUGH_BALL, p.pos - ahead * 0.3, ahead * 7.0)
		check(not SimDuel.in_reach_arc(p, ctx.ball.pos), "the ball is behind his hips")
		check_less(p.dist_to(ctx.ball.pos), SimDuel.AT_FEET, "and at his feet")
		SimDuel.resolve_contacts(ctx)
		if on:
			check(SimDuel._contenders.has(p), "the man it is for can play it")
		else:
			check(not SimDuel._contenders.has(p), "with receiver_at_feet off, it rolls through him")
		# Nobody else's pass is his from behind.
		ctx.ball.intended_target = mate.id
		ctx.ball.last_touch_player = mate.id
		SimDuel.resolve_contacts(ctx)
		check(not SimDuel._contenders.has(p), "a ball for another man behind his hips is not")
	SimDuel.receiver_at_feet = true


func _a_ball_he_runs_onto_is_not_under_control() -> void:
	var set_up := _pair()
	var ctx: SimContext = set_up[0]
	var p: SimPlayer = set_up[1]
	var mate: SimPlayer = set_up[2]
	var ahead := p.heading_dir()
	for on in [true, false]:
		SimDecision.closing_uncontrolled = on
		# Rolling at him at 4 while he runs at it at 3.5: they meet at 7.5.
		p.vel = ahead * 3.5
		_pass_from(ctx, mate, p, SimTelemetry.Touch.GROUND_PASS, p.pos + ahead * 0.6, -ahead * 4.0)
		SimDecision._generate(ctx, p)
		if on:
			check(SimDecision._uncontrolled, "a slow ball he runs onto is met first time or taken down")
		else:
			check(not SimDecision._uncontrolled, "with closing_uncontrolled off, it is a ball under control")
		# The same ball rolling away from him as he follows it.
		_pass_from(ctx, mate, p, SimTelemetry.Touch.GROUND_PASS, p.pos + ahead * 0.6, ahead * 4.0)
		SimDecision._generate(ctx, p)
		check(not SimDecision._uncontrolled, "a ball rolling with his run is under control")
		# And a fast one is uncontrolled whatever he is doing.
		p.vel = Vector3.ZERO
		_pass_from(ctx, mate, p, SimTelemetry.Touch.GROUND_PASS, p.pos + ahead * 0.6, -ahead * 8.0)
		SimDecision._generate(ctx, p)
		check(SimDecision._uncontrolled, "a fast ball is uncontrolled to a standing man")
	SimDecision.closing_uncontrolled = true
	SimDecision.candidates.clear()


func _the_turn_stops_where_the_ball_leaves_his_reach() -> void:
	var set_up := _pair()
	var ctx: SimContext = set_up[0]
	var p: SimPlayer = set_up[1]
	var mate: SimPlayer = set_up[2]
	var arc := SimExecution.PLANT_ARC
	var ahead := Vector3(0.8, 0.0, 0.0)
	var most := deg_to_rad(150.0)
	check_near(SimExecution.turn_in_reach(p, most, ahead), arc, 1e-5,
		"turning from a ball in front of him stops with it at the edge of his leg's arc")
	check_near(SimExecution.turn_in_reach(p, -most, ahead), -arc, 1e-5, "either way")
	check_near(SimExecution.turn_in_reach(p, most, ahead * 0.3), most, 1e-6, "a ball at his feet is in reach of any hips")
	var toward := Vector3(cos(deg_to_rad(60.0)), 0.0, sin(deg_to_rad(60.0))) * 0.8
	check_near(SimExecution.turn_in_reach(p, most, toward), most, 1e-6, "a turn toward the ball is made whole")
	var behind := Vector3(cos(deg_to_rad(-160.0)), 0.0, sin(deg_to_rad(-160.0))) * 0.8
	check_near(SimExecution.turn_in_reach(p, most, behind), most, 1e-6,
		"and a ball behind him is turned onto, not away from")
	check_near(SimExecution.turn_in_reach(p, deg_to_rad(40.0), ahead), deg_to_rad(40.0), 1e-6,
		"a turn that keeps the ball in the arc is not touched")
	# The act: a pass back the way he came, the ball 0.8 m in front of him.
	mate.pos = Vector3(-12.0, 0.0, 0.5)
	for on in [true, false]:
		SimExecution.turn_keeps_ball = on
		p.facing = 0.0
		p.strike_at = -1
		p.strike_act = {}
		p.commit_ticks = 0
		p.plant_face = INF
		ctx.ball.reset(Vector3(0.8, SimConsts.BALL_RADIUS, 0.0))
		ctx.ball.last_touch_player = p.id
		ctx.ball.last_touch_team = p.team
		ctx.ball.last_touch_kind = SimTelemetry.Touch.DRIBBLE
		ctx.ball.last_touch_tick = ctx.tick_index - 30
		ctx.invalidate_trajectory()
		var c := {"action": SimDecision.Action.GROUND_PASS, "point": mate.pos, "pace": 4.0,
			"target": mate.id, "first_time": false}
		var line := SimConsts.horizontal(mate.pos - ctx.ball.pos)
		var whole := SimStrikeModel.windup_turn(p, line, 0.8)
		check_greater(absf(whole), arc + 0.2, "eight tenths of wind-up would turn him past the ball")
		SimExecution.wind_up(ctx, p, c, 0.8)
		var turned := absf(angle_difference(p.facing, p.plant_face))
		if on:
			check_near(turned, arc, 1e-4, "he turns side-on to it and no further")
		else:
			check_near(turned, absf(whole), 1e-4, "with turn_keeps_ball off, the whole turn, the ball behind him")
		SimExecution.cancel_windup(ctx, p)
	SimExecution.turn_keeps_ball = true


func _a_ball_behind_the_struck_hips_is_not_struck() -> void:
	for on in [true, false]:
		SimExecution.strike_in_reach = on
		var set_up := _pair()
		var ctx: SimContext = set_up[0]
		var p: SimPlayer = set_up[1]
		var mate: SimPlayer = set_up[2]
		mate.pos = Vector3(12.0, 0.0, 0.0)
		ctx.ball.last_touch_player = p.id
		ctx.ball.last_touch_team = p.team
		ctx.ball.last_touch_kind = SimTelemetry.Touch.DRIBBLE
		ctx.ball.last_touch_tick = ctx.tick_index - 30
		ctx.invalidate_trajectory()
		var c := {"action": SimDecision.Action.GROUND_PASS, "point": mate.pos, "pace": 4.0,
			"target": mate.id, "first_time": false}
		SimExecution.wind_up(ctx, p, c, 0.3)
		check(p.strike_at >= 0, "he is wound up for the pass in front of him")
		check(SimExecution.in_strike_reach(p, ctx.ball.pos), "the ball in front of his hips is in reach")
		# By the strike the ball is behind him: he has run past it.
		var struck_at := ctx.ball.last_touch_tick
		ctx.tick_index = p.strike_at
		ctx.ball.pos = Vector3(-0.8, SimConsts.BALL_RADIUS, 0.0)
		ctx.invalidate_trajectory()
		check_less(p.dist_to(ctx.ball.pos), SimExecution.PLANT_REACH, "still within the distance the plant allows")
		check(not SimExecution.in_strike_reach(p, ctx.ball.pos), "but behind the hips he strikes with")
		var lost_before: int = ctx.tallies.decision.tally_out_of_reach
		SimExecution.tick_windups(ctx)
		check_equal(p.strike_at, -1, "the wind-up is over")
		if on:
			check_equal(ctx.ball.last_touch_tick, struck_at, "and the ball was not struck")
			check_equal(ctx.tallies.decision.tally_out_of_reach, lost_before + 1, "counted as lost off his reach")
		else:
			check_equal(ctx.ball.last_touch_tick, ctx.tick_index, "with strike_in_reach off, it is struck from behind his hips")
	SimExecution.strike_in_reach = true


## The carrier between two touches of his carry, a mate within reach of it.
func _a_mates_carry_is_left_to_him() -> void:
	for on in [true, false]:
		SimDuel.mate_keeps_ball = on
		var set_up := _pair()
		var ctx: SimContext = set_up[0]
		var holder: SimPlayer = set_up[1]
		var mate: SimPlayer = set_up[2]
		ctx.ball.reset(Vector3(0.5, SimConsts.BALL_RADIUS, 0.0))
		ctx.ball.last_touch_player = holder.id
		ctx.ball.last_touch_team = holder.team
		ctx.ball.last_touch_kind = SimTelemetry.Touch.DRIBBLE
		ctx.ball.last_touch_tick = ctx.tick_index - 6
		holder.touch_cooldown = 0.15
		mate.pos = Vector3(1.0, 0.0, 0.0)
		mate.facing = PI
		ctx.invalidate_trajectory()
		check(SimDuel.mate_has_it(ctx, mate), "the ball is his mate's own")
		check(not SimDuel.mate_has_it(ctx, holder), "not another man's to the carrier himself")
		SimDuel.resolve_contacts(ctx)
		if on:
			check(not SimDuel._contenders.has(mate), "the mate does not play it off his feet")
		else:
			check(SimDuel._contenders.has(mate), "with mate_keeps_ball off, the mate is a contender for it")
	SimDuel.mate_keeps_ball = true
	# What ends it: the touch got away, the carrier is off his feet, or it
	# was a pass.
	var s := _pair()
	var ctx2: SimContext = s[0]
	var h: SimPlayer = s[1]
	var m: SimPlayer = s[2]
	ctx2.ball.last_touch_player = h.id
	ctx2.ball.last_touch_team = h.team
	ctx2.ball.last_touch_kind = SimTelemetry.Touch.FIRST_TOUCH
	ctx2.ball.pos = Vector3(0.5, SimConsts.BALL_RADIUS, 0.0)
	check(SimDuel.mate_has_it(ctx2, m), "a first touch at his feet is his")
	ctx2.ball.pos = Vector3(SimConsts.CONTROL_RANGE + 0.3, SimConsts.BALL_RADIUS, 0.0)
	check(not SimDuel.mate_has_it(ctx2, m), "a touch that got away from him is anyone's")
	ctx2.ball.pos = Vector3(0.5, SimConsts.BALL_RADIUS, 0.0)
	h.recovery_ticks = 10
	check(not SimDuel.mate_has_it(ctx2, m), "so is the ball of a man knocked off it")
	h.recovery_ticks = 0
	ctx2.ball.last_touch_kind = SimTelemetry.Touch.GROUND_PASS
	check(not SimDuel.mate_has_it(ctx2, m), "and a pass is for whoever it reaches")


func _the_shot_is_priced_at_the_pace_it_is_struck() -> void:
	var set_up := _pair()
	var ctx: SimContext = set_up[0]
	var p: SimPlayer = set_up[1]
	var goal := ctx.pitch.target_goal(p.team)
	p.pos = Vector3(goal.x - signf(goal.x) * 18.0, 0.0, 0.0)
	var line := SimConsts.horizontal(goal - p.pos)
	# Side-on to goal.
	p.facing = atan2(line.z, line.x) + PI * 0.5
	var windup := 0.45
	var as_he_stands := SimTouch.shot_speed(p, 0.8, line)
	SimShotOptions.pace_on_turn = true
	var priced := SimShotOptions.struck_pace(p, 0.8, line, windup)
	SimShotOptions.pace_on_turn = false
	check_near(SimShotOptions.struck_pace(p, 0.8, line, windup), as_he_stands, 1e-6,
		"with pace_on_turn off, the price reads the hips as they stand")
	SimShotOptions.pace_on_turn = true
	# The wind-up turns him, and the strike reads the hips he has then.
	p.facing += SimStrikeModel.windup_turn(p, line, windup)
	var struck := SimTouch.shot_speed(p, 0.8, line)
	check_near(priced, struck, 1e-3, "the pace priced is the pace struck after the turn")
	check_greater(struck, as_he_stands + 3.0, "which is not the poke his hips allowed before it")
	check_near(SimShotOptions.struck_pace(p, 0.8, line, 0.0), SimTouch.shot_speed(p, 0.8, line), 1e-6,
		"a first-time shot is priced on the hips he has")


func _a_throw_is_lobbed_from_the_hands() -> void:
	SimTouch.throw_from_hands = true
	check_near(SimSetPiece.throw_flight(16.0) / SimSetPiece.throw_flight(4.0), 2.0, 1e-4,
		"a lob four times as far is in the air twice as long")
	check_greater(SimSetPiece.throw_flight(16.0), 1.25, "a long throw hangs")
	SimTouch.throw_from_hands = false
	check_near(SimSetPiece.throw_flight(16.0), 0.45 + 16.0 * 0.035, 1e-6, "with throw_from_hands off, the flight it had")
	for on in [true, false]:
		SimTouch.throw_from_hands = on
		var vels: Array[Vector3] = []
		var set_up := _pair()
		var ctx: SimContext = set_up[0]
		var taker: SimPlayer = set_up[1]
		var mate: SimPlayer = set_up[2]
		mate.pos = Vector3(12.0, 0.0, 0.0)
		for facing: float in [0.0, PI]:
			taker.facing = facing
			ctx.ball.reset(Vector3(taker.pos.x, SimSetPiece.THROW_HEIGHT, taker.pos.z))
			ctx.rng.set_seed(77)
			SimTouch.lofted_pass(ctx, taker, mate.pos, SimSetPiece.throw_flight(12.0), mate.id, SimTelemetry.Touch.THROW_IN)
			vels.append(ctx.ball.vel)
		if on:
			check_less(vels[0].distance_to(vels[1]), 1e-5, "a throw is not charged for where his hips or his feet point")
		else:
			check_greater(vels[0].distance_to(vels[1]), 1e-3, "with throw_from_hands off, his back to it costs the throw its aim")
		# A short one, to a man three metres away.
		taker.facing = 0.0
		ctx.ball.reset(Vector3(taker.pos.x, SimSetPiece.THROW_HEIGHT, taker.pos.z))
		ctx.rng.set_seed(77)
		SimTouch.lofted_pass(ctx, taker, Vector3(3.0, 0.0, 0.0), SimSetPiece.throw_flight(3.0), mate.id, SimTelemetry.Touch.THROW_IN)
		if on:
			check_less(ctx.ball.vel.y, 1.0, "a short throw leaves the hands level or down")
		else:
			check_greater(ctx.ball.vel.y, 1.0 - 1e-6, "with throw_from_hands off, it leaves upward like a kick")
	SimTouch.throw_from_hands = true
