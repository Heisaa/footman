class_name TestWindup
extends SimTestCase
## The planted foot (`SimExecution.wind_up`): the mechanism, not the match.
##
## A struck long ball leaves `strike_at` ticks after the decision and from
## where the ball was forecast to be; a first-time strike leaves at once.


func run() -> void:
	_the_long_ball_waits_for_the_swing()
	_the_first_time_strike_goes_at_once()
	_a_challenge_inside_it_rushes_the_strike()
	_the_readers_read_the_backlift()
	_the_chase_charges_the_reaction_left()
	_the_run_up_turns_the_hips_onto_the_line()
	_the_plant_keeps_momentum_and_brakes_within_the_body_limit()
	_touch_facts_survive_replay_copy()
	_receive_forecast_is_an_intent()
	_a_set_pass_behind_pays_turn_time_and_stays_offered()
	_a_keepers_catch_ends_the_wind_up()


## The ball taken into a keeper's hands inside a striker's backlift: his
## strike is over. `SimDuel.resolve_contacts` returns on a held ball before
## `tick_windups`, and he stood planted until the release
## (`SimDuel.held_cancels`).
func _a_keepers_catch_ends_the_wind_up() -> void:
	for on in [true, false]:
		SimDuel.held_cancels = on
		var ctx := _settled_match().ctx
		var st: SimPlayer = null
		for pid in ctx.team_players[SimConsts.TEAM_HOME]:
			if not ctx.players[pid].is_keeper and ctx.players[pid].on_pitch:
				st = ctx.players[pid]
		var k: SimPlayer = ctx.teams[SimConsts.TEAM_AWAY].keeper()
		var goal := ctx.pitch.target_goal(st.team)
		var out := -signf(goal.x)
		st.pos = Vector3(goal.x + out * 9.0, 0.0, 0.0)
		st.facing = atan2(0.0, goal.x - st.pos.x)
		st.vel = Vector3.ZERO
		st.touch_cooldown = 0.0
		st.recovery_ticks = 0
		st.commit_ticks = 0
		ctx.ball.reset(st.pos + st.heading_dir() * 0.5 + Vector3(0.0, SimConsts.BALL_RADIUS, 0.0))
		ctx.ball.last_touch_player = st.id
		ctx.ball.last_touch_team = st.team
		ctx.ball.last_touch_tick = ctx.tick_index - 30
		ctx.invalidate_trajectory()
		k.pos = st.pos + st.heading_dir() * 1.2
		k.vel = Vector3.ZERO
		SimExecution.wind_up(ctx, st, {"action": SimDecision.Action.SHOOT,
			"aim": Vector3(goal.x, 0.5, 2.5), "power": 0.8, "first_time": false, "success": 0.3}, 0.45)
		check(st.strike_at >= 0 and st.commit_planted, "the striker is planted for his shot")
		ctx.tick_index += 3
		SimTouch.apply(ctx, k, SimTelemetry.Touch.KEEPER_CATCH, Vector3.ZERO, Vector3.ZERO)
		check(SimKeeper.ball_in_hands(ctx), "the keeper has it in his hands")
		SimDuel.resolve_contacts(ctx)
		if on:
			check(st.strike_at < 0 and not st.commit_planted, "the catch ends the wind-up and frees the body")
		else:
			check(st.strike_at >= 0, "with held_cancels off, the wind-up stays queued under a held ball")
	SimDuel.held_cancels = true


