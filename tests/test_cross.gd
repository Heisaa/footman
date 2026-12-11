class_name TestCross
extends SimTestCase
## Cross delivery and pricing (`SimPassOptions.cross_priced`): the mechanisms,
## not the match rates.
##
## - `_rising_survival` at `CROSS_ARRIVE` solves the real climb so a whipped
##   cross clears body height while pricing close blockers via `SimDuel.block_chance`.
## - `_drop_survival` at `CROSS_ARRIVE` prices simultaneous arrival as one
##   aerial duel rather than an auto-loss to an early-waiting defender, while
##   still charging a late runner.
## - `SimAerial.header_xg` and `_head` price and strike glancing box headers
##   off the forehead (`SimAerial.off_the_forehead`) with zero foot wind-up.
## - `SimExecution.cross_plant_arc` wraps a deep cross when the hips already
##   face the box, avoiding the walk-around cliff.
## - `SimPossessionValue.turnover_stretch(..., after)` discounts counterpress
##   recovery by the cross's flight time.


func run() -> void:
	var keep := SimPassOptions.cross_priced
	SimPassOptions.cross_priced = true
	_rising_survival_clears_body_and_prices_blocker()
	_drop_survival_prices_simultaneous_arrival_as_aerial_duel()
	_header_xg_and_head_at_goal_arc()
	_cross_plant_arc_wraps_when_facing_box()
	_add_crosses_keeps_whipped_delivery()
	_turnover_stretch_discounts_flight()
	_aerial_box_receiver_opens_toward_goal()
	SimPassOptions.cross_priced = keep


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


static func _clear_pitch(ctx: SimContext, team: int, keep_ids: Array[int]) -> void:
	var dir := ctx.pitch.attack_dir(team)
	for p in ctx.players:
		if not p.on_pitch or p.id in keep_ids:
			continue
		p.vel = Vector3.ZERO
		p.recovery_ticks = 0
		p.commit_ticks = 0
		if p.is_keeper:
			var gx := (ctx.pitch.half_length - 1.5) * (dir if p.team != team else -dir)
			p.pos = Vector3(gx, 0.0, 0.0)
		else:
			p.pos = Vector3(-40.0 * dir, 0.0, -30.0 if p.id % 2 == 0 else 30.0)


func _rising_survival_clears_body_and_prices_blocker() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var crosser := ctx.players[ctx.teammate_ids(team)[1]]
	var blocker := ctx.players[ctx.opponent_ids(team)[1]]
	_clear_pitch(ctx, team, [crosser.id, blocker.id])
	var from := Vector3(34.0 * dir, SimConsts.BALL_RADIUS, 24.0)
	var to := Vector3(42.0 * dir, 0.0, 0.0)
	var line := SimConsts.horizontal(to - from)
	var dist := line.length()
	var line_dir := line / dist
	crosser.pos = from - line_dir * 0.4
	crosser.vel = Vector3.ZERO
	crosser.facing = atan2(line_dir.z, line_dir.x)
	ctx.ball.reset(from)
	ctx.ball.last_touch_player = crosser.id
	ctx.ball.last_touch_team = team
	# Clear lane: whipped cross arrives at head height (1.9 m) rather than ground.
	blocker.pos = Vector3(-35.0 * dir, 0.0, 0.0)
	blocker.vel = Vector3.ZERO
	var whipped := SimStrikeModel.cross_flight(dist)
	var hung := SimStrikeModel.cross_hang(dist)
	var clear_cross := SimPassModel._rising_survival(ctx, crosser, to, whipped, 0.35, SimStrikeModel.CROSS_ARRIVE)
	check_greater(clear_cross, 0.95, "an open whipped cross clears the rising check")
	# Put a defender 3.2 m straight in front of the crosser: whipped hits his
	# jump/block, while a hung cross climbs over him.
	blocker.pos = from + line_dir * 3.2
	blocker.facing = atan2(-line_dir.z, -line_dir.x)
	SimPerception.look_round(ctx)
	var blocked_whipped := SimPassModel._rising_survival(ctx, crosser, to, whipped, 0.35, SimStrikeModel.CROSS_ARRIVE)
	var clipped_hung := SimPassModel._rising_survival(ctx, crosser, to, hung, 0.35, SimStrikeModel.CROSS_ARRIVE)
	check_less(blocked_whipped, 0.5, "a close defender directly in front blocks a flat whipped cross")
	check_greater(clipped_hung, blocked_whipped + 0.15, "a higher clipped cross climbs over the same close defender")


