class_name TestPressed
extends SimTestCase
## The man closing on the ball, priced as the contact rules meet him.
##
## A carry's touch with a man running onto the ball is his to contest
## (`SimCarryOptions.met_at_touch`), a carry is charged the press its next
## ball will meet (`SimDecision._carry_pressed`), a presser comes at the pace
## he closes at (`SimPassModel.press_cut`), and the marker of the man a
## ball is for pays no reaction in its lane.
## And the pick among what is left: a ball that cannot be drawn does not set
## the temperature the rest are drawn at (`SimDecision._sharpen_to_drawn`).


func run() -> void:
	_a_man_running_onto_the_ball_meets_the_touch()
	_a_ball_met_out_of_his_reach_is_taken_alone()
	_a_carry_is_charged_the_press_its_next_ball_meets()
	_a_presser_comes_at_the_pace_he_closes_at()
	_the_marker_goes_with_his_man()
	_a_ball_never_drawn_does_not_set_the_temperature()


## The holder on the ball in the middle, a teammate up the pitch, one of
## theirs to place, everybody else away.
func _stage() -> Array:
	var m := TestWindup._settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return []
	var holder := ctx.players[ctx.possession_player]
	var mate: SimPlayer = null
	for id in ctx.teammate_ids(holder.team):
		var q := ctx.players[id]
		if q.id != holder.id and not q.is_keeper and q.on_pitch:
			mate = q
			break
	var man: SimPlayer = null
	for id in ctx.opponent_ids(holder.team):
		var q := ctx.players[id]
		if not q.is_keeper and q.on_pitch:
			man = q
			break
	TestWindup._place(ctx, holder, mate, 0.0)
	return [ctx, holder, mate, man]


func _a_man_running_onto_the_ball_meets_the_touch() -> void:
	var s := _stage()
	if s.is_empty():
		return
	var ctx: SimContext = s[0]
	var holder: SimPlayer = s[1]
	var man: SimPlayer = s[3]
	var dir := ctx.pitch.attack_dir(holder.team)
	var ball := ctx.ball.ground_pos()
	# A touch square, the man coming straight at the ball from in front.
	var touch := Vector3(0.0, 0.0, 1.0)
	var from := Vector3(dir, 0.0, 0.0)
	man.recovery_ticks = 0
	man.pos = ball + from * 1.2
	man.vel = -from * 5.0
	man.facing = atan2(-from.z, -from.x)
	man.move_target = ball
	var when := 0.3
	var running := SimCarryOptions.met_at_touch(ctx, holder, man, touch, 1.5, when)
	check_greater(running, 0.5, "a man running onto the ball from 1.2 m has it in his reach as the touch is played")

	man.vel = Vector3.ZERO
	var standing := SimCarryOptions.met_at_touch(ctx, holder, man, touch, 1.5, when)
	check_less(standing, 0.1, "the same man standing does not")

	man.vel = -from * 5.0
	man.move_target = man.pos
	var pulls_up := SimCarryOptions.met_at_touch(ctx, holder, man, touch, 1.5, when)
	check_less(pulls_up, running, "a man coming to stand off him pulls up where he is going")

	man.move_target = ball
	man.pos = ball + from * 4.0
	check_less(SimCarryOptions.met_at_touch(ctx, holder, man, touch, 1.5, when), 0.05,
		"a man his reaction's run short of the ball is the race to the landing's")

	man.pos = ball + from * 1.2
	man.recovery_ticks = int(1.0 * SimConsts.TICK_HZ)
	check_equal(SimCarryOptions.met_at_touch(ctx, holder, man, touch, 1.5, when), 0.0,
		"a man getting up meets nothing")
	man.recovery_ticks = 0

	# The carry's price reads it, with the race to the landing, as one man:
	# running onto the ball from 1.2 m costs more than standing there.
	var prices := []
	for vel in [-from * 5.0, Vector3.ZERO]:
		man.vel = vel
		ctx.update_pressure()
		SimDecision.candidates.clear()
		SimCarryOptions.add_dribbles(ctx, holder, false, man, 0.0)
		var best := 0.0
		for c in SimDecision.candidates:
			if c.has("landing"):
				best = maxf(best, float(c["success"]))
		prices.append(best)
	SimDecision.candidates.clear()
	check_less(prices[0], prices[1], "the best carry on the list is worth less with him running onto it")