## The view must distinguish successive touches even when the pose name is
## unchanged, and rewinding must keep the earlier contact's incoming ball.
func _touch_facts_survive_replay_copy() -> void:
	var m := SimRunner.build(SimRunner.Options.new())
	var ctx := m.ctx
	var p := ctx.players[9]
	var at := Vector3(0.4, SimConsts.BALL_RADIUS, 0.0)
	var incoming := Vector3(8.0, 0.0, 1.0)
	var outgoing := Vector3(1.5, 0.0, 0.0)
	ctx.ball.reset(at)
	ctx.ball.vel = incoming
	ctx.tick_index = 17
	SimTouch.apply(ctx, p, SimTelemetry.Touch.FIRST_TOUCH, outgoing, Vector3.ZERO)
	var live := SimSnapshot.new()
	m.write_snapshot(live)
	var recorded := SimSnapshot.new()
	recorded.copy_from(live)
	ctx.tick_index = 18
	SimTouch.apply(ctx, p, SimTelemetry.Touch.FIRST_TOUCH, outgoing * 0.5, Vector3.ZERO)
	m.write_snapshot(live)
	check_equal(live.player_touch_tick[p.id], 18, "a repeated trap has its own contact tick")
	check_equal(recorded.player_touch_tick[p.id], 17, "the replay keeps the earlier contact tick")
	check_equal(recorded.player_touch_kind[p.id], SimTelemetry.Touch.FIRST_TOUCH,
		"the touch kind survives the snapshot copy")
	check_less(recorded.player_touch_pos[p.id].distance_to(at), 0.001, "replay keeps the contact point")
	check_less(recorded.player_touch_in[p.id].distance_to(incoming), 0.001,
		"incoming pace is captured before the impulse and survives later touches")
	check_less(recorded.player_touch_out[p.id].distance_to(outgoing), 0.001,
		"replay keeps the original outgoing ball")
	ctx.tick_index = 19
	ctx.ball.pos.y = 1.2
	SimTouch.apply(ctx, p, SimTelemetry.Touch.CHEST, Vector3.ZERO, Vector3.ZERO)
	m.write_snapshot(live)
	check_equal(live.player_touch_tick[p.id], 19, "body contacts are observed too")
	check_near(live.player_touch_pos[p.id].y, 1.2, 0.001, "the chest pose receives its actual height")
	check_equal(live.player_strike[p.id], 18, "body contact does not overwrite the footed strike clock")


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


## The holder over a ball rolling gently ahead of him in the middle of the
## pitch, one teammate thirty metres up it to hit, everybody else away.
static func _place(ctx: SimContext, holder: SimPlayer, mate: SimPlayer, roll: float) -> void:
	var dir := ctx.pitch.attack_dir(holder.team)
	var at := Vector3(-10.0 * dir, 0.0, 0.0)
	ctx.ball.reset(Vector3(at.x, SimConsts.BALL_RADIUS, at.z))
	ctx.ball.vel = Vector3(roll * dir, 0.0, 0.0)
	ctx.ball.last_touch_player = holder.id
	ctx.ball.last_touch_team = holder.team
	ctx.ball.last_touch_tick = ctx.tick_index - 30
	holder.pos = at + Vector3(-0.5 * dir, 0.0, 0.0)
	holder.vel = Vector3(roll * dir, 0.0, 0.0)
	holder.facing = 0.0 if dir > 0.0 else PI
	holder.spell_start_tick = ctx.tick_index - 60
	holder.touch_cooldown = 0.0
	holder.recovery_ticks = 0
	holder.commit_ticks = 0
	var far_z := ctx.pitch.half_width - 2.0
	for p in ctx.players:
		if p.id == holder.id or not p.on_pitch:
			continue
		p.vel = Vector3.ZERO
		p.recovery_ticks = 0
		p.commit_ticks = 0
		if p.id == mate.id:
			p.pos = at + Vector3(30.0 * dir, 0.0, 4.0)
		elif p.is_keeper:
			p.pos = Vector3((ctx.pitch.half_length - 1.0) * (dir if p.team != holder.team else -dir), 0.0, 0.0)
		else:
			p.pos = Vector3(-40.0 * dir, 0.0, far_z if p.id % 2 == 0 else -far_z)
	ctx.update_pressure()
	ctx.update_possession()


static func _lofted(ctx: SimContext, mate: SimPlayer, first_time: bool) -> Dictionary:
	return {
		"action": SimDecision.Action.LOFTED_PASS,
		"point": Vector3(mate.pos.x, 0.0, mate.pos.z),
		"flight": SimStrikeModel.lofted_flight(SimConsts.horizontal_length(mate.pos - ctx.ball.pos)),
		"target": mate.id,
		"first_time": first_time,
	}


