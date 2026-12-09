class_name SimKeeper
extends RefCounted
## Goalkeeper positioning and shot response (PLAN.md §3.4).
##
## Special-cased, but physically resolved rather than dice-rolled. Fingertip
## saves, tip-arounds and beaten-but-recovering keepers come out of the reach
## envelope and the reaction time, not from authored outcomes.

## Reaction time distribution, in seconds.
const REACTION_MEAN := 0.20
const REACTION_SD := 0.04
## How far a keeper can reach from a standing start.
const REACH_STANDING := 1.35
## The dive as a body: hands reach `ARM_NEAR` with no time and `ARM_FULL` once
## the arm and lean extend (`ARM_TIME`); the body pushes off the near leg for
## `PUSH_TIME` up to `DIVE_SPEED_*` (by agility) and travels up to
## `DIVE_TRAVEL_*` (also by agility).
const ARM_NEAR := 0.8
const ARM_FULL := 1.25
const ARM_TIME := 0.2
const PUSH_TIME := 0.2
const DIVE_SPEED_POOR := 3.2
const DIVE_SPEED_GOOD := 4.4
const DIVE_TRAVEL_POOR := 1.7
const DIVE_TRAVEL_GOOD := 2.3
## The shortest flight a dive is, in seconds; how long he is down after one
## that caught it or missed (a parry has its own); and the most a body can be
## thrown at, in m/s.
const DIVE_MIN := 0.2
const DIVE_DOWN := 0.3
const DIVE_PACE := 8.0
## Experiment switch: up off the floor after a dive takes time, on a knee and
## then up, and nothing moves or turns him until he is stood (`_dive`). Off, he
## was on his feet and running `DIVE_DOWN` after he landed while the view still
## had him lying, so a body on its side slid and spun across the grass. On
## since 2026-10-22; false is the engine before it.
static var get_up := true
## How long the getting up takes, slow to quick by agility, in seconds.
const RISE_SLOW := 0.8
const RISE_QUICK := 0.45
## Distance from the line the keeper holds, per metre of ball distance.
const DEPTH_PER_METRE := 0.17
const DEPTH_MAX := 13.0
## Range at which a keeper can gather a slow ball inside their own area.
const GATHER_RANGE := 1.45
## How fast a held ball is drawn in to the keeper's hands, in metres per second.
## A ball caught at full stretch is a body's length away from his chest, and
## snapping it there is a teleport in front of goal — which is exactly where a
## teleport gets noticed.
const DRAW_IN_SPEED := 6.0


static func update(ctx: SimContext) -> void:
	for team in 2:
		var k: SimPlayer = ctx.teams[team].keeper()
		if k == null or not k.on_pitch:
			continue
		if _holding(ctx, k):
			_hold_and_distribute(ctx, k)
			continue
		if way_round and k.strike_at >= 0:
			var taken: bool = ctx.ball.last_touch_tick >= int(k.strike_act.get("planted", 0)) \
				and ctx.ball.last_touch_player != k.id
			if taken or k.down:
				SimExecution.cancel_windup(ctx, k)
			else:
				continue
		if way_round and _controlling_with_feet(ctx, k):
			_play_at_feet(ctx, k)
			continue
		# A back-pass that is his -- meant for him, or rolling at his goal
		# inside his area -- he goes to and plays with his feet. Not a dive:
		# his hands may not have it, and diving at one left him on the floor
		# while it rolled past him into the net.
		if _back_pass_to(ctx, k):
			if way_round:
				_meet_back_pass(ctx, k)
			else:
				k.steer_to(ctx.pitch.clamp_to_pitch(SimMovement._intercept_point(ctx, k), 0.3), INF)
			_try_gather(ctx, k)
			continue
		if way_round and _incoming_to_keeper(ctx, k):
			_meet_back_pass(ctx, k)
			_try_gather(ctx, k)
			continue
		if honest_station:
			_drift_misjudgement(ctx, k)
		if _reacting(ctx, k):
			k.steer_to(k.pos, INF)
		else:
			_position(ctx, k)
		_shot_response(ctx, k)
		_try_gather(ctx, k)


## Whether a shot at him is struck and he has not yet reacted to it.
## Struck at him, he holds where he is until he has reacted.
static func _reacting(ctx: SimContext, k: SimPlayer) -> bool:
	var state: Dictionary = ctx.keeper_state.get(k.id, {})
	# His state while he holds the ball (`_hold_and_distribute`) is not a shot's.
	return state.has("shot") and state["shot"] == ctx.ball.last_touch_tick and not state["resolved"] \
		and int(state["react_ticks"]) > 0


## True while either goalkeeper has the ball in his hands.
##
## A caught ball is dead. The situation is over, the restart is his, and nothing
## outside this module used to say so: `SimDuel.resolve_contacts` skips keepers
## as contenders and then treated the ball sitting at his chest as a loose one,
## so the striker he had just taken it from was a contender for it and took it
## straight back. Watched, that reads as the keeper rolling the ball out to the
## man he saved from -- `docs/THE_FOOTBALL.md` 40, and the reason a `1v1-clear`
## he had ended came back as a goal from six yards.
static func ball_in_hands(ctx: SimContext) -> bool:
	for team in 2:
		var k: SimPlayer = ctx.teams[team].keeper()
		if k != null and k.on_pitch and _holding(ctx, k):
			return true
	return false


## True while this keeper has the ball in hand.
static func _holding(ctx: SimContext, k: SimPlayer) -> bool:
	return ctx.ball.last_touch_player == k.id \
		and ctx.ball.last_touch_kind == SimTelemetry.Touch.KEEPER_CATCH \
		and ctx.in_play


## Where the ball sits while he has it: at his chest, in two hands.
##
## It used to be held at 0.6 m, which is the height of a ball being carried at
## arm's length by somebody's knee, and it made a caught ball look dropped. The
## whole reason a save is worth watching is the moment after it, when the ball
## stops being loose and is visibly *his*.
const HOLD_HEIGHT := 1.15
## And how far in front of him, along his facing. The hold point used to be his
## own centre line, which is inside the torso: the chest capsule is about 0.22 m
## from the axis at the figure's proportions and the ball is 0.11 m across, so a ball
## "in his hands" was buried in his sternum with nothing of it showing. This is
## the two of them added -- the ball resting against the front of the chest,
## which is where the `KEEPER_HOLD` hands cup it.
const HOLD_REACH := 0.32
## And how long he keeps it, in seconds, from decisive to dithering. The old
## figure was one second flat for everybody, which is not a goalkeeper looking
## up, it is a goalkeeper being hurried by nobody.
const HOLD_MIN := 2.0
const HOLD_MAX := 3.6
## Where a punt is struck from, and how long before the release he drops it
## there. Both exist so a kick out of the hands reads as a kick out of the hands:
## the ball leaves the chest, falls to about knee height, and is hit.
const PUNT_HEIGHT := 0.55
const PUNT_DROP_TICKS := 15


## The ball travels with the keeper until he releases it.
##
## He decides *how* he is releasing it at the moment he gathers it rather than at
## the moment he lets go, which is the only way the action before it can be the
## right one -- a keeper who has not decided cannot wind up, and a release with
## no wind-up in front of it is a ball that leaves a standing man.
static func _hold_and_distribute(ctx: SimContext, k: SimPlayer) -> void:
	var state: Dictionary = ctx.keeper_state.get(k.id, {})
	if not state.has("release"):
		var tactics := ctx.tactics(k.team)
		var hold: float = lerpf(HOLD_MAX, HOLD_MIN, k.attrs.decisions)
		state = {
			"release": ctx.ball.last_touch_tick + int(round(hold * float(SimConsts.TICK_HZ))),
			# Whether he means to throw it. The man he throws it *to* is chosen at
			# the release, because by then everyone has moved.
			"throw": _short_option(ctx, k) != null \
				and ctx.rng.unit_float() > clampf(0.2 + tactics.directness * 0.65, 0.0, 0.95),
		}
		if _short_option(ctx, k) != null:
			var act := SimSetPiece._priced_kick(ctx, k, SimSetPiece.GOAL_KICK_ACTS)
			if not act.is_empty():
				state["throw"] = SimConsts.horizontal_length(Vector3(act["point"]) - k.pos) <= THROW_REACH
		ctx.keeper_state[k.id] = state

	var to_release: int = int(state["release"]) - ctx.tick_index
	var throwing: bool = bool(state["throw"])
	var height := HOLD_HEIGHT
	if not throwing and to_release < PUNT_DROP_TICKS:
		# Dropping it onto his boot.
		height = lerpf(PUNT_HEIGHT, HOLD_HEIGHT, clampf(float(to_release) / float(PUNT_DROP_TICKS), 0.0, 1.0))
	var hands := Vector3(k.pos.x, height, k.pos.z) + k.heading_dir() * HOLD_REACH
	ctx.ball.pos = ctx.ball.pos.move_toward(hands, DRAW_IN_SPEED * SimConsts.DT)
	ctx.ball.vel = Vector3.ZERO
	ctx.ball.spin = Vector3.ZERO
	ctx.ball.grounded = false

	# The wind-up, for a throw only: the punt's own swing is short enough that
	# `SimTouch.apply` starting it at the strike lands in the right place.
	if throwing and to_release <= SimSetPiece.THROW_WINDUP:
		k.play_anim(SimConsts.Anim.THROW, float(SimSetPiece.THROW_WINDUP + 12) / float(SimConsts.TICK_HZ))
	elif to_release > 0:
		k.play_anim(SimConsts.Anim.KEEPER_HOLD, 0.2)

	# Carries it forward while he looks up -- but not out of his own area, which
	# is both the rule and the difference between a keeper walking to the edge of
	# the box and a keeper strolling to the halfway line with the ball under his
	# arm. The carry target is recomputed every tick from where he now is, so
	# without a limit on the *destination* it walks him upfield for as long as he
	# holds it: measured at the old one-second hold that was three metres and
	# invisible, and at a realistic hold it put him twenty-eight metres out.
	var dir := ctx.pitch.attack_dir(k.team)
	var goal_line := ctx.pitch.own_goal(k.team).x
	var edge := goal_line + dir * (ctx.pitch.penalty_depth - 1.5)
	var ahead := k.pos.x + dir * 6.0
	var carry := Vector3(ahead if (ahead - edge) * dir < 0.0 else edge, 0.0, k.pos.z * 0.5)
	# Looking up the pitch, so the hands (`heading_dir() * HOLD_REACH`) sit in
	# front of him whichever way the walk drifts.
	k.look_target = carry
	k.steer_to(carry, k.max_speed() * 0.45)
	# Not from the floor: he is up before it goes.
	if to_release > 0 or k.recovery_ticks > 0:
		return
	ctx.keeper_state.erase(k.id)
	_release(ctx, k, throwing)


## How far from the keeper a ball he has let go of is still his release, in
## metres. Arm's length and a stride: the ball leaving the hand or the boot.
const RELEASE_CLEAR := 3.0


## True while `p` is an opponent of the keeper and the ball is still leaving that
## keeper's hands.
##
## Law 12: a player who plays the ball, or tries to, while the keeper is in the
## process of releasing it gives away an indirect free kick, and a player who
## stands where he will block it is preventing the release. Nobody does either,
## so neither does anyone here. It was 7% of all goals: an attacker who had
## stood beside the keeper since the catch headed the overarm throw on the tick
## it left his hand, from fourteen metres, with the goal empty behind them.
static func releasing(ctx: SimContext, p: SimPlayer) -> bool:
	var ball := ctx.ball
	if ctx.hands_release_tick < 0 or ball.last_touch_tick != ctx.hands_release_tick:
		return false
	var k := ctx.players[ball.last_touch_player]
	if not k.is_keeper or k.team == p.team:
		return false
	return SimConsts.horizontal_length(ball.pos - k.pos) < RELEASE_CLEAR


## Out of the hands: thrown overarm, or punted.
static func _release(ctx: SimContext, k: SimPlayer, throwing: bool) -> void:
	_release_from_hands(ctx, k, throwing)
	ctx.hands_release_tick = ctx.tick_index


static func _release_from_hands(ctx: SimContext, k: SimPlayer, throwing: bool) -> void:
	if throwing:
		var mate := _short_option(ctx, k)
		if mate != null:
			ctx.ball.pos = Vector3(k.pos.x, SimSetPiece.THROW_HEIGHT, k.pos.z) + k.heading_dir() * HOLD_REACH
			var d := k.dist_to(mate.pos)
			# Flat and fast. A keeper's throw is aimed at a full-back's chest, not
			# hung up for him, and it used to be rolled along the grass -- which is
			# a pass, and cannot be animated as a throw because it is not one.
			SimTouch.lofted_pass(ctx, k, mate.pos + mate.vel * 0.3, clampf(0.35 + d * 0.022, 0.35, 1.0),
				mate.id, SimTelemetry.Touch.KEEPER_THROW)
			return
	# In front of the boot, not on his axis: the same offset the hold uses, so the
	# ball is struck from where it has been sitting rather than jumping back into
	# him on the tick it leaves.
	ctx.ball.pos = Vector3(k.pos.x, PUNT_HEIGHT, k.pos.z) + k.heading_dir() * HOLD_REACH
	var target := _long_option(ctx, k)
	var punted := ctx.nearest_to(target, k.team, k.id)
	SimTouch.lofted_pass(ctx, k, target, 2.2, punted.id if punted != null else -1, SimTelemetry.Touch.LOFTED_PASS)


# --- Positioning ------------------------------------------------------------


## The arc a keeper holds when nothing in particular is happening: on the line
## between the ball and the centre of his goal, at a depth that grows with the
## ball's distance -- on his line for a close shot, sweeping high when play is
## away at the other end.
##
## Public because the restart code needs it too. A keeper used to be positioned
## for a set piece by `SimShape.shape_position`, like an outfielder, and that
## function slides the whole formation toward the ball: at the opposition's goal
## kick it put him nearly thirty metres off his own line and walking further,
## which is a shape for a centre-half and not for a goalkeeper.
static func station(ctx: SimContext, k: SimPlayer, ball: Vector3, defend := false) -> Vector3:
	if way_round and not defend and ctx.in_play and ctx.possession_team == k.team:
		return _support_station(ctx, k, ball)
	var goal := angle_point(ctx, k, ball)
	var to_ball := SimConsts.horizontal(ball - goal)
	var distance: float = maxf(to_ball.length(), 0.1)
	var dir := to_ball / distance
	var depth: float = clampf(0.45 + distance * DEPTH_PER_METRE, 0.45, DEPTH_MAX)
	depth *= lerpf(0.7, 1.25, k.attrs.command)
	var at := goal + dir * depth + _misjudged(k, dir)
	# Never stray outside the width of the six-yard area unless coming for a ball.
	at.z = clampf(at.z, -ctx.pitch.goal_area_half_width - 2.5, ctx.pitch.goal_area_half_width + 2.5)
	if honest_station:
		# Out wide, the line to the ball runs along his goal line, and
		# following it put him outside his post and further off his line than
		# the ball: he holds the near post instead, inside it, and is no
		# further out than `WIDE_DEPTH` of the ball's own distance.
		var line := ctx.pitch.own_goal(k.team)
		var side := signf(line.x)
		at.z = clampf(at.z, line.z - ctx.pitch.goal_half_width + POST_INSIDE, line.z + ctx.pitch.goal_half_width - POST_INSIDE)
		var most := maxf(0.45, absf(ball.x - line.x) * WIDE_DEPTH)
		if (line.x - at.x) * side > most:
			at.x = line.x - side * most
	return at