func _drop_survival_prices_simultaneous_arrival_as_aerial_duel() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var crosser := ctx.players[ctx.teammate_ids(team)[1]]
	var runner := ctx.players[ctx.teammate_ids(team)[2]]
	var defender := ctx.players[ctx.opponent_ids(team)[1]]
	_clear_pitch(ctx, team, [crosser.id, runner.id, defender.id])
	var from := Vector3(32.0 * dir, SimConsts.BALL_RADIUS, 24.0)
	var to := Vector3(42.0 * dir, 0.0, 0.0)
	var flight := 1.4
	crosser.pos = from
	crosser.vel = Vector3.ZERO
	ctx.ball.reset(from)
	# Match what the duel in the air weighs (`SimDuel.air_weight`) so an even
	# aerial duel reads ~0.5.
	for p in [runner, defender]:
		p.attrs.heading = 0.65
		p.attrs.jumping = 0.65
		p.attrs.strength = 0.6
		p.attrs.aggression = 0.6
		p.height = SimPlayer.HEIGHT_MEAN
	defender.pos = to
	defender.vel = Vector3.ZERO
	# Runner arrives on time (~1.05 s for a 1.4 s flight) while defender waits
	# early on the spot (~0.15 s reaction): simultaneous arrival when the ball
	# drops, NOT a waiting-early auto-loss.
	runner.pos = to + Vector3(-7.0 * dir, 0.0, 0.0)
	runner.vel = Vector3(6.0 * dir, 0.0, 0.0)
	runner.facing = 0.0 if dir > 0.0 else PI
	var even_cross := SimPassModel._drop_survival(ctx, crosser, to, flight, 0.35, runner, SimStrikeModel.CROSS_ARRIVE)
	var old_model := SimPassModel._drop_survival(ctx, crosser, to, flight, 0.35, runner, 0.0)
	check_between(even_cross, 0.35, 0.65,
		"simultaneous arrival under a cross is priced as an aerial duel, not a waiting-early auto-loss")
	check_greater(even_cross, old_model + 0.15,
		"cross drop survival fixes the waiting-early auto-loss on an equal-time arrival")
	# Runner 16 m away (late): defender wins it cleanly.
	runner.pos = to + Vector3(-16.0 * dir, 0.0, 0.0)
	runner.vel = Vector3.ZERO
	var late_cross := SimPassModel._drop_survival(ctx, crosser, to, flight, 0.35, runner, SimStrikeModel.CROSS_ARRIVE)
	check_less(late_cross, 0.15, "a late runner still loses cleanly to the defender under the drop")


