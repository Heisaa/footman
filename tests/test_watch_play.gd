class_name TestWatchPlay
extends SimTestCase
## A man off the ball watches it (`SimMovement.watch_play`): standing he faces
## it, on the move his hips leave his run only as far as keeps the ball over
## his shoulder, and an arm that holds his body, or a run at the ball, is left
## alone.


func run() -> void:
	_standing_he_faces_it()
	_jogging_away_the_ball_is_over_his_shoulder()
	_running_at_it_his_hips_are_on_the_run()
	_an_arms_look_stands()
	_the_chaser_is_not_held()


## A man off the ball somewhere in his own half, the ball 15 m behind him.
func _picture() -> Array:
	var m := TestClearingHeader._settled_match()
	var ctx := m.ctx
	var p := TestClearingHeader._defender(ctx)
	p.pos = Vector3(-20.0, 0.0, 5.0)
	p.vel = Vector3.ZERO
	p.facing = 0.0
	p.look_target = Vector3.INF
	p.watch_look = Vector3.INF
	p.body_slaved = true
	p.block_until = -1
	ctx.chase_role[p.id] = SimMovement.CHASE_NONE
	ctx.ball.reset(Vector3(-35.0, SimConsts.BALL_RADIUS, 5.0))
	ctx.ball.last_touch_player = -1
	return [ctx, p]


func _standing_he_faces_it() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var p: SimPlayer = c[1]
	for t in 90:
		p.desired_vel = Vector3.ZERO
		SimMovement.watch_play(ctx, p)
		p.locomote(SimConsts.DT)
	check(p.look_target.is_finite(), "standing off the ball, he holds a look")
	check_near(absf(angle_difference(p.facing, PI)), 0.0, 0.05, "and turns to face the ball behind him")


func _jogging_away_the_ball_is_over_his_shoulder() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var p: SimPlayer = c[1]
	var pace := p.max_speed() * SimPlayer.STRAFE_SHARE * 0.6
	for t in 120:
		p.desired_vel = Vector3(pace, 0.0, 0.0)
		SimMovement.watch_play(ctx, p)
		p.locomote(SimConsts.DT)
	var to_ball := SimConsts.horizontal(ctx.ball.pos - p.pos)
	var off := absf(angle_difference(p.facing, atan2(to_ball.z, to_ball.x)))
	check_near(off, SimMovement.WATCH_ARC, 0.05, "jogging straight away from it, the ball is square to his hips")
	check(p.vel.x > pace * 0.9, "and he still goes where he was going, at his pace")
	# The same run at a sprint takes the hips with it.
	for t in 120:
		p.desired_vel = Vector3(p.max_speed(), 0.0, 0.0)
		SimMovement.watch_play(ctx, p)
		p.locomote(SimConsts.DT)
	check_near(absf(angle_difference(p.facing, 0.0)), 0.0, 0.05, "sprinting away, his hips are on the run")


func _running_at_it_his_hips_are_on_the_run() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var p: SimPlayer = c[1]
	p.facing = PI
	p.desired_vel = Vector3(-2.0, 0.0, 1.0)
	SimMovement.watch_play(ctx, p)
	check(not p.look_target.is_finite(), "with the ball within his shoulder of his run, nothing holds his hips")


func _an_arms_look_stands() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var p: SimPlayer = c[1]
	var arm := p.pos + Vector3(0.0, 0.0, 4.0)
	p.look_target = arm
	p.desired_vel = Vector3.ZERO
	SimMovement.watch_play(ctx, p)
	check_equal(p.look_target, arm, "a look an arm set is not the watch's to move")
	# His own watch he moves, and lets go of.
	p.look_target = Vector3.INF
	SimMovement.watch_play(ctx, p)
	var first := p.look_target
	p.desired_vel = Vector3(-2.0, 0.0, 0.0)
	SimMovement.watch_play(ctx, p)
	check(first.is_finite() and not p.look_target.is_finite(), "his own watch is let go once his run is at the ball")


func _the_chaser_is_not_held() -> void:
	var c := _picture()
	var ctx: SimContext = c[0]
	var p: SimPlayer = c[1]
	ctx.chase_role[p.id] = SimMovement.CHASE_PRIMARY
	p.desired_vel = Vector3.ZERO
	SimMovement.watch_play(ctx, p)
	check(not p.look_target.is_finite(), "the man going to the ball is not held on it")
