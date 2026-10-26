class_name SimHoldOptions
extends RefCounted
## Keeping the ball, the set touch, the dummy, the clearance and putting it out, as candidates.


## Where the ball ends up if he holds it, which is two different places.
##
## A settling touch leaves it a metre in front of him on the grass -- that is
## what `SimTouch.settle` is for -- so his own feet are the right place to read
## it, to within a stride.
##
## A ball arriving with pace on it is not that act at all. `SimExecution.play_hold` sends it
## to `SimReceive.first_touch`, which is a cushion and not a stop: an ordinary one
## leaves 2.6 to 3.5 m/s on the ball, one to two and a half metres of it, in a
## direction the receiver only partly chooses. Scored at his feet, that was the
## settling touch's bug in miniature -- the option said the ball stays here and
## the engine then moved it. `SimReceive.first_touch_drift` is the execution's own
## model asked in advance, so the two layers cannot drift apart again.
##
## Since `SimDecision.hold_score` went in this feeds the loss term alone -- where the ball
## would be handed over, which for a first touch is a metre or two from where it
## was received. The gain half of the question is no longer asked here, because a
## hold is not worth the grass it sits on. It is worth what he does next.
##
## What this deliberately does not do is grade the *option* on how well he will
## take it. `success` is the chance his side still has the ball afterwards, and
## measured it is already about right: 86-92% kept three seconds later across all
## three bands of `Taking it down`, against the 0.72-0.97 this reads off the
## attribute.
static func _hold_rest_point(ctx: SimContext, player: SimPlayer, uncontrolled: bool,
		recv_dir := Vector3.ZERO) -> Vector3:
	if not uncontrolled:
		return player.pos
	var dir := recv_dir if recv_dir != Vector3.ZERO else SimExecution.safe_direction(ctx, player, SimDecision.HOLD_AHEAD)
	var drift := SimReceive.first_touch_drift(ctx, player, dir)
	return ctx.pitch.clamp_to_pitch(ctx.ball.ground_pos() + drift, 1.0)


## Where a receiving touch takes the ball, chosen rather than inherited.
##
## The receive used to play its first touch toward `safe_direction` -- forward
## if clear, sheltered otherwise -- which is the right rule for a man under a
## challenge and blind for a free one. An unpressed receiver's first touch is
## how he buys the better position (owner, 2026-08-25: receive and, under
## control, move the ball to a better angle, away from opponents), and nothing
## chose it: the direction was decided by a rule no candidate had scored, the
## same shape as `SimExecution.play_hold`'s own history.
##
## Probes the compass through the touch model's own forecast
## (`first_touch_drift`, so the spot scored is where the compromised half-turn
## touch actually puts the ball) and takes the best of value and space:
## expected threat for the position, the nearest opponent's distance for "away
## from him". Sheltering still wins outright when a body is arriving -- no
## probe outweighs that.
const RECEIVE_DIRS := 8
## Metres to the nearest opponent past which a landing spot is as safe as it
## needs to be, and what full safety is worth beside expected threat. Threat
## moves ~0.01-0.02 over a touch, so 0.1 lets space dominate near a man and
## threat break the ties of a free one.
const RECEIVE_SPACE_FULL := 6.0
const RECEIVE_SPACE_WORTH := 0.1


## What taking an arriving ball down is worth against striking it first-time,
## by how free the receiver is. At 1.0 the pressed man keeps first-time
## football; the free man's end is the knob for how composed the receive looks.
const RECEIVE_FREE_BIAS := 2.2
## Experiment switch: the take-down's lift for a free receiver
## (`RECEIVE_FREE_BIAS`, the owner's composed receive) is open play's, not
## their box's. Off, a free man meeting a square ball 13 m out took it down
## (hold 0.72 = the best ball after control x 1.68) over a shot priced 0.15:
## in the attack drill such men shot on 37% of the balls that reached them,
## and those shots scored 0.41. On: the attack drill's goals a trial 19% ->
## 20%, `cross-byline` 31% -> 39%, chances let go fewer; ten matches 1.80 ->
## 1.85 goals a side. On since 2026-10-23; false is everywhere.
static var take_down_box := true
## Experiment switch: the hold is priced as the touch it is -- his side's at
## his next decision -- not as the ball still his side's three seconds on,
## which holds the next act's risk that `SimDecision.hold_score` already
## charges through the continuation, and the press after the touch that
## `SimDecision.onward_loss` charges. Only a challenge arriving now is taken
## off. Off, in the keep-ball and receive drills taking it down was priced
## 0.80 with a man 2-4 m off and kept all 25 times, 0.62 with a poor first
## touch and kept 0.92-1.00. On since 2026-10-26; false is the engine before
## it.
static var touch_only := true
const TOUCH_KEPT_POOR := 0.95
const TOUCH_KEPT_GOOD := 0.99