func _header_xg_and_head_at_goal_arc() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var attacker := ctx.players[ctx.teammate_ids(team)[1]]
	_clear_pitch(ctx, team, [attacker.id])
	var goal := ctx.pitch.target_goal(team)
	var spot := Vector3(goal.x - 8.5 * dir, SimStrikeModel.CROSS_ARRIVE, 1.5)
	attacker.pos = Vector3(spot.x, 0.0, spot.z)
	attacker.vel = Vector3.ZERO
	attacker.attrs.heading = 0.65
	attacker.attrs.jumping = 0.65
	# Glancing angle (~75 deg off the line to goal): positive xG and heads at goal.
	var to_goal := SimConsts.horizontal(goal - attacker.pos)
	var goal_ang := atan2(to_goal.z, to_goal.x)
	attacker.facing = goal_ang + deg_to_rad(75.0)
	var xg := SimAerial.header_xg_best(ctx, attacker, spot, 16.0, 0.0, NAN, Vector3(0.0, -2.0, -16.0))
	check_greater(xg, SimAerial.HEADER_SHOT_FLOOR + 0.05,
		"a glancing box header 8.5 m out prices above the header shot floor")
	var keep_noise := SimStrikeModel.noise_scale
	SimStrikeModel.noise_scale = 0.0
	ctx.ball.reset(spot)
	ctx.ball.vel = Vector3(0.0, -2.0, -14.0)
	var before_shots: int = ctx.telemetry.events.size()
	SimAerial._head(ctx, attacker)
	var shot_logged := false
	for i in range(before_shots, ctx.telemetry.events.size()):
		if int(ctx.telemetry.events[i]["ev"]) == SimTelemetry.Ev.SHOT:
			shot_logged = true
	check(shot_logged, "opened to the cross, an attacker meeting it heads at goal off his forehead")
	check_greater(ctx.ball.vel.x * dir, 4.0, "the header drives toward the target goal")
	# Facing 140 deg away from goal: the push at goal is behind his ear
	# (`SimAerial.off_the_forehead`), and he does not head backward at it.
	attacker.facing = goal_ang + deg_to_rad(140.0)
	ctx.ball.reset(spot)
	ctx.ball.vel = Vector3(0.0, -2.0, -14.0)
	before_shots = ctx.telemetry.events.size()
	SimAerial._head(ctx, attacker)
	var back_shot := false
	for i in range(before_shots, ctx.telemetry.events.size()):
		if int(ctx.telemetry.events[i]["ev"]) == SimTelemetry.Ev.SHOT:
			back_shot = true
	check(not back_shot, "an attacker facing away does not attempt a backwards header at goal")
	SimStrikeModel.noise_scale = keep_noise


func _cross_plant_arc_wraps_when_facing_box() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var crosser := ctx.players[ctx.teammate_ids(team)[1]]
	_clear_pitch(ctx, team, [crosser.id])
	var to := Vector3(44.5 * dir, 0.0, 2.5)
	var from := Vector3(49.5 * dir, SimConsts.BALL_RADIUS, 27.0)
	var line := SimConsts.horizontal(to - from)
	# Ball is 0.6 m downfield of crosser (~102 deg between to_ball and cross line),
	# while crosser's hips are already turned toward the box (18 deg off line).
	crosser.pos = Vector3(from.x - 0.6 * dir, 0.0, from.z)
	crosser.vel = Vector3.ZERO
	crosser.facing = atan2(line.z, line.x) + deg_to_rad(18.0)
	ctx.ball.reset(from)
	var c := {
		"action": SimDecision.Action.CROSS,
		"point": to,
		"flight": 1.3,
		"target": ctx.teammate_ids(team)[2],
		"first_time": false,
	}
	check_near(SimExecution.cross_plant_arc(crosser, line), SimExecution.CROSS_PLANT_ARC, 1e-4,
		"facing the box uses CROSS_PLANT_ARC for a deep wrap-around cross")
	var wu_on := SimExecution.windup_of(ctx, crosser, c)
	SimPassOptions.cross_priced = false
	var wu_off := SimExecution.windup_of(ctx, crosser, c)
	SimPassOptions.cross_priced = true
	check_less(wu_on, wu_off - 0.25, "wrap-around plant avoids the walk-around cliff on a deep cross")
	# Turning his back to the box falls back to PLANT_ARC.
	crosser.facing = atan2(-line.z, -line.x)
	check_near(SimExecution.cross_plant_arc(crosser, line), SimExecution.PLANT_ARC, 1e-4,
		"facing away from the box keeps standard PLANT_ARC")