func _the_long_ball_waits_for_the_swing() -> void:
	var m := _settled_match()
	var ctx := m.ctx
	check(ctx.possession_player >= 0, "the match reached an uncontested holder")
	if ctx.possession_player < 0:
		return
	var holder := ctx.players[ctx.possession_player]
	var mate: SimPlayer = null
	for id in ctx.teammate_ids(holder.team):
		var q := ctx.players[id]
		if q.id != holder.id and not q.is_keeper and q.on_pitch:
			mate = q
			break
	_place(ctx, holder, mate, 2.0)
	var c := _lofted(ctx, mate, false)
	var seconds := SimExecution.windup_of(ctx, holder, c)
	check_between(seconds, 0.35, 0.46, "a thirty-metre lofted ball winds up for about four tenths")
	var decided := ctx.tick_index
	var struck_before := ctx.ball.last_touch_tick
	var forecast := ctx.trajectory_now().position_at(seconds)
	SimExecution.execute(ctx, holder, c, false)
	var ticks := int(ceil(seconds * float(SimConsts.TICK_HZ)))
	check_equal(holder.strike_at, decided + ticks, "the strike is queued strike_at ticks after the decision")
	check_equal(ctx.ball.last_touch_tick, struck_before, "and the ball has not been struck yet")
	check(holder.commit_ticks > 0 and holder.commit_planted and not holder.down,
		"the body is committed on its feet for the wind-up")
	var seen := ctx.telemetry.events.size()
	var struck_at := -1
	var from := Vector3.INF
	var loaded := false
	var previous_velocity := holder.vel
	var largest_change := 0.0
	var largest_allowed := 0.0
	for i in ticks + 5:
		largest_allowed = maxf(largest_allowed,
			maxf(holder.max_decel(), holder.accel_at(holder.vel.length())) * SimConsts.DT)
		m.tick()
		largest_change = maxf(largest_change, holder.vel.distance_to(previous_velocity))
		previous_velocity = holder.vel
		if holder.strike_at >= 0 and ctx.tick_index >= holder.anim_plant_tick and holder.vel.length() < 2.0:
			loaded = true
		while seen < ctx.telemetry.events.size():
			var e: Dictionary = ctx.telemetry.events[seen]
			seen += 1
			if e["ev"] == SimTelemetry.Ev.TOUCH and int(e["p"]) == holder.id and struck_at < 0:
				struck_at = int(e["t"])
				from = e["from"]
		if struck_at >= 0:
			break
	check_equal(struck_at, decided + ticks, "the ball leaves on the strike tick")
	check_less(SimConsts.horizontal_length(from - forecast), 0.25,
		"and from where the ball was forecast to be at the strike")
	check_equal(holder.strike_at, -1, "the state is cleared after the strike")
	check_less(holder.dist_to(from), SimConsts.CONTROL_RANGE + 0.1,
		"the body was carried to the ball for the strike")
	check(loaded, "the body sheds speed over its supporting leg before the strike")
	check_less(largest_change, largest_allowed + 0.001,
		"the approach, plant and release never replace the body's velocity")
	check(holder.follow_through_ticks > 0, "the standing strike starts a push into the next step")
	var snap := SimSnapshot.new()
	m.write_snapshot(snap)
	var copied := SimSnapshot.new()
	copied.copy_from(snap)
	check_equal(copied.player_plant[holder.id], holder.anim_plant_tick,
		"the plant tick survives the strike and snapshot copy")
	check_less(copied.player_contact[holder.id].distance_to(from), 0.001,
		"the view receives the actual ball contact")


func _the_plant_keeps_momentum_and_brakes_within_the_body_limit() -> void:
	for speed in [0.0, 2.0, 7.0]:
		var p := make_player()
		p.vel = Vector3(speed, 0.0, 0.0)
		var incoming := p.vel
		p.commit_move(Vector3(-4.0, 0.0, 2.0), 0.4, false, 0.0, true, 0.15)
		p.plant_target = p.pos + Vector3(0.5, 0.0, 0.2)
		check_equal(p.vel, incoming, "committing to a plant preserves incoming velocity at %.1f m/s" % speed)
		var bounded := true
		while p.commit_ticks > 0:
			var before := p.vel
			var limit := maxf(p.max_decel(), p.accel_at(before.length())) * SimConsts.DT
			p.locomote(SimConsts.DT)
			bounded = bounded and p.vel.distance_to(before) <= limit + 1e-5
		check(bounded, "every approach and braking step respects the body's force limit")
		if speed == 7.0:
			check_greater(p.vel.length(), 1.0, "a sprinter cannot stop in a short plant window")