static func _take_down_bias(ctx: SimContext, player: SimPlayer) -> float:
	# In their box the first-time act it stands against is the shot, and a
	# composed touch there is the defence's time to close.
	if take_down_box and ctx.pitch.in_opponent_penalty_area(player.team, ctx.ball.pos):
		return 1.0
	var pressed := ctx.closed_on(player)
	return lerpf(RECEIVE_FREE_BIAS, 1.0, pressed)


static func receive_direction(ctx: SimContext, player: SimPlayer) -> Vector3:
	var safe := SimExecution.safe_direction(ctx, player, SimDecision.HOLD_AHEAD)
	if ctx.challenge_on(player) > 0.1:
		return safe
	var best_dir := safe
	var best := _receive_worth(ctx, player, safe)
	for i in RECEIVE_DIRS:
		var angle := TAU * float(i) / float(RECEIVE_DIRS)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var worth := _receive_worth(ctx, player, dir)
		if worth > best:
			best = worth
			best_dir = dir
	return best_dir


static func _receive_worth(ctx: SimContext, player: SimPlayer, dir: Vector3) -> float:
	var drift := SimReceive.first_touch_drift(ctx, player, dir)
	var run := SimConsts.horizontal_length(drift)
	# A drift the grass cannot hold is not a direction, and the clamped point
	# must not be scored in its place -- clamping hides that it was outside.
	if run > 0.05 and SimCarryModel.settle_room(ctx, player, drift / run, run) < run:
		return -INF
	var spot := ctx.ball.ground_pos() + drift
	var opp := ctx.nearest_to(spot, SimConsts.other_team(player.team))
	var space := 1.0
	if opp != null:
		space = clampf(opp.dist_to(spot) / RECEIVE_SPACE_FULL, 0.0, 1.0)
	return ctx.value.xt_at(player.team, spot, ctx.pitch) + space * RECEIVE_SPACE_WORTH


