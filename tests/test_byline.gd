class_name TestByline
extends SimTestCase
## Pull-back and byline approach (`SimPassOptions.byline_priced`): the
## mechanisms, not match rates.
##
## - `SimExecution.pullback_plant_arc` wraps a byline cut-back when the passer's
##   hips already face inside, avoiding the 0.8 s walk-around cliff.
## - `SimShotOptions.expected_goals` charges only `windup` (not pass `delay`)
##   to `SimDuel.block_chance` on a first-time future strike, while keeping
##   `standing_block` for bodies on the ray.
## - `SimPassOptions.add_pullback` ranks open shooting-pocket cut-backs (regular
##   and driven), floors `gain` at `xt * focus`, and ignores wide touchline mates.
## - `SimCarryOptions` uses stride-capped touch length in `in_play_odds` and
##   credits forward byline carries (not retreats) in `_carry_delivery_gain`.


func run() -> void:
	var keep := SimPassOptions.byline_priced
	SimPassOptions.byline_priced = true
	_pullback_plant_arc_wraps_cutback_from_byline()
	_first_time_future_shot_does_not_charge_delay_as_backlift()
	_add_pullback_ranks_open_cutback_and_floors_gain()
	_in_play_odds_uses_stride_room_not_uncapped_wanted()
	_carry_delivery_gain_credits_forward_byline_not_retreat()
	SimPassOptions.byline_priced = keep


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


func _pullback_plant_arc_wraps_cutback_from_byline() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var winger := ctx.players[ctx.teammate_ids(team)[1]]
	var mate := ctx.players[ctx.teammate_ids(team)[2]]
	_clear_pitch(ctx, team, [winger.id, mate.id])
	var from := Vector3(50.6 * dir, SimConsts.BALL_RADIUS, 18.0)
	var to := Vector3(39.0 * dir, 0.0, 7.0)
	var line := SimConsts.horizontal(to - from)
	# Ball is 0.6 m downfield of winger (~138 deg between to_ball and cut-back),
	# while winger's hips are already angled inward toward the box.
	winger.pos = Vector3(50.0 * dir, 0.0, 18.0)
	winger.vel = Vector3.ZERO
	winger.facing = atan2(line.z, line.x) + deg_to_rad(30.0)
	ctx.ball.reset(from)
	var c := {
		"action": SimDecision.Action.GROUND_PASS,
		"point": to,
		"target": mate.id,
		"first_time": false,
		"pullback": true,
	}
	check_near(SimExecution.pullback_plant_arc(winger, line), SimExecution.PULLBACK_PLANT_ARC, 1e-4,
		"facing inside uses PULLBACK_PLANT_ARC for a byline cut-back")
	var wu_on := SimExecution.windup_of(ctx, winger, c)
	SimPassOptions.byline_priced = false
	var wu_off := SimExecution.windup_of(ctx, winger, c)
	SimPassOptions.byline_priced = true
	check_less(wu_on, wu_off - 0.25, "wrap-around pull-back avoids the walk-around cliff")
	winger.facing = atan2(-line.z, -line.x)
	check_near(SimExecution.pullback_plant_arc(winger, line), SimExecution.PLANT_ARC, 1e-4,
		"facing away from the cut-back keeps standard PLANT_ARC")


func _first_time_future_shot_does_not_charge_delay_as_backlift() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var striker := ctx.players[ctx.teammate_ids(team)[1]]
	var defender := ctx.players[ctx.opponent_ids(team)[1]]
	_clear_pitch(ctx, team, [striker.id, defender.id])
	var goal := ctx.pitch.target_goal(team)
	var at := Vector3(goal.x - 13.0 * dir, SimConsts.BALL_RADIUS, 0.0)
	var aim := Vector3(goal.x, 0.4, -(ctx.pitch.goal_half_width - 0.5))
	striker.pos = Vector3(at.x, 0.0, at.z)
	striker.vel = Vector3.ZERO
	striker.facing = 0.0 if dir > 0.0 else PI
	# Defender 4.5 m off the shot line, facing the striker: cannot dive-block a
	# first-time strike before the cut-back even arrives.
	defender.pos = Vector3(at.x + 2.5 * dir, 0.0, 4.5)
	defender.vel = Vector3.ZERO
	defender.facing = atan2(at.z - defender.pos.z, at.x - defender.pos.x)
	SimPerception.look_round(ctx)
	var xg_on := SimShotOptions.expected_goals(ctx, striker, at, aim, true, 1.6)
	SimPassOptions.byline_priced = false
	var xg_off := SimShotOptions.expected_goals(ctx, striker, at, aim, true, 1.6)
	SimPassOptions.byline_priced = true
	check_greater(xg_on, xg_off * 1.4,
		"first-time future strike does not grant pass delay as diving block backlift")
	# Put the defender squarely on the shot ray: standing_block still blocks it.
	var ray_dir := SimConsts.horizontal(aim - at).normalized()
	defender.pos = Vector3(at.x, 0.0, at.z) + ray_dir * 4.0
	var xg_blocked := SimShotOptions.expected_goals(ctx, striker, at, aim, true, 1.6)
	check_less(xg_blocked, xg_on * 0.4, "a body directly in the shot corridor still blocks the future strike")


