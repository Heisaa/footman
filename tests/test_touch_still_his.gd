class_name TestTouchStillHis
extends SimTestCase
## A carry's touch is no bigger than leaves the ball his
## (`SimCarryOptions.touch_still_his`): with a man of theirs stood down his
## run the touch that way is the one kept under his foot, played again short
## of him and priced as a ball he keeps; with nobody near its road the touch
## is the one his pace asks for, as it was. And the challenge on the carrier
## himself, charged by the second, is no reason to shorten it.


func run() -> void:
	var keep := SimCarryOptions.touch_still_his
	_a_man_down_his_run_shortens_the_touch()
	_nobody_near_leaves_it_alone()
	_a_man_on_his_shoulder_does_not_shorten_it()
	SimCarryOptions.touch_still_his = keep
	SimCarryOptions.debug_parts = false


## A carrier at a run, the ball at his feet, and one man of theirs `gap`
## metres down his run, standing, facing him. Everyone else is a long way off.
func _carrier_and_man(gap: float) -> Array:
	var ctx := TestByline._settled_match().ctx
	var team := SimConsts.TEAM_HOME
	var dir := ctx.pitch.attack_dir(team)
	var carrier := ctx.players[ctx.teammate_ids(team)[1]]
	var man: SimPlayer = null
	for j in ctx.opponent_ids(team):
		if not ctx.players[j].is_keeper:
			man = ctx.players[j]
			break
	TestByline._clear_pitch(ctx, team, [carrier.id, man.id])
	carrier.pos = Vector3(-5.0 * dir, 0.0, 0.0)
	carrier.vel = Vector3(4.5 * dir, 0.0, 0.0)
	carrier.facing = 0.0 if dir > 0.0 else PI
	ctx.ball.reset(carrier.pos + Vector3(0.6 * dir, SimConsts.BALL_RADIUS, 0.0))
	ctx.ball.last_touch_player = carrier.id
	ctx.ball.last_touch_team = team
	man.vel = Vector3.ZERO
	man.recovery_ticks = 0
	man.commit_ticks = 0
	if gap > 0.0:
		man.pos = ctx.ball.ground_pos() + Vector3(gap * dir, 0.0, 0.3)
		man.facing = PI if dir > 0.0 else 0.0
		man.move_target = man.pos
		man.desired_vel = Vector3.ZERO
	ctx.update_pressure()
	return [ctx, carrier, man, Vector3(dir, 0.0, 0.0)]


## The ordinary carry along `dir` on his list, or an empty dictionary.
func _carry_on(ctx: SimContext, carrier: SimPlayer, dir: Vector3) -> Dictionary:
	SimCarryOptions.debug_parts = true
	SimDecision.candidates.clear()
	SimCarryOptions.add_dribbles(ctx, carrier, false, null, 0.0)
	for c in SimDecision.candidates:
		if int(c["action"]) == SimDecision.Action.DRIBBLE and (c["dir"] as Vector3).dot(dir) > 0.98 \
				and c.has("parts") and not (c["parts"] as Dictionary).has("seconds"):
			return c
	return {}