func _the_first_time_strike_goes_at_once() -> void:
	var m := _settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return
	var holder := ctx.players[ctx.possession_player]
	var mate: SimPlayer = null
	for id in ctx.teammate_ids(holder.team):
		var q := ctx.players[id]
		if q.id != holder.id and not q.is_keeper and q.on_pitch:
			mate = q
			break
	_place(ctx, holder, mate, 2.0)
	var c := _lofted(ctx, mate, true)
	check_equal(SimExecution.windup_of(ctx, holder, c), 0.0, "a first-time strike has no wind-up")
	SimExecution.execute(ctx, holder, c, true)
	check_equal(ctx.ball.last_touch_tick, ctx.tick_index, "and the ball leaves at once")
	check_equal(holder.strike_at, -1, "with nothing queued")
	check_equal(holder.anim_plant_tick, -1, "a first-time strike carries no stale support-foot lock")


## A challenge landing inside the wind-up (`SimDuel._resolve_contest`): the
## strike goes now, scuffed by the share of the swing left, or is cancelled
## when the challenge takes the ball.
func _a_challenge_inside_it_rushes_the_strike() -> void:
	var m := _settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return
	var holder := ctx.players[ctx.possession_player]
	var mate: SimPlayer = null
	for id in ctx.teammate_ids(holder.team):
		var q := ctx.players[id]
		if q.id != holder.id and not q.is_keeper and q.on_pitch:
			mate = q
			break
	_place(ctx, holder, mate, 0.0)
	var dir := Vector3(ctx.pitch.attack_dir(holder.team), 0.0, 0.0)
	var full := SimStrikeModel.strike_scale(holder, dir)
	holder.rushed = 1.0
	check_near(SimStrikeModel.strike_scale(holder, dir), full * SimStrikeModel.STRIKE_BEHIND, 1e-4,
		"a strike with no swing behind it has the range of one struck with no backlift")
	var calm := SimStrikeModel.aim_sigma(ctx, holder, 0.6, 20.0, SimStrikeModel.GROUND_AIM_BASE, dir)
	holder.rushed = 0.0
	check_near(calm, SimStrikeModel.aim_sigma(ctx, holder, 0.6, 20.0, SimStrikeModel.GROUND_AIM_BASE, dir)
		* SimTouch.FIRST_TIME_HARD, 1e-4, "and the aim error of a first-time ball forced square")

	var c := _lofted(ctx, mate, false)
	SimExecution.execute(ctx, holder, c, false)
	var queued := holder.strike_at
	check_greater(float(queued), float(ctx.tick_index), "the long ball is queued")
	var seen := ctx.telemetry.events.size()
	SimExecution.fire(ctx, holder, 0.5)
	var rushed := -1.0
	for i in range(seen, ctx.telemetry.events.size()):
		var e: Dictionary = ctx.telemetry.events[i]
		if e["ev"] == SimTelemetry.Ev.TOUCH and int(e["p"]) == holder.id:
			rushed = float(e.get("rushed", -1.0))
	check_equal(ctx.ball.last_touch_tick, ctx.tick_index, "rushed, the ball leaves now")
	check_near(rushed, 0.5, 1e-6, "logged with the share of the swing it had left")
	check_equal(holder.strike_at, -1, "and nothing is queued after it")
	check_equal(holder.rushed, 0.0, "the rush is the one strike's")

	_place(ctx, holder, mate, 0.0)
	SimExecution.execute(ctx, holder, c, false)
	SimExecution.cancel_windup(ctx, holder)
	check_equal(holder.strike_at, -1, "a challenge that takes the ball cancels the strike")
	check_equal(holder.commit_ticks, 0, "and releases the body")
	check_equal(holder.anim_plant_tick, -1, "cancellation releases the drawn supporting foot")
	check_equal(holder.anim_contact, Vector3.INF, "and discards the predicted contact")