## The man who meets a ball that has left its carrier's reach has it with
## no contest (`SimCarryOptions.met_takes_alone`); one who meets it while the
## carrier is still on it has his share of the contest.
func _a_ball_met_out_of_his_reach_is_taken_alone() -> void:
	var s := _stage()
	if s.is_empty():
		return
	var ctx: SimContext = s[0]
	var holder: SimPlayer = s[1]
	var man: SimPlayer = s[3]
	var keep := SimCarryOptions.met_takes_alone
	var on := Vector3(ctx.pitch.attack_dir(holder.team), 0.0, 0.0)
	var ball := ctx.ball.ground_pos()
	man.recovery_ticks = 0
	# A touch three metres on from a run, a man standing two metres down its
	# road, facing him: the ball is at his feet with its carrier a stride and
	# more behind it.
	holder.vel = on * 5.0
	man.pos = ball + on * 2.0
	man.vel = Vector3.ZERO
	man.facing = atan2(-on.z, -on.x)
	man.move_target = man.pos
	SimCarryOptions.met_takes_alone = true
	var met := SimCarryOptions.met_at_touch(ctx, holder, man, on, 3.0, 1.2)
	var share := SimCarryOptions.met_share(ctx, holder, man)
	var alone := SimCarryOptions.met_first(ctx, holder, man, on, 3.0, 1.2)
	check_greater(met, 0.5, "a ball knocked past a man's feet is met")
	check(SimCarryOptions._met_alone, "and its carrier is not in reach of it when it is")
	check_less(share, 0.9, "the contest would have left the carrier a share")
	check_near(alone, met, 1e-9, "met out of its carrier's reach, it is the man's outright")
	SimCarryOptions.met_takes_alone = false
	check_near(SimCarryOptions.met_first(ctx, holder, man, on, 3.0, 1.2), met * share, 1e-9,
		"off, every meeting is charged the contest's share")
	# The same man running onto a touch that stays under a standing carrier's
	# foot: both are on the ball, and it is a contest.
	SimCarryOptions.met_takes_alone = true
	holder.vel = Vector3.ZERO
	man.pos = ball + on * 1.2
	man.vel = -on * 5.0
	man.move_target = ball
	var under := SimCarryOptions.met_at_touch(ctx, holder, man, Vector3(0.0, 0.0, 1.0), 0.5, 0.3)
	var contested := SimCarryOptions.met_first(ctx, holder, man, Vector3(0.0, 0.0, 1.0), 0.5, 0.3)
	check_greater(under, 0.5, "a man running onto a ball under its carrier's foot meets it")
	check(not SimCarryOptions._met_alone, "with its carrier still on it")
	check_near(contested, under * SimCarryOptions.met_share(ctx, holder, man), 1e-9,
		"and has his share of the contest, no more")
	SimCarryOptions.met_takes_alone = keep


func _a_carry_is_charged_the_press_its_next_ball_meets() -> void:
	var s := _stage()
	if s.is_empty():
		return
	var ctx: SimContext = s[0]
	var holder: SimPlayer = s[1]
	var man: SimPlayer = s[3]
	var dir := ctx.pitch.attack_dir(holder.team)
	var ball := ctx.ball.ground_pos()
	var from := Vector3(dir, 0.0, 0.0)
	var landing := ball + Vector3(0.0, 0.0, 1.5)
	var c := {"action": SimDecision.Action.DRIBBLE, "landing": landing, "end": ball + Vector3(0.0, 0.0, 4.5),
		"when": 0.25}
	man.recovery_ticks = 0
	man.pos = ball + from * 2.5
	man.facing = atan2(-from.z, -from.x)
	man.vel = SimConsts.horizontal(landing - man.pos).normalized() * 5.0
	var closing := SimDecision._carry_pressed(ctx, holder, c)
	man.vel = Vector3.ZERO
	var standing := SimDecision._carry_pressed(ctx, holder, c)
	check_greater(closing, standing + 0.05, "a man closing on where the touch leaves him is on him before the next ball is away")

	man.vel = SimConsts.horizontal(landing - man.pos).normalized() * 5.0
	man.pos = ball + from * 12.0
	check_less(SimDecision._carry_pressed(ctx, holder, c), 0.02, "from 12 m he is not")

	man.pos = ball + from * 2.5
	check_near(SimDecision.onward_loss(ctx, holder, c), clampf(closing * SimDecision.onward_scale, 0.0, 0.9), 1e-5,
		"and that is the carry's onward loss")