## Experiment switch: where he stands is his positioning. On the line that
## halves the angle the posts make from the ball, not the line to the middle
## of the goal -- from out wide the middle's line leaves the near post open by
## the difference -- and off it by a misjudgement that wanders
## (`SimPlayer.station_error`, `_drift_misjudgement`), small for a good
## positioner and up to `MISJUDGE_ACROSS` and `MISJUDGE_DEPTH` for a poor one.
## Off, he stood on the middle's line exactly, whoever he was, and nothing of
## his read `positioning`. On since 2026-10-22; false is the middle's line.
static var honest_station := true
const MISJUDGE_ACROSS := 0.6
## Out wide: how far inside the post he stands, and how far off his line, as
## a share of the ball's distance from it.
const POST_INSIDE := 0.4
const WIDE_DEPTH := 0.6
const MISJUDGE_DEPTH := 1.0
const MISJUDGE_GOOD := 0.08
## How long a misjudgement lasts, in seconds, before it is another.
const MISJUDGE_SECONDS := 1.5


## The point of his goal line the angle's halving line meets, from `ball`:
## the posts' split in the ratio of their distances (the bisector theorem).
## The middle of the goal without `honest_station`.
static func angle_point(ctx: SimContext, k: SimPlayer, ball: Vector3) -> Vector3:
	var goal := ctx.pitch.own_goal(k.team)
	if not honest_station:
		return goal
	var near := goal + Vector3(0.0, 0.0, -ctx.pitch.goal_half_width)
	var far := goal + Vector3(0.0, 0.0, ctx.pitch.goal_half_width)
	var a := SimConsts.horizontal_length(near - ball)
	var b := SimConsts.horizontal_length(far - ball)
	return near.lerp(far, a / maxf(a + b, 1e-4))


## His misjudgement of a station along `dir`, the line from his goal to the ball.
static func _misjudged(k: SimPlayer, dir: Vector3) -> Vector3:
	if not honest_station:
		return Vector3.ZERO
	return Vector3(-dir.z, 0.0, dir.x) * k.station_error.x + dir * k.station_error.y


## The misjudgement wanders: each tick it is pulled back toward none and
## pushed by a draw, so it holds about `MISJUDGE_SECONDS` and has the spread
## his positioning gives it.
static func _drift_misjudgement(ctx: SimContext, k: SimPlayer) -> void:
	var dt := SimConsts.DT
	var keep := dt / MISJUDGE_SECONDS
	var poor: float = 1.0 - k.attrs.positioning
	var across: float = lerpf(MISJUDGE_GOOD, MISJUDGE_ACROSS, poor)
	var depth: float = lerpf(MISJUDGE_GOOD, MISJUDGE_DEPTH, poor)
	var push := sqrt(2.0 * keep)
	k.station_error.x += -k.station_error.x * keep + across * push * ctx.rng.gauss_clamped(0.0, 1.0, 3.0)
	k.station_error.y += -k.station_error.y * keep + depth * push * ctx.rng.gauss_clamped(0.0, 1.0, 3.0)


## How high a keeper's hands go, standing.
##
## A head reaches 2.35 m and this is the difference between claiming a cross and
## watching one drop over the top of everybody. It is the one advantage he has in
## a crowded six-yard box, and until it existed a ball hung up in his own area was
## somebody else's ball.
const CLAIM_HEIGHT := 2.8
## How far from him he can claim it, horizontally. A step and two hands, which
## goes further than a boot: `GATHER_RANGE` is a keeper picking a ball up off the
## floor and this is one coming to take it out of the air.
const CLAIM_RANGE := 1.9
## The margin, in seconds, by which he has to beat the first attacker to a ball
## he can only get his head to. Scaled by `command`, which is the whole of what
## the attribute means: a commanding keeper comes for balls a nervous one leaves.
const CLAIM_LEAD := 0.2
## How far up the pitch a ball in the air is worth walking the forecast for.
const CLAIM_SIGHT := 24.0


## Where to go and claim a ball in the air, or Vector3.INF to stay at home.
##
## The rule has two halves and the height decides which one applies. Above head
## reach the ball is his and nobody else's -- that is what hands are for, and he
## needs only to be there when it arrives. Between his boot and the top of a
## jumping centre-half it is a contest like any other, so he has to beat the
## first attacker to it by a margin or leave it to his defenders. A keeper who
## comes for everything is the one who gets lobbed, and a keeper who comes for
## nothing is the one a cross goes over.
##
## Only inside his own area, because outside it he may not use his hands and a
## claim that ends there is not a claim.
static func _claim_target(ctx: SimContext, k: SimPlayer) -> Vector3:
	var ball := ctx.ball
	if ball.grounded or ball.pos.y <= SimConsts.FOOT_REACH_HEIGHT:
		return Vector3.INF
	if ctx.possession_team == k.team:
		return Vector3.INF
	var goal := ctx.pitch.own_goal(k.team)
	if absf(ball.pos.x - goal.x) > ctx.pitch.penalty_depth + CLAIM_SIGHT:
		return Vector3.INF
	var boldness: float = lerpf(0.8, 1.2, k.attrs.command)
	var traj := ctx.trajectory_now()
	# Where he reads it dropping: an outswinger read straight has him off his
	# line for a ball that is not coming to him.
	var read := SimTrajectory.bend_read(k)
	for i in range(0, traj.count, 2):
		var sample := traj.at(i, read)
		if sample.y <= SimConsts.FOOT_REACH_HEIGHT or sample.y > CLAIM_HEIGHT * boldness:
			continue
		var at := Vector3(sample.x, 0.0, sample.z)
		if not ctx.pitch.in_own_penalty_area(k.team, at):
			continue
		var t := traj.time_of_index(i)
		var mine := SimValueField.time_to_arrive(k, at, SimValueField.reaction_of(k) * 0.6)
		if mine > t:
			continue
		if sample.y > SimConsts.HEAD_REACH_HEIGHT:
			return at
		var needed := CLAIM_LEAD / boldness
		var contested := false
		for oid in ctx.opponent_ids(k.team):
			var o := ctx.players[oid]
			if not o.on_pitch:
				continue
			if SimValueField.time_to_arrive(o, at, SimValueField.reaction_of(o)) < mine + needed:
				contested = true
				break
		if not contested:
			return at
	return Vector3.INF


static func _position(ctx: SimContext, k: SimPlayer) -> void:
	# The movement layer's ladder does not run for him, so his look is cleared
	# here: a claim, a sweep and a one-on-one are sprints, and the body goes
	# with them; the arc is held facing the ball.
	k.look_target = Vector3.INF
	var hold_at := station(ctx, k, ctx.ball.ground_pos())

	# A cross, a lofted ball or a clearance dropping into his own area. Ahead of
	# the sweep because it is the same decision made about a ball that has not
	# come down yet, and the sweep cannot see one: it only looks at the part of
	# the forecast a man could already head.
	var claim := _claim_target(ctx, k)
	if claim != Vector3.INF:
		k.steer_to(ctx.pitch.clamp_to_pitch(claim, 0.3), INF)
		return

	# Come off the line for a through ball when the keeper beats the attacker
	# to it. This is the whole of "sweeper keeper" -- a time comparison, not a
	# behaviour switch.
	var sweep := _sweep_target(ctx, k)
	if sweep != Vector3.INF:
		k.steer_to(sweep, INF)
		return

	# A man running clean through is the other case, and it is not a race for a
	# loose ball, so `_sweep_target` never sees it.
	var meet := _one_on_one(ctx, k)
	if meet != Vector3.INF:
		k.steer_to(ctx.pitch.clamp_to_pitch(meet, 0.3), INF)
		return

	# Set on the plant: an opponent winding up a strike inside range
	# (`SimPlayer.strike_at`) is a ball about to come, and a keeper still
	# walking when it does is beaten by his own feet. He stands, on the ball,
	# until it is struck, and dives on the strike.
	if _strike_coming(ctx, k):
		k.look_target = ctx.ball.ground_pos()
		k.desired_vel = Vector3.ZERO
		return

	# A man who can shoot: come off the line at him. The arc above is a
	# resting depth; this is the depth at which his reach covers the goal as
	# the shooter sees it.
	var narrowed := _narrowed_station(ctx, k, hold_at)
	k.look_target = ctx.ball.ground_pos()
	k.steer_to(ctx.pitch.clamp_to_pitch(narrowed, 0.3), k.max_speed() * NARROW_PACE)


## Where he will stand `seconds` from now for a man on the ball at `ball`: the
## station `_position` narrows to for him (or the arc, out of its range),
## reached at the pace he narrows at once he has reacted. For pricing a shot
## struck later (`SimShotOptions.expected_goals`' delay), which otherwise
## meets him where he stands at the decision.
##
## `narrows` false is a ball still on its way to the man who will strike it:
## the keeper narrows on a man with the ball (`_narrowed_station`), and until
## then he goes to the station for where it is going.
static func priced_stand(ctx: SimContext, k: SimPlayer, ball: Vector3, seconds: float,
		narrows := true) -> Vector3:
	var want := station(ctx, k, ball, true)
	if narrows:
		want = _narrowed_for(ctx, k, ball, want, false)
	var run := k.max_speed() * NARROW_PACE * maxf(seconds - SimValueField.reaction_of(k), 0.0)
	var now := SimConsts.horizontal(k.pos)
	var to := SimConsts.horizontal(want) - now
	var at := now + to * minf(run / maxf(to.length(), 1e-4), 1.0)
	return Vector3(at.x, k.pos.y, at.z)


## The share of his top speed he narrows at (`_position`).
const NARROW_PACE := 0.7


## An opponent in his wind-up inside `NARROW_RANGE` of this goal.
##
## With `honest_station` he sets once he has read it coming: `SET_READ_POOR`
## to `SET_READ_GOOD` seconds before the strike, by positioning. Off, he set
## the tick the wind-up began, whoever he was.
const SET_READ_POOR := 0.12
const SET_READ_GOOD := 0.45


static func _strike_coming(ctx: SimContext, k: SimPlayer) -> bool:
	if SimConsts.horizontal_length(ctx.ball.pos - ctx.pitch.own_goal(k.team)) \
			> (SHOT_RANGE if honest_station else NARROW_RANGE):
		return false
	var read: float = lerpf(SET_READ_POOR, SET_READ_GOOD, k.attrs.positioning)
	for oid in ctx.opponent_ids(k.team):
		var o := ctx.players[oid]
		if o.strike_at >= 0 and o.on_pitch:
			if not honest_station or float(o.strike_at - ctx.tick_index) * SimConsts.DT <= read:
				return true
	return false


## Narrowing the angle. With the ball at an opponent's feet inside
## `NARROW_RANGE`, the keeper stands where what he covers either side of him
## (`NARROW_REACH`, set and stepping) closes the goal from the shooter's point
## of view: depth `D * (1 - reach / half_width)` along the line from the goal
## to the ball. Capped at `NARROW_MAX` so he is never chipped from thirty
## metres, and only for a ball in front of the goal -- a ball out by the
## byline is covered from the near post, and coming down its line abandons
## the far one. Everything the trade costs is already in the save model: a
## keeper who comes out has less time to extend his dive and less angle to
## cover, and the chip is priced against his distance off the line.
const NARROW_RANGE := 24.0
const NARROW_MAX := 6.5
const NARROW_REACH := 2.4
## Tangent of the widest angle off the goal's normal the rule applies at.
const NARROW_ANGLE := 1.2


static func _narrowed_station(ctx: SimContext, k: SimPlayer, hold_at: Vector3) -> Vector3:
	if ctx.possession_team == k.team or ctx.possession_player < 0 \
			or ctx.possession_player >= ctx.players.size():
		return hold_at
	var carrier := ctx.players[ctx.possession_player]
	if carrier.team == k.team or not carrier.on_pitch:
		return hold_at
	var ball := ctx.ball.ground_pos()
	if carrier.dist_to(ball) > SimConsts.CONTROL_RANGE:
		return hold_at
	return _narrowed_for(ctx, k, ball, hold_at)


## The narrowed station's geometry for a man on the ball at `ball`.
static func _narrowed_for(ctx: SimContext, k: SimPlayer, ball: Vector3, hold_at: Vector3,
		cached := true) -> Vector3:
	var goal := ctx.pitch.own_goal(k.team)
	var to_ball := SimConsts.horizontal(ball - goal)
	var dx: float = absf(to_ball.x)
	if dx < 1.0 or absf(to_ball.z) > dx * NARROW_ANGLE:
		return hold_at
	var distance := to_ball.length()
	if distance > (SHOT_RANGE if honest_station else NARROW_RANGE):
		return hold_at
	goal = angle_point(ctx, k, ball)
	to_ball = SimConsts.horizontal(ball - goal)
	distance = to_ball.length()
	if honest_station:
		return goal + to_ball / distance * _best_depth(ctx, k, ball, goal, cached) + _misjudged(k, to_ball / distance)
	var reach: float = NARROW_REACH * lerpf(0.85, 1.15, k.attrs.command)
	var depth: float = distance * (1.0 - reach / ctx.pitch.goal_half_width)
	depth = minf(depth, NARROW_MAX * lerpf(0.85, 1.15, k.attrs.command))
	var at := goal + to_ball / distance * depth
	# Never deeper than the arc already has him.
	if SimConsts.horizontal_length(at - goal) <= SimConsts.horizontal_length(hold_at - goal):
		return hold_at
	return at


