class_name TestCarried
extends SimTestCase
## The man in a lane, carried on the run he is steering.
##
## Through a wind-up and his reaction a man in a ball's lane goes on with the
## run he is making, and the lane reads him where that has him
## (`SimPassModel.carried`, `lane_steered`): steered at his target as
## `SimMovement.update` steers him, his body following as `SimPlayer.locomote`
## has it. A man chasing the ball closes on the lane's own start; a man
## settling on his spot stops on it; and the forecast is the body's own.


func run() -> void:
	_a_man_on_a_steady_run_is_where_his_velocity_has_him()
	_a_man_chasing_the_ball_closes_on_it()
	_a_man_settling_on_his_spot_is_not_carried_past_it()
	_the_forecast_is_the_bodys_own()
	_a_man_not_on_his_feet_keeps_the_velocity_he_has()
	_the_presser_up_the_balls_road_is_read_where_his_run_has_him()


## One of ours running at `speed` along `going`, steered at `target`.
func _runner(at: Vector3, going: Vector3, speed: float, target: Vector3, cap: float = INF) -> SimPlayer:
	var p := make_player()
	p.pos = at
	p.vel = going.normalized() * speed
	p.facing = atan2(going.z, going.x)
	p.move_target = target
	p.move_speed_cap = cap
	p.move_arrive = 0.0
	p.move_target_vel = Vector3.ZERO
	p.steer_to(p.move_target, p.move_speed_cap, p.move_deadband, p.move_arrive)
	return p


func _a_man_on_a_steady_run_is_where_his_velocity_has_him() -> void:
	var along := Vector3(1.0, 0.0, 0.0)
	var p := _runner(Vector3.ZERO, along, 5.0, along * 40.0, 5.0)
	var at := SimPassModel.carried(p, 0.5)
	check_near(at.x, 2.5, 0.05, "a man at the pace he is asked for, going where he is steered, is carried on his velocity")
	check_near(at.z, 0.0, 0.01, "and stays on his line")
	check_near(SimPassModel._carry_vel.length(), 5.0, 0.05, "at the pace he has")
	check_equal(SimPassModel.carried(p, 0.0), p.pos, "and no time on he is where he is")
	var keep := SimPassModel.lane_steered
	SimPassModel.lane_steered = false
	var turning := _runner(Vector3.ZERO, along, 5.0, Vector3(0.0, 0.0, 30.0))
	check_equal(SimPassModel.carried(turning, 0.5), Vector3(2.5, 0.0, 0.0), "off, every man is carried on his velocity")
	SimPassModel.lane_steered = keep


func _a_man_chasing_the_ball_closes_on_it() -> void:
	# A ball at the origin, its road up +x. The man eight metres up the road
	# and two and a half off it, running back down it: his velocity keeps him
	# two and a half off; his run is at the ball.
	var p := _runner(Vector3(8.0, 0.0, 2.5), Vector3(-1.0, 0.0, 0.0), 6.0, Vector3.ZERO)
	var at := SimPassModel.carried(p, 0.55)
	check_less(at.z, 2.0, "a man running at the ball closes on its road as he comes")
	check_greater(SimPassModel._carry_vel.z * -1.0, 0.8, "and is going toward it there")
	check_less(at.x, 5.5, "at the pace he had")
	# The further on, the nearer the road.
	check_less(SimPassModel.carried(p, 0.9).z, at.z, "and the longer he comes the nearer it he is")


func _a_man_settling_on_his_spot_is_not_carried_past_it() -> void:
	var along := Vector3(1.0, 0.0, 0.0)
	var spot := along * 1.0
	var p := _runner(Vector3.ZERO, along, 3.0, spot)
	var at := SimPassModel.carried(p, 0.8)
	check_less(at.x, 1.5, "a man a metre from his spot stops on it; his velocity had him 2.4 m on")
	check_less(SimPassModel._carry_vel.length(), 1.0, "and is all but stood there")
	# A man asked for a velocity by something other than his target is held to it.
	var asked := _runner(Vector3.ZERO, along, 3.0, spot)
	asked.desired_vel = Vector3(0.0, 0.0, 4.0)
	check_greater(SimPassModel.carried(asked, 0.8).z, 0.5, "a man asked for a velocity his target does not ask goes the way he is asked")