## The block's window is the wind-up plus the flight, and the lane charges
## the same seconds as the defender's head start; a first-time strike gives
## neither of them anything.
func _the_readers_read_the_backlift() -> void:
	var m := _settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return
	var holder := ctx.players[ctx.possession_player]
	var mate: SimPlayer = null
	for id in ctx.teammate_ids(holder.team):
		var q := ctx.players[id]
		if q.id != holder.id and not q.is_keeper and q.on_pitch:
			mate = q
			break
	_place(ctx, holder, mate, 0.0)
	var dir := Vector3(ctx.pitch.attack_dir(holder.team), 0.0, 0.0)
	var from := ctx.ball.pos
	# A defender four metres along the line and two off it, facing the striker.
	var o: SimPlayer = null
	for id in ctx.opponent_ids(holder.team):
		var q := ctx.players[id]
		if not q.is_keeper and q.on_pitch:
			o = q
			break
	o.pos = from + dir * 4.0 + Vector3(0.0, 0.0, 2.0)
	o.vel = Vector3.ZERO
	o.facing = atan2(-dir.z, -dir.x)
	o.recovery_ticks = 0
	SimPerception.update(ctx)
	var read := SimDuel.block_chance(ctx, o, holder, from, dir, 22.0, 0.0, 0.0, 0.45)
	var unread := SimDuel.block_chance(ctx, o, holder, from, dir, 22.0, 0.0, 0.0, 0.0)
	check_greater(read, unread + 0.05, "a body two metres off the line gets there on the backlift and not off a first-time strike")
	# Priced and thrown from the same window: the survival `expected_goals`
	# charges for a wound-up shot is lower than for a first-time one.
	var aim := Vector3(ctx.pitch.target_goal(holder.team).x, 0.9, 0.0)
	var wound := SimDuel.block_survival(ctx, holder, from, aim, 22.0, 0.45)
	var instant := SimDuel.block_survival(ctx, holder, from, aim, 22.0, 0.0)
	check_less(wound, instant, "and the price reads the same window")
	# The lane: the same man a metre off a pass's line. A struck ball slows as it
	# rolls, so it reaches him sooner than an even share of its journey's time,
	# and the wind-up is no head start of his (`SimPassModel.lane_survival`).
	o.pos = from + dir * 6.0 + Vector3(0.0, 0.0, 1.6)
	var length := 20.0
	var speed := ctx.ballistics.ground_speed_for_time(length, 1.4, ctx.env)
	var rolled := SimPassModel.cut_chance(ctx, holder, o, o.pos, from, dir, length, length - 2.0, 1.4, 0.0, speed)
	var even := SimPassModel.cut_chance(ctx, holder, o, o.pos, from, dir, length, length - 2.0, 1.4, 0.0, 0.0)
	check_less(rolled, even, "the lane races him against the ball as it rolls, not an even share of its time")