## With `honest_station`, how deep he stands on the angle's line for a man
## who can shoot from inside `SHOT_RANGE`: of `DEPTHS`, the one that leaves
## least of the goal open by his own model (`beaten_chance` over the mouth,
## the share of it a strike there beats him), and where a chip does not go
## over him for good (`_chipped`), the shallower on a tie. Coming out
## takes away angle and gives away the time to dive and the net behind him;
## the models are what weigh them, so where he stands and what a shot against
## him is priced at are one keeper. The strike is the man on the ball's, at
## `TYPICAL_POWER`. Read again when the ball has moved `DEPTH_STALE` or
## `DEPTH_TICKS` have passed (`SimPlayer.station_depth`). Off, the depth was
## where `NARROW_REACH` closed the angle, capped, and scaled by command.
const SHOT_RANGE := 32.0
const DEPTHS := [0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5]
## The mouth as `GOAL_COLUMNS` across, `GOAL_EDGE` in from each post, at
## `GOAL_HEIGHTS`.
const GOAL_COLUMNS := 7
const GOAL_EDGE := 0.25
const GOAL_HEIGHTS := [0.3, 1.6]
const TYPICAL_SPEED := 24.0
const TYPICAL_POWER := 0.9
const TYPICAL_WINDUP := 0.3
const DEPTH_STALE := 0.4
const DEPTH_TICKS := 12


static func _best_depth(ctx: SimContext, k: SimPlayer, ball: Vector3, mid: Vector3, cached := true) -> float:
	if cached and k.station_depth_ball.is_finite() \
			and SimConsts.horizontal_length(ball - k.station_depth_ball) < DEPTH_STALE \
			and ctx.tick_index - k.station_depth_tick < DEPTH_TICKS:
		return k.station_depth
	var goal := ctx.pitch.own_goal(k.team)
	var line := SimConsts.horizontal(ball - mid)
	var dist := line.length()
	var dir := line / maxf(dist, 1e-4)
	var from := Vector3(ball.x, SimConsts.BALL_RADIUS, ball.z)
	var shooter: SimPlayer = null
	if ctx.possession_player >= 0 and ctx.possession_player < ctx.players.size() \
			and ctx.players[ctx.possession_player].team != k.team:
		shooter = ctx.players[ctx.possession_player]
	var speed: float = SimTouch.shot_speed(shooter, TYPICAL_POWER, goal - from) if shooter != null else TYPICAL_SPEED
	var half: float = ctx.pitch.goal_half_width - GOAL_EDGE
	var best_depth: float = DEPTHS[0]
	var best := INF
	for depth in DEPTHS:
		if depth > dist - 1.5:
			break
		var stand := mid + dir * float(depth)
		var open := 0.0
		for i in GOAL_COLUMNS:
			var z := goal.z + lerpf(-half, half, float(i) / float(GOAL_COLUMNS - 1))
			for y in GOAL_HEIGHTS:
				open += beaten_chance(ctx, k, from, Vector3(goal.x, y, z), speed, 0.0, TYPICAL_WINDUP, 0.0, stand,
					0.0, 0.0, false)
		open /= float(GOAL_COLUMNS * GOAL_HEIGHTS.size())
		if shooter != null and _chipped(ctx, k, SimConsts.horizontal_length(goal - from), float(depth), stand):
			open = 1.0
		if open < best - 1e-3:
			best = open
			best_depth = depth
	if cached:
		k.station_depth_ball = ball
		k.station_depth_tick = ctx.tick_index
		k.station_depth = best_depth
	return best_depth


## Whether a chip from `distance` out beats him standing `depth` off his
## line: the chip's arc (`SimTouch.chip_flight`, drag left out) is over him
## (`_over`) where he stands, and his recovery cannot get him back
## before it comes down (`RECOVER_COMMIT`): his run back from `stand` as the
## act's own legs make it (`SimValueField.time_to_arrive_from`).
static func _chipped(ctx: SimContext, k: SimPlayer, distance: float, depth: float, stand: Vector3) -> bool:
	if distance < CHIP_NEAR or distance > CHIP_FAR:
		return false
	var flight := SimTouch.chip_flight(distance)
	var apex := 9.81 * flight * flight / 8.0
	var u := clampf((distance - depth) / (distance + CHIP_BEHIND), 0.0, 1.0)
	if not _over(ctx, k, SimConsts.BALL_RADIUS + 4.0 * apex * u * (1.0 - u)):
		return false
	var goal_x := ctx.pitch.own_goal(k.team).x
	var back := Vector3(goal_x - signf(goal_x) * RECOVER_DEPTH, 0.0, stand.z)
	var still := k.vel
	k.vel = Vector3.ZERO
	var t := SimValueField.time_to_arrive_from(k, stand, back, reaction_for(k, 0.0))
	k.vel = still
	return t > flight - RECOVER_COMMIT
## Where a chip is offered from (`SimShotOptions.add_chip`) and how far over
## the line it is aimed to drop.
const CHIP_NEAR := 7.0
const CHIP_FAR := 26.0
const CHIP_BEHIND := 0.8


## How far out a carrier has to be before the keeper stops thinking about him.
##
## Thirty was the first try and it is a keeper who lives outside his box. A
## carrier thirty metres out has three seconds of running still to do and any
## number of things to do instead, and coming for him is not brave, it is
## abandoning the goal on a guess. Twenty-two is the edge of the D.
const ONE_ON_ONE_RANGE := 22.0
## A defender inside this cone, goal-side of the carrier, means somebody is
## covering and the keeper stays home. It widens toward the goal because a
## defender who is nearly level with the goal covers a much broader angle of it
## than one still back at the ball -- a flat corridor called half the covered
## breaks one-on-ones and sent the keeper out for them.
const COVER_WIDTH := 4.0
const COVER_SPREAD := 0.45
## And how hard the carrier has to be running at goal. Anything slower is a man
## with the ball near the box, which is most of a match.
const RUNNING_AT_GOAL := 2.5
## How much of the distance to the carrier the keeper takes off him, and the
## furthest out he will go doing it.
const CLOSE_DOWN_FRACTION := 0.55
const CLOSE_DOWN_MAX := 15.0
## Inside this, he stops narrowing the angle and goes for the ball.
const SMOTHER_RANGE := 5.0


## Where to stand when somebody is through on goal, or Vector3.INF if nobody is.
##
## The station in `_position` is an arc: 0.45 m off the line plus 0.17 per metre
## of ball distance, so a striker clean through from twelve metres out finds the
## keeper two and a half metres off his line, waiting for him. That is the one
## situation in football where a goalkeeper does the opposite of waiting. All he
## owns in a one-on-one is the angle he can take away, and the angle is worth
## more the further from his own goal he takes it -- standing still and letting
## the striker choose his corner is giving away the only thing he has.
##
## Written as a comparison rather than as a mode, like everything else in this
## module. There is no "one-on-one state": there is a carrier, a distance, a test
## for whether anybody is covering, and a station that comes out to meet him and
## goes back when a defender gets across. Inside `SMOTHER_RANGE` he stops
## narrowing and goes at the ball, which is the moment the whole thing is decided
## and is worth being able to see.
static func _one_on_one(ctx: SimContext, k: SimPlayer) -> Vector3:
	if ctx.possession_team == k.team or ctx.possession_player < 0:
		return Vector3.INF
	if ctx.possession_player >= ctx.players.size():
		return Vector3.INF
	var carrier := ctx.players[ctx.possession_player]
	if carrier.team == k.team or not carrier.on_pitch:
		return Vector3.INF
	var goal := ctx.pitch.own_goal(k.team)
	var to_goal := SimConsts.horizontal(goal - carrier.pos)
	var range_to_goal: float = to_goal.length()
	if range_to_goal > ONE_ON_ONE_RANGE or range_to_goal < 0.5:
		return Vector3.INF
	var dir := to_goal / range_to_goal
	# Running at the goal, not across the face of it. A man carrying it along the
	# byline is not through, however close he is.
	if carrier.vel.dot(dir) < RUNNING_AT_GOAL:
		return Vector3.INF
	# Nor is a man in along the byline running at it (`honest_station`): out
	# there the keeper holds his near post, and going out at him left the
	# cut-back an open goal.
	if honest_station and absf(to_goal.z) > absf(to_goal.x) * NARROW_ANGLE:
		return Vector3.INF

	for pid in ctx.team_players[k.team]:
		var d := ctx.players[pid]
		if d.id == k.id or not d.on_pitch:
			continue
		var rel := SimConsts.horizontal(d.pos - carrier.pos)
		var along: float = rel.dot(dir)
		if along < -1.5 or along > range_to_goal:
			continue
		if absf(rel.x * -dir.z + rel.z * dir.x) <= COVER_WIDTH + COVER_SPREAD * maxf(along, 0.0):
			return Vector3.INF

	if range_to_goal <= SMOTHER_RANGE:
		return ctx.ball.ground_pos()
	var limit: float = minf(CLOSE_DOWN_MAX, ctx.pitch.penalty_depth - 1.0)
	var advance: float = minf(range_to_goal * CLOSE_DOWN_FRACTION
		* lerpf(0.8, 1.15, k.attrs.command), limit)
	return goal - dir * advance


## Returns the point to sweep to, or Vector3.INF if the keeper should hold.
##
## Cheap rejections first: this walks the forecast against every opponent, so it
## must not run when the ball is nowhere near our goal.
static func _sweep_target(ctx: SimContext, k: SimPlayer) -> Vector3:
	if ctx.possession_team == k.team:
		return Vector3.INF
	var goal_x := ctx.pitch.own_goal(k.team).x
	if absf(ctx.ball.pos.x - goal_x) > ctx.pitch.penalty_depth + 26.0:
		return Vector3.INF
	if ctx.tick_index % SimConsts.OFF_BALL_DECISION_TICKS != k.id % SimConsts.OFF_BALL_DECISION_TICKS:
		return Vector3.INF
	var traj := ctx.trajectory_now()
	var goal := ctx.pitch.own_goal(k.team)
	var read := SimTrajectory.bend_read(k)
	for i in range(0, traj.count, 2):
		var sample := traj.at(i, read)
		if sample.y > SimConsts.HEAD_REACH_HEIGHT:
			continue
		# Only inside our own third, and only inside the penalty area: a keeper
		# who sweeps to the halfway line is a bug, not a sweeper keeper.
		if absf(sample.x - goal.x) > ctx.pitch.penalty_depth + 4.0:
			continue
		var t := traj.time_of_index(i)
		var keeper_time := SimValueField.time_to_arrive(k, sample, SimValueField.reaction_of(k) * 0.6)
		if keeper_time > t + 0.1:
			continue
		# Would an attacker beat us to it?
		var attacker_time := INF
		for oid in ctx.opponent_ids(k.team):
			var o := ctx.players[oid]
			if o.on_pitch:
				attacker_time = minf(attacker_time, SimValueField.time_to_arrive(o, sample, SimValueField.reaction_of(o)))
		if keeper_time < attacker_time - 0.15:
			return Vector3(sample.x, 0.0, sample.z)
	return Vector3.INF


# --- Shot response ----------------------------------------------------------