func _a_man_down_his_run_shortens_the_touch() -> void:
	var gap := 8.0
	var set_up := _carrier_and_man(gap)
	var ctx: SimContext = set_up[0]
	var carrier: SimPlayer = set_up[1]
	var dir: Vector3 = set_up[3]
	var ball := ctx.ball.ground_pos()
	SimCarryOptions.touch_still_his = false
	var was := _carry_on(ctx, carrier, dir)
	SimCarryOptions.touch_still_his = true
	var now := _carry_on(ctx, carrier, dir)
	check(not was.is_empty() and not now.is_empty(), "the carry along his run is on his list both ways")
	if was.is_empty() or now.is_empty():
		return
	var ran_was := SimConsts.horizontal_length(Vector3(was["landing"]) - ball)
	var ran_now := SimConsts.horizontal_length(Vector3(now["landing"]) - ball)
	# The touch his pace asks for sends the ball as far as the man, and is
	# priced as a ball given to him.
	check_greater(ran_was, gap - 2.0, "sized by the grass, its ball runs as far as the man")
	check_less(float(was["success"]), 0.3, "and is priced as his")
	# Sized to stay the carrier's, it is played again short of him.
	check_near(float(now["max_ahead"]), SimTouch.DRIBBLE_AHEAD_FLOOR, 1e-9, "the touch is the one kept under his foot")
	check_less(ran_now, gap - 2.0, "and is played again short of the man")
	check_greater(float(now["success"]), 0.7, "a ball he keeps")
	# The definition: as much his as the touch kept under his foot, less the slack.
	var under := SimCarryOptions._still_his(ctx, carrier, null, -1, dir, SimTouch.DRIBBLE_AHEAD_FLOOR)
	var his := SimCarryOptions._still_his(ctx, carrier, null, -1, dir, float(now["max_ahead"]))
	check_greater(his, under - SimCarryOptions.STILL_HIS_SLACK - 1e-6, "as much his as the touch under his foot")
	# And no smaller than that touch: the direction stays a carry.
	check_greater(float(now["max_ahead"]), SimTouch.DRIBBLE_AHEAD_FLOOR - 1e-6, "never under the touch at his feet")


func _nobody_near_leaves_it_alone() -> void:
	var set_up := _carrier_and_man(0.0)
	var ctx: SimContext = set_up[0]
	var carrier: SimPlayer = set_up[1]
	var dir: Vector3 = set_up[3]
	SimCarryOptions.touch_still_his = false
	var was := _carry_on(ctx, carrier, dir)
	SimCarryOptions.touch_still_his = true
	var now := _carry_on(ctx, carrier, dir)
	check(not was.is_empty() and not now.is_empty(), "the carry along his run is on his list with nobody near")
	if was.is_empty() or now.is_empty():
		return
	check_near(float(now["max_ahead"]), float(was["max_ahead"]), 1e-9, "nobody near its road: the touch his pace asks for")
	check_near(float(now["success"]), float(was["success"]), 1e-9, "at the price it had")


## A man chasing on his shoulder is on him, not in the ball's road: the
## challenge he threatens is charged by the second (`SimDuel.take_chance`),
## less of it on a touch played again sooner, and that is not the ball being
## less his. The touch stays the one his pace asks for.
func _a_man_on_his_shoulder_does_not_shorten_it() -> void:
	var set_up := _carrier_and_man(0.0)
	var ctx: SimContext = set_up[0]
	var carrier: SimPlayer = set_up[1]
	var man: SimPlayer = set_up[2]
	var dir: Vector3 = set_up[3]
	man.pos = carrier.pos - dir * 2.2 + Vector3(0.0, 0.0, 0.6)
	man.vel = dir * 5.5
	man.facing = atan2(dir.z, dir.x)
	man.move_target = carrier.pos + dir * 6.0
	ctx.update_pressure()
	var reach := 4.0
	var far := SimDuel.take_chance(ctx, carrier, man, 1.5)
	var soon := SimDuel.take_chance(ctx, carrier, man, 0.35)
	check_greater(far, soon, "the challenge is charged by the second")
	check_near(SimCarryOptions._reach_still_his(ctx, carrier, man, man.id, dir, reach), reach, 1e-9,
		"and does not shorten the touch away from him")
	# The reading does not hold the challenge at all: a man keener to go in
	# takes more of it, and the ball is no less the carrier's for that.
	var was: float = man.attrs.aggression
	man.attrs.aggression = 0.0
	var calm_take := SimDuel.take_chance(ctx, carrier, man, 1.5)
	var calm := SimCarryOptions._still_his(ctx, carrier, man, man.id, dir, reach)
	man.attrs.aggression = 1.0
	check_greater(SimDuel.take_chance(ctx, carrier, man, 1.5), calm_take + 0.01, "a man keener to go in takes more of it")
	# (His keenness is a sliver of the contest's weights too, hence not exact.)
	check_near(SimCarryOptions._still_his(ctx, carrier, man, man.id, dir, reach), calm, 0.002,
		"and the ball is read no less his")
	man.attrs.aggression = was
