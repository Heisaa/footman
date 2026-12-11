class_name TestStrikePace
extends SimTestCase
## No ball leaves a boot faster than the leg behind it can send it
## (`SimStrikeModel`, *The leg on the ball*): the law, the flight table it
## reads, and the strikes held to it.
##
## - A boot swung at his leg's speed gives a still ball his hardest shot's
##   pace; a ball coming onto it leaves faster, one running away slower, and
##   his own run is on top.
## - The flight table is the ball: struck for the flight it names, a ball
##   leaves at the pace it was asked of.
## - A cross asked for in less time than his leg can cover the ground is
##   hung longer and still comes down on its aim; past the furthest his pace
##   carries it comes down short, and is not on his list.
## - The error in the weight of a full swing only costs.


func run() -> void:
	_the_pace_is_the_legs()
	_the_flight_table_is_the_ball()
	_a_cross_is_flown_as_his_leg_can_strike_it()
	_past_his_reach_it_is_not_his_to_cross()
	_a_corner_goes_to_a_post_he_reaches()
	_the_error_cannot_add_to_a_full_swing()


func _the_pace_is_the_legs() -> void:
	var p := make_player()
	p.attrs.power = 0.6
	var boot := SimStrikeModel.boot_speed(p)
	var on := Vector3(1.0, 0.0, 0.0)
	var still := SimStrikeModel.strike_most(Vector3.ZERO, on, boot, Vector3.ZERO)
	check_near(still, SimStrikeModel.top_pace(p), 0.01,
		"a still ball leaves a standing man at his hardest shot's pace, and no faster")
	check_near(SimStrikeModel.boot_speed_for(Vector3.ZERO, on * still, Vector3.ZERO), boot, 0.01,
		"and that pace is the one his leg's speed gives, read back")
	var arriving := SimStrikeModel.strike_most(Vector3(-15.0, 0.0, 0.0), on, boot, Vector3.ZERO)
	check_near(arriving, SimStrikeModel.BOOT_GIVES * (boot + 15.0) - 15.0, 0.01,
		"a ball coming onto the boot leaves with what the boot gives the two together, less what it brought")
	check_greater(arriving, still + 1.0, "which is faster than the same swing at a still one")
	var leaving := SimStrikeModel.strike_most(Vector3(10.0, 0.0, 0.0), on, boot, Vector3.ZERO)
	check_less(leaving, still - 1.0, "a ball running away from the boot is helped on by less")
	check_greater(leaving, 10.0, "and never leaves slower than it was going")
	check_greater(SimStrikeModel.strike_most(Vector3.ZERO, on, boot, Vector3(4.0, 0.0, 0.0)), still + 4.0,
		"his own run into it is on top of his leg")
	var strong := make_player()
	strong.attrs.power = 1.0
	check_greater(SimStrikeModel.boot_speed(strong), boot + 0.5, "the leg's speed is his power")

	p.vel = Vector3.ZERO
	var hard := on * SimStrikeModel.top_pace(p)
	check_near(SimStrikeModel.struck(p, Vector3.ZERO, hard).length(), hard.length(), 0.01,
		"his hardest shot is his to strike")
	var harder := SimStrikeModel.struck(p, Vector3.ZERO, hard * 1.4)
	check_near(harder.length(), hard.length(), 0.02, "and a ball asked for harder leaves at that")
	check_greater(harder.normalized().dot(on), 0.999, "along the line it was asked for")