func _add_pullback_ranks_open_cutback_and_floors_gain() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var winger := ctx.players[ctx.teammate_ids(team)[1]]
	var pocket := ctx.players[ctx.teammate_ids(team)[2]]
	var wide_mate := ctx.players[ctx.teammate_ids(team)[3]]
	var blocker := ctx.players[ctx.opponent_ids(team)[1]]
	_clear_pitch(ctx, team, [winger.id, pocket.id, wide_mate.id, blocker.id])
	var goal := ctx.pitch.target_goal(team)
	var from := Vector3((goal.x - 2.0) * dir, SimConsts.BALL_RADIUS, 18.0)
	winger.pos = Vector3((goal.x - 2.5) * dir, 0.0, 18.0)
	winger.vel = Vector3.ZERO
	winger.facing = atan2(-12.0, -10.0 * dir)
	ctx.ball.reset(from)
	ctx.ball.last_touch_player = winger.id
	ctx.ball.last_touch_team = team
	# Open teammate in the shooting pocket at the edge of the box; wide mate near touchline.
	pocket.pos = Vector3((goal.x - 16.0) * dir, 0.0, 5.5)
	pocket.vel = Vector3.ZERO
	pocket.facing = 0.0 if dir > 0.0 else PI
	wide_mate.pos = Vector3((goal.x - 13.0) * dir, 0.0, 18.5)
	wide_mate.vel = Vector3.ZERO
	# Blocker standing right in the central (11 m, 0) lane.
	blocker.pos = Vector3((goal.x - 6.0) * dir, 0.0, 9.0)
	blocker.vel = Vector3.ZERO
	SimPerception.look_round(ctx)
	ctx.update_pressure()
	SimDecision.candidates.clear()
	SimPassOptions.add_pullback(ctx, winger, false)
	check_equal(SimDecision.candidates.size(), 1, "add_pullback emits the single best cut-back candidate")
	if SimDecision.candidates.size() == 1:
		var c: Dictionary = SimDecision.candidates[0]
		check(bool(c.get("pullback", false)), "emitted candidate carries pullback flag")
		check_equal(int(c["target"]), pocket.id, "targets the open shooting-pocket teammate, not the wide touchline mate")
		var pt: Vector3 = c["point"]
		var floor_xt := ctx.value.xt_at(team, pt, ctx.pitch) * ctx.tactics(team).focus_at(pt.z, ctx.pitch)
		check_greater(float(c["gain"]) + 1e-5, floor_xt, "pull-back gain is floored at xt * focus")


func _in_play_odds_uses_stride_room_not_uncapped_wanted() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var winger := ctx.players[ctx.teammate_ids(team)[1]]
	_clear_pitch(ctx, team, [winger.id])
	winger.pos = Vector3(38.0 * dir, 0.0, 26.0)
	winger.vel = Vector3(3.0 * dir, 0.0, 0.0)
	winger.facing = 0.0 if dir > 0.0 else PI
	ctx.ball.reset(winger.pos + Vector3(0.6 * dir, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.last_touch_player = winger.id
	ctx.ball.last_touch_team = team
	ctx.update_pressure()
	SimCarryOptions.debug_parts = true
	SimDecision.candidates.clear()
	SimCarryOptions.add_dribbles(ctx, winger, false, null, 0.0)
	var on_play := -1.0
	for c in SimDecision.candidates:
		if int(c["action"]) == SimDecision.Action.DRIBBLE and (c["dir"] as Vector3).x * dir > 0.95:
			on_play = float(c["parts"]["in_play"])
			break
	SimPassOptions.byline_priced = false
	SimDecision.candidates.clear()
	SimCarryOptions.add_dribbles(ctx, winger, false, null, 0.0)
	var off_play := -1.0
	for c in SimDecision.candidates:
		if int(c["action"]) == SimDecision.Action.DRIBBLE and (c["dir"] as Vector3).x * dir > 0.95:
			off_play = float(c["parts"]["in_play"])
			break
	SimPassOptions.byline_priced = true
	SimCarryOptions.debug_parts = false
	check_greater(on_play, 0.95, "14.5 m from the byline, stride-capped in_play_odds stays near 1.0")
	check_greater(on_play, off_play + 0.15, "fixes the phantom out-of-bounds penalty from uncapped DRIBBLE_DISTANCE")


func _carry_delivery_gain_credits_forward_byline_not_retreat() -> void:
	var ctx := _settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var winger := ctx.players[ctx.teammate_ids(team)[1]]
	var striker := ctx.players[ctx.teammate_ids(team)[2]]
	_clear_pitch(ctx, team, [winger.id, striker.id])
	var goal := ctx.pitch.target_goal(team)
	winger.pos = Vector3(42.0 * dir, 0.0, 25.0)
	winger.vel = Vector3(3.0 * dir, 0.0, 0.0)
	ctx.ball.reset(winger.pos + Vector3(0.5 * dir, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.last_touch_player = winger.id
	ctx.ball.last_touch_team = team
	striker.pos = Vector3((goal.x - 11.5) * dir, 0.0, 5.0)
	striker.vel = Vector3.ZERO
	striker.facing = 0.0 if dir > 0.0 else PI
	var forward_gain := SimCarryOptions._carry_delivery_gain(ctx, winger, Vector3(48.0 * dir, 0.0, 20.0))
	var retreat_gain := SimCarryOptions._carry_delivery_gain(ctx, winger, Vector3(34.0 * dir, 0.0, 25.0))
	check_greater(forward_gain, 0.05, "carrying into byline pull-back ground earns real delivery value")
	check_near(retreat_gain, 0.0, 1e-6, "retreating away from the goal line earns zero delivery value")
