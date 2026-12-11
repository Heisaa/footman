class_name TestShowMovesOn
extends SimTestCase
## A show is for the man on the ball (`SimOffBall.offer_for`) and goes when
## the ball does (`SimOffBall.expire`, `show_moves_on`); while a pass travels,
## the side arranges round the man it is for (`SimOffBall.ball_man`).


func run() -> void:
	_a_pass_on_its_way_has_a_man()
	_the_show_goes_when_the_ball_does()


## Three of ours: the passer, the man the pass is for, and a third.
func _picture() -> Array:
	var ctx := TestBoxHandshake._settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var x := TestBoxHandshake._find_mate(ctx, team, [SimRole.CM], [])
	var y := TestBoxHandshake._find_mate(ctx, team, [SimRole.CM, SimRole.DM], [x.id])
	var s := TestBoxHandshake._find_mate(ctx, team, [SimRole.AM, SimRole.ST, SimRole.WIDE], [x.id, y.id])
	TestBoxHandshake._reset_offers(ctx)
	ctx.possession_team = team
	ctx.possession_player = x.id
	ctx.ball.reset(x.pos + Vector3(0.5, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.last_touch_player = x.id
	ctx.ball.last_touch_team = team
	ctx.ball.intended_target = -1
	return [ctx, x, y, s]


## The ball struck from x to y and on its way: nobody is on it.
static func _pass(ctx: SimContext, x: SimPlayer, to: SimPlayer) -> void:
	ctx.possession_player = -1
	ctx.ball.last_touch_player = x.id
	ctx.ball.intended_target = to.id


func _a_pass_on_its_way_has_a_man() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var x: SimPlayer = c[1]
	var y: SimPlayer = c[2]
	check_equal(SimOffBall.ball_man(ctx, x.team), x.id, "on the ball, he is the man the side arranges round")
	_pass(ctx, x, y)
	check_equal(SimOffBall.ball_man(ctx, x.team), y.id, "with the pass on its way, the man it is for")
	ctx.ball.intended_target = -1
	check_equal(SimOffBall.ball_man(ctx, x.team), x.id, "a loose ball is still the last man's")
	check_equal(SimOffBall.ball_man(ctx, 1 - x.team), -1, "and not the other side's")


func _the_show_goes_when_the_ball_does() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var x: SimPlayer = c[1]
	var y: SimPlayer = c[2]
	var s: SimPlayer = c[3]
	SimOffBall._commit(ctx, s.id, SimOffBall.SHOW, x.pos + Vector3(4.0, 0.0, 4.0), false, x.id)
	check_equal(ctx.offer_for[s.id], x.id, "the show is made for the man on the ball")
	ctx.tick_index += 1
	SimOffBall.expire(ctx)
	check_equal(int(ctx.offer_intent[s.id]), SimOffBall.SHOW, "it stands while he has the ball")
	_pass(ctx, x, s)
	SimOffBall.expire(ctx)
	check_equal(int(ctx.offer_intent[s.id]), SimOffBall.SHOW, "and while the ball is coming to the man showing")
	_pass(ctx, x, y)
	SimOffBall.expire(ctx)
	check_equal(int(ctx.offer_intent[s.id]), SimOffBall.NONE, "passed to someone else, it goes")
	# A run other than a show stays with the ball moving on.
	ctx.possession_player = x.id
	ctx.ball.intended_target = -1
	SimOffBall._commit(ctx, s.id, SimOffBall.BEHIND, x.pos + Vector3(20.0, 0.0, 0.0), false, x.id)
	_pass(ctx, x, y)
	SimOffBall.expire(ctx)
	check_equal(int(ctx.offer_intent[s.id]), SimOffBall.BEHIND, "a run in behind does not end with the pass")
	# Off, the show held its window.
	var keep := SimOffBall.show_moves_on
	SimOffBall.show_moves_on = false
	ctx.possession_player = x.id
	ctx.ball.intended_target = -1
	SimOffBall._commit(ctx, s.id, SimOffBall.SHOW, x.pos + Vector3(4.0, 0.0, 4.0), false, x.id)
	_pass(ctx, x, y)
	SimOffBall.expire(ctx)
	check_equal(int(ctx.offer_intent[s.id]), SimOffBall.SHOW, "with show_moves_on off, it held its window")
	SimOffBall.show_moves_on = keep
