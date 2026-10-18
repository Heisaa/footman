class_name TestBeat
extends SimTestCase
## The beat (`SimDecision._apply_set_damp`) prices the strikes of a man who
## has just come by the ball: the shot always, the passes while
## `SimDecision.DAMP_PASSES` says so.


func run() -> void:
	_the_beat_damps_the_shot_and_the_pass_as_switched()


func _the_beat_damps_the_shot_and_the_pass_as_switched() -> void:
	var opts := SimRunner.Options.new()
	opts.seed_value = 5
	opts.minutes = 2.0
	var m := SimRunner.build(opts)
	for i in 600:
		m.tick()
		if m.ctx.in_play and m.ctx.possession_player >= 0:
			break
	var ctx := m.ctx
	check(ctx.possession_player >= 0, "the match reached a holder")
	if ctx.possession_player < 0:
		return
	var p := ctx.players[ctx.possession_player]
	# Eighteen metres out, square to the goal, the ball at his feet, a mate ten
	# metres square of him, and his spell begun 0.4 s ago with no flight to
	# bank: past the shot's gate (`SimShotOptions.SET_STRIKE_FLOOR`), short of
	# set.
	var goal := ctx.pitch.target_goal(p.team)
	var dir := ctx.pitch.attack_dir(p.team)
	p.pos = Vector3(goal.x - 18.0 * dir, 0.0, 0.0)
	p.vel = Vector3.ZERO
	p.facing = atan2(0.0, dir)
	ctx.ball.reset(Vector3(p.pos.x + 0.5 * dir, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.last_touch_player = p.id
	ctx.ball.last_touch_team = p.team
	ctx.ball.last_touch_tick = ctx.tick_index
	for mid in ctx.teammate_ids(p.team):
		var mate := ctx.players[mid]
		if mid != p.id and mate.on_pitch and not mate.is_keeper:
			mate.pos = p.pos + Vector3(0.0, 0.0, 10.0)
			mate.vel = Vector3.ZERO
			# And the passer has just looked at him.
			var idx := p.id * ctx.players.size() + mid
			ctx.beliefs[idx] = mate.pos
			ctx.belief_ticks[idx] = ctx.tick_index
			ctx.seen_ticks[idx] = ctx.tick_index
			break
	p.spell_start_tick = ctx.tick_index - int(0.4 * SimConsts.TICK_HZ)
	p.spell_prep_seconds = 0.0
	ctx.update_pressure()
	ctx.update_possession()
	check_less(SimDecision.readiness(ctx, p), SimDecision.PREPARE_SECONDS, "he is not set")
	var shots := 0
	var passes := 0
	for c in SimDecision.options_for(ctx, p):
		var a := int(c["action"])
		if a == SimDecision.Action.SHOOT:
			shots += 1
			check_less(float(c.get("set", 1.0)), 1.0, "his shot is damped")
		elif a == SimDecision.Action.GROUND_PASS:
			passes += 1
			check(c.has("set") == SimDecision.DAMP_PASSES, "his ball to feet is damped as the switch says")
	check_greater(float(shots), 0.0, "a shot is on the list")
	check_greater(float(passes), 0.0, "a pass is on the list")