static func add_hold(ctx: SimContext, player: SimPlayer, uncontrolled: bool, regain: float) -> void:
	var tactics := ctx.tactics(player.team)
	var recv_dir := Vector3.ZERO
	if uncontrolled:
		recv_dir = receive_direction(ctx, player)
	var rest := _hold_rest_point(ctx, player, uncontrolled, recv_dir)
	# Standing over the ball as a challenge comes in is how the ball is lost, and
	# it is the option the engine used to take almost every time, because the
	# pressure field it reads rates the man on the carrier's back at nearly
	# nothing. `success` is the only term here that says so.
	#
	# Unless he shields it. A hold under challenge is not a man frozen over the
	# ball, it is a man with his body between the ball and the challenger --
	# `safe_direction` already plays the touch across the man -- and how much of
	# the challenge tax that buys back is strength and balance, not luck. The
	# duel model honours the same fact from the other side (`SimDuel`), so the
	# option priced here and the contest that tests it agree.
	var success: float = lerpf(0.72, 0.97, player.attrs.first_touch)
	var shield_cost: float = lerpf(0.30, SimCarryModel.SHIELD_CHALLENGE_COST, SimCarryModel.shield_skill(player))
	if touch_only:
		success = lerpf(TOUCH_KEPT_POOR, TOUCH_KEPT_GOOD, player.attrs.first_touch) \
			- ctx.challenge_on(player) * shield_cost
	else:
		success -= ctx.pressure_on(player) * 0.16 + ctx.challenge_on(player) * shield_cost
	# And a settling touch is a *check*, which a man at a sprint cannot make in
	# one touch.
	#
	# `SimTouch.settle` leaves the ball about a metre away measured against the
	# grass, with none of his pace on it -- and he keeps all of his. The distance
	# he needs to pull up in is his own, `v^2 / 2a`, and when that is longer than
	# where the ball comes to rest he runs straight past it and has to turn back.
	# Nothing said so: the hold read `success` 0.90 for a man doing nine metres a
	# second.
	#
	# Measured on `1v1-clear` trial 6: at **9.1 m/s** he settled the ball, it left
	# his foot at **3.0**, and it was 1.3 m *behind* him a quarter of a second
	# later. He braked from 9.1 to 2.4, turned, came back, and the situation had
	# lost 1.3 seconds and no ground -- the owner's "the ball ends up behind the
	# player, so he loses the momentum".
	#
	# Priced rather than forbidden, and `first_touch` is already the other half of
	# this success, so it stays what the owner asked for: something a man with bad
	# control does occasionally and a good one rarely.
	# Only for a ball already at his feet. A ball arriving with pace is taken by
	# `SimReceive.first_touch`, which is a cushion and not a stop -- it leaves pace
	# on the ball and the man running onto it keeps up with it, which is what
	# taking one down on the move is.
	if not uncontrolled:
		var pull_up: float = SimConsts.horizontal(player.vel).length_squared() \
			/ (2.0 * maxf(player.max_decel(), 0.1))
		success *= clampf(SimDecision.HOLD_AHEAD / maxf(pull_up, SimDecision.HOLD_AHEAD), 0.15, 1.0)
	SimDecision.note_factor(SimAblation.F_RETENTION, tactics.retention_bias())
	SimDecision.candidates.append({
		"action": SimDecision.Action.HOLD,
		# The receiving touch's chosen direction; ZERO for a settled ball, whose
		# hold direction stays `safe_direction`'s call at execution.
		"dir": recv_dir,
		# Not `point`: nothing executes a hold from a target, and the overlay
		# draws no arrow for it. It is where the ball would be handed over.
		"end": rest,
		"success": clampf(success, 0.05, 0.98),
		# Filled in by `SimDecision.hold_score`, which is the only place a hold's value can
		# be worked out: it is the best of the other candidates, and they do not
		# exist yet. Written back so the debug overlay reports the number that
		# was used rather than one nothing reads.
		"gain": 0.0,
		"loss": ctx.value.xt_at(SimConsts.other_team(player.team), rest, ctx.pitch),
		# "Take a touch rather than play a ball that is still moving" -- and how
		# strongly depends on who is near. A free receiver takes the ball down
		# and buys the better position (`receive_direction`); a pressed one has
		# no such luxury and the first-time ball keeps its place. The flat 1.5
		# this replaces gave the composed touch the same weight in both moments,
		# which is why 70% of passes were struck first-time by men nobody was
		# pressing (owner, 2026-08-25: the stressed look).
		"bias": tactics.retention_bias() * (_take_down_bias(ctx, player) if uncontrolled else 1.0)
			* lerpf(1.0, 0.5, regain),
	})
	SimDecision.keep_factors()


## The setting touch: a metre out of the feet, onto the
## line of a strike the body is not set for. `strike_range` and `strike_scale`
## price what a bad facing costs; this is the act a footballer answers them
## with, made a candidate so it competes with playing something now. How far
## out of the feet it goes, what fraction of his facing the strike must have
## lost before the touch is worth a candidate, how long the beat costs (charged
## through the discount as `seconds`), and what a deferred long ball is assumed
## to complete at -- an estimate, because the real pass is scored properly on
## the next decision, once he is facing it.
const SET_AHEAD := 1.3
const SET_FACING := 0.7
const SET_SECONDS := 0.7
const SET_PASS_SUCCESS := 0.62
## Experiment switch: the long ball a setting touch buys is priced as that
## ball, struck once he is set (`SimPassOptions.add_passes`: the pass model
## over its lane and its man, `SET_SECONDS` on), not its map value times a
## flat `SET_PASS_SUCCESS`. In matches (`branch`, 268 pairs) it parts 12%
## of moments: the side on the ball gains 0.7 m less in six seconds (t
## -2.4), fewer setting touches bought for a ball the model prices under
## 0.62; nothing else moves, scenario checks nothing. On since 2026-10-25;
## false is the flat estimate.
static var set_priced := true

