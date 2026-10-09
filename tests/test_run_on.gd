class_name TestRunOn
extends SimTestCase
## A ball into space that the receiver is late to runs on (`SimPassModel.run_on`):
## the mechanism, not the calibration it was built for.
##
## On time, the arrival is the contest at the point and nothing else. Late, it
## is the contest where the ball has rolled to, so a defender standing past the
## point costs a late ball and not an on-time one.


func run() -> void:
	_late_ball_is_priced_where_it_runs_to()
	_the_runner_is_met_where_he_will_be()


static func _settled_match() -> SimMatch:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	for i in 600:
		m.tick()
		if m.ctx.in_play and m.ctx.possession_player >= 0:
			break
	return m


## The passer on the ball at halfway, the ball's point 15 m ahead of him, the
## receiver `short` metres short of it, one of theirs `beyond` metres past it
## on the line (or out of the way when negative), everybody else far off.
static func _place(ctx: SimContext, passer: SimPlayer, receiver: SimPlayer, defender: SimPlayer,
		short: float, beyond: float) -> Vector3:
	var dir := ctx.pitch.attack_dir(passer.team)
	var from := Vector3(0.0, 0.0, 0.0)
	var to := from + Vector3(15.0 * dir, 0.0, 0.0)
	ctx.ball.reset(Vector3(from.x, SimConsts.BALL_RADIUS, from.z))
	ctx.ball.last_touch_player = passer.id
	ctx.ball.last_touch_team = passer.team
	var far_z := ctx.pitch.half_width - 2.0
	for p in ctx.players:
		if not p.on_pitch:
			continue
		p.vel = Vector3.ZERO
		p.recovery_ticks = 0
		if p.id == passer.id:
			p.pos = from + Vector3(-0.4 * dir, 0.0, 0.0)
		elif p.id == receiver.id:
			p.pos = to - Vector3(short * dir, 0.0, 0.0)
		elif p.id == defender.id and beyond >= 0.0:
			p.pos = to + Vector3(beyond * dir, 0.0, 0.0)
		elif p.is_keeper:
			p.pos = Vector3((ctx.pitch.half_length - 1.0) * (dir if p.team != passer.team else -dir), 0.0, 0.0)
		else:
			p.pos = Vector3(-30.0 * dir, 0.0, far_z if p.id % 2 == 0 else -far_z)
	ctx.update_pressure()
	ctx.update_possession()
	return to


func _late_ball_is_priced_where_it_runs_to() -> void:
	var m := _settled_match()
	var ctx := m.ctx
	check(ctx.possession_player >= 0, "the match reached a holder")
	if ctx.possession_player < 0:
		return
	var passer := ctx.players[ctx.possession_player]
	var receiver: SimPlayer = null
	for id in ctx.teammate_ids(passer.team):
		var q := ctx.players[id]
		if q.id != passer.id and not q.is_keeper and q.on_pitch:
			receiver = q
			break
	var defender: SimPlayer = null
	for id in ctx.teammate_ids(SimConsts.other_team(passer.team)):
		var q := ctx.players[id]
		if not q.is_keeper and q.on_pitch:
			defender = q
			break
	var from := Vector3.ZERO
	var at_point := 0.9
	# A second's flight, which a man on the spot beats and a man twelve metres
	# off does not.
	var ball_time := 1.0

	var to := _place(ctx, passer, receiver, defender, 0.0, 4.0)
	var on_time := SimPassModel.run_on(ctx, passer, from, to, ball_time, receiver, at_point)
	check_near(on_time, at_point, 0.02, "a man on the point meets it, whoever is past it")

	to = _place(ctx, passer, receiver, defender, 12.0, -1.0)
	var late_clear := SimPassModel.run_on(ctx, passer, from, to, ball_time, receiver, at_point)
	to = _place(ctx, passer, receiver, defender, 12.0, 4.0)
	var late_met := SimPassModel.run_on(ctx, passer, from, to, ball_time, receiver, at_point)
	check_less(late_met, late_clear - 0.1, "a defender where a late ball runs to takes it")
	check_less(late_met, at_point - 0.1, "a late ball is not priced at the point it never stopped at")


## A ball in behind is aimed where the runner meets it: he runs through the
## wind-up as well as the flight, so a set strike is led further than a
## first-time one; and a lofted ball over the top leads him past the end of his
## run, where a ball to feet stops at it.
func _the_runner_is_met_where_he_will_be() -> void:
	var m := _settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return
	var passer := ctx.players[ctx.possession_player]
	var runner: SimPlayer = null
	for id in ctx.teammate_ids(passer.team):
		var q := ctx.players[id]
		if q.id != passer.id and not q.is_keeper and q.on_pitch:
			runner = q
			break
	var dir := ctx.pitch.attack_dir(passer.team)
	_place(ctx, passer, runner, runner, 18.0, -1.0)
	runner.vel = Vector3(6.0 * dir, 0.0, 0.0)
	var from := Vector3.ZERO
	var going := runner.pos + Vector3(8.0 * dir, 0.0, 0.0)
	var tac := ctx.tactics(passer.team)
	var set_aim := SimPassModel.behind_aim(ctx, passer, runner, from, runner.pos, going, tac, false)
	var first_aim := SimPassModel.behind_aim(ctx, passer, runner, from, runner.pos, going, tac, true)
	check_greater((set_aim.x - first_aim.x) * dir, 0.5, "a set strike's wind-up is a stride more of his run")

	SimOffBall.plant(ctx, runner, SimOffBall.BEHIND, going, 3.0)
	var capped := SimPassModel.lead_point(ctx, runner, runner.pos, 2.5)
	var runs_on := SimPassModel.lead_point(ctx, runner, runner.pos, 2.5, true)
	check_near((capped.x - going.x) * dir, 0.0, 0.05, "a ball to feet stops where his run does")
	check_greater((runs_on.x - going.x) * dir, 2.0, "a ball over the top leads him past it")
