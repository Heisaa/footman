class_name TestStaysOnside
extends SimTestCase
## Off the ball with one of his on it, a man goes no further than a stride
## short of the line as he believes it, unless the ball is coming to him, and
## a man past it gets back at a jog and all the way (`SimMovement._stay_onside`).


func run() -> void:
	_held_a_stride_short_of_the_line()
	_the_ball_further_on_is_the_line()
	_free_when_the_ball_is_his_or_in_the_air()
	_past_it_he_gets_back_at_a_jog()


## x on the ball 10 m into their half, s up front, the rest out of the way;
## two of theirs hold a line 25 m in.
func _picture() -> Array:
	var ctx := TestBoxHandshake._settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var x := TestBoxHandshake._find_mate(ctx, team, [SimRole.CM], [])
	var s := TestBoxHandshake._find_mate(ctx, team, [SimRole.ST, SimRole.AM, SimRole.WIDE], [x.id])
	var them := ctx.opponent_ids(team)
	var a := ctx.players[them[1]]
	var b := ctx.players[them[2]]
	TestBoxHandshake._clear_pitch(ctx, team, [x.id, s.id, a.id, b.id])
	TestBoxHandshake._reset_offers(ctx)
	x.pos = Vector3(10.0 * dir, 0.0, 0.0)
	s.pos = Vector3(20.0 * dir, 0.0, 5.0)
	a.pos = Vector3(25.0 * dir, 0.0, -5.0)
	b.pos = Vector3(25.0 * dir, 0.0, 8.0)
	for p in [x, s, a, b]:
		p.vel = Vector3.ZERO
	s.making_run = false
	ctx.possession_team = team
	ctx.possession_player = x.id
	ctx.ball.reset(x.pos + Vector3(0.5 * dir, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.last_touch_player = x.id
	ctx.ball.last_touch_team = team
	ctx.ball.intended_target = -1
	return [ctx, x, s]


static func _limit(ctx: SimContext, p: SimPlayer) -> float:
	var dir := ctx.pitch.attack_dir(p.team)
	return maxf(SimReferee.believed_offside_line(ctx, p) * dir, ctx.ball.pos.x * dir) \
		- SimOfferPoints.ONSIDE_MARGIN


func _held_a_stride_short_of_the_line() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var s: SimPlayer = c[2]
	var dir := ctx.pitch.attack_dir(s.team)
	var limit := _limit(ctx, s)
	var held := SimMovement._stay_onside(ctx, s, Vector3(35.0 * dir, 0.0, 5.0))
	check_near(held.x * dir, limit, 0.01, "a target past the line comes back a stride short of it")
	check_near(held.z, 5.0, 0.01, "and keeps its width")
	var short := Vector3((limit - 4.0) * dir, 0.0, 5.0)
	check(SimMovement._stay_onside(ctx, s, short) == short, "a target short of it is his to keep")


func _the_ball_further_on_is_the_line() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var x: SimPlayer = c[1]
	var s: SimPlayer = c[2]
	var dir := ctx.pitch.attack_dir(s.team)
	x.pos = Vector3(32.0 * dir, 0.0, 0.0)
	ctx.ball.reset(x.pos + Vector3(0.5 * dir, SimConsts.BALL_RADIUS, 0.0))
	var held := SimMovement._stay_onside(ctx, s, Vector3(40.0 * dir, 0.0, 5.0))
	check_near(held.x * dir, ctx.ball.pos.x * dir - SimOfferPoints.ONSIDE_MARGIN, 0.01,
		"level with the ball is onside, beyond the defenders")


func _free_when_the_ball_is_his_or_in_the_air() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var x: SimPlayer = c[1]
	var s: SimPlayer = c[2]
	var dir := ctx.pitch.attack_dir(s.team)
	var past := Vector3(35.0 * dir, 0.0, 5.0)
	check(SimMovement._stay_onside(ctx, x, past) == past, "the man on the ball goes where he likes")
	ctx.ball.intended_target = s.id
	check(SimMovement._stay_onside(ctx, s, past) == past, "the man the pass is for goes to it")
	ctx.ball.intended_target = -1
	ctx.possession_player = -1
	check(SimMovement._stay_onside(ctx, s, past) == past,
		"with the ball in the air everyone may go for it: offside was judged as it was played")


func _past_it_he_gets_back_at_a_jog() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var s: SimPlayer = c[2]
	var dir := ctx.pitch.attack_dir(s.team)
	s.pos = Vector3(30.0 * dir, 0.0, 5.0)
	SimMovement.recompute_target(ctx, s)
	check(s.move_target.x * dir <= _limit(ctx, s) + 0.01, "his point is onside")
	check(s.move_deadband <= SimMovement.ONSIDE_DEADBAND + 1e-4, "he stops onside, not near his point")
	check(s.move_speed_cap >= s.max_speed() * SimMovement.ONSIDE_PACE - 1e-4,
		"he gets back at a jog, not at the shape's walk")