## The best long ball refused for facing this decision, filed by `SimPassOptions.add_passes`.
static var set_worth := 0.0
static var set_point := Vector3.ZERO


static func add_set_touch(ctx: SimContext, player: SimPlayer, uncontrolled: bool) -> void:
	if uncontrolled:
		return  # A moving ball is settled by the first touch; that act exists.
	var from := ctx.ball.pos
	var goal := ctx.pitch.target_goal(player.team)
	var best_dir := Vector3.ZERO
	var best_gain := 0.0
	# The shot he cannot hit facing this way.
	var goal_dist := SimConsts.horizontal_length(goal - from)
	if goal_dist <= 36.0 and goal_dist > 1.0:
		var scale := SimStrikeModel.strike_scale(player, goal - from)
		if scale < SET_FACING:
			var q := SimShotOptions.goals_at_best(ctx, player, from)
			# The shot once he is over it, against the defence as it will be then.
			var q_later := SimShotOptions.goals_at_best(ctx, player, from, false, SET_SECONDS)
			var q_set: float = clampf(q_later / maxf(scale, 0.05), 0.0, 0.9)
			if q_set - q > 0.01:
				best_gain = q_set
				best_dir = SimConsts.horizontal(goal - from).normalized()
	# The long ball he cannot hit facing this way.
	if set_worth > 0.0:
		var pass_gain: float = set_worth * (1.0 if set_priced else SET_PASS_SUCCESS)
		if pass_gain > best_gain:
			best_gain = pass_gain
			best_dir = SimConsts.horizontal(set_point - from).normalized()
	if best_gain <= 0.0 or best_dir == Vector3.ZERO:
		return
	if SimCarryModel.settle_room(ctx, player, best_dir, SET_AHEAD) < SimTouch.DRIBBLE_AHEAD_FLOOR:
		return
	# A setting touch with a man arriving is how the ball is taken off you --
	# that trade, priced, is what keeps this an act for a man with half a
	# second rather than a habit.
	var success: float = lerpf(0.75, 0.97, player.attrs.technique)
	success -= ctx.pressure_on(player) * 0.2 + ctx.challenge_on(player) * 0.5
	if success <= 0.1:
		return
	var rest := ctx.pitch.clamp_to_pitch(from + best_dir * SET_AHEAD, 1.0)
	SimDecision.candidates.append({
		"action": SimDecision.Action.SET,
		"dir": best_dir,
		"point": ctx.pitch.clamp_to_pitch(from + best_dir * 3.0, 1.0),
		"end": rest,
		"success": clampf(success, 0.05, 0.97),
		# What the strike will be worth once he is over the ball, not the grass
		# the touch covers. `seconds` charges the beat it costs.
		"gain": best_gain,
		"seconds": SET_SECONDS,
		"loss": ctx.value.xt_at(SimConsts.other_team(player.team), rest, ctx.pitch),
		"bias": 1.0,
	})
	SimDecision.keep_factors()


## The dummy: a ball arriving with pace that is better let run. The receiver
## steps over it and the man beyond, facing play, takes it instead -- the one
## act on the list that costs no touch at all, which is exactly why it wins
## when the receiver is pressed and every ball he could strike is off balance.
const DUMMY_MIN_PACE := 4.0
const DUMMY_RANGE := 16.0
const DUMMY_REACH := 2.8