func _the_forecast_is_the_bodys_own() -> void:
	var cases := [
		["turning in for the ball", Vector3(8.0, 0.0, 2.5), Vector3(-1.0, 0.0, 0.0), 6.0, Vector3.ZERO],
		["settling on his spot", Vector3.ZERO, Vector3(1.0, 0.0, 0.0), 3.0, Vector3(1.0, 0.0, 0.0)],
		["off the mark", Vector3.ZERO, Vector3(1.0, 0.0, 0.0), 0.0, Vector3(20.0, 0.0, 0.0)],
		["turning back", Vector3.ZERO, Vector3(1.0, 0.0, 0.0), 5.0, Vector3(-10.0, 0.0, 3.0)],
	]
	for c in cases:
		var p := _runner(c[1], c[2], c[3], c[4])
		if float(c[3]) == 0.0:
			p.vel = Vector3.ZERO
		for seconds: float in [0.3, 0.6]:
			var q := _runner(c[1], c[2], c[3], c[4])
			if float(c[3]) == 0.0:
				q.vel = Vector3.ZERO
			var said := SimPassModel.carried(p, seconds)
			var going := SimPassModel._carry_vel
			for _i in int(round(seconds / SimConsts.DT)):
				q.steer_to(q.move_target, q.move_speed_cap, q.move_deadband, q.move_arrive)
				q.locomote(SimConsts.DT)
			check_less(SimConsts.horizontal_length(said - q.pos), 0.2,
				"%s, %.1f s on: he is carried to where his body takes him" % [c[0], seconds])
			check_less(SimConsts.horizontal_length(going - q.vel), 0.8,
				"%s, %.1f s on: at the velocity it has" % [c[0], seconds])


func _a_man_not_on_his_feet_keeps_the_velocity_he_has() -> void:
	var p := _runner(Vector3(8.0, 0.0, 2.5), Vector3(-1.0, 0.0, 0.0), 6.0, Vector3.ZERO)
	p.commit_ticks = 10
	check_equal(SimPassModel.carried(p, 0.5), Vector3(5.0, 0.0, 2.5), "a man thrown into a move goes where it throws him")
	p.commit_ticks = 0
	p.recovery_ticks = 10
	check_equal(SimPassModel.carried(p, 0.5), Vector3(5.0, 0.0, 2.5), "and a man getting up is not steering")


func _the_presser_up_the_balls_road_is_read_where_his_run_has_him() -> void:
	var s := TestPressed.new()._stage()
	if s.is_empty():
		return
	var ctx: SimContext = s[0]
	var holder: SimPlayer = s[1]
	var man: SimPlayer = s[3]
	var from := ctx.ball.ground_pos()
	var dir := Vector3(0.0, 0.0, 1.0)
	var length := 20.0
	var windup := 0.3
	var speed := 18.0
	# Seven metres up the ball's road and 2.3 m off it, running back down it at
	# the ball: when the ball goes by he is a leg from it.
	man.recovery_ticks = 0
	man.commit_ticks = 0
	man.pos = from + dir * 7.0 + Vector3(2.3, 0.0, 0.0)
	man.vel = -dir * 6.0
	man.facing = atan2(-dir.z, -dir.x)
	man.move_target = from
	man.move_speed_cap = INF
	man.move_arrive = 0.0
	man.move_target_vel = Vector3.ZERO
	man.steer_to(man.move_target, man.move_speed_cap, man.move_deadband, man.move_arrive)
	SimPerception.update(ctx)
	var keep := SimPassModel.lane_steered
	SimPassModel.lane_steered = false
	SimPassModel.cut_chance(ctx, holder, man, SimPassModel.carried(man, windup), from, dir, length, length, 1.2,
		0.0, speed, 0.0, windup)
	var on_his_velocity := SimPassModel._cut_margin
	SimPassModel.lane_steered = true
	var cut := SimPassModel.cut_chance(ctx, holder, man, SimPassModel.carried(man, windup), from, dir, length,
		length, 1.2, 0.0, speed, 0.0, windup)
	check_greater(SimPassModel._cut_margin, on_his_velocity + 0.15,
		"a presser running at the ball up its road is nearer it, and going its way, when he can first go for it")
	check_greater(cut, 0.02, "and is charged for it")
	# The same man running the same way for a spot beyond the passer and wide
	# of him is on the run his velocity says, and is read as he was.
	man.move_target = from - dir * 30.0 + Vector3(2.3, 0.0, 0.0)
	man.steer_to(man.move_target, 6.0, man.move_deadband, man.move_arrive)
	man.move_speed_cap = 6.0
	SimPassModel.cut_chance(ctx, holder, man, SimPassModel.carried(man, windup), from, dir, length, length, 1.2,
		0.0, speed, 0.0, windup)
	check_near(SimPassModel._cut_margin, on_his_velocity, 0.03, "a man running by on his own line is read on it")
	SimPassModel.lane_steered = keep