static func _shot_response(ctx: SimContext, k: SimPlayer) -> void:
	# The crossing test walks the whole forecast, so reject early: the ball has
	# to be moving toward this goal, fast, and in this half.
	var goal_x := ctx.pitch.own_goal(k.team).x
	if ctx.ball.vel.x * signf(goal_x) <= 1.0 or absf(ctx.ball.pos.x - goal_x) > 45.0:
		if not ctx.keeper_state.is_empty():
			ctx.keeper_state.erase(k.id)
		return
	var crossing := _goal_line_crossing(ctx, k)
	var state: Dictionary = ctx.keeper_state.get(k.id, {})
	if crossing.is_empty():
		if not state.is_empty():
			ctx.keeper_state.erase(k.id)
		return

	var shot_id: int = ctx.ball.last_touch_tick
	if state.get("shot", -1) != shot_id:
		# A new attempt on goal. Sample a reaction time, scaled by reflexes.
		var striker_id := ctx.ball.last_touch_player
		var windup: float = ctx.players[striker_id].struck_windup \
			if striker_id >= 0 and striker_id < ctx.players.size() else 0.0
		var reaction := reaction_for(k, windup,
			maxf(ctx.rng.gauss_clamped(REACTION_MEAN, REACTION_SD, 2.5), 0.06))
		state = {
			"shot": shot_id,
			"react_ticks": int(round(reaction * float(SimConsts.TICK_HZ))),
			"resolved": false,
			"spread": _spreads(k, ctx.ball.last_touch_pos),
		}
		ctx.keeper_state[k.id] = state
		if state["spread"]:
			k.play_anim(SimConsts.Anim.KEEPER_SPREAD, SPREAD_HOLD)

	if state["resolved"]:
		_take_the_save(ctx, k, state)
		return
	# Through his body while he is still reading it: it hits him.
	if _through_body(ctx, k, bool(state["spread"])):
		state["resolved"] = true
		_body_save(ctx, k, state, ctx.ball.pos, SimConsts.horizontal_length(ctx.ball.pos - k.pos), 0.0,
			ctx.ball.vel.length())
		return
	if state["react_ticks"] > 0:
		state["react_ticks"] -= 1
		return

	var point: Vector3 = crossing["point"]
	var time_left: float = crossing["time"]
	# Going over him, with time: back toward where it crosses, and he goes
	# for it only when it is coming down to him (`honest_station`). Off, he
	# shuffled across where he stood, and a chip over a keeper off his line
	# was a goal however long it hung.
	if honest_station and time_left > RECOVER_COMMIT and _over_him(ctx, k):
		var back := ctx.pitch.own_goal(k.team).x - signf(ctx.pitch.own_goal(k.team).x) * RECOVER_DEPTH
		k.steer_to(Vector3(back, 0.0, clampf(point.z, -ctx.pitch.goal_half_width, ctx.pitch.goal_half_width)), INF)
		k.look_target = ctx.ball.ground_pos()
		return
	if time_left > SET_UNTIL:
		# Coming down in front of him where he can take it: he goes to meet
		# it, as he would a cross (`_claim_target`), rather than waiting on his
		# spot for it to bounce past him (`honest_station`).
		var claim := _claim_target(ctx, k) if honest_station else Vector3.INF
		if claim != Vector3.INF:
			# Until it is all but on him: he takes it where he went to.
			state["claiming"] = true
			k.steer_to(ctx.pitch.clamp_to_pitch(claim, 0.3), INF)
			if _closest_approach(ctx, k, crossing["index"]).y > CLAIM_COMMIT:
				return
		elif not state.get("claiming", false):
			# Still time to set: step to where he reads the ball passing him.
			# Gone to claim it and no longer first anywhere, he goes for it
			# from where he is, now, and does not wait on the line he left.
			var seen := ctx.trajectory_now().at(int(_closest_approach(ctx, k, crossing["index"]).z),
				SimTrajectory.bend_read(k))
			k.steer_to(Vector3(seen.x, 0.0, seen.z), INF)
			return

	# Where does the ball actually come closest to the keeper, and when?
	#
	# Measuring to the goal-line crossing instead is a real mistake: a keeper who
	# has come three metres off the line is much closer to a shot passing them
	# than to where it would eventually cross, and would be given no credit for
	# narrowing the angle -- which is the entire point of coming off the line.
	#
	# And he sets off for the ball he reads, not the ball there is
	# (`SimTrajectory.seen`), and pays what the bend took from him on top of
	# the margin (`_misread_cost`): all of it when it bent away from him, only
	# the sideways part when it bent into his dive. A shot with no bend to
	# misread is the same save it was.
	var traj := ctx.trajectory_now()
	var approach := _best_approach(ctx, k, crossing["index"])
	var at: Vector3 = traj.points[int(approach.z)]
	var read_at := traj.at(int(approach.z), SimTrajectory.bend_read(k))
	var misread := _misread_cost(k, at, read_at)
	var margin: float = approach.x + misread
	# When it gets to him, and how much of that he has to dive in.
	var arrive: float = approach.y
	var dive_time: float = arrive - _unset(k, at)

	# Reach envelope: an ellipsoid that grows over the dive duration, sized by
	# height and agility.
	# How far out it was struck, for the fit (`SimMatchConfig.fit_by_range`).
	var struck_from := SimConsts.horizontal_length(ctx.ball.last_touch_pos - ctx.pitch.own_goal(k.team))
	var reach := reach_at(ctx, k, dive_time, struck_from)
	# On the floor from the last one: a body in the way, not a dive.
	if k.recovery_ticks > 0:
		reach *= PARRY_DOWN_REACH

	state["resolved"] = true
	var ball_speed := ctx.ball.vel.length()
	# At his body: no dive. He gets behind it and it is his -- held, or spilled
	# off his chest in front of him -- and never through him. The dive and the
	# roll below are for a ball he has to reach for.
	# In his line and no higher than his hands over his head: the reach-space
	# margin weighs height up from the hips, and read alone it sent a keeper
	# diving at a ball at his own face.
	if SimConsts.horizontal_length(at - k.pos) <= _body_width(k, bool(state.get("spread", false)), at.y) \
			and misread < BODY_SAVE and at.y <= k.head_reach() + BODY_HANDS_UP and k.recovery_ticks <= 0:
		_body_save(ctx, k, state, at, margin, arrive, ball_speed)
		return
	if margin > reach:
		# Beaten. The keeper still dives, which is what the player sees -- and
		# lands short of the ball's line, not on it (`MISS_SHORT`). Beaten by
		# the bend, he dives at the ball he read.
		var dive_at := read_at if misread > MISS_SHORT else at
		var side := SimConsts.Anim.DIVE_LEFT if dive_at.z < k.pos.z else SimConsts.Anim.DIVE_RIGHT
		_dive(ctx, k, dive_at, arrive, _short_of(k, dive_at, reach), side)
		_record_facing(ctx, k, margin, reach, false, false, misread)
		return

	var closeness: float = 1.0 - clampf(margin / maxf(reach, 0.01), 0.0, 1.0)
	var save_chance := save_odds(ctx, k, closeness, ball_speed, struck_from)
	var side := SimConsts.Anim.DIVE_LEFT if point.z < k.pos.z else SimConsts.Anim.DIVE_RIGHT
	if not ctx.rng.chance(save_chance):
		# Within reach and not saved: he got there a hand short, and the dive
		# says so. Dived all the way, his body landed in the ball's line and
		# it went through him.
		_dive(ctx, k, at, arrive, _short_of(k, at, reach), side)
		_record_facing(ctx, k, margin, reach, true, false, misread)
		return
	_dive(ctx, k, at, arrive, reach, side)
	_record_facing(ctx, k, margin, reach, true, true, misread)

	# Saved. Parry versus catch is decided by margin and ball speed.
	var can_catch := closeness > 0.55 and ball_speed < 24.0 and ctx.rng.chance(lerpf(0.2, 0.9, k.attrs.handling))
	# Only a shot goes in the book as a save. This response fires for any ball
	# the forecast has going in -- a cross, a sliced clearance, a pass drifting
	# for the corner of the goal -- and a keeper claiming those has made a
	# claim, not a save. The dive is real either way; the ledger entry is not.
	if _shot_in_flight(ctx, k):
		ctx.log_event(SimTelemetry.Ev.SAVE, {
			"p": k.id,
			"team": k.team,
			"caught": can_catch,
			"margin": margin,
			"speed": ball_speed,
			"minute": ctx.minute(),
		})
	_resolve_pass_of_shot(ctx, k)
	# Decided, not yet done. The keeper commits before he can know — that is what
	# a dive is — but the ball keeps flying, and is taken when it arrives.
	state["caught"] = can_catch
	state["closeness"] = closeness
	state["save_tick"] = ctx.tick_index + int(round(arrive * float(SimConsts.TICK_HZ)))


## Seconds before it crosses his line that he stops setting and goes for it
## (`_shot_response`).
const SET_UNTIL := 0.9
## Experiment switch: the keeper's half of a shot priced by the act's own
## response run on the forecast of the ball priced (`_beaten_on_forecast`):
## its real flight, the ball through his body on the way, his recovery under
## one going over him, his claim of one coming down in front of him, else
## where along it he has most reach to spare after his reaction
## (`best_approach`), his reach by then and the save odds. Off, a straight
## road read level with him: a shot from range is struck up and dropping, and
## passed a keeper 6 m out at 2 m where the line had 0.4. The keeper's own
## depth search (`_best_depth`, a hundred typical shots a look) stays on the
## straight road: on the forecast it cost a match 1.6 s. In
## `tools/_keeper_drill.gd --chosen` (with `SimMatch.goal_at_line`) goals a
## shot priced against scored, off:
## 6-10 m 0.59 v 0.61, 11-17 m 0.29 v 0.29, 17-23 m 0.14 v 0.16, 24-32 m
## 0.08 v 0.13, the angle 0.24 v 0.22; on: 0.62 v 0.63, 0.25 v 0.30, 0.13 v
## 0.16, 0.10 v 0.13, 0.19 v 0.22. On since 2026-10-23; false is the road.
static var priced_by_forecast := true
static var _fc_ball := SimBall.new()
static var _fc_cache := {}
static var _fc_tick := -1
## And the match it was kept for: two matches at the same tick (a match and
## its clone, `tests/test_clone.gd`) must not answer from each other's.
static var _fc_owner := 0
## How many of the shared forecast's horizons the price's runs to the line,
## and the pace below which a ball on the grass has died short of it.
const FORECAST_LONG := 4
const SHORT_PACE := 0.5


## The forecast of a ball struck from `from` at `aim` at `speed` with `curl`,
## to the goal line: kept for the tick, since a decision prices the same
## strike at several aims and from several men.
static func _forecast(ctx: SimContext, from: Vector3, aim: Vector3, speed: float,
		curl: float) -> Array:
	if _fc_tick != ctx.tick_index or _fc_owner != ctx.get_instance_id():
		_fc_cache.clear()
		_fc_tick = ctx.tick_index
		_fc_owner = ctx.get_instance_id()
	var key := [from.snappedf(0.05), aim.snappedf(0.05), roundi(speed * 4.0), roundi(curl * 10.0)]
	if _fc_cache.has(key):
		return _fc_cache[key]
	var spin := Vector3.UP * curl
	_fc_ball.pos = from
	_fc_ball.grounded = from.y <= SimConsts.BALL_RADIUS + 0.01
	_fc_ball.launch(ctx.ballistics.solve_direct(from, aim, speed, ctx.env, spin), spin)
	_fc_ball.grounded = _fc_ball.vel.y <= 0.0 and _fc_ball.grounded
	# Stepped to the line, the ball's own steps (`SimTrajectory.recompute`)
	# and no further, however long a soft one takes; one that dies short of
	# it never gets there.
	var out := PackedVector3Array()
	var vels := PackedVector3Array()
	var gx := absf(aim.x)
	for i in SimConsts.FORECAST_STEPS * FORECAST_LONG:
		_fc_ball.integrate(SimConsts.FORECAST_DT, ctx.env)
		out.append(_fc_ball.pos)
		vels.append(_fc_ball.vel)
		if absf(_fc_ball.pos.x) >= gx:
			break
		if _fc_ball.grounded and _fc_ball.vel.length() < SHORT_PACE:
			out.clear()
			break
	_fc_cache[key] = [out, vels]
	return _fc_cache[key]