func _a_presser_comes_at_the_pace_he_closes_at() -> void:
	var s := _stage()
	if s.is_empty():
		return
	var ctx: SimContext = s[0]
	var holder: SimPlayer = s[1]
	var man: SimPlayer = s[3]
	var dir := ctx.pitch.attack_dir(holder.team)
	var ball := ctx.ball.ground_pos()
	var from := Vector3(dir, 0.0, 0.0)
	man.recovery_ticks = 0
	man.commit_ticks = 0
	man.pos = ball + from * 3.0
	man.vel = -from * 2.5
	var windup := 0.3
	var there := (3.0 - SimConsts.CONTROL_RANGE) / 2.5
	check_near(SimPassModel.press_cut(man, ball, windup, 0.9),
		0.9 / (1.0 + exp(-(windup - there) / SimPassModel.PRESS_WIDTH)), 1e-5,
		"a man closing at 2.5 m/s is within reach when that pace gets him there")
	var carried := SimPassModel.press_cut(man, ball, windup, 0.9)
	var with_challenge := SimPassModel.press_cut(man, ball, windup, 0.9, ctx, holder)
	check_near(with_challenge, 1.0 - (1.0 - carried) * (1.0 - SimDuel.take_chance(ctx, holder, man, windup)), 1e-5,
		"and his challenge on the man while he winds up is the contact rules' own")


func _the_marker_goes_with_his_man() -> void:
	var s := _stage()
	if s.is_empty():
		return
	var ctx: SimContext = s[0]
	var holder: SimPlayer = s[1]
	var mate: SimPlayer = s[2]
	var man: SimPlayer = s[3]
	var ball := ctx.ball.ground_pos()
	mate.pos = ball + Vector3(ctx.pitch.attack_dir(holder.team) * 22.0, 0.0, 0.0)
	var line := SimConsts.horizontal(mate.pos - ball)
	var length := line.length()
	var along := line / length
	var side := Vector3(-along.z, 0.0, along.x)
	# Their man 4 m short of ours and 6 m to the side of the ball's road.
	man.recovery_ticks = 0
	man.vel = Vector3.ZERO
	man.errand = SimMovement.Errand.MARK
	var travel := SimDecision._pass_travel(ctx, length, holder.team)
	var speed := ctx.ballistics.ground_pass_speed(length, SimPassModel.arrival_pace(ctx, length, holder.team), ctx.env)
	man.pos = ball + along * (length - 4.0) + side * 6.0
	var keep_for := SimPassModel.lane_for
	var lanes := {}
	for marks in [mate.id, holder.id]:
		man.marking_target = marks
		SimPassModel.lane_for = mate.id
		lanes[marks] = SimPassModel.lane_survival(ctx, holder, ball, mate.pos, travel, 0.0, -1, 0.0, speed, 0.0, 0.2)
	SimPassModel.lane_for = keep_for
	check_less(lanes[mate.id], lanes[holder.id],
		"the man marking the man the ball is for is in its lane without a reaction")


func _a_ball_never_drawn_does_not_set_the_temperature() -> void:
	var p := make_player()
	var three := PackedFloat32Array([0.03, 0.02, 0.0])
	var alone := PackedFloat32Array()
	SimDecision._softmax_weights(p, three, alone)

	SimDecision.candidates.clear()
	for i in 4:
		SimDecision.candidates.append({})
	SimDecision._scores = PackedFloat32Array([0.03, 0.02, 0.0, -0.3])
	SimDecision._weights = PackedFloat32Array()
	var shape := SimDecision._softmax_weights(p, SimDecision._scores, SimDecision._weights)
	check_greater(SimDecision._weights[1], alone[1] + 0.05,
		"a hopeless ball on the list flattens the pick among the rest")
	# Under the floor, it is not drawn.
	SimDecision._weights[3] = 0.0
	var own := SimDecision._sharpen_to_drawn(shape.x, shape.y)
	check_less(own, shape.x, "out of the draw, it is out of the temperature")
	check_near(SimDecision._weights[1], alone[1], 1e-5, "and the rest are picked as if it were not there")
	check_near(SimDecision._weights[2], alone[2], 1e-5, "all of them")
	check_equal(SimDecision._weights[3], 0.0, "and it stays undrawn")
	SimDecision.candidates.clear()