static func add_dummy(ctx: SimContext, player: SimPlayer) -> void:
	var vel := SimConsts.horizontal(ctx.ball.vel)
	var pace := vel.length()
	if pace < DUMMY_MIN_PACE:
		return
	var dir := vel / pace
	var from := ctx.ball.ground_pos()
	# The ball has to still be rolling when it gets there, so the reach of the
	# dummy is the ball's own roll.
	var roll: float = pace * pace / (2.0 * maxf(ctx.env.roll_decel, 0.1))
	var mate_id := -1
	var mate_along := INF
	for tid in ctx.teammate_ids(player.team):
		if tid == player.id:
			continue
		var mate := ctx.players[tid]
		if not mate.on_pitch or mate.is_keeper:
			continue
		var rel := SimConsts.horizontal(mate.pos - from)
		var along: float = rel.dot(dir)
		if along < 3.0 or along > minf(DUMMY_RANGE, roll - 1.0):
			continue
		if absf(rel.x * -dir.z + rel.z * dir.x) > DUMMY_REACH:
			continue
		if along < mate_along:
			mate_along = along
			mate_id = tid
	if mate_id < 0:
		return
	var mate := ctx.players[mate_id]
	var spot := from + dir * mate_along
	var when: float = clampf(mate_along / pace, 0.2, 2.0)
	# An opponent between the two cuts a dummied ball like any pass.
	var lane := SimPassModel.lane_survival(ctx, player, from, spot, when, SimPassModel.FEET_TAIL)
	var success: float = lane * lerpf(0.7, 0.92, mate.attrs.first_touch)
	var xt := ctx.value.xt_at(player.team, spot, ctx.pitch)
	ctx.tallies.decision.note_rare(SimDecisionTally.RARE_DUMMY, false)
	SimDecision.candidates.append({
		"action": SimDecision.Action.DUMMY,
		"target": mate_id,
		"point": spot,
		"end": spot,
		"success": clampf(success, 0.02, 0.95),
		"gain": xt * ctx.tactics(player.team).focus_at(spot.z, ctx.pitch),
		"loss": ctx.value.xt_at(SimConsts.other_team(player.team), spot, ctx.pitch),
		# How long to stand out of the ball's way.
		"wait": clampf(2.5 / maxf(pace, 1.0) + 0.15, 0.25, 0.6),
		"bias": 1.0,
	})
	SimDecision.keep_factors()


static func add_clear(ctx: SimContext, player: SimPlayer) -> void:
	# Only a real option when deep and under pressure; it is a panic action.
	var own_goal := ctx.pitch.own_goal(player.team)
	var depth := absf(player.pos.x - own_goal.x)
	var chal := ctx.challenge_on(player)
	# Only a real option deep in your own territory. Anywhere else a clearance
	# is just a pass you have given away, and it puts the ball out of play.
	#
	# The exception is a man about to take it off you inside your own third.
	# Hooking it away rather than being tackled there is football; a defender who
	# never has that option has to stay in every challenge he cannot pass out of.
	#
	# Kept to the defensive third rather than the own half on purpose. Extended
	# to the halfway line it fired often enough to be the *first* answer to a
	# challenge rather than the last -- 29% of challenged touches and thirty-odd
	# clearances in ten minutes, which is a team that never plays through
	# anything. The situation is the same one; what changes with distance from
	# your own goal is whether giving the ball away is worth avoiding it.
	if depth > 26.0 and (chal < 0.8 or depth > ctx.pitch.half_length * (2.0 / 3.0)):
		return
	if depth > 18.0 and ctx.pressure_on(player) < 0.8 and chal < 0.8:
		return
	# Priced along the line his body will send it (`SimTouch.clear_line`), the
	# same line the execution plays: a clear that can only go behind is the
	# corner it concedes, not forty metres upfield.
	var line := SimTouch.clear_line(ctx, player, SimTouch.FOOT_ARC)
	var way := int(line[1])
	var landing := ctx.pitch.clamp_to_pitch(player.pos + (line[0] as Vector3) * CLEAR_REACH, 1.0)
	if way == SimTouch.CLEAR_AWAY:
		landing = ctx.pitch.orient(player.team, Vector3(minf(player.pos.x * ctx.pitch.attack_dir(player.team) + 40.0, ctx.pitch.half_length - 5.0), 0.0, 0.0))
	var gain: float = ctx.value.xt_at(player.team, landing, ctx.pitch) * 0.7
	# The point of a clearance is what it avoids, so its loss term is the
	# threat it removes rather than the one it creates.
	var loss: float = ctx.value.xt_at(SimConsts.other_team(player.team), landing, ctx.pitch) * 0.5
	if way == SimTouch.CLEAR_BEHIND:
		gain = 0.0
		loss = CORNER_WORTH
	SimDecision.candidates.append({
		"action": SimDecision.Action.CLEAR,
		"end": landing,
		# A hack made with a man coming through you is not the same stroke as one
		# made in space, and if it were the clearance would be strictly the best
		# answer to a challenge: every other option's success falls as the man
		# arrives and this one used to be a flat 0.42 whatever was happening.
		"success": 0.42 * lerpf(1.0, 0.65, clampf(chal, 0.0, 1.0)),
		"gain": gain,
		"loss": loss,
		# Deliberately not lifted by the challenge, and deliberately not lifted by
		# a regain either. The gate above already says a clearance is available
		# *because* a man is coming; paying for the same fact twice is what made it
		# the default answer to a challenge. And a clearance is the one thing a
		# player who has just won the ball should not be encouraged into -- putting
		# it back in the air is not getting it to a better place, it is giving it
		# away again, which is the very cycle the regain window exists to break.
		# With the lift on, clearances ran at three times their previous rate.
		"bias": 0.6 + clampf(ctx.pressure_on(player), 0.0, 2.0) * 0.55,
	})
	SimDecision.keep_factors()
	_add_put_out(ctx, player, depth, chal)


