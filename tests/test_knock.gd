class_name TestKnock
extends SimTestCase
## The knock past a man: the ball played on beyond one of theirs and run onto.
##
## The man running onto a ball rolling away from him meets it at its pace and
## does not ease to a stop behind it (`SimMovement.run_onto`,
## `SimPlayer.move_arrive`), and the man it is knocked past is priced with
## the leg he has once he has reacted, as it goes by him
## (`SimCarryOptions.met_after`).


func run() -> void:
	_a_man_told_a_pace_to_arrive_at_does_not_ease_to_a_stop()
	_the_pace_he_meets_it_at_is_the_balls_along_his_way()
	_the_man_it_goes_past_has_his_leg_once_he_has_reacted()


func _a_man_told_a_pace_to_arrive_at_does_not_ease_to_a_stop() -> void:
	var p := make_player()
	p.pos = Vector3.ZERO
	p.vel = Vector3(6.0, 0.0, 0.0)
	var spot := Vector3(1.0, 0.0, 0.0)
	p.steer_to(spot, INF, 0.25)
	var settles := p.desired_vel.length()
	p.steer_to(spot, INF, 0.25, 4.0)
	check_greater(p.desired_vel.length(), settles, "a metre short of it he comes faster than a man settling on the spot")
	check_greater(p.desired_vel.length(), 3.99, "and never under the pace he is to arrive at")
	# Further out he eases to that pace and not to nothing.
	var far := Vector3(4.0, 0.0, 0.0)
	p.steer_to(far, INF, 0.25)
	var eased := p.desired_vel.length()
	p.steer_to(far, INF, 0.25, 4.0)
	check_greater(p.desired_vel.length() + 0.001, eased, "the pace he may come at only rises with the pace he arrives at")
	# On the spot he keeps it, the way he is going.
	p.steer_to(Vector3(0.1, 0.0, 0.0), INF, 0.25, 4.0)
	check_near(p.desired_vel.x, 4.0, 0.01, "inside the deadband he runs on at it")
	p.steer_to(Vector3(0.1, 0.0, 0.0), INF, 0.25)
	check_equal(p.desired_vel, Vector3.ZERO, "and with none to arrive at he stops there")


func _the_pace_he_meets_it_at_is_the_balls_along_his_way() -> void:
	var s := TestPressed.new()._stage()
	if s.is_empty():
		return
	var ctx: SimContext = s[0]
	var holder: SimPlayer = s[1]
	var man: SimPlayer = s[3]
	var dir := ctx.pitch.attack_dir(holder.team)
	var away := Vector3(dir, 0.0, 0.0)
	var start := ctx.ball.ground_pos()
	# His own knock, eight metres a second up the pitch, him behind it.
	ctx.ball.vel = away * 8.0
	ctx.invalidate_trajectory()
	holder.settling = false
	man.pos = start + Vector3(0.0, 0.0, 30.0)
	var when := 0.8
	var meets := ctx.trajectory_now().position_at(when)
	var point := Vector3(meets.x, 0.0, meets.z)
	var rolls := SimConsts.horizontal(ctx.trajectory_now().position_at(when + 0.1) - meets).length() / 0.1
	check_greater(rolls, 1.0, "the ball is still rolling where he meets it")
	check_near(SimMovement._pace_at_meeting(ctx, holder, point, when), rolls, 0.3,
		"a man behind a ball rolling away meets it at its pace")

	# The same ball, him in front of it: it comes to him.
	holder.pos = point + away * 6.0
	check_equal(SimMovement._pace_at_meeting(ctx, holder, point, when), 0.0,
		"a ball coming at him is one he arrives set for")
	# And across him.
	holder.pos = point + Vector3(0.0, 0.0, 6.0)
	check_less(SimMovement._pace_at_meeting(ctx, holder, point, when), 0.3,
		"a ball crossing him gives him none of its pace")

	# A ball he is settling is his to stop on.
	holder.pos = start - away * 0.5
	holder.settling = true
	check_equal(SimMovement._pace_at_meeting(ctx, holder, point, when), 0.0,
		"a ball he is settling is one he stops on")
	holder.settling = false

	# One of theirs chasing a ball at its carrier's feet is closing a man.
	man.pos = start + away * 12.0
	check_equal(SimMovement._pace_at_meeting(ctx, man, point, when), 0.0,
		"a man closing a carrier arrives set")


func _the_man_it_goes_past_has_his_leg_once_he_has_reacted() -> void:
	var s := TestPressed.new()._stage()
	if s.is_empty():
		return
	var ctx: SimContext = s[0]
	var holder: SimPlayer = s[1]
	var man: SimPlayer = s[3]
	var dir := ctx.pitch.attack_dir(holder.team)
	var touch := Vector3(dir, 0.0, 0.0)
	var ball := ctx.ball.ground_pos()
	var ahead := 8.0
	var when := 1.4
	var reaction := SimValueField.reaction_of(man)
	# Where the knock is a little after his reaction, and him standing most of
	# a leg to the side of that, facing the ball: out of his feet, in his leg.
	var decel: float = maxf(ctx.env.roll_decel, 0.1)
	var pace: float = maxf(holder.vel.dot(touch), 0.0) \
		+ sqrt(2.0 * decel * SimTouch.dribble_opening(ctx, holder, touch, ahead))
	var t := reaction + 0.15
	var passes := ball + touch * (pace * t - 0.5 * decel * t * t)
	man.recovery_ticks = 0
	man.pos = passes + Vector3(0.0, 0.0, 0.7)
	man.vel = Vector3.ZERO
	man.move_target = man.pos
	var to_ball := ball - man.pos
	man.facing = atan2(to_ball.z, to_ball.x)
	var keep := SimCarryOptions.met_after
	SimCarryOptions.met_after = false
	var to_reaction := SimCarryOptions.met_at_touch(ctx, holder, man, touch, ahead, when)
	SimCarryOptions.met_after = true
	var past_it := SimCarryOptions.met_at_touch(ctx, holder, man, touch, ahead, when)
	check_greater(past_it, to_reaction, "a ball going by inside his leg just after his reaction is his to meet")
	check_less(to_reaction, 0.1, "read to his reaction alone it was not")

	# Two legs off its line he is not in it either way.
	man.pos = passes + Vector3(0.0, 0.0, 2.2)
	to_ball = ball - man.pos
	man.facing = atan2(to_ball.z, to_ball.x)
	check_less(SimCarryOptions.met_at_touch(ctx, holder, man, touch, ahead, when), 0.05,
		"a man two legs off its line has no part in it")

	# A touch that is his again before the man has reacted reads no further.
	man.pos = passes + Vector3(0.0, 0.0, 0.7)
	to_ball = ball - man.pos
	man.facing = atan2(to_ball.z, to_ball.x)
	var short := reaction * 0.5
	SimCarryOptions.met_after = false
	var before := SimCarryOptions.met_at_touch(ctx, holder, man, touch, ahead, short)
	SimCarryOptions.met_after = true
	check_near(SimCarryOptions.met_at_touch(ctx, holder, man, touch, ahead, short), before, 0.02,
		"a touch that is his again inside the man's reaction is read as it was")
	SimCarryOptions.met_after = keep