func _the_flight_table_is_the_ball() -> void:
	var solver := SimBallistics.new()
	var env := dry_env()
	var from := Vector3(0.0, SimConsts.BALL_RADIUS, 0.0)
	for rise: float in [0.0, SimBallistics.LOFT_RISE_HIGH]:
		for pace: float in [22.0, 25.5]:
			var reach := SimBallistics.loft_range(pace, rise)
			for share: float in [0.5, 0.75, 0.95]:
				var d := reach * share
				var flight := SimBallistics.loft_flight(d, pace, rise)
				var struck := solver.solve_lofted(from, from + Vector3(d, rise, 0.0), flight, env)
				check_near(struck.length(), pace, pace * 0.03,
					"%.0f m at %.1f m/s, down %.1f m up: the flight the table names is struck at that pace" % [d, pace, rise])
			check(is_inf(SimBallistics.loft_flight(reach * 1.05, pace, rise)),
				"past the furthest %.1f m/s carries there is no flight" % pace)
	check_greater(SimBallistics.loft_flight(35.0, 25.0), SimBallistics.loft_flight(25.0, 25.0) + 0.3,
		"further at one pace is longer in the air")
	check_greater(SimBallistics.loft_flight(30.0, 22.0), SimBallistics.loft_flight(30.0, 27.0) + 0.3,
		"and the same ground at less pace is a higher ball")
	check_greater(SimBallistics.loft_range(27.0), SimBallistics.loft_range(22.0) + 5.0,
		"a harder strike carries further")


## A man with the ball at his feet, set and facing `aim`, nobody near.
static func _crosser(ctx: SimContext, aim: Vector3) -> SimPlayer:
	var p := TestClearingHeader._defender(ctx)
	p.attrs.power = 0.6
	p.pos = Vector3(ctx.pitch.attack_dir(p.team) * 30.0, 0.0, 30.0)
	p.vel = Vector3.ZERO
	p.rushed = 0.0
	var to := SimConsts.horizontal(aim - p.pos)
	p.facing = atan2(to.z, to.x)
	ctx.ball.reset(p.pos + to.normalized() * 0.5)
	return p


## Where a ball in the air comes down through `height`, flown on from now.
static func _comes_down(ctx: SimContext, height: float) -> Vector3:
	var ball := SimBall.new()
	ball.meets_frame = false
	ball.pos = ctx.ball.pos
	ball.vel = ctx.ball.vel
	ball.spin = ctx.ball.spin
	ball.grounded = false
	for i in SimConsts.TICK_HZ * 6:
		ball.integrate(SimConsts.DT, ctx.env)
		if ball.vel.y < 0.0 and ball.pos.y <= height:
			break
	return ball.pos


func _a_cross_is_flown_as_his_leg_can_strike_it() -> void:
	var ctx := TestClearingHeader._settled_match().ctx
	var keep_noise := SimStrikeModel.noise_scale
	SimStrikeModel.noise_scale = 0.0
	var dir := ctx.pitch.attack_dir(SimConsts.TEAM_HOME)
	var aim := Vector3(dir * 30.0, 2.0, 0.0)
	var p := _crosser(ctx, aim)
	var from := ctx.ball.pos
	var top := SimStrikeModel.top_pace(p)
	# Thirty metres in a second: more than any leg has.
	var asked := ctx.ballistics.solve_lofted(from, aim, 1.0, ctx.env)
	check_greater(asked.length(), top + 5.0,
		"thirty metres in a second is a ball struck far harder than his hardest shot")
	SimTouch.lofted_pass(ctx, p, aim, 1.0, -1, SimTelemetry.Touch.CROSS)
	check_less(ctx.ball.vel.length(), top + 0.3, "asked for, the cross leaves no harder than his leg sends it")
	check_greater(ctx.ball.vel.length(), top * 0.93, "and at about all his leg has: the flattest ball he can strike")
	var down := _comes_down(ctx, aim.y)
	check_less(SimConsts.horizontal_length(down - aim), 1.5, "hung for longer, it still comes down on its aim")
	# A flight his leg has in hand is the flight asked for.
	p = _crosser(ctx, aim)
	var hung := SimStrikeModel.cross_hang(SimConsts.horizontal_length(aim - from))
	check_near(SimStrikeModel.strikable_flight(p, SimConsts.horizontal_length(aim - from), hung, aim.y - from.y), hung, 1e-6,
		"a ball hung up within his pace is flown as asked")
	SimStrikeModel.noise_scale = keep_noise


