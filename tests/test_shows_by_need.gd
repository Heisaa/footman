class_name TestShowsByNeed
extends SimTestCase
## How many men come short follows the man on the ball's ways out
## (`SimOffBall.ways_out`, `shows_for`), read as none until seen otherwise
## (`read_ways`); a second comes from behind the ball and another way
## (`behind_ball`, `extra_show_fits`); who answers is a skill
## (`show_need_for`, `SimOfferPoints.show_point`).


func run() -> void:
	_more_ways_out_fewer_shows()
	_a_man_already_showing_is_not_a_way_out()
	_a_new_man_on_the_ball_is_taken_to_have_none()
	_a_second_show_comes_from_behind_the_ball()
	_a_second_show_comes_another_way()
	_awareness_reads_ahead_and_work_rate_answers()
	_positioning_finds_room()
	_a_strong_need_comes_from_nearer()


func _more_ways_out_fewer_shows() -> void:
	check_equal(SimOffBall.shows_for(0, 0.0), 2, "no way out: two come")
	check_equal(SimOffBall.shows_for(0, 1.0), 3, "no way out and shut in: three")
	check_equal(SimOffBall.shows_for(1, 1.0), 2, "one way out: two, shut in or not")
	check_equal(SimOffBall.shows_for(2, 0.0), 1, "two ways out: one")
	check_equal(SimOffBall.shows_for(3, 1.0), 0, "three ways out: nobody")
	check_equal(SimOffBall.shows_for(6, 0.0), 0, "six ways out: nobody")