## The ball from step `i` of `points` on as a man reads it who cannot see the
## bend still to come: the same ball with its sidespin taken off there
## (`SimTrajectory.seen`), to step `n`.
static func _seen_from(ctx: SimContext, points: PackedVector3Array, vels: PackedVector3Array,
		i: int, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	_fc_ball.pos = points[i]
	_fc_ball.vel = vels[i]
	_fc_ball.spin = Vector3.ZERO
	_fc_ball.grounded = false
	out.append(points[i])
	for j in range(i + 1, n):
		_fc_ball.integrate(SimConsts.FORECAST_DT, ctx.env)
		out.append(_fc_ball.pos)
	return out


## `beaten_chance` by the act's own response (`priced_by_forecast`): over the
## aim error across and up, each ball the forecast's points moved by the
## error in proportion to how far they are from the boot; for each, his body
## if it passes through it, else the point after his reaction where he has
## most reach to spare (`_best_approach`), his reach there and the odds.
static func _beaten_on_forecast(ctx: SimContext, k: SimPlayer, from: Vector3, aim: Vector3,
		speed: float, curl: float, windup: float, spread: float, rise: float, kp: Vector3,
		stepped: float) -> float:
	var fc := _forecast(ctx, from, aim, speed, curl)
	var pts: PackedVector3Array = fc[0]
	if pts.is_empty():
		return 0.0
	var chord := SimConsts.horizontal(aim - from)
	var length := maxf(chord.length(), 1.0)
	var across := Vector3(-chord.z, 0.0, chord.x) / length
	# The error is an angle off the boot (`SimStrikeModel.perturb`), handed
	# over as the miss at the goal's distance; at the aim it is in proportion.
	var at_goal := maxf(SimConsts.horizontal_length(ctx.pitch.own_goal(k.team) - from), 1.0)
	spread *= length / at_goal
	rise *= length / at_goal
	var hands := Vector3(kp.x, 0.85, kp.z)
	var react0 := reaction_for(k, windup) + stepped
	var reaction := react0
	# Over him where it passes him, with time, he goes back toward where it
	# crosses (`honest_station`'s recovery) until `RECOVER_COMMIT` before it
	# does, and goes for it from there.
	if honest_station and pts.size() > 0:
		var level := pts[0]
		var nearest := INF
		for q in pts:
			var hq := SimConsts.horizontal_length(q - hands)
			if hq < nearest:
				nearest = hq
				level = q
		var crossing_t := float(pts.size()) * SimConsts.FORECAST_DT
		if _over(ctx, k, level.y) and crossing_t - react0 > RECOVER_COMMIT:
			var back := Vector3(aim.x - signf(aim.x) * RECOVER_DEPTH, 0.0,
				clampf(pts[pts.size() - 1].z, -ctx.pitch.goal_half_width, ctx.pitch.goal_half_width))
			var run := crossing_t - react0 - RECOVER_COMMIT
			var vmax: float = maxf(k.max_speed(), 0.1)
			var acc: float = maxf(k.max_accel(), 0.1)
			var ramp := vmax / acc
			var covered := 0.5 * acc * run * run if run < ramp else vmax * (run - 0.5 * ramp)
			var to_back := SimConsts.horizontal(back - kp)
			if to_back.length() > 1e-3:
				kp += to_back / to_back.length() * minf(to_back.length(), covered)
			hands = Vector3(kp.x, 0.85, kp.z)
			reaction = crossing_t - RECOVER_COMMIT
	var spread_body := _spreads_at(kp, from)
	var lats: Array = FIVE_POINTS if spread > 0.0 else [[0.0, 1.0]]
	var ups: Array = [[-DRAW_STEP, 1.0 / 6.0], [0.0, 2.0 / 3.0], [DRAW_STEP, 1.0 / 6.0]] if rise > 0.0 else [[0.0, 1.0]]
	# With time to go to it (the act's `time_left > SET_UNTIL`), a ball coming
	# down where he can take it he goes and claims (`_claim_target`).
	var n := pts.size()
	var can_claim: bool = honest_station and n > 0 and float(n) * SimConsts.FORECAST_DT - react0 > SET_UNTIL
	# What does not change with the error: how far along each point is, and
	# his reach by then.
	var fracs := PackedFloat32Array()
	var reaches := PackedFloat32Array()
	var rel := PackedVector3Array()
	fracs.resize(n)
	reaches.resize(n)
	rel.resize(n)
	# `reach_at`, unrolled.
	var scale: float = ctx.config.keeper_reach_scale(length)
	var arm_near: float = ARM_NEAR * k.reach_scale()
	var arm_full: float = ARM_FULL * k.reach_scale()
	var dive_v: float = lerpf(DIVE_SPEED_POOR, DIVE_SPEED_GOOD, k.attrs.agility)
	var dive_cap: float = lerpf(DIVE_TRAVEL_POOR, DIVE_TRAVEL_GOOD, k.attrs.agility)
	for i in n:
		var q := pts[i]
		var fx := q.x - from.x
		var fz := q.z - from.z
		fracs[i] = clampf(sqrt(fx * fx + fz * fz) / length, 0.0, 1.0)
		rel[i] = q - hands
		var t := float(i + 1) * SimConsts.FORECAST_DT - reaction
		if t <= 0.0:
			reaches[i] = -INF
		else:
			var travel: float = 0.5 * dive_v / PUSH_TIME * t * t if t < PUSH_TIME else dive_v * (t - 0.5 * PUSH_TIME)
			reaches[i] = (lerpf(arm_near, arm_full, smoothstep(0.0, ARM_TIME, t)) + minf(travel, dive_cap)) * scale
	# A ball bent hard enough to misread (`SimTrajectory.SEEN_YAW_MIN`), read
	# from where it is when he moves.
	var seen := PackedVector3Array()
	var first := 0
	var read := SimTrajectory.bend_read(k)
	if absf(curl) >= SimTrajectory.SEEN_YAW_MIN and read < 1.0:
		first = clampi(int(ceil(reaction / SimConsts.FORECAST_DT)) - 1, 0, n - 1)
		seen = _seen_from(ctx, pts, fc[1], first, n)
	var top := k.head_reach() + BODY_HANDS_UP
	# `_body_width` and `_lifted`, unrolled: this loop runs for every aim of
	# every shot the decisions weigh.
	var wide_body := _body_width(k, spread_body, 0.0)
	var narrow_body := _body_width(k, false, 0.0)
	var spread_top := SPREAD_HIGH * k.reach_scale() if spread_body else -INF
	var wide2 := wide_body * wide_body
	var narrow2 := narrow_body * narrow_body
	var total := 0.0
	var weight := 0.0
	for g in ups:
		var high := float(g[0]) * rise
		if aim.y + high > ctx.pitch.goal_height:
			continue
		for w in lats:
			var side_shift := float(w[0]) * spread
			if _wide_at(ctx, from, aim + across * side_shift, aim.x):
				continue
			var share := float(w[1]) * float(g[1])
			weight += share
			var shift := across * side_shift + Vector3.UP * high
			var best := -INF
			var best_d := INF
			var best_i := -1
			var body := can_claim and _claims(ctx, k, pts, from, across, side_shift, high, length)
			# From his hands, and on the way from the last point to this one
			# through him, as the act asks it every tick (`_through_body`).
			var lx := from.x - hands.x
			var ly := from.y
			var lz := from.z - hands.z
			for i in (n if not body else 0):
				var fr := fracs[i]
				var r := rel[i]
				var hx := r.x + shift.x * fr
				var py := r.y + hands.y + shift.y * fr
				var hz := r.z + shift.z * fr
				var ax := hx - lx
				var az := hz - lz
				var f: float = clampf(-(lx * ax + lz * az) / maxf(ax * ax + az * az, 1e-6), 0.0, 1.0)
				var by := ly + (py - ly) * f
				var ox := lx + ax * f
				var oz := lz + az * f
				lx = hx
				ly = py
				lz = hz
				if by <= top and ox * ox + oz * oz <= (wide2 if by <= spread_top else narrow2):
					body = true
					break
				var reach_i := reaches[i]
				if reach_i == -INF:
					continue
				var hd := sqrt(hx * hx + hz * hz)
				var dy := maxf(maxf(py - 0.85, 0.0) - OVERHEAD_FREE * maxf(1.0 - hd / OVERHEAD_SPAN, 0.0), 0.0) * VERTICAL_REACH_RATIO
				var d := sqrt(hd * hd + dy * dy)
				if reach_i - d > best:
					best = reach_i - d
					best_d = d
					best_i = i
			var b := 1.0
			if body:
				b = 0.0
			elif best_i >= 0:
				# He went for the ball he read, and pays what the bend took
				# from him on top (`_misread_cost`).
				var reach := best_d + best
				var margin := best_d
				if not seen.is_empty() and best_i >= first:
					var at := pts[best_i] + shift * fracs[best_i]
					var read_at := (seen[best_i - first] + shift * fracs[best_i]).lerp(at, read)
					margin += _misread_cost(k, at, read_at, kp)
				if margin <= reach:
					b = 1.0 - save_odds(ctx, k, 1.0 - clampf(margin / maxf(reach, 0.01), 0.0, 1.0), speed, length)
			total += share * clampf(b, 0.0, 1.0)
	if weight <= 0.0:
		return 1.0
	return total / weight


## Whether he would claim this ball (`_claim_target`'s test, on the
## forecast moved by the aim error): coming down in his area between his feet
## and his claiming height where he gets to it in time, and before anyone of
## theirs if it is not above their heads.
static func _claims(ctx: SimContext, k: SimPlayer, pts: PackedVector3Array, from: Vector3,
		across: Vector3, side_shift: float, high: float, length: float) -> bool:
	var boldness: float = lerpf(0.8, 1.2, k.attrs.command)
	for i in range(0, pts.size(), 2):
		var frac := clampf(SimConsts.horizontal(pts[i] - from).length() / length, 0.0, 1.0)
		var p := pts[i] + across * (side_shift * frac) + Vector3.UP * (high * frac)
		if p.y <= SimConsts.FOOT_REACH_HEIGHT or p.y > CLAIM_HEIGHT * boldness:
			continue
		var at := Vector3(p.x, 0.0, p.z)
		if not ctx.pitch.in_own_penalty_area(k.team, at):
			continue
		var t := float(i + 1) * SimConsts.FORECAST_DT
		var mine := SimValueField.time_to_arrive(k, at, SimValueField.reaction_of(k) * 0.6)
		if mine > t:
			continue
		if p.y > SimConsts.HEAD_REACH_HEIGHT:
			return true
		var needed := CLAIM_LEAD / boldness
		var contested := false
		for oid in ctx.opponent_ids(k.team):
			var o := ctx.players[oid]
			if o.on_pitch and SimValueField.time_to_arrive(o, at, SimValueField.reaction_of(o)) < mine + needed:
				contested = true
				break
		if not contested:
			return true
	return false


## Five-point Gauss-Hermite for a standard normal: [node, weight].
const FIVE_POINTS := [[-2.856970, 0.011257], [-1.355626, 0.222076], [0.0, 0.533333],
	[1.355626, 0.222076], [2.856970, 0.011257]]


## A shot coming down where he can claim it he goes to, and commits to when it
## is this many seconds from him.
const CLAIM_COMMIT := 0.25


## The recovery (`honest_station`): a ball that passes over where he stands
## further than he reaches in an arm's time (`_over`) is over him, and he
## goes back to `RECOVER_DEPTH` off his line until `RECOVER_COMMIT` seconds
## before it crosses.
const RECOVER_DEPTH := 0.4
const RECOVER_COMMIT := 0.45


## Whether the ball's forecast is over him where it is level with him.
static func _over_him(ctx: SimContext, k: SimPlayer) -> bool:
	var traj := ctx.trajectory_now()
	var side := signf(ctx.pitch.own_goal(k.team).x)
	for i in traj.count:
		var p := traj.points[i]
		if (p.x - k.pos.x) * side >= 0.0:
			return _over(ctx, k, p.y)
	return false


## A ball at `height` straight above his hands is further, in his reach
## space, than he reaches in `ARM_TIME`: he has to jump or go back for it.
static func _over(ctx: SimContext, k: SimPlayer, height: float) -> bool:
	return _reach_space(Vector3(0.0, height - 0.85, 0.0)).length() > reach_at(ctx, k, ARM_TIME)


## The chance a ball he has reached is kept out, `closeness` 1 at his hands
## and 0 at the end of his reach. One function for the save and its price
## (`beaten_chance`).
##
## The reach is the model and this is only the hand on the ball: behind it
## (`closeness` past `HAND_FULL`) it stays out, a fingertip at the end of his
## reach turns a soft ball away and loses a hard one (`TIP_SOFT` at `TIP_PACE`
## m/s, down `TIP_LOSS` a m/s, to `TIP_HARD`). Handling is what he does with it
## once it is kept out (the catch, the parry), not whether it is.
static func save_odds(ctx: SimContext, _k: SimPlayer, closeness: float, ball_speed: float,
		distance: float = NAN) -> float:
	var tip: float = clampf(TIP_SOFT - (ball_speed - TIP_PACE) * TIP_LOSS, TIP_HARD, TIP_SOFT)
	return lerpf(tip, HAND_HOLDS, smoothstep(0.0, HAND_FULL, closeness)) \
		* ctx.config.keeper_save_scale(distance)


## How long after the strike he moves, `base` being the draw (`REACTION_MEAN`
## for the price), by his reflexes. What the wind-up gives him is a read of the
## body shape -- the plant, the hips -- worth up to `READ_POOR`-`READ_GOOD`
## seconds by his awareness, the attribute that reads the ball, and no more
## than the wind-up he watched.
static func reaction_for(k: SimPlayer, windup: float, base := REACTION_MEAN) -> float:
	var reaction: float = base * lerpf(1.35, 0.72, k.attrs.reflexes)
	return reaction - minf(windup, lerpf(READ_POOR, READ_GOOD, k.attrs.awareness))
const READ_POOR := 0.02
const READ_GOOD := 0.09


const TIP_SOFT := 0.8
const TIP_HARD := 0.35
const TIP_PACE := 15.0
const TIP_LOSS := 0.025
const HAND_FULL := 0.6
const HAND_HOLDS := 0.98


## His reach `dive_time` seconds into a dive, before the floor's cut, against
## a shot struck `distance` out.
static func reach_at(ctx: SimContext, k: SimPlayer, dive_time: float, distance: float = NAN) -> float:
	var t := maxf(dive_time, 0.0)
	var arm: float = lerpf(ARM_NEAR, ARM_FULL, smoothstep(0.0, ARM_TIME, t)) * k.reach_scale()
	return (arm + _dive_travel(k, t)) * ctx.config.keeper_reach_scale(distance)


## The keeper's half of a shot, priced before it is struck: the chance a ball
## from `from` at `aim`, leaving at `speed` with `curl` rad/s of sidespin, gets
## past him -- by `_shot_response`'s own numbers, read off where he stands now.
## The bend is where it came from: the path bows off the chord
## (`SimBallistics.curl_bow`), and whatever of the swerve is still to come when
## he reacts, he reads short by his `bend_read` and pays as margin
## (`SimTrajectory.seen`). `spread` is the aim error in metres at the goal: the
## margin is averaged over it, so a ball struck at his body is not priced as
## certain to hit it; at his station it is `spread` scaled by how far along the
## flight he stands. Only the ratio of two of these is meant to be read -- the
## decision layer's `expected_goals` is the calibrated half.
##
## `stand` is where to price him from instead of where he is: a shot struck
## later (`expected_goals`' delay) meets him where he will be by then.
static func beaten_chance(ctx: SimContext, k: SimPlayer, from: Vector3, aim: Vector3,
		speed: float, curl: float, windup: float, spread: float, stand := Vector3.INF,
		pace_sd := 0.0, rise := 0.0, by_forecast := true) -> float:
	if k == null or not k.on_pitch:
		return 1.0
	var chord := SimConsts.horizontal(aim - from)
	var length := chord.length()
	if length < 1.0:
		return 1.0
	var kp := k.pos if stand == Vector3.INF else stand
	var along := chord / length
	var u := clampf(SimConsts.horizontal(kp - from).dot(along) / length, 0.0, 1.0)
	var bow := SimBallistics.curl_bow(curl, speed, length)
	var left := Vector3.UP.cross(along)
	var at := from.lerp(aim, u) + left * (4.0 * bow * u * (1.0 - u))
	# With time to set before it crosses (`SET_UNTIL`), he steps toward where
	# it passes him at his pace, and dives with what is left.
	var stepped := maxf(length / maxf(speed, 1.0) - reaction_for(k, windup) - SET_UNTIL, 0.0)
	if stepped > 0.0:
		var to := SimConsts.horizontal(at - kp)
		# From a set start, by his own legs: accelerating to his top
		# speed, then at it.
		var vmax: float = maxf(k.max_speed(), 0.1)
		var acc: float = maxf(k.max_accel(), 0.1)
		var ramp := vmax / acc
		var reach := 0.5 * acc * stepped * stepped if stepped < ramp else vmax * (stepped - 0.5 * ramp)
		var go := minf(to.length(), reach)
		if to.length() > 1e-3:
			kp += to / to.length() * go
		u = clampf(SimConsts.horizontal(kp - from).dot(along) / length, 0.0, 1.0)
		at = from.lerp(aim, u) + left * (4.0 * bow * u * (1.0 - u))
	if priced_by_forecast and by_forecast:
		return _beaten_on_forecast(ctx, k, from, aim, speed, curl, windup, spread, rise, kp, stepped)
	var arrive := u * length / maxf(speed, 1.0)
	var dive_time := maxf(_priced_dive_time(k, arrive, windup) - stepped, 0.0)
	# His reaction is a draw and so is the pace off the boot (`pace_sd`, a
	# share of `speed`): the dive is priced over both, the way the margin is
	# over the aim error, so a ball he reaches only on a quick read is priced
	# as one he sometimes reaches.
	var sd := sqrt(pow(REACTION_SD * lerpf(1.35, 0.72, k.attrs.reflexes), 2.0) + pow(arrive * pace_sd, 2.0))
	var mean := arrive - reaction_for(k, windup)
	var dives: Array = [[maxf(mean - DRAW_STEP * sd, 0.0), 1.0 / 6.0], [dive_time, 2.0 / 3.0],
		[maxf(mean + DRAW_STEP * sd, 0.0), 1.0 / 6.0]]
	var beaten := 0.0
	for dv in dives:
		beaten += float(dv[1]) * _beaten_at(ctx, k, from, aim, at, along, left, kp, u, length, speed, curl,
			float(dv[0]), spread, rise)
	return beaten


## The three-point rule's step, in standard deviations.
const DRAW_STEP := 1.7320508


static func _beaten_at(ctx: SimContext, k: SimPlayer, from: Vector3, aim: Vector3, at: Vector3,
		along: Vector3, left: Vector3, kp: Vector3, u: float, length: float, speed: float, curl: float,
		dive_time: float, spread: float, rise: float) -> float:
	var hands := Vector3(kp.x, 0.85, kp.z)
	var reach := reach_at(ctx, k, dive_time, length)
	if k.recovery_ticks > 0:
		reach *= PARRY_DOWN_REACH
	var read_at := _priced_read(k, at, left, speed, curl, dive_time)
	var across := Vector3(-along.z, 0.0, along.x)
	var beaten := 0.0
	# Three-point quadrature carrying the full variance of the aim error.
	var points: Array = [[0.0, 1.0]] if spread <= 0.0 \
		else [[-DRAW_STEP, 1.0 / 6.0], [0.0, 2.0 / 3.0], [DRAW_STEP, 1.0 / 6.0]]
	# And up (`rise`, its standard deviation at the goal): a ball struck a
	# little high is over his hands where he meets it.
	var ups: Array = [[-DRAW_STEP, 1.0 / 6.0], [0.0, 2.0 / 3.0], [DRAW_STEP, 1.0 / 6.0]] \
		if rise > 0.0 else [[0.0, 1.0]]
	var weight := 0.0
	for g in ups:
		var high := float(g[0]) * rise
		if aim.y + high > ctx.pitch.goal_height:
			continue
		var y := maxf(at.y + high * u, SimConsts.BALL_RADIUS)
		for w in points:
			if _wide_at(ctx, from, aim + across * (float(w[0]) * spread), aim.x):
				continue
			var share := float(w[1]) * float(g[1])
			weight += share
			beaten += share * _beaten_point(ctx, k, from, at, read_at, across * (float(w[0]) * spread * u),
				y, hands, kp, reach, speed, length)
	# Every one of them wide: the shot is priced on target as near none,
	# and he is beaten by the one that is not.
	return beaten / weight if weight > 0.0 else 1.0


## One ball of `_beaten_at`'s: the aim error moved it `shift` across and to
## height `y` where he meets it.
static func _beaten_point(ctx: SimContext, k: SimPlayer, from: Vector3, at: Vector3, read_at: Vector3,
		shift: Vector3, y: float, hands: Vector3, kp: Vector3, reach: float, speed: float,
		length: float) -> float:
	at = Vector3(at.x, y, at.z)
	read_at = Vector3(read_at.x, y, read_at.z)
	# The aim error moves the ball and the read with it.
	var misread := _misread_cost(k, at + shift, read_at + shift, kp)
	var side := SimConsts.horizontal_length(at + shift - hands)
	var dy := _lifted(at.y - hands.y, side)
	# At his body he is behind it (`_body_save`), unless the bend took him.
	var body := _body_width(k, _spreads_at(kp, from), at.y)
	if side <= body and misread < BODY_SAVE and (dy <= 0.0 or body > BODY_SAVE * k.reach_scale()):
		return 0.0
	var margin := sqrt(side * side + dy * dy) + misread
	var p := 1.0
	if margin <= reach:
		p = 1.0 - save_odds(ctx, k, 1.0 - clampf(margin / maxf(reach, 0.01), 0.0, 1.0), speed, length)
	return clampf(p, 0.0, 1.0)


## Whether a ball from `from` through `to` passes the goal line, at
## `goal_x`, outside the posts.
static func _wide_at(ctx: SimContext, from: Vector3, to: Vector3, goal_x: float) -> bool:
	var run := to.x - from.x
	if absf(run) < 1e-3:
		return true
	var z := from.z + (to.z - from.z) * (goal_x - from.x) / run
	return absf(z) > ctx.pitch.goal_half_width


## What the bend alone costs him on this ball, in reach-space metres: the
## misread `beaten_chance` adds to his margin, with no aim error. For choosing
## a corner by the foot's bend (`SimShotOptions.pick_shot_aim`).
static func bend_cost(k: SimPlayer, from: Vector3, aim: Vector3, speed: float,
		curl: float, windup: float) -> float:
	if k == null or not k.on_pitch or absf(curl) < SimTrajectory.SEEN_YAW_MIN:
		return 0.0
	var chord := SimConsts.horizontal(aim - from)
	var length := chord.length()
	if length < 1.0:
		return 0.0
	var along := chord / length
	var u := clampf(SimConsts.horizontal(k.pos - from).dot(along) / length, 0.0, 1.0)
	var left := Vector3.UP.cross(along)
	var at := from.lerp(aim, u) + left * (4.0 * SimBallistics.curl_bow(curl, speed, length) * u * (1.0 - u))
	var dive_time := _priced_dive_time(k, u * length / maxf(speed, 1.0), windup)
	return _misread_cost(k, at, _priced_read(k, at, left, speed, curl, dive_time))


## The time he loses to his own run before he can push toward `at`: whatever of
## his velocity is not already going that way has to be stopped first, at
## `SET_DECEL`. A keeper caught walking across his goal dives the other way
## late; one set when it is struck loses nothing.
const SET_DECEL := 12.0


static func _unset(k: SimPlayer, at: Vector3) -> float:
	var v := SimConsts.horizontal(k.vel)
	var to := SimConsts.horizontal(at - k.pos)
	var along: float = maxf(v.dot(to / to.length()), 0.0) if to.length() > 1e-3 else 0.0
	return maxf(v.length() - along, 0.0) / SET_DECEL


## How far his body has gone `t` seconds into a dive: pushed off the near leg
## up to his speed, then flying on at it.
static func _dive_travel(k: SimPlayer, t: float) -> float:
	var v: float = lerpf(DIVE_SPEED_POOR, DIVE_SPEED_GOOD, k.attrs.agility)
	var s: float = 0.5 * v / PUSH_TIME * t * t if t < PUSH_TIME else v * (t - 0.5 * PUSH_TIME)
	return minf(s, lerpf(DIVE_TRAVEL_POOR, DIVE_TRAVEL_GOOD, k.attrs.agility))


## The priced dive: the flight to his station less his reaction
## (`_shot_response`'s clock).
static func _priced_dive_time(k: SimPlayer, arrive: float, windup: float) -> float:
	return maxf(arrive - reaction_for(k, windup), 0.0)


## Where he reads a ball that will be at `at`: short of the swerve still to
## come when he reacts, by his `bend_read`.
static func _priced_read(k: SimPlayer, at: Vector3, left: Vector3, speed: float,
		curl: float, dive_time: float) -> Vector3:
	if absf(curl) < SimTrajectory.SEEN_YAW_MIN:
		return at
	return at - left * (SimBallistics.curl_swerve(curl, speed, dive_time)
		* (1.0 - SimTrajectory.bend_read(k)))


## Whether a save is decided and not yet taken: his body is the save model's.
static func save_pending(ctx: SimContext, k: SimPlayer) -> bool:
	var state: Dictionary = ctx.keeper_state.get(k.id, {})
	return state.has("save_tick")


## A ball at his body: this close to him sideways, at the point it comes
## closest (`_closest_approach`), he is behind it rather than reaching for it.
## His hands and chest together are about this wide.
const BODY_SAVE := 0.45
## And how far above his head his hands take a ball he is behind.
const BODY_HANDS_UP := 0.35
## Holding one that hits him: the handling range, and the pace a ball starts
## to be too hot to hold. A spill drops in front of him at this share of the
## pace it came in at.
const BODY_HOLD_POOR := 0.5
const BODY_HOLD_GOOD := 0.95
const BODY_HOLD_PACE := 60.0
const BODY_SPILL_LOW := 0.08
const BODY_SPILL_HIGH := 0.22


## The save behind the ball. The model used to treat a shot at a keeper's
## chest like one at the top corner: it dived at it, and the same roll that
## beats a man at full stretch let one in four through him at the body
## (`tools/_ghost_probe.gd`: 4-10 balls a match through a keeper). Here he
## steps into its line and it hits him; what is rolled is only whether he
## holds it (`handling`, the pace) or it spills off him in front. It goes in
## the book as a save.
static func _body_save(ctx: SimContext, k: SimPlayer, state: Dictionary, at: Vector3,
		margin: float, arrive: float, ball_speed: float) -> void:
	k.steer_to(ctx.pitch.clamp_to_pitch(Vector3(at.x, 0.0, at.z), 0.3), INF)
	var hold: float = lerpf(BODY_HOLD_POOR, BODY_HOLD_GOOD, k.attrs.handling) \
		* clampf(1.2 - ball_speed / BODY_HOLD_PACE, 0.4, 1.0)
	var can_catch := ctx.rng.chance(clampf(hold, 0.05, 0.97))
	# Into the spread it is the spread that took it, and it goes on.
	if not state.get("spread", false):
		k.play_anim(SimConsts.Anim.KEEPER_CATCH, 0.6)
	_record_facing(ctx, k, margin, BODY_SAVE * k.reach_scale(), true, true)
	if _shot_in_flight(ctx, k):
		ctx.log_event(SimTelemetry.Ev.SAVE, {
			"p": k.id,
			"team": k.team,
			"caught": can_catch,
			"margin": margin,
			"speed": ball_speed,
			"minute": ctx.minute(),
			"body": true,
		})
	_resolve_pass_of_shot(ctx, k)
	state["caught"] = can_catch
	state["closeness"] = 1.0
	state["spill"] = true
	state["save_tick"] = ctx.tick_index + int(round(arrive * float(SimConsts.TICK_HZ)))


## Spread block at a shooter's feet: inside `SPREAD_RANGE` the keeper makes
## himself big (`SPREAD_POOR` to `SPREAD_GOOD` either side by positioning, up
## to `SPREAD_HIGH`). A ball passing through his body while he is still
## reacting hits him (`_through_body`).
const SPREAD_RANGE := 3.0
const SPREAD_POOR := 0.55
const SPREAD_GOOD := 0.85
const SPREAD_HIGH := 1.7
## How long the spread is held, for the view.
const SPREAD_HOLD := 0.7


## Whether he spreads for a strike from `from`.
static func _spreads(k: SimPlayer, from: Vector3) -> bool:
	return _spreads_at(k.pos, from)


static func _spreads_at(stand: Vector3, from: Vector3) -> bool:
	return SimConsts.horizontal_length(stand - from) < SPREAD_RANGE


## How far either side of him his body takes a ball at `height`.
static func _body_width(k: SimPlayer, spread: bool, height: float) -> float:
	if spread and height <= SPREAD_HIGH * k.reach_scale():
		return lerpf(SPREAD_POOR, SPREAD_GOOD, k.attrs.positioning) * k.reach_scale()
	return BODY_SAVE * k.reach_scale()


## The ball this tick passes through his body: within its width of him on
## the way between where it is and where it will be, and no higher than his
## hands go.
static func _through_body(ctx: SimContext, k: SimPlayer, spread: bool) -> bool:
	var a := SimConsts.horizontal(ctx.ball.pos)
	var b := a + SimConsts.horizontal(ctx.ball.vel) * SimConsts.DT
	var p := SimConsts.horizontal(k.pos)
	var ab := b - a
	var f: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	var y: float = ctx.ball.pos.y + ctx.ball.vel.y * SimConsts.DT * f
	if y > k.head_reach() + BODY_HANDS_UP:
		return false
	return (a + ab * f).distance_to(p) <= _body_width(k, spread, y)


## How short of the ball's line a dive that does not save it lands.
const MISS_SHORT := 0.7


## A dive's length that stops `MISS_SHORT` short of the ball, and no longer
## than his reach.
static func _short_of(k: SimPlayer, at: Vector3, reach: float) -> float:
	return clampf(SimConsts.horizontal_length(at - k.pos) - MISS_SHORT, 0.0, reach)


## The dive: the body thrown at the ball (`SimPlayer.commit_move`), as far as
## his reach, timed to be there when it is, and nothing turns it in the air.
## Whether he gets a hand to it was decided before he left the ground; this is
## only the flight, then the floor and, with `get_up`, the getting up
## (`SimPlayer.rise_ticks`). `side` is the anim, `DIVE_LEFT` or `DIVE_RIGHT`,
## held until he is up. A keeper already on the floor does not leave it again,
## and is not shown diving.
static func _dive(ctx: SimContext, k: SimPlayer, at: Vector3, dive_time: float, reach: float,
		side: int) -> void:
	if k.recovery_ticks > 0:
		return
	var to := SimConsts.horizontal(at - k.pos)
	var d := to.length()
	var flight: float = maxf(dive_time, DIVE_MIN)
	var v := Vector3.ZERO
	if d > 1e-3:
		# The hands go to the ball; the body goes as far as leaves the arm to
		# do the rest.
		var go := minf(maxf(minf(d, reach) - ARM_FULL * k.reach_scale(), 0.0), _dive_travel(k, flight))
		v = to / d * minf(go / flight, DIVE_PACE)
	var rise: float = lerpf(RISE_SLOW, RISE_QUICK, k.attrs.agility) if get_up else 0.0
	k.commit_move(v, flight, true, DIVE_DOWN + rise)
	k.rise_ticks = int(round(rise * float(SimConsts.TICK_HZ)))
	k.anim_dive_at = at
	k.play_anim(side, flight + DIVE_DOWN + rise if get_up else 0.8)


## Records which of the save model's two stages resolved a shot, on the shot's
## own event.
##
## They multiply, and only the second one is calibrated. `save_chance` claims two
## thirds to three quarters of shots on target are kept out, and it is asked only
## of the shots the reach envelope has already passed — so the compound can never
## be more than that figure times the envelope's pass rate. Nothing measured the
## envelope: being beaten for reach returns without logging anything, so a keeper
## who stops half of what is goal-bound reads exactly like one whose roll is
## unlucky, and the two want opposite fixes.
##
## Stamped onto `ctx.active_shot` rather than logged as an event of its own, so
## these rows and `SimReferee.close_shot`'s fates describe one population and can
## be read against each other. The tick test is what makes that true:
## `_shot_response` fires for any ball the forecast has going in, a deflection or
## a sliced clearance included, and those are not shots.
static func _record_facing(ctx: SimContext, k: SimPlayer, margin: float, reach: float,
		reached: bool, saved: bool, misread := 0.0) -> void:
	if ctx.active_shot.is_empty() or ctx.ball.last_touch_tick != ctx.active_shot_tick:
		return
	if int(ctx.active_shot.get("team", -1)) == k.team:
		return
	ctx.active_shot["k_margin"] = margin
	ctx.active_shot["k_reach"] = reach
	ctx.active_shot["k_reached"] = reached
	ctx.active_shot["k_saved"] = saved
	ctx.active_shot["k_misread"] = misread


## Takes the ball at the end of a dive whose outcome was settled up to nine
## tenths of a second earlier.
##
## Applying that outcome at the moment it was decided was a plain teleport, and a
## conspicuous one because it always happened in front of goal: the ball jumped
## to where it *would* have crossed the line — five to nine metres on a normal
## shot, three times that on a hard one — and a save from head height dropped it
## to the grass on the way. The decision belongs where it is, because a keeper
## who waits for certainty has already been beaten. Only the touch moves.
static func _take_the_save(ctx: SimContext, k: SimPlayer, state: Dictionary) -> void:
	if not state.has("save_tick"):
		return
	var goal_x := ctx.pitch.own_goal(k.team).x
	var side := signf(goal_x)
	# The dive was timed off a forecast, so honour whichever comes first: the tick
	# the ball was predicted to come closest, or the ball actually drawing level.
	var arrived: bool = ctx.tick_index >= int(state["save_tick"])
	if not arrived and (ctx.ball.pos.x - k.pos.x) * side < 0.0:
		return
	state.erase("save_tick")

	if bool(state["caught"]):
		k.play_anim(SimConsts.Anim.KEEPER_CATCH, 0.6)
		# Caught where it was met, not at the keeper's chest. A save at full
		# stretch is two and a half metres from him, and `_hold_and_distribute`
		# draws it in from there.
		SimTouch.apply(ctx, k, SimTelemetry.Touch.KEEPER_CATCH, Vector3.ZERO, Vector3.ZERO)
		return

	# A parry is a live ball, and where it goes is the keeper's choice as far
	# as the hand he got to it allows (`docs/THE_FOOTBALL.md` 3). It used to be
	# pushed forty-five degrees back into play at every save, which is the
	# rebound cascade: a third of all shots were second attempts inside four
	# seconds. A full hand on it goes wide of the post -- behind, for the
	# corner -- or over the bar if the ball was rising; a fingertip or a fist
	# drops in front of him, which is the rebound football does have. It
	# keeps the height it was met at: a shot pushed over starts where the hand
	# was.
	var pos := ctx.ball.pos
	var away := ctx.pitch.target_goal(k.team) - pos
	away.y = 0.0
	away = away.normalized()
	var out: float = signf(pos.z) if absf(pos.z) > 0.4 else (1.0 if ctx.rng.chance(0.5) else -1.0)
	var closeness: float = float(state.get("closeness", 0.5))
	var full_hand: float = clampf(closeness * lerpf(PARRY_HAND_POOR, PARRY_HAND_GOOD, k.attrs.handling), 0.0, 0.95)
	var speed_in := ctx.ball.vel.length()
	var dir: Vector3
	var speed: float
	var lift: float
	var where: String
	if bool(state.get("spill", false)):
		# Off his chest, in front of him: he was behind it and did not hold
		# it. Standing, so not on the floor after.
		dir = (away + Vector3(0.0, 0.0, out * ctx.rng.range_float(0.0, 0.6))).normalized()
		dir = dir.rotated(Vector3.UP, ctx.rng.gauss_clamped(0.0, 0.5, 2.0))
		pos.y = maxf(pos.y, SimConsts.BALL_RADIUS)
		if (pos.x - goal_x) * side > -0.4:
			pos.x = goal_x - side * 0.4
		ctx.ball.pos = pos
		SimTouch.apply(ctx, k, SimTelemetry.Touch.KEEPER_PARRY,
			dir * speed_in * ctx.rng.range_float(BODY_SPILL_LOW, BODY_SPILL_HIGH) + Vector3(0.0, ctx.rng.range_float(0.2, 1.2), 0.0),
			Vector3.ZERO)
		ctx.log_event(SimTelemetry.Ev.PARRY, {"p": k.id, "team": k.team, "where": "spilled"})
		return
	if ctx.rng.chance(full_hand):
		if ctx.ball.vel.y > PARRY_RISING and pos.y > PARRY_HIGH:
			# Over the bar.
			dir = (away * 0.2 + Vector3(0.0, 0.0, out * 0.5)).normalized()
			speed = speed_in * ctx.rng.range_float(0.25, 0.4)
			lift = ctx.rng.range_float(4.0, 7.0)
			where = "over"
		else:
			# Round the post: sideways, a little toward the byline.
			dir = Vector3(side * PARRY_BACK, 0.0, out).normalized()
			speed = speed_in * ctx.rng.range_float(0.35, 0.55)
			lift = ctx.rng.range_float(0.3, 1.5)
			where = "wide"
	else:
		dir = (away + Vector3(0.0, 0.0, out * ctx.rng.range_float(0.2, 1.0))).normalized()
		dir = dir.rotated(Vector3.UP, ctx.rng.gauss_clamped(0.0, 0.4, 2.0))
		speed = speed_in * ctx.rng.range_float(0.12, 0.3)
		lift = ctx.rng.range_float(0.5, 2.5)
		where = "front"
	pos.y = maxf(pos.y, SimConsts.BALL_RADIUS)
	# A dive can meet the ball level with the posts, and a parry struck from
	# behind them is a goal.
	if (pos.x - goal_x) * side > -0.4:
		pos.x = goal_x - side * 0.4
	ctx.ball.pos = pos
	SimTouch.apply(ctx, k, SimTelemetry.Touch.KEEPER_PARRY, dir * speed + Vector3(0.0, lift, 0.0), Vector3.ZERO)
	# And he is on the floor. A keeper who has dived is not set for the
	# rebound until he has got up; without this he was the first body to the
	# ball he had just pushed out.
	k.recovery_ticks = maxi(k.recovery_ticks,
		int(ctx.rng.range_float(PARRY_DOWN_MIN, PARRY_DOWN_MAX) * float(SimConsts.TICK_HZ)))
	ctx.log_event(SimTelemetry.Ev.PARRY, {"p": k.id, "team": k.team, "where": where})


## The parry. How much of a full hand he gets on a ball, per unit of
## `closeness`, from a poor handler to a good one; a ball rising this fast and
## met this high is pushed over rather than round; and how far toward the
## byline a ball pushed round the post is sent, as a share of the sideways.
const PARRY_HAND_POOR := 0.55
const PARRY_HAND_GOOD := 1.1
const PARRY_RISING := 2.0
const PARRY_HIGH := 1.5
const PARRY_BACK := 0.35
## How long he is down after a parry, in seconds, and what is left of his
## reach while he is.
const PARRY_DOWN_MIN := 0.4
const PARRY_DOWN_MAX := 0.7
const PARRY_DOWN_REACH := 0.5


## Vertical reach is smaller than lateral: a keeper covers the ground faster
## than the top corner.
const VERTICAL_REACH_RATIO := 1.45


## Closest approach of the ball to the keeper before it crosses the line, as
## (distance, time, forecast index). Distance is measured in the keeper's own
## reach space, so a ball at head height is further away than one at the same
## lateral offset along the ground.
static func _closest_approach(ctx: SimContext, k: SimPlayer, crossing_index: int) -> Vector3:
	var traj := ctx.trajectory_now()
	var best := INF
	var best_time := 0.0
	var best_i := 0
	var limit: int = mini(crossing_index + 1, traj.count)
	for i in limit:
		var p := traj.points[i]
		var dx := p.x - k.pos.x
		var dz := p.z - k.pos.z
		# The keeper's hands start at roughly hip height when set.
		var dy := _lifted(p.y - 0.85, sqrt(dx * dx + dz * dz))
		var d := sqrt(dx * dx + dz * dz + dy * dy)
		if d < best:
			best = d
			best_time = traj.time_of_index(i)
			best_i = i
	if is_inf(best):
		return Vector3(99.0, 0.0, 0.0)
	return Vector3(best, best_time, float(best_i))


## Where along its flight he has most reach to spare for the ball, as
## `_closest_approach` returns it: his reach by then (`reach_at`, after the
## time his run costs him, `_unset`) less how far it is from his hands.
static func _best_approach(ctx: SimContext, k: SimPlayer, crossing_index: int) -> Vector3:
	var traj := ctx.trajectory_now()
	var struck_from := SimConsts.horizontal_length(ctx.ball.last_touch_pos - ctx.pitch.own_goal(k.team))
	var best := -INF
	var out := Vector3(99.0, 0.0, 0.0)
	var limit: int = mini(crossing_index + 1, traj.count)
	for i in limit:
		var p := traj.points[i]
		var dx := p.x - k.pos.x
		var dz := p.z - k.pos.z
		var dy := _lifted(p.y - 0.85, sqrt(dx * dx + dz * dz))
		var d := sqrt(dx * dx + dz * dz + dy * dy)
		var t := traj.time_of_index(i)
		var spare := reach_at(ctx, k, t - _unset(k, p), struck_from) - d
		if spare > best:
			best = spare
			out = Vector3(d, t, float(i))
	return out


## What a bend he read short costs him, in reach-space metres (a metre up is
## further than a metre across, `VERTICAL_REACH_RATIO`): the ball is at `at`,
## he went for `read_at`. Bent away from him -- further than he went -- he is
## beaten by the whole gap. Bent into him, the ball comes back across the line
## he is diving along, and only the part of the gap off that line is lost.
## That asymmetry is "bend it away from the keeper".
static func _misread_cost(k: SimPlayer, at: Vector3, read_at: Vector3, stand := Vector3.INF) -> float:
	var kp := k.pos if stand == Vector3.INF else stand
	var hands := Vector3(kp.x, 0.85, kp.z)
	var t := _reach_space(at - hands)
	var r := _reach_space(read_at - hands)
	var gap := t - r
	if t.length() >= r.length() or r.length() < 1e-4:
		return gap.length()
	var line := r.normalized()
	return (gap - line * gap.dot(line)).length()


static func _reach_space(d: Vector3) -> Vector3:
	return Vector3(d.x, _lifted(d.y, sqrt(d.x * d.x + d.z * d.z)), d.z)


## Height `up` above his hands as reach-space metres, `lateral` out from him.
## Over his own head his arms go up as fast as they go out: `OVERHEAD_FREE`
## costs nothing at his body, fading to the full cost `OVERHEAD_SPAN` out,
## where a high ball is one he has to dive up at.
const OVERHEAD_FREE := 1.5
const OVERHEAD_SPAN := 1.5


static func _lifted(up: float, lateral: float) -> float:
	up = maxf(up, 0.0)
	up = maxf(up - OVERHEAD_FREE * maxf(1.0 - lateral / OVERHEAD_SPAN, 0.0), 0.0)
	return up * VERTICAL_REACH_RATIO


## Where and when the ball would cross the plane of this keeper's goal line, if
## it is on target. Empty if the ball is not going in.
static func _goal_line_crossing(ctx: SimContext, k: SimPlayer) -> Dictionary:
	var goal := ctx.pitch.own_goal(k.team)
	var side := signf(goal.x)
	if ctx.ball.vel.x * side <= 0.5:
		return {}
	var traj := ctx.trajectory_now()
	var prev := ctx.ball.pos
	for i in traj.count:
		var p := traj.points[i]
		if (p.x - goal.x) * side >= 0.0:
			var span := (p.x - prev.x)
			var f: float = 0.0 if absf(span) < 1e-5 else clampf((goal.x - prev.x) / span, 0.0, 1.0)
			var point := prev.lerp(p, f)
			# Only balls that are actually going in. A keeper who dives at
			# everything near the goal manufactures saves out of shots that were
			# always going wide, and the statistics stop meaning anything.
			#
			# The frame is the referee's, to the millimetre. This used to allow a
			# ball radius of slack at each post and over the bar, and
			# `SimReferee.crosses_goal` does not -- so a ball passing just
			# outside the post was a shot the keeper saved and a shot the match
			# record called wide. Two implementations of "is this going in", and
			# the disagreement was worth half of every shot in a match:
			# `keeper saved, wide` ran at 23% and 52% on two seeds before these
			# two lines agreed. `docs/INVARIANTS.md`, two models of the same event.
			if not SimReferee.crosses_goal(ctx, SimConsts.other_team(k.team)):
				return {}
			return {"point": point, "index": i, "time": traj.time_of_index(i) - SimConsts.FORECAST_DT * (1.0 - f)}
		prev = p
	return {}


## A save closes out whatever the ball was carrying, so a shot does not linger
## as an unresolved pass.
static func _resolve_pass_of_shot(ctx: SimContext, _k: SimPlayer) -> void:
	ctx.ball.intended_target = -1


# --- Contact rules ----------------------------------------------------------


## True while an opponent's attempt on goal is still live and unresolved.
##
## Read off `ctx.active_shot`, which is the same record the referee fills in and
## the shot log carries, so there is one answer to "is this ball a shot" rather
## than two that can disagree.
static func _shot_in_flight(ctx: SimContext, k: SimPlayer) -> bool:
	if ctx.active_shot.is_empty():
		return false
	return int(ctx.active_shot.get("team", -1)) != k.team


## A keeper gathers a slow ball inside their own area, or takes a high one out of
## the air above it.
static func _try_gather(ctx: SimContext, k: SimPlayer) -> void:
	if not k.can_touch() or (way_round and k.strike_at >= 0):
		return
	# A shot belongs to the save model from the moment it is struck until it
	# resolves, and this function may not have it.
	#
	# Without the gate the catch roll below quietly did the whole job.
	# `_goal_line_crossing` deliberately ignores a ball that is not going in --
	# its own comment says a keeper who dives at everything near the goal
	# manufactures saves out of shots that were always going wide -- and then
	# this picked those balls up regardless, three metres from a post, because
	# proximity was the only test. Measured across three seeds: three quarters of
	# every shot ended with the keeper touching the ball, better than a third of
	# them after they had already missed the target, and *nothing* went out of
	# play. The reach envelope, the reaction time and the dive were being
	# bypassed; seed 7 had fifteen shots end at the keeper and zero logged saves.
	#
	# It resolves the moment he touches it, so the parry, the rebound and the
	# loose ball afterwards are all still his -- `SimReferee.close_shot` clears
	# the record on any touch, and this is a gather again on the next tick.
	if _shot_in_flight(ctx, k):
		return
	# The back-pass law: a ball his own side deliberately kicked to him, or
	# threw in, is not his to handle. He plays it with his feet, like a keeper
	# outside his area. Before this the gather had no rule for it
	# (`tools/_backpass_probe.gd`: one handled back-pass in three matches, and
	# a high press makes it common).
	if is_back_pass(ctx, k):
		if k.dist_to(ctx.ball.pos) <= SimConsts.CONTROL_RANGE and ctx.ball.pos.y < SimConsts.FOOT_REACH_HEIGHT:
			decide_with_ball(ctx, k)
		elif way_round and ctx.ball.pos.y >= SimConsts.FOOT_REACH_HEIGHT \
				and not SimAerial.settling_a_chest(ctx, k) \
				and k.dist_to(ctx.ball.pos) <= SimAerial.contact_range(ctx.ball.pos.y) \
				and SimTouch.playable_height(k, ctx.ball.pos.y):
			if not SimAerial.is_aerial(ctx):
				SimReceive.chest(ctx, k, SimExecution.safe_direction(ctx, k, SimAerial.CHEST_AHEAD))
				ctx.keeper_state[k.id] = {"feet": true, "back_pass": true}
			elif not SimAerial.lets_it_drop(ctx, k):
				SimAerial.play(ctx, k)
				if ctx.ball.last_touch_player == k.id and ctx.ball.intended_target < 0:
					ctx.keeper_state[k.id] = {"feet": true, "back_pass": true}
				else:
					ctx.keeper_state.erase(k.id)
		return
	if not ctx.pitch.in_own_penalty_area(k.team, k.pos):
		# Outside the area a keeper is just a player with bad feet.
		if k.dist_to(ctx.ball.pos) <= SimConsts.CONTROL_RANGE and ctx.ball.pos.y < SimConsts.FOOT_REACH_HEIGHT:
			SimTouch.clearance(ctx, k)
		return
	var high := ctx.ball.pos.y > SimConsts.FOOT_REACH_HEIGHT
	if ctx.ball.pos.y > CLAIM_HEIGHT * lerpf(0.8, 1.2, k.attrs.command):
		return
	if k.dist_to(ctx.ball.pos) > (CLAIM_RANGE if high else GATHER_RANGE):
		return
	var speed := ctx.ball.vel.length()
	var handled: float = clampf(lerpf(0.45, 0.97, k.attrs.handling) - speed / 45.0, 0.05, 0.97)
	if high:
		# A ball he has come for is a different question from a ball that arrives
		# at him. He has both hands to it by the time this is asked -- getting
		# there is `_claim_target`'s problem -- so what is left is whether he holds
		# it, which is handling for the catch and command for the bodies around
		# him. That is what the two attributes are for, and the pace term is far
		# gentler than the shot's because a cross is dropping rather than driven.
		handled = clampf(lerpf(0.6, 0.97, k.attrs.handling) * lerpf(0.82, 1.1, k.attrs.command)
			- speed / 110.0, 0.1, 0.95)
		handled *= lerpf(1.0, 0.78, clampf(ctx.pressure_on(k) / 2.0, 0.0, 1.0))
	if ctx.rng.chance(clampf(handled, 0.05, 0.97)):
		SimTouch.apply(ctx, k, SimTelemetry.Touch.KEEPER_CATCH, Vector3.ZERO, Vector3.ZERO)
	elif high:
		# He could not hold it, so he punches: two fists, away and wide, which is
		# the same ball a defender's clearing header is. Named after the touch,
		# like the hold: `apply` gave the clearance a kick.
		SimTouch.clearance(ctx, k)
		k.play_anim(SimConsts.Anim.PUNCH, 0.45)
	else:
		SimTouch.poke(ctx, k, SimTelemetry.Touch.BLOCK)


## The touches that are a teammate deliberately kicking (or throwing) it: a
## header, a chest-down, a block and a deflection are not, and a keeper may
## handle a ball that came off one of them.
const BACK_PASS_KINDS := [
	SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.LOFTED_PASS, SimTelemetry.Touch.THROUGH_BALL,
	SimTelemetry.Touch.CROSS, SimTelemetry.Touch.CLEARANCE, SimTelemetry.Touch.DRIBBLE,
	SimTelemetry.Touch.FIRST_TOUCH, SimTelemetry.Touch.SHOT, SimTelemetry.Touch.THROW_IN,
]


## A back-pass he has to deal with: meant for him, or inside his area going
## toward his goal.
static func _back_pass_to(ctx: SimContext, k: SimPlayer) -> bool:
	if not is_back_pass(ctx, k):
		return false
	var ball := ctx.ball
	if ball.intended_target == k.id:
		return true
	var goal := ctx.pitch.own_goal(k.team)
	return ctx.pitch.in_own_penalty_area(k.team, ball.ground_pos()) \
		and SimConsts.horizontal(ball.vel).dot(SimConsts.horizontal(goal - ball.pos)) > 0.0


## Whether the ball is a back-pass to this keeper: last touched, deliberately,
## by his own side (or still at his feet from his own controlling touch of one).
static func is_back_pass(ctx: SimContext, k: SimPlayer) -> bool:
	var ball := ctx.ball
	if way_round and ball.last_touch_player == k.id \
			and (ball.last_touch_kind == SimTelemetry.Touch.FIRST_TOUCH \
				or ball.last_touch_kind == SimTelemetry.Touch.DRIBBLE \
				or ball.last_touch_kind == SimTelemetry.Touch.CHEST \
				or ball.last_touch_kind == SimTelemetry.Touch.HEADER):
		var st: Dictionary = ctx.keeper_state.get(k.id, {})
		if bool(st.get("back_pass", false)):
			return true
	return ball.last_touch_team == k.team and ball.last_touch_player != k.id \
		and BACK_PASS_KINDS.has(ball.last_touch_kind)


## Where the keeper stands as a supporting outlet while his own side has the
## ball (`way_round`): off his line by ball depth (matching DFL tracking: ~10 m
## in own third, ~17 m in middle third, ~24 m in final third, always goal-side
## of the ball and the deepest opponent), angled slightly outside the near post
## so back-passes stay out of the goal frame and stepping out of a pressing
## striker's cover shadow when the direct lane is blocked.
static func _support_station(ctx: SimContext, k: SimPlayer, ball: Vector3) -> Vector3:
	var goal := ctx.pitch.own_goal(k.team)
	var dir := ctx.pitch.attack_dir(k.team)
	var ball_up: float = maxf((ball.x - goal.x) * dir, 0.0)
	var depth: float = clampf(4.5 + ball_up * 0.24, 4.5, 24.0) * lerpf(0.85, 1.15, k.attrs.command)
	depth = minf(depth, maxf(2.0, ball_up - 8.0))
	var deepest_opp := INF
	for oid in ctx.opponent_ids(k.team):
		var o := ctx.players[oid]
		if o.on_pitch and not o.is_keeper:
			deepest_opp = minf(deepest_opp, (o.pos.x - goal.x) * dir)
	if not is_inf(deepest_opp):
		depth = minf(depth, maxf(4.0, deepest_opp - 6.0))
	var x := goal.x + dir * depth
	var base_z: float = clampf(ball.z * 0.22, -6.5, 6.5)
	var at := Vector3(x, 0.0, base_z)
	var cur_open := SimOffBall.lane_open(ctx, ball, at, k.team)
	if cur_open < 0.75:
		var pref_sign := 1.0 if k.pos.z >= base_z else -1.0
		var best_open := cur_open
		for side in [pref_sign, -pref_sign]:
			var cand := Vector3(x, 0.0, clampf(base_z + side * 4.0, -7.5, 7.5))
			var lo := SimOffBall.lane_open(ctx, ball, cand, k.team)
			if lo > best_open + 0.15:
				best_open = lo
				at = cand
	return at


## True while a teammate is winding up a ground back-pass announced to `k`.
static func _incoming_to_keeper(ctx: SimContext, k: SimPlayer) -> bool:
	return SimReceiving.receiving(ctx, k) and ctx.receive_struck < 0 \
		and ctx.ball.last_touch_team == k.team and ctx.ball.last_touch_player != k.id


## True while `k` is controlling the ball with his feet after taking a first or
## setting touch, waiting for cooldown / proximity to play his next action.
static func _controlling_with_feet(ctx: SimContext, k: SimPlayer) -> bool:
	var st: Dictionary = ctx.keeper_state.get(k.id, {})
	if not bool(st.get("feet", false)):
		return false
	var ball := ctx.ball
	var still_his := ctx.in_play and ball.last_touch_player == k.id \
		and (ball.last_touch_kind == SimTelemetry.Touch.FIRST_TOUCH \
			or ball.last_touch_kind == SimTelemetry.Touch.DRIBBLE \
			or ball.last_touch_kind == SimTelemetry.Touch.CHEST \
			or ball.last_touch_kind == SimTelemetry.Touch.HEADER) \
		and k.dist_to(ball.pos) < 8.0
	if not still_his:
		st.erase("feet")
		if ball.last_touch_player != k.id or not (ball.last_touch_kind == SimTelemetry.Touch.FIRST_TOUCH \
				or ball.last_touch_kind == SimTelemetry.Touch.DRIBBLE \
				or ball.last_touch_kind == SimTelemetry.Touch.CHEST \
				or ball.last_touch_kind == SimTelemetry.Touch.HEADER):
			ctx.keeper_state.erase(k.id)
		return false
	return true


## Steers `k` onto the ball he just took a controlling touch on (keeping any
## `look_target` set by `first_touch` so his hips turn during cooldown) and
## plays the next foot decision once ready.
static func _play_at_feet(ctx: SimContext, k: SimPlayer) -> void:
	k.steer_to(ctx.pitch.clamp_to_pitch(SimMovement._intercept_point(ctx, k), 0.3), INF)
	if k.can_touch() and k.strike_at < 0 and k.dist_to(ctx.ball.pos) <= SimConsts.CONTROL_RANGE \
			and ctx.ball.pos.y < SimConsts.FOOT_REACH_HEIGHT:
		decide_with_ball(ctx, k)


## Meets an incoming back-pass (during wind-up or flight) and opens his hips on
## the half-turn upfield when unchallenged so far-side outlets stay in his arc.
static func _meet_back_pass(ctx: SimContext, k: SimPlayer) -> void:
	if SimReceiving.receiving(ctx, k):
		SimReceiving.steer(ctx, k)
		k.steer_to(ctx.pitch.clamp_to_pitch(k.move_target, 0.3), k.move_speed_cap, k.move_deadband)
	else:
		k.steer_to(ctx.pitch.clamp_to_pitch(SimMovement._intercept_point(ctx, k), 0.3), INF)
	var to_ball := SimConsts.horizontal(ctx.ball.pos - k.pos)
	if ctx.challenge_on(k) > 0.5:
		if to_ball.length() > 0.5:
			k.look_target = k.pos + to_ball.normalized() * 4.0
		return
	var to_goal := SimConsts.horizontal(ctx.pitch.target_goal(k.team) - k.pos)
	if to_ball.length() > 0.5 and to_goal.length() > 0.5:
		var open := to_ball.normalized() * 0.45 + to_goal.normalized()
		if open.length() > 0.2:
			k.look_target = k.pos + open.normalized() * 4.0


## Open-play foot options for a keeper: passes, clearance, and taking a touch
## (`HOLD` / `SET`) to control and open his hips to the far side.
const FEET_ACTS := [SimDecision.Action.GROUND_PASS, SimDecision.Action.LOFTED_PASS,
	SimDecision.Action.THROUGH_BALL, SimDecision.Action.CLEAR,
	SimDecision.Action.HOLD, SimDecision.Action.SET]


## The keeper has the ball at his *feet* -- a back-pass, or a ball he came out
## for and could not pick up -- and has to play it like an outfielder. The ball
## in his hands is `_hold_and_distribute` and `_release`, which are a different
## act with different animation and different physics, and used to share this
## function with it.
static func decide_with_ball(ctx: SimContext, k: SimPlayer) -> void:
	if priced_feet:
		if way_round:
			var was_bp := is_back_pass(ctx, k)
			var act := SimSetPiece._priced_kick(ctx, k, FEET_ACTS)
			if not act.is_empty():
				var a := int(act["action"])
				SimExecution.execute(ctx, k, act, SimDecision._uncontrolled)
				if a == SimDecision.Action.HOLD or a == SimDecision.Action.SET:
					ctx.keeper_state[k.id] = {"feet": true, "back_pass": was_bp}
				elif was_bp and k.strike_at >= 0:
					ctx.keeper_state[k.id] = {"back_pass": true}
				else:
					ctx.keeper_state.erase(k.id)
				return
		var act := SimSetPiece._priced_kick(ctx, k, SimSetPiece.GOAL_KICK_ACTS + [SimDecision.Action.CLEAR])
		if not act.is_empty():
			SimReceiving.announce(ctx, k, act, 0.0)
			if int(act["action"]) == SimDecision.Action.CLEAR:
				SimTouch.clearance(ctx, k)
			else:
				SimExecution.strike(ctx, k, act)
			return
	var tactics := ctx.tactics(k.team)
	var short_option := _short_option(ctx, k)
	# `distribution` is what the attribute is for, and until now nothing on the
	# pitch read it: it sat in `SimRole.attribute_weights`, so it was priced into
	# `role_rating`, squad quality and every scout report, and changed nothing
	# (`docs/THE_FOOTBALL.md` 14). A keeper who can pass keeps it; one who cannot
	# hits it long, which is the one decision the attribute names.
	#
	# It shifts the plan's own threshold rather than replacing it — the plan still
	# decides whether this side plays out at all, and the keeper decides whether he
	# is the man to do it. A 0.2 distribution gives up about a fifth of the short
	# balls the plan asks for, a 0.9 takes a fifth more.
	var can_play: float = lerpf(-0.12, 0.12, k.attrs.distribution)
	var go_short := short_option != null \
		and ctx.rng.unit_float() > clampf(0.2 + tactics.directness * 0.65 - can_play, 0.0, 0.95)
	if go_short:
		if SimDebug.enabled:
			SimDebug.capture_choice(ctx, k, "throw short -> #%d" % short_option.shirt,
				PackedStringArray(["kick long"]))
		# With his feet: this is the ball at them (a back-pass is not his to
		# handle). Named a keeper's throw, it was animated as one -- a back-pass
		# picked up, to the eye -- and struck with no charge for his body.
		SimTouch.ground_pass(ctx, k, short_option.pos, 4.0, short_option.id)
		return
	var target := _long_option(ctx, k)
	var mate := ctx.nearest_to(target, k.team, k.id)
	if SimDebug.enabled:
		SimDebug.capture_choice(ctx, k, "kick long, %.0f m" % k.dist_to(target),
			PackedStringArray(["throw short -> #%d" % short_option.shirt] if short_option != null else []))
	SimTouch.lofted_pass(ctx, k, target, 2.2, mate.id if mate != null else -1, SimTelemetry.Touch.LOFTED_PASS)


## Maximum distance to the best priced open-play option for the keeper to throw
## from his hands rather than punt (`_hold_and_distribute`).
const THROW_REACH := 30.0


## Experiment switch: the keeper with the ball at his feet chooses from the
## open-play list, priced as the goal kick is (`SimSetPiece._priced_kick`):
## the passes and the clearance. It was a coin weighted by the plan's
## directness and his distribution, short to the man with the most grass or
## long to the furthest forward whatever was round him -- against a press a
## balanced side's back-pass went long about half the time and was lost
## (`./run.sh scenario --only goal-kick --away-plan press`: 15 of 26 balls
## lost were lofted). Measured on, the goal kick against a press (60 trials):
## lost 62% -> 45%, out to the middle third 38% -> 55%, lofted balls lost 23
## -> 5; against the balanced plan lost 42% -> 37%, a deep block unchanged.
## On since 2026-10-25; false is the engine before it.
static var priced_feet := true

## Experiment switch: the keeper as the way round in open play. Steps out to a
## support station in possession (matching DFL depth and angled outside the near
## post), counts as a defender in `turnover_stretch` inside his own area, keeps
## turnover loss bounded to <= 1.0 goal (and measured `maxf` in `hold_score`),
## holds a guaranteed own-half `shortlist` slot, receives `SimReceiving`
## announcements on the half-turn, and can take a controlling first/set touch
## and proper planted wind-up with his feet (respecting Law 12 back-pass state).
## On since 2026-12-09; false is the engine before it.
static var way_round := true


## How open the line to a man has to be before the keeper throws to him
## (`SimOffBall.lane_open`). A throw is flat and fast but it is a throw: a man
## standing in its line takes it, and the keeper is the only one who cannot get
## back to the goal behind him. Seed 2 at 1.0 v 1.0 had one thrown twenty-two
## metres across the face of his own goal, past a forward who scored from it.
const THROW_LANE_OPEN := 0.9


static func _short_option(ctx: SimContext, k: SimPlayer) -> SimPlayer:
	var best: SimPlayer = null
	var best_space := 6.0
	for pid in ctx.team_players[k.team]:
		var p := ctx.players[pid]
		if p.id == k.id or not p.on_pitch:
			continue
		var d := p.dist_to(k.pos)
		if d < 6.0 or d > 30.0:
			continue
		if SimOffBall.lane_open(ctx, k.pos, p.pos, k.team) < THROW_LANE_OPEN:
			continue
		var opponent := ctx.nearest_opponent(p)
		var space := opponent.dist_to(p.pos) if opponent != null else 25.0
		if space > best_space:
			best_space = space
			best = p
	return best


static func _long_option(ctx: SimContext, k: SimPlayer) -> Vector3:
	var dir := ctx.pitch.attack_dir(k.team)
	var best := Vector3(dir * 12.0, 0.0, 0.0)
	var best_x := -INF
	for pid in ctx.team_players[k.team]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		if p.pos.x * dir > best_x:
			best_x = p.pos.x * dir
			best = Vector3(p.pos.x + dir * 3.0, 0.0, p.pos.z)
	return best