func _past_his_reach_it_is_not_his_to_cross() -> void:
	var ctx := TestClearingHeader._settled_match().ctx
	var keep_noise := SimStrikeModel.noise_scale
	SimStrikeModel.noise_scale = 0.0
	var dir := ctx.pitch.attack_dir(SimConsts.TEAM_HOME)
	var rise := SimStrikeModel.CROSS_ARRIVE - SimConsts.BALL_RADIUS
	var far := Vector3(dir * 30.0, SimStrikeModel.CROSS_ARRIVE, -22.0)
	var p := _crosser(ctx, far)
	p.attrs.power = 0.0
	var reach := SimBallistics.loft_range(SimStrikeModel.top_pace(p), rise)
	var d := SimConsts.horizontal_length(far - ctx.ball.pos)
	check_greater(d, reach + 5.0, "the far side is past the furthest a weak leg carries a ball to a head")
	check(is_inf(SimStrikeModel.strikable_flight(p, d, SimStrikeModel.cross_flight(d), rise)),
		"so there is no flight for it, and the cross to it is not on his list")
	SimTouch.lofted_pass(ctx, p, far, SimStrikeModel.cross_flight(d), -1, SimTelemetry.Touch.CROSS)
	check_less(ctx.ball.vel.length(), SimStrikeModel.top_pace(p) + 0.3, "struck all the same, it leaves at his leg's pace")
	var down := _comes_down(ctx, far.y)
	var short := d - SimConsts.horizontal_length(down - p.pos)
	check_between(short, 3.0, d - reach + 6.0, "and comes down short of it, about where his pace carries")
	p.attrs.power = 1.0
	check(is_finite(SimStrikeModel.strikable_flight(p, 40.0, SimStrikeModel.cross_flight(40.0), rise)),
		"a strong leg has a flight for forty metres")
	check_greater(SimStrikeModel.strikable_flight(p, 40.0, SimStrikeModel.cross_flight(40.0), rise),
		SimStrikeModel.cross_flight(40.0) + 0.2, "a higher one than the whipped ball asked for")
	SimStrikeModel.noise_scale = keep_noise


func _a_corner_goes_to_a_post_he_reaches() -> void:
	var ctx := TestClearingHeader._settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var rise := SimSetPiece.CORNER_HEIGHT - SimConsts.BALL_RADIUS
	var far := 0
	var past := 0
	for power: float in [0.0, 1.0]:
		for pid in ctx.team_players[team]:
			ctx.players[pid].attrs.power = power
		for i in 30:
			SimSetPiece.corner(ctx, team, 1.0 if i % 2 == 0 else -1.0)
			var taker := ctx.players[ctx.restart_taker]
			var to_target := SimConsts.horizontal_length(ctx.corner_target - ctx.restart_pos)
			if to_target > SimConsts.horizontal_length(ctx.corner_other - ctx.restart_pos):
				far += 1
			if to_target > SimBallistics.loft_range(SimStrikeModel.top_pace(taker), rise):
				past += 1
		if power == 0.0:
			check_equal(far, 0, "a taker whose leg does not carry to the far post sends none of thirty corners there")
	check_greater(float(far), 0.5, "one whose leg does still sends some to it")
	check_equal(past, 0, "and no corner is aimed past the furthest its taker carries a ball to a head")


func _the_error_cannot_add_to_a_full_swing() -> void:
	var ctx := TestClearingHeader._settled_match().ctx
	var goal := ctx.pitch.target_goal(SimConsts.TEAM_HOME)
	var aim := Vector3(goal.x, 1.0, 0.0)
	var top := 0.0
	var fastest := 0.0
	var slowest := INF
	for i in 40:
		var p := _crosser(ctx, aim)
		top = SimStrikeModel.top_pace(p)
		SimTouch.shot(ctx, p, aim, 1.0, false, 0.1)
		fastest = maxf(fastest, ctx.ball.vel.length())
		slowest = minf(slowest, ctx.ball.vel.length())
	check_less(fastest, top + 0.05, "no shot of forty at full power leaves faster than his hardest")
	check_less(slowest, top * 0.97, "and the ones he mishits leave slower: the error only costs")