func _add_crosses_keeps_whipped_delivery() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var crosser: SimPlayer = null
	var runner: SimPlayer = null
	for pid in ctx.teammate_ids(team):
		var p := ctx.players[pid]
		if p.is_keeper or not p.on_pitch:
			continue
		if runner == null and SimRole.is_attacking(p.role):
			runner = p
		elif crosser == null:
			crosser = p
	var back := ctx.players[ctx.opponent_ids(team)[1]]
	_clear_pitch(ctx, team, [crosser.id, runner.id, back.id])
	var from := Vector3(34.0 * dir, SimConsts.BALL_RADIUS, 25.0)
	var targets := SimOfferPoints.box_targets(ctx, team, from)
	var near_post: Vector3 = targets[0]
	crosser.pos = from + Vector3(-0.4 * dir, 0.0, 0.0)
	crosser.vel = Vector3.ZERO
	crosser.facing = atan2(near_post.z - from.z, near_post.x - from.x)
	ctx.ball.reset(from)
	ctx.ball.last_touch_player = crosser.id
	ctx.ball.last_touch_team = team
	# Keep runner onside via a back sitting near the far post, out of the near-post duel.
	back.pos = targets[2] + Vector3(1.0 * dir, 0.0, 0.0)
	back.vel = Vector3.ZERO
	# Runner attacking the near post from 9 m out, already moving in.
	runner.pos = near_post + Vector3(-9.0 * dir, 0.0, 0.0)
	runner.vel = Vector3(6.0 * dir, 0.0, 0.0)
	runner.facing = 0.0 if dir > 0.0 else PI
	ctx.box_claim_tick[team] = -1
	SimPerception.look_round(ctx)
	ctx.update_pressure()
	SimDecision.candidates.clear()
	SimPassOptions.add_crosses(ctx, crosser, false)
	check_equal(SimDecision.candidates.size(), 1, "add_crosses emits the single best cross candidate")
	if SimDecision.candidates.size() == 1:
		var c: Dictionary = SimDecision.candidates[0]
		check_equal(int(c["action"]), SimDecision.Action.CROSS, "emitted candidate is a CROSS")
		check_equal(int(c["target"]), runner.id, "targets the attacking box runner")
		check_near(float(c.get("seconds", -1.0)), float(c["flight"]), 1e-5,
			"carries flight as seconds for time discounting")
		var hung := SimStrikeModel.cross_hang(SimConsts.horizontal_length(near_post - from))
		check_less(float(c["flight"]), hung - 0.15,
			"keeps a faster whipped/fitted delivery alive instead of forcing a hung floater")


func _turnover_stretch_discounts_flight() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var runner := ctx.players[ctx.teammate_ids(team)[1]]
	_clear_pitch(ctx, team, [runner.id])
	var target := Vector3(44.0 * dir, 0.0, 0.0)
	runner.pos = target + Vector3(-13.0 * dir, 0.0, 0.0)
	runner.vel = Vector3.ZERO
	var now_s := SimPossessionValue.turnover_stretch(ctx, team, target, 0.0)
	var after_s := SimPossessionValue.turnover_stretch(ctx, team, target, 1.4)
	check_greater(now_s, 1.1, "evaluating at t=0 sees the team stretched far from the box landing")
	check_less(after_s, now_s - 0.1, "discounting by cross flight lowers stretch as runners arrive")


func _aerial_box_receiver_opens_toward_goal() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var crosser := ctx.players[ctx.teammate_ids(team)[1]]
	var striker := ctx.players[ctx.teammate_ids(team)[2]]
	_clear_pitch(ctx, team, [crosser.id, striker.id])
	var spot := ctx.pitch.penalty_spot(SimConsts.other_team(team))
	striker.pos = spot
	striker.look_target = Vector3.INF
	ctx.ball.reset(Vector3(34.0 * dir, 3.0, 22.0))
	ctx.ball.last_touch_team = team
	ctx.ball.last_touch_player = crosser.id
	ctx.ball.intended_target = -1
	ctx.chase_role[striker.id] = SimMovement.CHASE_PRIMARY
	SimMovement.orient_receiver(ctx, striker)
	check(not is_inf(striker.look_target.x),
		"an attacker meeting our own aerial cross opens his body even without intended_target")
	var look := SimConsts.horizontal(striker.look_target - striker.pos)
	check_greater(look.x * dir, 0.0, "the aerial receiver opens toward the target goal")