## Putting it out: a defender near his own line with a man on him plays it over
## the nearest line on purpose -- the goal line, conceding the corner, when he is
## beside his goal and wide of the posts; the touchline otherwise. Worth what the
## restart is worth to them, against what losing it where he stands would be.
## Nothing in the engine did this, which with the parry and the block is why a
## corner was 0.3 a team a match (50).
const PUT_OUT_DEPTH := 18.0
const PUT_OUT_CHALLENGE := 0.6
## How far from his goal line a man puts it behind rather than for a throw.
const PUT_OUT_BYLINE := 12.0
## What a corner is worth to the side taking it, as expected threat.
const CORNER_WORTH := 0.03
## Where a clear sent sideways or forced is priced as landing: this far along
## its line, inside the pitch.
const CLEAR_REACH := 30.0
const PUT_OUT_SUCCESS := 0.9


static func _add_put_out(ctx: SimContext, player: SimPlayer, depth: float, chal: float) -> void:
	if depth > PUT_OUT_DEPTH or chal < PUT_OUT_CHALLENGE:
		return
	var own_goal := ctx.pitch.own_goal(player.team)
	var at := ctx.ball.ground_pos()
	var out: Vector3
	var worth: float
	if depth <= PUT_OUT_BYLINE and absf(at.z) > ctx.pitch.goal_half_width + 3.0:
		out = Vector3(own_goal.x + signf(own_goal.x) * 3.0, 0.0, at.z)
		worth = CORNER_WORTH
	else:
		var side := signf(at.z) if absf(at.z) > 0.5 else 1.0
		out = Vector3(at.x, 0.0, side * (ctx.pitch.half_width + 3.0))
		worth = ctx.value.xt_at(SimConsts.other_team(player.team),
			Vector3(at.x, 0.0, side * ctx.pitch.half_width), ctx.pitch) * 0.3
	# Only a line his leg can reach from the way he faces (`SimTouch.FOOT_ARC`).
	# Offered whatever the body, it was played 176 degrees behind him
	# (`./run.sh act-audit --seed 3`).
	var to_out := SimConsts.horizontal(out - at)
	if to_out.length_squared() > 1e-6 and player.heading_dir().angle_to(to_out) > SimTouch.FOOT_ARC:
		return
	SimDecision.candidates.append({
		"action": SimDecision.Action.CLEAR,
		"out": out,
		"end": out,
		"success": PUT_OUT_SUCCESS,
		"gain": 0.0,
		"loss": worth,
		"bias": 0.6 + clampf(ctx.pressure_on(player), 0.0, 2.0) * 0.55,
	})
	SimDecision.keep_factors()