## A man who has seen the strike and had his reaction is not charged it again
## (`SimChase.intercept_time`): the same ball, the same man, and the older the
## news the sooner he meets it.
func _the_chase_charges_the_reaction_left() -> void:
	var m := _settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return
	var holder := ctx.players[ctx.possession_player]
	var mate: SimPlayer = null
	for id in ctx.team_players[holder.team]:
		if id != holder.id and not ctx.players[id].is_keeper:
			mate = ctx.players[id]
			break
	_place(ctx, holder, mate, 0.0)
	var dir := Vector3(ctx.pitch.attack_dir(holder.team), 0.0, 0.0)
	# The pass is three metres out of his foot, rolling at twelve metres a second.
	ctx.ball.reset(holder.pos + dir * 3.0 + Vector3(0.0, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.vel = dir * 12.0
	ctx.ball.last_touch_player = holder.id
	ctx.ball.last_touch_team = holder.team
	ctx.ball.last_touch_kind = SimTelemetry.Touch.GROUND_PASS
	ctx.invalidate_trajectory()
	var o: SimPlayer = null
	for id in ctx.opponent_ids(holder.team):
		if not ctx.players[id].is_keeper:
			o = ctx.players[id]
			break
	# Five metres down the line and a metre and a bit off it, facing the passer:
	# near enough that the reaction is what decides whether he meets it.
	o.pos = ctx.ball.ground_pos() + dir * 5.0 + Vector3(0.0, 0.0, 1.2)
	o.vel = Vector3.ZERO
	o.facing = atan2(-dir.z, -dir.x)
	SimPerception.update(ctx)
	# News now, and news two thirds of a second old, whichever clock he is on
	# (the strike if he had the passer in his eyes, else the ball seen).
	ctx.ball.last_touch_tick = ctx.tick_index
	o.ball_seen_tick = ctx.tick_index
	var fresh := SimChase.intercept_time(ctx, o)
	ctx.ball.last_touch_tick = ctx.tick_index - 40
	o.ball_seen_tick = ctx.tick_index - 40
	var served := SimChase.intercept_time(ctx, o)
	check_less(served, fresh, "the chase charges the reaction he has left, not the whole of it again")


## The run-up turns the hips onto the strike line by the turn the price read
## (`SimStrikeModel.windup_turn`): the decision prices the strike on the body the
## wind-up leaves him with (`faced_line`), and at the strike he has it.
func _the_run_up_turns_the_hips_onto_the_line() -> void:
	var m := _settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return
	var holder := ctx.players[ctx.possession_player]
	var mate: SimPlayer = null
	for id in ctx.teammate_ids(holder.team):
		var q := ctx.players[id]
		if q.id != holder.id and not q.is_keeper and q.on_pitch:
			mate = q
			break
	_place(ctx, holder, mate, 0.0)
	# Square on to the line: the ball at his feet, the target off his hip.
	var line := SimConsts.horizontal(mate.pos - ctx.ball.pos)
	holder.facing = atan2(line.z, line.x) + PI * 0.5
	var c := _lofted(ctx, mate, false)
	var seconds := SimExecution.windup_of(ctx, holder, c)
	var turn := SimStrikeModel.windup_turn(holder, line, seconds)
	check_between(absf(turn), 0.5, PI * 0.5 + 1e-4, "four tenths of wind-up turns him a good part of the way round")
	check_less(SimStrikeModel.off_axis(holder, SimStrikeModel.faced_line(holder, line, seconds)),
		SimStrikeModel.off_axis(holder, line) - 0.05, "and the price reads the body after the turn")
	check_equal(SimStrikeModel.windup_turn(holder, line, 0.0), 0.0, "a first-time strike turns nothing")
	var before := holder.facing
	SimExecution.execute(ctx, holder, c, false)
	check_near(holder.plant_face, before + turn, 1e-6, "the body is committed to land the turn on the strike")
	var ticks := holder.strike_at - ctx.tick_index
	for i in ticks / 2:
		m.tick()
	var half: float = absf(angle_difference(before, holder.facing))
	check_between(half, absf(turn) * 0.3, absf(turn) * 0.7, "half-way through the wind-up he has turned about half of it")
	for i in ticks:
		if holder.strike_at < 0:
			break
		m.tick()
	check_equal(holder.strike_at, -1, "the strike went")
	check_near(absf(angle_difference(before + turn, holder.facing)), 0.0, 1e-4,
		"and the hips at the strike are the hips the price read")


func _receive_forecast_is_an_intent() -> void:
	var m := SimRunner.build(SimRunner.Options.new())
	var ctx := m.ctx
	for player in ctx.players:
		player.pos = Vector3(40.0, 0.0, 25.0)
		player.vel = Vector3.ZERO
	var p := ctx.players[9]
	p.pos = Vector3.ZERO
	p.facing = PI
	ctx.in_play = true
	ctx.tick_index = 17
	ctx.ball.reset(Vector3(-2.0, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.vel = Vector3(6.0, 0.0, 0.0)
	ctx.ball.intended_target = p.id
	ctx.ball.last_touch_player = 8
	ctx.ball.last_touch_team = p.team
	SimChase.assign_chasers(ctx)
	var snap := SimSnapshot.new()
	m.write_snapshot(snap)
	check(snap.player_receive_tick[p.id] > ctx.tick_index, "named receiver prepares before arrival")
	check(snap.player_receive_pos[p.id].is_finite(), "receiver observes a reachable forecast point")
	check(snap.player_receive_in[p.id].x > 0.0, "preparation knows the incoming direction")
	check_equal(snap.player_touch_tick[p.id], p.anim_touch_tick, "a forecast invents no actual touch")
	var recorded := SimSnapshot.new()
	recorded.copy_from(snap)
	ctx.ball.intended_target = -1
	m.write_snapshot(snap)
	check_equal(snap.player_receive_tick[p.id], -1, "proximity without a named receiver gives no preparation")
	check(recorded.player_receive_tick[p.id] > 0, "replay retains the earlier intended arrival")
	check(recorded.player_receive_pos[p.id].is_finite(), "replay retains its own contact point")
	ctx.ball.intended_target = p.id
	ctx.ball.last_touch_player = p.id
	m.write_snapshot(snap)
	check_equal(snap.player_receive_tick[p.id], -1, "a carrier does not prepare for their own old pass")
	ctx.ball.last_touch_player = 8
	ctx.in_play = false
	m.write_snapshot(snap)
	check_equal(snap.player_receive_tick[p.id], -1, "the whistle cancels preparation")
	ctx.in_play = true
	ctx.ball.vel = Vector3(-6.0, 0.0, 0.0)
	m.write_snapshot(snap)
	check_equal(snap.player_receive_tick[p.id], -1, "a receding ball cancels preparation")


func _a_set_pass_behind_pays_turn_time_and_stays_offered() -> void:
	# Teammate 18 m behind the carrier (160 deg off his hips): on a set ball,
	# `turn_to_strike` pays hip-turn time in `plant_wait` so the pass stays on
	# the candidate list; on a first-time ball, backward reach tapers to
	# `BACK_REACH` and no driven pass is offered behind `PUSH_ARC`.
	var m := _settled_match()
	var ctx := m.ctx
	if ctx.possession_player < 0:
		return
	var holder := ctx.players[ctx.possession_player]
	var mate: SimPlayer = null
	for id in ctx.teammate_ids(holder.team):
		var q := ctx.players[id]
		if q.id != holder.id and not q.is_keeper and q.on_pitch:
			mate = q
			break
	_place(ctx, holder, mate, 0.0)
	var dir := ctx.pitch.attack_dir(holder.team)
	var behind := Vector3(-dir * cos(deg_to_rad(20.0)), 0.0, sin(deg_to_rad(20.0)))
	mate.pos = ctx.ball.ground_pos() + behind * 18.0
	SimPerception.look_round(ctx)
	var set_opts := SimDecision.options_for(ctx, holder)
	var set_found := false
	for c in set_opts:
		if int(c["action"]) == SimDecision.Action.GROUND_PASS and int(c.get("target", -1)) == mate.id:
			set_found = true
			var w := SimExecution.windup_of(ctx, holder, c)
			check_greater(w, SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, 18.0, 0.0, false) + 0.05,
				"a set pass 160 deg behind pays extra hip-turn time in wind-up")
			break
	check(set_found, "an 18 m set pass behind the hips stays on the candidate list")
	# First-time ball moving at 8 m/s toward him: backward reach tapers to BACK_REACH.
	ctx.ball.last_touch_player = mate.id
	ctx.ball.vel = -behind * 8.0
	var ft_reach := SimStrikeModel.strike_range(holder, behind, SimDecision.MAX_GROUND_PASS, 0.0)
	check_less(ft_reach, SimStrikeModel.BACK_REACH + 0.1,
		"without wind-up, reach 160 deg behind the hips tapers to BACK_REACH")
	var ft_opts := SimDecision.options_for(ctx, holder)
	var ft_driven := false
	for c in ft_opts:
		if int(c["action"]) == SimDecision.Action.GROUND_PASS and int(c.get("target", -1)) == mate.id \
				and bool(c.get("driven", false)):
			ft_driven = true
	check(not ft_driven, "and no first-time driven pass is offered 160 deg behind the hips")