## x on the ball, y and s free 13 m ahead of him either side, everyone else
## out of range at the far end.
func _picture() -> Array:
	var ctx := TestBoxHandshake._settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var x := TestBoxHandshake._find_mate(ctx, team, [SimRole.CM], [])
	var y := TestBoxHandshake._find_mate(ctx, team, [SimRole.CM, SimRole.DM], [x.id])
	var s := TestBoxHandshake._find_mate(ctx, team, [SimRole.AM, SimRole.ST, SimRole.WIDE], [x.id, y.id])
	TestBoxHandshake._clear_pitch(ctx, team, [x.id, y.id, s.id])
	TestBoxHandshake._reset_offers(ctx)
	x.pos = Vector3(10.0 * dir, 0.0, 0.0)
	y.pos = Vector3(20.0 * dir, 0.0, 8.0)
	s.pos = Vector3(20.0 * dir, 0.0, -8.0)
	for p in [x, y, s]:
		p.vel = Vector3.ZERO
		ctx.time_free[p.id] = 5.0
	ctx.possession_team = team
	ctx.possession_player = x.id
	ctx.ball.reset(x.pos + Vector3(0.5 * dir, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.last_touch_player = x.id
	ctx.ball.last_touch_team = team
	ctx.ball.intended_target = -1
	return [ctx, x, y, s]


func _a_man_already_showing_is_not_a_way_out() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var x: SimPlayer = c[1]
	var y: SimPlayer = c[2]
	check_equal(SimOffBall.ways_out(ctx, x, ctx.ball.pos), 2, "two free men in range are two ways out")
	ctx.offer_intent[y.id] = SimOffBall.SHOW
	check_equal(SimOffBall.ways_out(ctx, x, ctx.ball.pos), 1,
		"a man already coming to him is what a show adds, not a way out")


func _a_new_man_on_the_ball_is_taken_to_have_none() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var x: SimPlayer = c[1]
	var team := x.team
	var point := ctx.ball.pos
	SimOffBall.read_ways(ctx, team, x.id, point)
	check_equal(ctx.show_ball_man[team], x.id, "the read is of the new man")
	check_equal(ctx.show_known_ways[team], 0, "a new man on the ball has no way out until he is seen to")
	var hold := int(SimOffBall.SHOW_KNOWN_OPEN * SimConsts.TICK_HZ)
	ctx.tick_index += hold - 1
	SimOffBall.read_ways(ctx, team, x.id, point)
	check_equal(ctx.show_known_ways[team], 0, "two ways out not yet believed short of the hold")
	ctx.tick_index += 1
	SimOffBall.read_ways(ctx, team, x.id, point)
	check_equal(ctx.show_known_ways[team], 2, "two ways out believed once they have held")
	ctx.show_known_ways[team] = 5
	ctx.tick_index += 1
	SimOffBall.read_ways(ctx, team, x.id, point)
	check_equal(ctx.show_known_ways[team], 2, "fewer are believed at once")


func _a_second_show_comes_from_behind_the_ball() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var y: SimPlayer = c[2]
	var dir := ctx.pitch.attack_dir(y.team)
	var ball := Vector3(10.0 * dir, 0.0, 0.0)
	y.pos = Vector3(11.0 * dir, 0.0, 6.0)
	check(SimOffBall.behind_ball(ctx, y, ball), "a metre up the pitch of the ball is level with it")
	y.pos = Vector3(16.0 * dir, 0.0, 6.0)
	check(not SimOffBall.behind_ball(ctx, y, ball), "six metres up the pitch of it is ahead")
	# The ball at the byline, out wide: a man in the box is behind it by x and
	# is the attack all the same.
	var byline := Vector3((ctx.pitch.half_length - 2.0) * dir, 0.0, 25.0)
	y.pos = Vector3((ctx.pitch.half_length - 6.0) * dir, 0.0, 2.0)
	check(not SimOffBall.behind_ball(ctx, y, byline), "a man in the box with the ball at the byline is not behind it")
	y.pos = Vector3((ctx.pitch.half_length - 18.0) * dir, 0.0, 28.0)
	check(SimOffBall.behind_ball(ctx, y, byline), "a man back down the touchline is behind it")


func _a_second_show_comes_another_way() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var x: SimPlayer = c[1]
	var y: SimPlayer = c[2]
	var s: SimPlayer = c[3]
	var dir := ctx.pitch.attack_dir(x.team)
	var ball := ctx.ball.pos
	ctx.offer_intent[y.id] = SimOffBall.SHOW
	ctx.offer_point[y.id] = ball + Vector3(-8.0 * dir, 0.0, 4.0)
	s.pos = ball + Vector3(-12.0 * dir, 0.0, 0.0)
	check(not SimOffBall.extra_show_fits(ctx, s, ball, ball + Vector3(-8.0 * dir, 0.0, 3.0)),
		"not the way another man is already coming")
	check(SimOffBall.extra_show_fits(ctx, s, ball, ball + Vector3(-2.0 * dir, 0.0, -8.0)),
		"from another way he can come")


func _awareness_reads_ahead_and_work_rate_answers() -> void:
	var p := SimPlayer.new()
	SimOffBall._show_need = 0.0
	SimOffBall._show_need_soon = 1.0
	p.attrs.work_rate = 1.0
	p.attrs.awareness = 0.0
	var blind := SimOffBall.show_need_for(p)
	p.attrs.awareness = 1.0
	var sharp := SimOffBall.show_need_for(p)
	check(sharp > blind, "the aware man reads the ways closing a beat early (%.2f against %.2f)" % [sharp, blind])
	SimOffBall._show_need = 1.0
	p.attrs.work_rate = 0.0
	var lazy := SimOffBall.show_need_for(p)
	p.attrs.work_rate = 1.0
	var keen := SimOffBall.show_need_for(p)
	check(keen > lazy, "the hard worker answers more of it (%.2f against %.2f)" % [keen, lazy])
	SimOffBall._show_need = 0.0
	SimOffBall._show_need_soon = 0.0


func _positioning_finds_room() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var y: SimPlayer = c[2]
	var s: SimPlayer = c[3]
	var team := y.team
	var dir := ctx.pitch.attack_dir(team)
	var ball := ctx.ball.pos
	y.pos = ball + Vector3(-15.0 * dir, 0.0, 0.0)
	var straight := SimOfferPoints._show_on(ctx, team, ball, Vector3(-dir, 0.0, 0.0))
	# A teammate stood on the straight point.
	s.pos = straight
	y.attrs.positioning = 0.0
	var plain := SimOfferPoints.show_point(ctx, y, team, ball)
	check(plain.distance_to(straight) < 0.01, "no positioning: straight at the ball")
	y.attrs.positioning = 1.0
	var placed := SimOfferPoints.show_point(ctx, y, team, ball)
	check(SimOfferPoints._show_room(ctx, y, placed) > SimOfferPoints._show_room(ctx, y, plain),
		"positioning finds the angle with room off the teammate")


func _a_strong_need_comes_from_nearer() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var y: SimPlayer = c[2]
	var dir := ctx.pitch.attack_dir(y.team)
	var ball := ctx.ball.pos
	y.pos = ball + Vector3(-8.0 * dir, 0.0, 0.0)
	check(SimOfferPoints.show_point(ctx, y, y.team, ball) == Vector3.INF, "eight metres off: too near to show, as a rule")
	check(SimOfferPoints.show_point(ctx, y, y.team, ball, true) != Vector3.INF, "eight metres off: near enough when it is tight")
