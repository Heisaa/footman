class_name SimMovement
extends RefCounted
## Off-ball positioning, pressing and defensive assignment (PLAN.md §4.3).
##
## A player's target position is a sum of contributions: the formation's home
## position, a response vector as the ball moves off centre, a phase-of-play
## offset, a role behaviour vector, gradient ascent on value for attackers and
## an assignment vector for defenders.
##
## The primary failure mode to watch for is ball-swarming. The guard against it
## lives in `SimChase` and nowhere else: only a small, explicitly chosen set of
## players per team may target the ball. Everyone else holds shape.
##
## This class picks each man's target every tick. Its parts live beside it in
## `sim/movement/`: `SimChase` (who goes to the ball), `SimShape` (where a man
## stands in the shape) and `SimDefending` (the trap, the escort, the jockey,
## cover and the support press).


## Speed a player uses to hold shape, as a fraction of their maximum, and the
## gap past which he is not holding shape but getting back into it.
##
## 0.25 of top speed is about 1.9 m/s, and the obvious reading of `diagnose`'s
## `Holding the shape` -- every errand leaving its man eight to nine metres
## behind his own target -- is that this is too slow. It was tried: a continuous
## ramp from `SHAPE_SPEED` at the station to `RECOVER_SPEED` at twelve metres.
## The gap did not move (8.5 m against 8.5) and the mean speed of an outfielder
## went from 2.49 m/s to 3.34, against football's two. It was not the pace. The
## point he was running at was moving at 4 to 7 m/s -- see `SimContext.shape_ball`
## -- and no pace closes a gap to something moving faster than you.
const SHAPE_SPEED := 0.25
const RECOVER_SPEED := 0.72
const SHAPE_SPEED_GAP := 12.0
## How far off their station a player is willing to be before bothering to move.
const SHAPE_DEADBAND := 3.9
## A probe has to be this much better than standing still before an attacker
## bothers to move. Without hysteresis they chase a flickering optimum and end
## the match having run twice as far as a footballer.
const PROBE_MARGIN := 1.25
## Gradient-ascent probe distance for attackers looking for space.
const PROBE_DISTANCE := 4.5
## The probe set, in the canonical attacking frame.
const PROBES := [
	Vector3(PROBE_DISTANCE, 0.0, 0.0),
	Vector3(-PROBE_DISTANCE * 0.6, 0.0, 0.0),
	Vector3(0.0, 0.0, PROBE_DISTANCE),
	Vector3(0.0, 0.0, -PROBE_DISTANCE),
]


## How long a player counts as beaten after the ball is taken off him, and how
## much that adds to his ranked time-to-the-ball. Roughly the time it takes to
## turn and get going again, and enough of a penalty to put a teammate a few
## metres further away ahead of him without ruling him out.
const BEATEN_TICKS := 45
const BEATEN_PENALTY := 0.9


## Chase assignment refresh interval, in ticks. Fast enough to react, slow
## enough not to cost the whole tick budget.
const CHASE_TICKS := 3


## Chase role per player id: 0 none, 1 primary, 2 support, 3 the second
## ball under a dropping one (`SimChase.second_ball_off`)
## (`SimContext.chase_role`).
enum { CHASE_NONE, CHASE_PRIMARY, CHASE_SUPPORT, CHASE_SECOND }


## Read-only views of the assignment, for the debug overlay. The anti-swarm guard
## lives in `SimChase.assign_chasers` and nowhere else; these two say what it decided and
## are read by nothing in `sim/`.
static func chase_role_of(ctx: SimContext, id: int) -> int:
	return ctx.chase_role[id] if id >= 0 and id < ctx.chase_role.size() else CHASE_NONE


static func chase_time_of(ctx: SimContext, id: int) -> float:
	return ctx.chase_time[id] if id >= 0 and id < ctx.chase_time.size() else INF


## The arms of `recompute_target`, in the order the ladder tries them. Each is
## stamped on `SimPlayer.errand` by the branch that takes it, so this list and
## the code cannot drift: an arm that stops firing stops appearing.
##
## `STATION` is the shape and nothing on top of it, and it is the one that has
## to be common. Everything else is a reason a man is somewhere his formation
## did not put him, and the diagnostics count them because "they all clump on
## the ball" is a claim about which of these arms is winning.
## Experiment switch: rest defence. With the ball, a centre-half goes no
## further than `REST_LINE` into their half. Nothing held him: the possession
## shape (`SimShape`), the score's push for a side behind (`SimGameState.push`,
## ten metres late on) and a drift into a pocket stacked up, and a side
## chasing a game had its centre-halves 85-90 m from their own goal and
## drifting into the other box (`tools/_crowd_probe.gd`, seed 8: 15-18 men
## within ten metres of the ball). The real side on the ball in the final
## third holds its last man 53-54 m out (`docs/REFERENCE_SHAPES.md`); the
## line is a little past that, so it holds only what the push and the drift
## add. Held off their highest man instead it fed back -- their forwards mark
## the centre-halves and came down with them -- and the line fell to 44-47.
## Measured on: no in-play sample with 15 within ten metres of the ball on
## four seeds (2-11 off), the final third's last line 54-57 (real 53-54). On
## since 2026-10-25; false is the engine before it.
static var rest_defence := true
const REST_LINE := 10.0


static func _rest_defence(ctx: SimContext, p: SimPlayer, shape: Vector3) -> Vector3:
	var dir := ctx.pitch.attack_dir(p.team)
	if shape.x * dir > REST_LINE:
		shape.x = REST_LINE * dir
	return shape


## Out of possession, with the ball in his own half and his point more than
## `RECOVER_BEHIND` goal-side of him, a player runs back at recovery pace
## whatever the gap.
const RECOVER_BEHIND := 3.0


static func _recovering(ctx: SimContext, p: SimPlayer) -> bool:
	if ctx.possession_team == p.team or ctx.possession_team < 0:
		return false
	var dir := ctx.pitch.attack_dir(p.team)
	if ctx.ball.pos.x * dir > 0.0:
		return false
	return (p.pos.x - p.move_target.x) * dir > RECOVER_BEHIND


## Lookahead used to read a station's velocity off the shape so a man holding
## his shape moves with it between recomputes.
const SHAPE_LOOKAHEAD := 0.5


## The errands whose target is the station or a few metres off it.
static func _held_off_shape(p: SimPlayer) -> bool:
	return p.errand == Errand.STATION or p.errand == Errand.SUPPORT or p.errand == Errand.DRIFT \
		or p.errand == Errand.ASCENT


## How fast his station is moving: the shape with its ball where the ball is
## going, against the shape now.
static func _shape_velocity(ctx: SimContext, p: SimPlayer) -> Vector3:
	var v := ctx.shape_ball_vel
	if v.length_squared() < 1e-4:
		return Vector3.ZERO
	var now := SimShape.shape_position(ctx, p, ctx.shape_ball)
	var then := SimShape.shape_position(ctx, p, ctx.shape_ball + v * SHAPE_LOOKAHEAD)
	var out := (then - now) / SHAPE_LOOKAHEAD
	out.y = 0.0
	if SimDefending.shared_trap and (p.role == SimRole.CB or p.role == SimRole.FB) \
			and SimDefending.trap_lift(ctx, p.team) > 0.0:
		out.x = 0.0  # Depth is fixed at the call, even as the ball moves.
	return out


enum Errand {
	STATION,   ## the formation's own point, slid with play
	CHASE,     ## designated to go to the ball
	PRESS,     ## the second man, supporting the press
	PATTERN,   ## a named pattern is running him somewhere
	SHOULDER,  ## a forward playing on the last defender
	OFFER,     ## SimOffBall relocated him: show, space, behind, box, decoy, second
	SUPPORT,   ## came short to give the carrier a angle
	DRIFT,     ## a few metres off his station, into a pocket
	ASCENT,    ## the value field's local gradient moved him
	MARK,      ## goal-side of an opponent
	BLOCK,     ## thrown at a shot (`SimDuel.commit_blocks`)
	COVER,     ## filling the space a beaten teammate lost (`SimDefending.pick_cover`)
	JOCKEY,    ## arrived at the carrier: standing off him, side-on, showing him wide
	ESCORT,    ## walking a dying ball over the line, body between it and the man
	STEP_IN,   ## the jockey meeting a carrier who runs at him (`step_in_weight`)
	CLOSE,     ## a race for their ball lost: closing the man who wins it (`SimDefending.close_receiver`)
	RECEIVE,   ## the man a ground pass is for, meeting it (`SimReceiving`)
}

const ERRAND_NAMES := [
	"station", "chase", "press", "pattern", "shoulder", "offer", "support",
	"drift", "ascent", "mark", "block", "cover", "jockey", "escort", "step-in",
	"close", "receive",
]


static func update(ctx: SimContext) -> void:
	var stride := ctx.config.decision_stride()
	# The first tick after `reset`, before anybody has decided anything. The
	# stagger below is a refresh cadence and must never delay a man's *first*
	# decision: `SimPlayer.move_target` starts at the world origin with no speed
	# cap, so until he has decided once he is steering at the centre spot flat
	# out. At a kick-off that is a few harmless centimetres with everyone
	# standing still. In a situation that starts men at speed it is decisive --
	# measured on `race`, a foot race set dead level, the man whose stagger came
	# up later spent three ticks braking toward the middle of the pitch, lost
	# half a metre a second, and never got it back: the quicker of the two won
	# 10 races out of 18, and 18 out of 18 once he decided on the first tick.
	var first := ctx.chase_role.size() != ctx.players.size()
	if first or ctx.tick_index % (CHASE_TICKS * stride) == 0:
		SimChase.assign_chasers(ctx)
	# Who is offering himself for a pass, and in which of the several ways there
	# are of doing it. Runs on its own cadence and only writes intents; the
	# targets it produces are read below like any other contribution.
	SimOffBall.update(ctx)
	for p in ctx.players:
		if not p.on_pitch or p.is_keeper:
			continue
		var wake := ctx.possession_team == p.team \
			and p.errand in [Errand.MARK, Errand.PRESS, Errand.COVER, Errand.JOCKEY, Errand.STEP_IN, Errand.CLOSE]
		var box_wake := SimOffBall.box_handshake and p.id < ctx.offer_intent.size() \
			and ctx.offer_intent[p.id] == SimOffBall.BOX and ctx.offer_since[p.id] == ctx.tick_index
		if first or wake or box_wake or ctx.tick_index >= p.next_decision_tick:
			p.next_decision_tick = ctx.tick_index + SimConsts.OFF_BALL_DECISION_TICKS * stride
			recompute_target(ctx, p)
			p.move_target_vel = _shape_velocity(ctx, p) if _held_off_shape(p) else Vector3.ZERO
			p.move_target_tick = ctx.tick_index
		if p.move_target_vel == Vector3.ZERO:
			p.steer_to(p.move_target, p.move_speed_cap, p.move_deadband, p.move_arrive)
		else:
			var ahead := p.move_target + p.move_target_vel * (float(ctx.tick_index - p.move_target_tick) * SimConsts.DT)
			p.steer_with(ctx.pitch.clamp_to_pitch(ahead, 0.5), p.move_target_vel, p.move_speed_cap, p.move_deadband)
		orient_receiver(ctx, p)
		orient_under_ball(ctx, p)
		watch_play(ctx, p)


## Receive on the half-turn: the hips are chosen before
## the ball arrives, not discovered when it does.
##
## A man waiting for a pass with his body slaved to his last run stands square
## to the ball he came to meet, and every act after his first touch then pays
## `facing_penalty` and `strike_scale` for it. A footballer opens his body
## while the ball travels: half-way between the line it is coming on and the
## way he wants to play, which is what lets the first touch go forward and the
## next ball be on. Written as a look, and `SimPlayer.locomote` decides whether
## the run allows it: a man sprinting onto the ball keeps his hips on the run,
## a man walking onto it or waiting for it opens up. Only for the man the pass
## is for -- from the plant, if he saw it (`SimReceiving`) -- and not with a man tight on him -- opening up with a challenger on
## your back is how the ball is nicked off it, so the tight receiver keeps his
## body closed and shields instead.
static func orient_receiver(ctx: SimContext, p: SimPlayer) -> void:
	if ctx.ball.last_touch_team != p.team:
		return
	var aerial_box := SimPassOptions.cross_priced and ctx.ball.pos.y >= SimAerial.CHEST_FROM \
		and (ctx.chase_role[p.id] == CHASE_PRIMARY or ctx.pitch.in_opponent_penalty_area(p.team, p.pos))
	if not SimReceiving.announced(ctx, p) and not aerial_box:
		return
	# The look is for receiving, and ends at the touch: `intended_target`
	# outlives it, and a carrier still held on his receiving look was capped
	# to a shuffle -- standing went from 20% to 31% of a match.
	if ctx.ball.last_touch_player == p.id:
		return
	var to_ball := SimConsts.horizontal(ctx.ball.pos - p.pos)
	if not aerial_box and ctx.challenge_on(p) > 0.5:
		# Closed: facing the ball, marker behind, the ball on the far foot.
		if to_ball.length() > 0.5:
			p.look_target = p.pos + to_ball.normalized() * 4.0
		return
	var to_goal := SimConsts.horizontal(ctx.pitch.target_goal(p.team) - p.pos)
	if to_ball.length() < 0.5 or to_goal.length() < 0.5:
		return
	var open := to_ball.normalized() + to_goal.normalized()
	# A ball over his shoulders is one for his head, and his head needs his
	# face to it (`SimAerial.off_the_forehead`): he watches it in, opened a
	# little to goal, and with the goal behind him stands square to it.
	if ctx.ball.pos.y > SimAerial.HEADER_FROM and ctx.chase_role[p.id] == CHASE_PRIMARY:
		open = to_ball.normalized() * WATCH_IN + to_goal.normalized()
	if open.length() < 0.2:
		if not opens_side_on:
			return
		# The ball is coming straight up the pitch at him: there is no half-way
		# between it and the goal, and with no look his hips went with his last
		# step, often away from the ball. Side-on to it, to the side his hips
		# are already nearer, or the middle of the pitch's.
		var across := Vector3(-to_ball.z, 0.0, to_ball.x).normalized()
		var lean := across.dot(p.heading_dir())
		if lean < -0.1 or (absf(lean) <= 0.1 and across.z * p.pos.z > 0.0):
			across = -across
		open = across
	p.look_target = p.pos + open.normalized() * 4.0


## How much more of his look a ball in the air has than the goal has.
const WATCH_IN := 2.0


## Experiment switch: the man a pass straight up the pitch is for opens side-on
## to it. False leaves him with no look when the ball and the goal are on one
## line through him.
static var opens_side_on := true


## The same half-turn for the man going to meet *their* ball in the air: the
## cross, the corner, the long ball he is first to. He watches it in, opened
## between the line it comes on and upfield, which is where a clearing header
## goes. Without it his body stayed slaved to his run, and 41% of clearing
## headers in the crossing and corner scenarios were met with his back to the
## ball (`tools/_cross_defence_probe.gd`). As with the receiver, the run
## decides whether the hips can follow: sprinting to the drop he faces the
## run, arrived under it he turns.
static func orient_under_ball(ctx: SimContext, p: SimPlayer) -> void:
	if ctx.chase_role[p.id] != CHASE_PRIMARY or ctx.ball.last_touch_team == p.team:
		return
	if ctx.ball.pos.y < SimAerial.CHEST_FROM:
		return
	var to_ball := SimConsts.horizontal(ctx.ball.pos - p.pos)
	var up := SimConsts.horizontal(ctx.pitch.target_goal(p.team) - p.pos)
	if to_ball.length() < 0.5 or up.length() < 0.5:
		return
	var open := to_ball.normalized() + up.normalized()
	if open.length() < 0.2:
		return
	p.look_target = p.pos + open.normalized() * 4.0


## How far round from his run a man on the move lets the ball go: to his
## shoulder, square to his hips, and no further.
const WATCH_ARC := PI * 0.5


## A man off the ball watches it. Standing, he faces it. On the move, his hips
## stay on his run while the ball is no further round than his shoulder, and
## past that they turn off the run just enough to keep it there: jogging back
## into shape he goes half-turned, the ball over his shoulder, and does not
## turn his back on it. The run decides whether the hips can (`SimPlayer.
## locomote`): past half his top speed the sprint takes them with it, and then
## it is his scans that look back (`SimPerception._consider_scan`).
##
## Only where no arm holds his body -- the receiver's half-turn, the jockey,
## the shield, the escort are their own -- and not for the man going to the
## ball, whose run is at it, or the man on it. What he sees is what his body
## faces (`SimPerception`), so this is also whether he saw the strike he has
## to react to.
static func watch_play(ctx: SimContext, p: SimPlayer) -> void:
	if p.look_target.is_finite() and p.look_target != p.watch_look:
		p.watch_look = Vector3.INF
		return
	var to_ball := SimConsts.horizontal(ctx.ball.pos - p.pos)
	if ctx.chase_role[p.id] == CHASE_PRIMARY or ctx.tick_index < p.block_until \
			or to_ball.length() < WATCH_NEAR \
			or (ctx.ball.last_touch_player == p.id and to_ball.length() < WATCH_OWN):
		_unwatch(p)
		return
	var want := atan2(to_ball.z, to_ball.x)
	var going := SimConsts.horizontal(p.desired_vel)
	if going.length() > 1e-4:
		var run := atan2(going.z, going.x)
		var off := angle_difference(run, want)
		if absf(off) <= WATCH_ARC:
			_unwatch(p)
			return
		want = run + signf(off) * (absf(off) - WATCH_ARC)
	p.watch_look = p.pos + Vector3(cos(want), 0.0, sin(want)) * 4.0
	p.look_target = p.watch_look


## Inside this he is at the ball, not watching it.
const WATCH_NEAR := 1.0
## The ball his own last touch left within this is his to play, not to watch.
const WATCH_OWN := 3.0


static func _unwatch(p: SimPlayer) -> void:
	if p.look_target == p.watch_look:
		p.look_target = Vector3.INF
	p.watch_look = Vector3.INF


# --- Target selection -------------------------------------------------------


## The pace a chaser who has not yet reacted to the strike may speed up to:
## legs that have had no news do not sprint. A man already running keeps his
## pace. See the gate below.
const UNSEEN_PACE := 0.35

## How far past the intercept the man a ball in behind was struck to carries his
## target: he meets the ball through it, still moving, instead of arriving on
## it, stopping, and being turned back toward the passer by `orient_receiver`.
const RUN_ON_THROUGH := 3.0
## How far ahead of him, along the run, the intercept has to be before the ball
## is one he meets through rather than a ball to his feet.
const RUN_ON_AHEAD := 2.0


## Defenders read the body. With the ball at a carrier's feet, the chaser
## closes half-way between the ball and where the carrier's hips say the next
## touch goes -- `READ_AHEAD`, the next touch's length at a walk -- inside
## `READ_RANGE`. It is what a feint sells to.
const READ_AHEAD := 1.5
const READ_RANGE := 4.5


## The pace floor of a presser at the lowest press weight.
const PRESS_PACE := 0.7


## Experiment switch: `SimPlayer.making_run` is cleared when his side is not
## on the ball.
static var run_ends_with_ball := true


static func recompute_target(ctx: SimContext, p: SimPlayer) -> void:
	# An arm that wants the body held sets a look; every other arm faces the run.
	p.look_target = Vector3.INF
	p.escorting = false
	p.move_arrive = 0.0
	var role: int = ctx.chase_role[p.id]
	var is_primary := role == CHASE_PRIMARY
	var is_support := role == CHASE_SUPPORT

	# A body thrown at a shot is committed (`SimPlayer.commit_move`); nothing
	# here steers it. Named for the instruments.
	if ctx.tick_index < p.block_until:
		p.errand = Errand.BLOCK
		return

	# The man a ground pass is for meets it, from the moment he knew it was
	# coming: the plant if he saw it, the strike if he did not. Not the
	# loose-ball chase below, which found the earliest grass he could just make
	# and dropped the run the passer had priced.
	if SimReceiving.receiving(ctx, p):
		p.errand = Errand.RECEIVE
		SimReceiving.steer(ctx, p)
		var meet_kind := SimOffBall.intent_of(ctx, p)
		if meet_kind == SimOffBall.SHOW or meet_kind == SimOffBall.SPACE:
			ctx.tallies.off_ball.meet_ease[1] += 1
		return

	# The ball dropping in open play is his side's other man's to contest; he
	# waits for what comes off it, goal-side of the drop.
	if role == CHASE_SECOND:
		p.errand = Errand.CHASE
		var drop := _intercept_point(ctx, p)
		var back := SimConsts.horizontal(ctx.pitch.own_goal(p.team) - drop)
		p.move_target = drop + back.normalized() * SimChase.SECOND_BALL_OFF \
			if back.length() > SimChase.SECOND_BALL_OFF else drop
		var when := maxf(SimChase.intercept_time(ctx, p), 0.35)
		p.move_speed_cap = clampf(p.dist_to(p.move_target) / when * 1.15, p.max_speed() * 0.35, p.max_speed())
		return

	if is_primary:
		p.errand = Errand.CHASE
		var meets := intercept_at(ctx, p)
		var point := Vector3(meets.x, 0.0, meets.z)
		# The struck ball makes its man the designated chaser, which converts a
		# runner in behind into a man running *at* the ball: he arrives at the
		# intercept, stops, and `orient_receiver` turns him back toward the
		# passer -- watched and named by the owner. Carry his target past the
		# intercept along his own committed run instead.
		if ctx.ball.intended_target == p.id and ctx.ball.last_touch_team == p.team \
				and SimOffBall.is_running_in_behind(ctx, p):
			var dest := SimOffBall.destination_for(ctx, p)
			# Only for a ball actually rolled past him -- the intercept ahead
			# of him along his own run. The first cut ran him through *every*
			# ball while committed, a pass to feet included, and he overran
			# those on purpose: the scenario read 90% lost with two touches a
			# trial, every trial ending on the first ball.
			if not is_inf(dest.x):
				var run_dir := SimConsts.horizontal(dest - p.pos)
				var to_point := SimConsts.horizontal(point - p.pos)
				if run_dir.length() > 1.0 \
						and to_point.dot(run_dir.normalized()) > RUN_ON_AHEAD:
					var on := SimConsts.horizontal(dest - point)
					if on.length() > 1.0:
						point += on / on.length() * RUN_ON_THROUGH
		# Their ball, and their man wins the race to it: close him, not the
		# grass the ball would roll to past him.
		var close := SimDefending.close_receiver(ctx, p)
		if close.w > 0.0:
			point = point.lerp(Vector3(close.x, 0.0, close.z), close.w)
			if close.w > 0.5:
				p.errand = Errand.CLOSE
				ctx.tallies.movement.closes += 1
		# Their man on the ball: read his body.
		var holder_id := ctx.ball.last_touch_player
		if holder_id >= 0 and holder_id != p.id and ctx.players[holder_id].team != p.team:
			var holder: SimPlayer = ctx.players[holder_id]
			var at := ctx.ball.ground_pos()
			if holder.on_pitch and holder.dist_to(at) < SimConsts.CONTROL_RANGE \
					and p.dist_to(at) < READ_RANGE:
				point = point.lerp(at + holder.heading_dir() * READ_AHEAD, 0.5)
			# And in front of our own goal, he is closed from goal-side: the
			# body between the ball and the net, which is what a block is
			# thrown from and what a defender in the box is for. Open play
			# stays as it was -- a chaser who cuts in front of every carry is
			# the wrong act (`_recovery_point`); this is the one place the
			# football says otherwise.
			# Not from behind him: a chaser in the slipstream aimed at a point
			# in front of the carrier is the tailgate INVARIANTS names, and it
			# undid the recovery run -- `1v1-clear` read 35% to 44% goals at
			# n=160 until this line. He runs round first; the lane is for the
			# man who is level or in front.
			if holder.on_pitch and at_his_feet(ctx, holder) \
					and _recovery_weight(ctx, p) <= 0.0:
				var lane := SimDefending.box_lane_weight(ctx, p.team, at)
				if lane > 0.0:
					var own_goal := ctx.pitch.own_goal(p.team)
					var to_goal := SimConsts.horizontal(own_goal - at)
					var gd := to_goal.length()
					if gd > SimDefending.LANE_STANDOFF + 0.5:
						point = point.lerp(at + to_goal / gd * SimDefending.LANE_STANDOFF, lane)
				# And having got there, he does not run through him. The
				# jockey: stand off, face him, shuffle with him, show him the
				# touchline. The challenge is still `SimDuel`'s commit roll;
				# this is what he does between rolls, which is most of
				# defending.
				var jockey := SimDefending.jockey_weight(ctx, p, holder, at)
				if jockey > 0.0:
					# Unless the carrier is running at him: then he is met,
					# not stood off, and the target stays the ball. The duel
					# reads the same weight for the commit roll.
					var step := maxf(SimDefending.step_in_weight(ctx, p, holder, at), SimDefending.press_on_weight(ctx, p))
					jockey *= 1.0 - step
					if step > 0.5:
						p.errand = Errand.STEP_IN
						ctx.tallies.movement.step_ins += 1
					else:
						p.errand = Errand.JOCKEY
						point = point.lerp(SimDefending.jockey_point(ctx, p, holder.pos), jockey)
					p.look_target = at
		# A ball dying over the line for our restart is walked out, not played:
		# shielding's cheapest special case.
		if SimDefending.escort_wanted(ctx, p):
			p.errand = Errand.ESCORT
			p.escorting = true
			point = SimDefending.escort_point(ctx, p)
			p.look_target = ctx.ball.ground_pos()
			ctx.tallies.movement.escorts += 1
		# A chaser coming from behind a man in possession runs round him rather
		# than into the back of him.
		var recovery := _recovery_weight(ctx, p)
		if recovery > 0.0:
			point = point.lerp(_recovery_point(ctx, p, point), recovery)
		p.move_target = point
		# Pace it. A player does not sprint at a ball rolling gently toward
		# them, and making every chaser sprint is worth several kilometres a
		# match of running that no footballer does. Getting round a carrier is the
		# exception: he is already at full speed and the way round is longer than
		# the way through.
		var gap_to_ball := p.dist_to(p.move_target)
		var when := maxf(SimChase.intercept_time(ctx, p), 0.35)
		p.move_speed_cap = clampf(gap_to_ball / when * 1.15, p.max_speed() * 0.35, p.max_speed())
		if recovery > 0.0:
			p.move_speed_cap = lerpf(p.move_speed_cap, p.max_speed() * RECOVERY_PACE, recovery)
		# A carrier is a chaser of his own touch, and pacing him like one is why
		# he was seen to walk the ball around with a man on his back. "Fast
		# enough to arrive" is the right rule for running onto a loose ball and
		# the wrong one for running away from a challenge: it caps him at the
		# speed that just reaches his own next touch, so the man behind him has
		# only to match a jog. Being challenged is the one case where the point
		# is not to arrive but to arrive first.
		#
		# The floors below ask a man on the ball for more than the pace that just
		# reaches it, and each is about a man going somewhere: away from a
		# challenge, or down the pitch. A man who has just settled the ball is
		# going nowhere by his own decision, and floored at 60-100% of his top
		# speed he sprints straight past a ball sitting a metre in front of him.
		# The race floor between the two needs no such gate: it is only ever
		# non-zero for a ball nobody owns.
		var settling := p.settling and ctx.ball.last_touch_player == p.id
		var escaping := 0.0 if settling else _escape_pace(ctx, p)
		if escaping > 0.0:
			p.move_speed_cap = maxf(p.move_speed_cap, p.max_speed() * lerpf(0.6, 1.0, escaping))
		# And the same rule again, for the other way a chase stops being about
		# arriving: somebody else is going for the same ball. Two men racing
		# shoulder to shoulder for a loose one do not each pace themselves to
		# turn up -- it belongs to whichever of them is a stride quicker, and
		# neither of them knows which that is until they have run.
		var contest := contest_pace(ctx, p)
		if contest > 0.0:
			p.move_speed_cap = maxf(p.move_speed_cap, p.max_speed() * contest)
		# Closing the man is a sprint: he is there to arrive with the ball, and
		# "fast enough to arrive" was paced on the ball's journey past him. So
		# is closing their man on the ball in front of our goal, paced until now
		# on his touch rolling free: a centre-back five metres off a striker
		# carrying across the box was capped near a jog. The approach still
		# brakes onto the point (`steer_to`), so he arrives set.
		var closing := maxf(close.w, SimDefending.box_carrier_weight(ctx, p.team))
		if closing > 0.0:
			p.move_speed_cap = maxf(p.move_speed_cap, p.max_speed() * closing)
		# And once more, for the man in possession with nobody in front of him.
		# He is not trying to catch his own touch, he is trying to get down the
		# pitch, and the touch he takes next is sized off the pace he is at.
		var driving := 0.0 if settling else _carry_pace(ctx, p)
		if driving > 0.0:
			p.move_speed_cap = maxf(p.move_speed_cap, p.max_speed() * driving)
		# And the presser: a man chasing a carrier who is running away from
		# him has to outrun him, and "fast enough to arrive" never does. Paced
		# that way in `counter-press` the nearest man held a 5.6 m gap to a
		# carrier running 4.8 m/s for the whole trial. Only a pressing side,
		# up the pitch with cover behind (`press_on_weight`).
		var pressed := ctx.possession_player
		if pressed >= 0 and ctx.players[pressed].team != p.team:
			var pressing := SimDefending.press_on_weight(ctx, p)
			if pressing > 0.0:
				p.move_speed_cap = maxf(p.move_speed_cap,
					p.max_speed() * lerpf(PRESS_PACE, 1.0, pressing))
		# A ball struck where he could not see it is not yet his errand: he
		# reacts, then runs. The contact rule already waits
		# (`SimDuel._ready_for`); the legs did not, so a back line turned and
		# sprinted the tick a ball was played over it from a striker at its
		# back. Same clock, one answer -- and his own side's ball is exempt in
		# the clock itself, it is their ball.
		#
		# Unseen, he cannot speed up; he does not brake either. Capped flat at
		# `UNSEEN_PACE`, a centre-back already running with a striker braked
		# from 5.4 to 3.6 m/s in the quarter-second before he reacted, and lost
		# every race in `race` -- eight of eight, faster or not.
		if ctx.ball.last_touch_team != p.team \
				and SimDuel.ball_news_age(ctx, p) < p.reaction:
			var going := SimConsts.horizontal_length(p.vel)
			p.move_speed_cap = minf(p.move_speed_cap, maxf(p.max_speed() * UNSEEN_PACE, going))
		# A shield is a body between the man and the ball. `SimExecution.play_hold` chose
		# it; this is where it is made: the hips turned away from the
		# challenger, and the pace held under the strafe cap so they stay
		# there. `SimDuel.shielded` reads the body it actually got.
		if p.shielding and ctx.ball.last_touch_player == p.id:
			var challenger := ctx.nearest_challenger(p)
			if challenger != null:
				var away := SimConsts.horizontal(p.pos - challenger.pos)
				if away.length() > 0.1:
					p.look_target = p.pos + away.normalized() * 4.0
					p.move_speed_cap = minf(p.move_speed_cap,
						p.max_speed() * SimPlayer.STRAFE_SHARE * SimPlayer.STRAFE_RELEASE)
		# The release half of `SimOffBall.MEET_EASE`'s timing, counted here
		# because the struck ball makes its man the designated chaser: the
		# station errand -- and `point_for` with it -- stops running for him.
		if ctx.ball.intended_target == p.id:
			var meet_kind := SimOffBall.intent_of(ctx, p)
			if meet_kind == SimOffBall.SHOW or meet_kind == SimOffBall.SPACE:
				ctx.tallies.off_ball.meet_ease[1] += 1
		p.move_deadband = 0.25
		# Running onto a ball that is rolling away from him, he meets it at
		# its pace: he does not pull up where it will be.
		if p.errand == Errand.CHASE and recovery <= 0.0:
			p.move_arrive = _pace_at_meeting(ctx, p, point, meets.w)
		return
	if ctx.cover.size() == 2 and ctx.cover[p.team] == p.id:
		p.errand = Errand.COVER
		p.move_target = SimDefending.cover_point(ctx, p.team)
		p.move_speed_cap = p.max_speed() * 0.92
		p.move_deadband = 0.8
		return
	if is_support:
		p.errand = Errand.PRESS
		p.move_target = SimDefending.support_press_point(ctx, p)
		p.move_speed_cap = p.max_speed() * 0.68
		p.move_deadband = 2.0
		return

	# A live pattern has this player making a specific run. It is still just a
	# target the ordinary locomotion has to reach, not a special mode.
	var scripted := SimPatterns.movement_override(ctx, p)
	if scripted != Vector3.INF:
		p.errand = Errand.PATTERN
		p.move_target = scripted
		p.move_speed_cap = p.max_speed() * 0.95
		p.move_deadband = 1.2
		p.making_run = true
		return

	var shape := SimShape.shape_position(ctx, p)
	p.errand = Errand.STATION
	_onside_limit = INF
	if ctx.possession_team == p.team or SimOffBall.intent_of(ctx, p) != SimOffBall.NONE:
		shape = _attacking_adjust(ctx, p, shape)
		shape = _stay_onside(ctx, p, shape)
		if rest_defence and p.role == SimRole.CB:
			shape = _rest_defence(ctx, p, shape)
	else:
		# The run he was making went with the ball. `_run_in_behind` clears it
		# on the other branch only, so a forward kept the run's pace floor and
		# its two-metre deadband on his defending station until his side had
		# the ball again.
		if run_ends_with_ball:
			p.making_run = false
		shape = _defensive_adjust(ctx, p, shape)
	p.move_target = ctx.pitch.clamp_to_pitch(shape, 0.5)
	# Holding shape is a jog; recovering a long way out of position is not.
	var gap := p.dist_to(p.move_target)
	p.move_speed_cap = p.max_speed() * (SHAPE_SPEED * lerpf(0.85, 1.2, p.attrs.work_rate) if gap < SHAPE_SPEED_GAP else RECOVER_SPEED)
	if _recovering(ctx, p):
		p.move_speed_cap = maxf(p.move_speed_cap, p.max_speed() * lerpf(RECOVER_SPEED * 0.8, RECOVER_SPEED, p.attrs.work_rate))
	if p.errand == Errand.MARK and p.marking_target >= 0:
		p.move_speed_cap = maxf(p.move_speed_cap, _mark_follow_pace(ctx, p, gap))
	var stepping := (p.role == SimRole.CB or p.role == SimRole.FB) \
		and (not SimDefending.shared_trap or ctx.possession_team != p.team) \
		and SimDefending.trap_lift(ctx, p.team) > 0.0
	if stepping:
		p.move_speed_cap = maxf(p.move_speed_cap, p.max_speed() * SimDefending.TRAP_PACE)
	# A footballer holding a station does not sprint to be exactly on it. This
	# tolerance is what keeps him from running all match. A timed run in
	# behind is the exception: it has to be made to the metre.
	if SimOffBall.intent_of(ctx, p) != SimOffBall.NONE:
		# He is not holding a station, he is making himself available, and the
		# pace and the tolerance come from which way he chose to do it: a man
		# coming to feet and a man going in behind are not the same errand.
		p.move_speed_cap = p.max_speed() * SimOffBall.pace_for(ctx, p)
		p.move_deadband = SimOffBall.deadband_for(ctx, p)
	elif not p.making_run:
		p.move_deadband = station_deadband(ctx, p)
	# The station's normal tolerance is nearly the length of the step.
	if stepping and SimDefending.shared_trap:
		p.move_deadband = minf(p.move_deadband, SimDefending.TRAP_DEADBAND)
	if p.making_run:
		# Taking the shoulder of the last defender outranks whatever else he had
		# decided to do with himself: it is the one position that has to be held
		# to the metre, and a striker drifting toward it at a drifter's pace is
		# not on it. Left the other way round, a front line that chose to move
		# into a pocket stopped playing on the last man for three seconds at a
		# time and the whole team spent the match a few metres too deep.
		p.move_deadband = minf(p.move_deadband, 2.0)
		p.move_speed_cap = maxf(p.move_speed_cap, p.max_speed() * 0.8)
	if _onside_limit != INF:
		p.move_deadband = minf(p.move_deadband, ONSIDE_DEADBAND)
		p.move_speed_cap = maxf(p.move_speed_cap, p.max_speed() * ONSIDE_PACE)
		_onside_limit = INF


## Experiment switch: a man running onto a ball that is rolling away from
## him gets to it at its pace (`SimPlayer.move_arrive`). Off, he eased to a
## stop at the point he would meet it, as a man settling on a spot does
## (`SimPlayer.steer_to`), and the point moved on as he slowed: in the flank
## drill a full-back who knocked the ball 8 m past his man reached 7.3 m/s
## and braked to 4.6 over the last 2 m behind a ball rolling at 4, and one of
## The ball's pace along his way to `point` when he meets it there, `when`
## seconds on; zero for a ball coming to him or across him, one he is
## settling, or one at one of theirs' feet (he is closing a man, and arrives
## set).
static func _pace_at_meeting(ctx: SimContext, p: SimPlayer, point: Vector3, when: float) -> float:
	if p.settling and ctx.ball.last_touch_player == p.id:
		return 0.0
	var holder_id := ctx.ball.last_touch_player
	if holder_id >= 0 and ctx.players[holder_id].team != p.team and at_his_feet(ctx, ctx.players[holder_id]):
		return 0.0
	var traj := ctx.trajectory_now()
	if traj.count < 2:
		return 0.0
	var read := SimTrajectory.bend_read(p)
	var roll := SimConsts.horizontal(traj.position_at(when + 0.1, read) - traj.position_at(when, read)) / 0.1
	var way := SimConsts.horizontal(point - p.pos)
	if way.length() < 0.3:
		way = SimConsts.horizontal(p.vel)
	if way.length() < 0.3:
		return 0.0
	return maxf(roll.dot(way.normalized()), 0.0)


## Where the primary presser goes: the earliest point on the shared forecast
## they can actually get to.
static func _intercept_point(ctx: SimContext, p: SimPlayer) -> Vector3:
	var at := intercept_at(ctx, p)
	return Vector3(at.x, 0.0, at.z)


## The same point with the time he meets the ball there in `w`: the ball's
## time, or his own when he is still running at the end of the forecast.
static func intercept_at(ctx: SimContext, p: SimPlayer) -> Vector4:
	var traj := ctx.trajectory_now()
	# The ball as he reads it: a bend he did not see coming takes him to the
	# wrong grass, and the forecast re-read every tick brings him back.
	var read := SimTrajectory.bend_read(p)
	var passing := SimChase.a_pass_in_flight(ctx)
	# A ball over his reach is read from where it first comes down into it:
	# that is where his head meets it, and it falls through a head's height
	# between one third sample and the next (`SimAerial.HEAD_RANGE`).
	var first := 0
	while first < traj.count and traj.at(first, read).y > p.head_reach():
		first += 1
	for i in range(first, traj.count, 3):
		var sample := traj.at(i, read)
		if sample.y > p.head_reach():
			continue
		var t := traj.time_of_index(i)
		# From a leg's length off the line (`SimChase.leg_point`); he still
		# runs at the ball's own grass, and gets it on the way.
		if SimValueField.time_to_arrive(p, SimChase.leg_point(p, sample, passing), 0.0) <= t + 0.12:
			return Vector4(sample.x, 0.0, sample.z, t)
	var last := traj.at(traj.count - 1, read)
	return Vector4(last.x, 0.0, last.z, maxf(traj.time_of_index(traj.count - 1),
		SimValueField.time_to_arrive(p, last, 0.0)))


## How far behind a carrier the approach angle is worth thinking about. Beyond
## this the chaser is not in anybody's slipstream and a straight line is right.
const RECOVERY_RADIUS := 5.0
## Frontness at which a chaser is level with the carrier and stops going round:
## 0 is directly behind him, 1 is square in front. The weight fades to nothing
## here, so the target moves continuously back onto the ball rather than
## flicking between two points.
const RECOVERY_LEVEL := 0.5
## How far to the side of the ball's line the recovery run is made. Wide enough
## to come round a body instead of into it, and it closes again as he arrives,
## so the run ends on the ball rather than beside it.
const RECOVERY_OFFSET := 2.4
## Distance from the ball over which the offset closes.
const RECOVERY_CLOSE := 4.0
## The carrier has to be going somewhere for there to be a way round him.
const RECOVERY_MIN_CARRIER_SPEED := 2.0
## How close two men's arrival times have to be for the ball to be a race worth
## sprinting for, and inside what margin it is a dead heat and they both go flat
## out. In seconds.
const CONTEST_DEAD_HEAT := 0.3
const CONTEST_WINDOW := 1.1


## Pace of a recovery run, as a fraction of the chaser's maximum. A defender
## going round a man is running, not jogging in his wake -- and the line round
## is longer than the line through, so without this he never completes it: the
## measured trails go straight back to two seconds and beyond.
##
## This and RECOVERY_RADIUS are the two knobs to turn while watching a match. If
## the chaser looks half-hearted, or gives up on carries he should be getting
## across, raise them; 0.92 and 7.0 were the first values and read the same on
## the diagnostic. They were trimmed to hold a shot count up, which is not a
## reason -- see CLAUDE.md.
const RECOVERY_PACE := 0.85


## The opponent carrying the ball, or null. "Carrying" means he touched it last
## and it is still within a dribbler's reach of him -- the same condition the
## challenge model uses, because it is the same situation seen from further out.
static func _carrier_ahead(ctx: SimContext, p: SimPlayer) -> SimPlayer:
	var holder := ctx.ball.last_touch_player
	if holder < 0 or holder >= ctx.players.size():
		return null
	var c := ctx.players[holder]
	if c.team == p.team or c.is_keeper or not c.on_pitch:
		return null
	if not at_his_feet(ctx, c):
		return null
	return c


## How much of the chaser's target is the way round the carrier rather than the
## straight line to the ball.
##
## Zero unless he is genuinely behind a running carrier. A defender who tracks a
## carrier from directly behind can never reach the ball: it is pushed two to
## four metres in front of the man, so the straight line to it runs through him,
## soft separation holds the defender a body's width off, and he settles into the
## slipstream for the length of the carry. Measured before this existed, the
## nearest defender to a running carrier was behind him 87% of the time, at 1.1 m,
## in trails averaging 3.3 seconds. `./run.sh diagnose` prints that split.
static func _recovery_weight(ctx: SimContext, p: SimPlayer) -> float:
	var carrier := _carrier_ahead(ctx, p)
	if carrier == null:
		return 0.0
	var to := SimConsts.horizontal(p.pos - carrier.pos)
	var d := to.length()
	if d > RECOVERY_RADIUS or d < 1e-3:
		return 0.0
	var heading := SimConsts.horizontal(carrier.vel)
	if heading.length() < RECOVERY_MIN_CARRIER_SPEED:
		return 0.0
	var frontness: float = 0.5 * (clampf(to.dot(heading.normalized()) / d, -1.0, 1.0) + 1.0)
	return clampf(1.0 - frontness / RECOVERY_LEVEL, 0.0, 1.0)


## Experiment switch: from square behind, the chaser goes round on the side
## his own goal is on, whichever way the carrier runs.
static var recover_inside := true


## The same interception point, approached from beside the carrier instead of
## through him: the ball's line, stepped sideways by enough to run past a body.
##
## Deliberately *not* a point in front of the carrier. Standing in his path is a
## stronger defensive act than getting round him -- the pressure model rates an
## opponent in front at three times one behind -- and a chaser who cuts in front
## of every carry halves the shots in a match. The offset closes with the last
## few metres, so the run finishes on the ball and he can take it or hack it
## clear like anyone else arriving.
static func _recovery_point(ctx: SimContext, p: SimPlayer, intercept: Vector3) -> Vector3:
	var carrier := _carrier_ahead(ctx, p)
	if carrier == null:
		return intercept
	var heading := SimConsts.horizontal(carrier.vel).normalized()
	var to := SimConsts.horizontal(p.pos - carrier.pos)
	var lateral := Vector3(-heading.z, 0.0, heading.x)
	# Which way round. Crossing behind a sprinting man to come up the other side
	# loses the race, so a chaser already committed to one side stays there. From
	# square behind there is nothing to lose by choosing, and the side worth
	# choosing is the inside: it shepherds the carrier toward the touchline
	# instead of following him toward goal.
	var offset := lateral.dot(to)
	# The inside is the side his own goal is on. It was `signf(-carrier.pos.z)`
	# applied to a `lateral` that turns with the carrier, which is the inside
	# for a carrier running toward +x and the touchline for one running the
	# other way: one side's chasers went outside, and they swapped at half-time.
	var inside: float = signf(lateral.dot(SimConsts.horizontal(ctx.pitch.own_goal(p.team) - carrier.pos))) \
		if recover_inside else signf(-carrier.pos.z)
	var side: float = signf(offset) if absf(offset) > 0.8 else inside
	if is_zero_approx(side):
		side = 1.0
	var closing: float = clampf(SimConsts.horizontal_length(intercept - p.pos) / RECOVERY_CLOSE, 0.0, 1.0)
	var point := intercept + lateral * side * RECOVERY_OFFSET * closing
	return ctx.pitch.clamp_to_pitch(Vector3(point.x, 0.0, point.z), 0.5)


## How hard the man in possession is running, 0 to 1, when he is the one being
## chased rather than the one chasing.
##
## Zero for everybody except the player who last touched the ball, so an
## ordinary chase is paced exactly as before. For him it rises with how imminent
## the challenge is, and it is the other half of the decision layer's knock past
## a man: `SimDecision` scores that touch on winning a race to the ball, and a
## carrier still capped at "fast enough to arrive" would lose every race he
## chose to start.
static func _escape_pace(ctx: SimContext, p: SimPlayer) -> float:
	if ctx.ball.last_touch_player != p.id:
		return 0.0
	return clampf(ctx.challenge_on(p) / 0.8, 0.0, 1.0)


## Half the width of the lane a carrier is running down: an opponent further off
## it than this is beside him rather than in front of him.
const CARRY_LANE := 3.5
## Clear grass down that lane before there is anything to run into: below this he
## is paced by his own touch like anybody else.
const CARRY_CLEAR := 9.0
## Clear grass down that lane, in metres, at which he is running as hard as he
## can. A third of the pitch in front of nobody is a man who has gone.
const CARRY_OPEN := 18.0
## What a carrier with grass in front of him is asked for, from the moment the
## lane opens at all to the moment it is wide open.
const CARRY_PACE_MIN := 0.62
const CARRY_PACE_MAX := 1.0


## How hard the man in possession runs at the space in front of him, 0 to 1.
##
## The third instance of the rule that "fast enough to arrive" is the wrong pace
## whenever arriving is not the point, after `_escape_pace` and `contest_pace`.
## Finding it three times says the rule is what wanted the exception, not any of
## the cases.
##
## Here it is a loop rather than a single mistake, and the loop is what made a
## carrier look like he was walking the ball about. He is chase-primary for his
## own touch, so he is paced at the speed that just reaches it; the decision
## layer sizes his next touch off the pace he is going; a jogger therefore takes
## a jogger's touch, which keeps him jogging. Nothing in it is wrong locally and
## between them they pin a man with the whole half in front of him to about three
## metres a second. Breaking it needs the pace to come from somewhere that is not
## the ball, and the honest somewhere is the grass: a footballer with twenty
## metres of it in front of him runs, and *then* pushes the ball into it.
##
## Zero for everybody but the man on the ball, and zero for him the moment there
## is a body in his lane -- at which point he is back to being paced by his own
## touch, which for a man with somebody in front of him is the right rule again.
static func _carry_pace(ctx: SimContext, p: SimPlayer) -> float:
	if ctx.possession_team != p.team or ctx.ball.last_touch_player != p.id:
		return 0.0
	if not at_his_feet(ctx, p):
		return 0.0  # Not carrying it -- he has knocked it away or lost it.
	var heading := SimConsts.horizontal(p.vel)
	if heading.length() < 1.0:
		return 0.0  # Standing over it. There is no run to pace.
	return carry_pace_for(ctx, p, heading.normalized())


## The share of his top speed the grass down `heading` asks of a carrier, 0 to
## 1. The rule above with the direction as an argument, so the decision layer
## can look down each probe as far as this will run him: a station that
## priced a four-metre carry for a man stood in front of fifteen metres of
## open lane was the decision layer not knowing what the movement layer was
## about to do with it (`SimCarryOptions.add_dribbles`).
static func carry_pace_for(ctx: SimContext, p: SimPlayer, heading: Vector3) -> float:
	var open := ctx.pitch.run_room(p.pos, heading, 1.0)
	for j in ctx.opponent_ids(p.team):
		var o: SimPlayer = ctx.players[j]
		if not o.on_pitch:
			continue
		# The goalkeeper coming out is not a body in his lane, he is the man to
		# beat, and the answer to him is to get there first.
		#
		# Counted like an outfielder he withdrew the pace floor of the one man
		# who most needs it. Measured on `1v1-clear`: a striker through on goal
		# with the ball a metre and a half in front of him was capped at 8.05
		# and then walked down to **5.06** as the keeper advanced -- decelerating
		# while the ball ran on at 6.3, so the gap grew and the keeper collected
		# it. `contest_pace` cannot cover this: it is guarded to a ball nobody
		# has, and this one is still his.
		if o.is_keeper:
			continue
		var to := SimConsts.horizontal(o.pos - p.pos)
		var along := to.dot(heading)
		if along <= 0.0 or along >= open:
			continue
		if absf(to.x * -heading.z + to.z * heading.x) > CARRY_LANE:
			continue
		open = along
	# It has to be space he can actually do something with. Ramping from the width
	# of the lane meant a man with an opponent four metres in front of him still
	# got 62% of his top speed for it, which is not running into space, it is
	# running into somebody -- and it was reported as exactly that.
	if open <= CARRY_CLEAR:
		return 0.0
	var t: float = clampf((open - CARRY_CLEAR) / maxf(CARRY_OPEN - CARRY_CLEAR, 0.1), 0.0, 1.0)
	return lerpf(CARRY_PACE_MIN, CARRY_PACE_MAX, t)


## True when the ball belongs to nobody: in flight, running away from the last
## man to touch it, or bouncing clear. The same test `_carrier_ahead` uses,
## asked of the ball rather than of a particular opponent.
static func ball_is_loose(ctx: SimContext) -> bool:
	var holder := ctx.ball.last_touch_player
	if holder < 0 or holder >= ctx.players.size():
		return true
	return not at_his_feet(ctx, ctx.players[holder])


## Whether the ball is at this man's feet: within a dribbler's reach of him
## over the grass, and low enough that he could play it. Over the grass alone
## said a clearing header looping over its own header's head was being
## carried: he was his side's chaser of his own touch, ran under it for a
## second and more, and the man going for the drop jockeyed and stepped in on
## him as if he had it (`corner-left`, `tools/_second_ball_probe.gd`). A ball
## above his head is nobody's until it comes down.
static func at_his_feet(ctx: SimContext, p: SimPlayer) -> bool:
	return p.dist_to(ctx.ball.ground_pos()) <= SimTouch.DRIBBLE_AHEAD_MAX \
		and ctx.ball.pos.y <= p.head_reach()


## How hard this chaser is racing somebody else for the same ball, 0 to 1.
##
## The companion to `_escape_pace`, and the same argument. "Fast enough to
## arrive" is the right rule for a loose ball nobody is contesting, and it is
## what keeps a match inside the distance a footballer actually covers. It is
## the wrong rule the moment an opponent is going for the same ball, because
## then arriving is not the point: arriving first is, and a man who paces
## himself to turn up loses every fifty-fifty to a man who does not.
##
## Measured before this existed, a chaser running shoulder to shoulder with a
## rival was being asked for 56% of his top speed.
##
## Zero unless the race is close. A chaser who is a second clear has won it and
## does not need to sprint; one who is a second down has lost it and cannot get
## there by trying harder. Both of those are also true of footballers, and both
## are cheaper than a squad that sprints at everything.
static func contest_pace(ctx: SimContext, p: SimPlayer) -> float:
	# Only for a ball nobody has. A man closing on a carrier is not racing him
	# for it, he is pressing him, and the carrier's own answer to that is
	# `_escape_pace`. Without this guard the two of them are chase-primary for
	# their sides at almost every moment of the match, every press reads as a
	# dead heat, and both men arrive flat out: measured, it doubled the
	# turnovers -- 53 interceptions to 104 on one seed -- and left 56% of
	# regains lost again inside two and a half seconds. Pinball, not football.
	if not ball_is_loose(ctx):
		ctx.contest_latch[p.id] = 0
		return 0.0
	var mine := ctx.chase_time[p.id]
	if is_inf(mine):
		ctx.contest_latch[p.id] = 0
		return 0.0
	var theirs := INF
	for oid in ctx.opponent_ids(p.team):
		if ctx.chase_role[oid] != CHASE_NONE:
			theirs = minf(theirs, ctx.chase_time[oid])
	if is_inf(theirs):
		ctx.contest_latch[p.id] = 0
		return 0.0
	var margin := absf(theirs - mine)
	# Latched, because this reads its own output.
	#
	# `_chase_time` is an intercept with a decelerating ball, so it is very
	# sensitive to the chaser's own speed -- and his own speed is what this
	# function sets. Recomputed clean every refresh the loop closes: the taper
	# eases him off, easing off lengthens his intercept, the margin moves, and
	# the pace comes back. Measured on `race`, a two-man foot race from a
	# standing start with both men level, the cap on each of them went 8.0, 5.0,
	# 8.0, 6.0, 8.0 over two seconds -- both men braking for a third of a sprint
	# they were four metres down on, and the race settled by whose brakes landed
	# worst rather than by who was quicker (`docs/THE_FOOTBALL.md` 44).
	#
	# `docs/INVARIANTS.md` already names the shape and the answer: latch a
	# discrete choice for the length of the act. Entering a race is the choice;
	# it holds until the race is *decided*, which is a margin outside the whole
	# window rather than outside the dead heat. Everything else is the taper as
	# it was.
	if ctx.contest_latch[p.id] != 0:
		if margin <= CONTEST_WINDOW:
			return 1.0
		ctx.contest_latch[p.id] = 0
	if margin <= CONTEST_DEAD_HEAT:
		ctx.contest_latch[p.id] = 1
		return 1.0
	return clampf(1.0 - (margin - CONTEST_DEAD_HEAT) / (CONTEST_WINDOW - CONTEST_DEAD_HEAT), 0.0, 1.0)


## How far past the last defender a forward is willing to position. Positive is
## offside; they mostly stay just short of it, and sometimes do not.
const BEHIND_MARGIN := -0.4


## Forwards play on the shoulder of the last defender.
##
## Without this the front line simply sits where the formation puts it, no
## attacker is ever beyond the defensive line, and the match records no offsides
## at all -- which is both wrong and a sign that nobody is threatening in behind.
##
## The run comes on and goes off with his point moving at
## `SimShape.GATE_PACE` (`SimShape.gate`). Each of its two conditions as a
## line moved a forward's point up to nine metres in one recompute as a pass
## crossed it, and back with the pass back. He is on the run, for its pace
## and its name, while its conditions hold.
static func _run_in_behind(ctx: SimContext, p: SimPlayer, shape: Vector3) -> Vector3:
	p.making_run = false
	if p.role != SimRole.ST and p.role != SimRole.WIDE:
		return shape
	var dir := ctx.pitch.attack_dir(p.team)
	# Only worth doing when the ball is somewhere it could actually be played
	# forward from, and near enough that this player is a candidate to receive
	# it. A forward who tracks the offside line for ninety minutes regardless
	# covers eighteen kilometres and offers nothing.
	var want: bool = ctx.ball.pos.x * dir >= -ctx.pitch.half_length * 0.1 \
		and p.dist_to(ctx.ball.ground_pos()) <= 38.0
	# The line as this player believes it to be, not as it is. That difference
	# is the whole reason anyone is ever caught offside.
	var line := SimReferee.believed_offside_line(ctx, p) * dir
	# Sit on the shoulder. A good reader of the game leaves themselves a margin;
	# a poor one plays right on it and gets caught.
	var judgement: float = lerpf(BEHIND_MARGIN, -4.0, p.attrs.positioning)
	var target_depth: float = line + judgement
	var current := shape.x * dir
	# Never further forward than the shape would allow by more than a stride or
	# two: a striker glued to the offside line stops offering anything else.
	var reach: float = minf(target_depth, current + 9.0)
	var on := SimShape.gate(ctx, p, SimShape.Gate.SHOULDER, want, maxf(reach - current, 0.0))
	if on <= 0.0 or current >= target_depth:
		return shape
	var depth: float = lerpf(current, reach, on)
	if want:
		p.making_run = true
		p.errand = Errand.SHOULDER
	return Vector3(depth * dir, shape.y, shape.z)


## Distance at which a teammate offers a genuine short option to the carrier.
const SUPPORT_RADIUS := 12.0
## Nobody further than this from the ball bothers to come and support it.
const SUPPORT_REACH := 34.0
## How far a man will travel to do it.
##
## Support is a few steps from where he stands, not a place on a circle. It used
## to return the ring outright: every man level with or behind the ball whose
## station was between 12 and 34 m from it was put on one 12 m circle round the
## ball, which is a relocation of up to 22 m and, for a 4-3-3, four or five men
## at once. `The clump` and `Holding the shape` between them are that stated
## twice -- the ten outfielders standing on six cells of a fifteen-cell grid, and
## a `support` target moving at 5.3 m/s with its man 13.7 m behind it, because a
## circle round the ball travels at the speed of the ball.
##
## Stepped instead, the ring becomes a gradient: the man at 15 m arrives at
## supporting distance, the man at 30 m comes to 23 and stays in his band, and
## nobody is asked for a journey he cannot finish before the ball has gone.
const SUPPORT_STEP := 7.0


## Players near the ball come and offer a short option.
##
## Without this the formation holds its spacing, the nearest teammate is
## twenty-five metres away, and every pass in the match is a long one -- which
## then completes half the time and the whole game reads as pinball. Support
## movement is what makes a short passing game possible at all.
##
## The step comes on and goes off with his point moving at
## `SimShape.GATE_PACE` (`SimShape.gate`). Each of its conditions as a line
## (a station six metres ahead of the ball, 34 m from it, the ball at his own
## feet) took the whole step away in one recompute and gave it back in the
## next.
static func _support_adjust(ctx: SimContext, p: SimPlayer, shape: Vector3) -> Vector3:
	# The shape's ball, like every other station rule: coming short is about where
	# play is, not about a ball that is in the air. Read live, the whole ring flew
	# with every pass and no one on it was ever standing still.
	var ball := ctx.shape_ball
	var away := shape - ball
	away.y = 0.0
	var d := away.length()
	var dir := ctx.pitch.attack_dir(p.team)
	# Only players level with or behind the ball come short, and not the man on
	# it. The front line runs beyond it -- pulling everyone back to the ball
	# would give the carrier lots of options and no way through.
	var want: bool = ctx.possession_player != p.id and d <= SUPPORT_REACH and (shape.x - ball.x) * dir <= 6.0
	var on := SimShape.gate(ctx, p, SimShape.Gate.SUPPORT, want, clampf(d - SUPPORT_RADIUS, 0.0, SUPPORT_STEP))
	# Inside the radius there is no step to take, on or off.
	if on <= 0.0 or d <= SUPPORT_RADIUS:
		return shape
	if want:
		p.errand = Errand.SUPPORT
	# Come along the line they already occupy, so the shape keeps its angles
	# instead of everyone converging on the same spot, and come only a few steps.
	return shape - away / d * minf(SUPPORT_STEP, d - SUPPORT_RADIUS) * on


## Off the ball with one of his on it, he comes back to a stride onside of the
## line as he believes it -- the second-last defender, or the ball if it is
## further on, never inside his own half -- unless the ball is coming to him.
## The runs in behind already do (`SimOffBall.point_for`); this is everyone
## else: a man drifting into space past it, or whose station the shape put
## there, was left standing offside until the play moved.
static func _stay_onside(ctx: SimContext, p: SimPlayer, target: Vector3) -> Vector3:
	# Only while one of his has it to play: offside is judged as the ball is
	# played, and with it in the air everyone may go for it.
	if not ctx.offside_on or ctx.possession_team != p.team or ctx.possession_player < 0 \
			or ctx.possession_player == p.id or SimReceiving.announced(ctx, p):
		return target
	var dir := ctx.pitch.attack_dir(p.team)
	var line := maxf(SimReferee.believed_offside_line(ctx, p) * dir, ctx.ball.pos.x * dir)
	var limit := line - SimOfferPoints.ONSIDE_MARGIN
	# Past the line himself, he gets back at a jog and all the way: holding
	# his place he walked, and stopped inside his tolerance still offside.
	if p.pos.x * dir > line:
		_onside_limit = limit
	if target.x * dir <= limit:
		return target
	return Vector3(limit * dir, target.y, target.z)


## `_stay_onside`'s read for the pace below it: the depth he must get back
## to, or INF when he is not past the line.
static var _onside_limit := INF
## The pace of a man getting back onside, of his top speed: a jog.
const ONSIDE_PACE := 0.55
## And how near his point he stops: onside, not near it.
const ONSIDE_DEADBAND := 0.4


## In possession: attackers climb the local gradient of control x threat, and
## everyone offers a passing angle rather than standing in the carrier's shadow.
static func _attacking_adjust(ctx: SimContext, p: SimPlayer, shape: Vector3) -> Vector3:
	shape = _run_in_behind(ctx, p, shape)
	shape = SimShape.link_station(ctx, p, shape)
	# He has decided to go and meet the ball, or to go past the last defender.
	# Both genuinely relocate him, so both stand in for the generic support and
	# ascent below -- which are the same ideas arrived at without a decision.
	var offer := SimOffBall.point_for(ctx, p)
	if offer != Vector3.INF:
		p.making_run = SimOffBall.is_running_in_behind(ctx, p)
		p.errand = Errand.OFFER
		return offer
	shape = _support_adjust(ctx, p, shape)
	# Drifting into a pocket is not a relocation, it is a few metres off a
	# station he is still holding, so it arrives as an offset and everything the
	# shape did survives underneath it. It replaces the ascent below because it
	# is the ascent, made deliberately and then committed to.
	var drift := SimOffBall.drift_for(ctx, p)
	if drift != Vector3.ZERO:
		p.errand = Errand.DRIFT
		return SimShape.in_from_touchline(ctx.pitch, ctx.pitch.clamp_to_pitch(shape + drift, 1.0), SimShape.margin_of(ctx, p))
	if not SimRole.is_attacking(p.role) and p.role != SimRole.CM and p.role != SimRole.FB:
		return shape
	# The value field is refreshed at about 5 Hz, so the ascent is too; between
	# refreshes the player keeps the offset they last found. Recomputing it on
	# the 10 Hz movement cadence doubled the cost of the most expensive thing in
	# the module for no change in behaviour.
	if ctx.tick_index - p.value_offset_tick < SimConsts.VALUE_FIELD_TICKS * ctx.config.decision_stride():
		if p.value_offset != Vector3.ZERO:
			p.errand = Errand.ASCENT
		return shape + p.value_offset

	# The probes are a few metres apart, so the players who could contest any of
	# them are the same set. Gather it once rather than per probe.
	ctx.value.begin_local(ctx, shape, PROBE_DISTANCE + 15.0)
	# **Built, measured and reverted: the incumbent may not be the point he is
	# already going to.** `PROBE_MARGIN` defends the station, and the obvious
	# reading is that it is defending a point he has already left -- a man with a
	# probe either side of him flips between the two, and `Holding the shape`
	# measured the point an `ascent` man was running at moving at 7.7 m/s, faster
	# than he can run, leaving him eleven metres off it. Starting `best` at
	# `shape + p.value_offset` instead fixed exactly that: the target came down to
	# 4.7-6.2 m/s and the gap to 7.8-9.4 m over three seeds.
	#
	# It also stopped the attack. Touches in the final third went to 0%, 12%, 2%
	# against 28%, 9%, 13%, and touches in the opposition box to 0, 0, 0 against
	# 6, 3, 1. The ascent is what climbs a man toward goal; made sticky, it holds
	# him wherever he first found value and the side never arrives. Whatever damps
	# it has to leave the climb intact, which a margin on the incumbent does not.
	var best := shape
	var best_value := ctx.value.value_at_local(ctx, shape, p.team) * PROBE_MARGIN
	# Four probes, clamped: a local ascent, not a search. Attackers drifting to
	# the single best point on the pitch would collapse the shape.
	var margin := SimShape.margin_of(ctx, p) if SimShape.touchline_margin else 0.0
	for i in PROBES.size():
		var point := SimShape.in_from_touchline(ctx.pitch,
			ctx.pitch.clamp_to_pitch(shape + ctx.pitch.orient(p.team, PROBES[i]), 1.0), margin)
		var v := ctx.value.value_at_local(ctx, point, p.team)
		if v > best_value:
			best_value = v
			best = point
	p.value_offset = best - shape
	p.value_offset_tick = ctx.tick_index
	if best != shape:
		p.errand = Errand.ASCENT
	return best


## Out of possession the back line holds a line together and, if the plan says
## so, steps up to spring the trap.
##
## Aligning the line is what turns a forward's misjudgement into an offside: an
## attacker sitting on where they *believe* the line is gets caught when the
## real line moves as a unit.
static func _hold_the_line(ctx: SimContext, p: SimPlayer, shape: Vector3) -> Vector3:
	if p.role != SimRole.CB and p.role != SimRole.FB:
		return shape
	var dir := ctx.pitch.attack_dir(p.team)
	var team: SimTeam = ctx.teams[p.team]
	# Where the back line as a whole should be, from the formation rather than
	# from wherever these players happen to have ended up. Constant for the
	# match, so it reuses the same cache as the line-height reference.
	var formation_depth := SimShape.default_line_x(ctx, team, ctx.pitch)
	var tactics := team.ensure_tactics()
	var line_depth := shape.x * dir
	# Pull each defender toward the shared line, then step it up by the trap.
	var own_depth := ctx.pitch.scale_point(team.formation.homes[clampi(p.slot, 0, team.formation.size() - 1)]).x
	var aligned: float = line_depth + (formation_depth - own_depth) * 0.6
	# The shape's ball. Where a back line holds its trap is a station like any
	# other, and read live it was the last thing in this function driven at the
	# speed of a pass -- worth up to `offside_trap * 5` metres of line height,
	# arriving as fast as the ball crossed the eighteen-metre band.
	var ball_far: float = clampf((SimConsts.horizontal_length(p.pos - ctx.shape_ball) - 18.0) / 22.0, 0.0, 1.0)
	aligned += tactics.offside_trap * 5.0 * ball_far
	return Vector3(aligned * dir, shape.y, shape.z)


## How far off his station or his mark he lets himself be.
static func station_deadband(ctx: SimContext, p: SimPlayer) -> float:
	var held := SHAPE_DEADBAND
	# A marker keeps to his point by how near the ball his man is.
	if p.errand == Errand.MARK and p.marking_target >= 0:
		held = lerpf(held, MARK_DEADBAND, _mark_tight(ctx, p))
	return lerpf(held, SHAPE_DEADBAND, ctx.shape_phase_of(p.team))


## With the ball in his own half a man of the back line marks no further out of
## it than `LINE_STEP_OUT` past his station; a man who drops further is handed
## on.
const LINE_STEP_OUT := 5.0


## Out of possession: position between the assigned opponent and goal, biased
## toward the ball side.
static func _defensive_adjust(ctx: SimContext, p: SimPlayer, shape: Vector3) -> Vector3:
	shape = _hold_the_line(ctx, p, shape)
	# The trap as an act: the whole line steps up together for a moment. Added
	# after the marking blend below, or the blend eats most of the step --
	# `pull` runs to 0.9 with the ball near.
	var lift := 0.0
	if p.role == SimRole.CB or p.role == SimRole.FB:
		lift = SimDefending.trap_lift(ctx, p.team)
	var mark := _assign_mark(ctx, p, shape)
	if mark < 0:
		# With no man he has no man to keep: the one he last had is picked up
		# again like any other.
		if mark_zone_station:
			p.marking_target = -1
		return SimDefending.trap_point(ctx, p, shape, lift)
	p.errand = Errand.MARK
	p.marking_target = mark
	p.mark_tick = ctx.tick_index
	var opponent := ctx.players[mark]
	var opp_pos := SimPerception.believed_pos(ctx, p, opponent)
	var own_goal := ctx.pitch.own_goal(p.team)
	var to_goal := own_goal - opp_pos
	to_goal.y = 0.0
	var d: float = maxf(to_goal.length(), 0.1)
	# Goal-side, but not on top of them. Marking this tight means the marker is
	# inside contest range of every ball played to their man, and no pass in the
	# match is ever completed cleanly.
	var tactics := ctx.tactics(p.team)
	var goal_side := opp_pos + to_goal / d * tactics.mark_goal_side()
	# Bias toward the ball so a marker can still intercept the pass.
	var to_ball := ctx.ball.ground_pos() - goal_side
	to_ball.y = 0.0
	var station := goal_side
	if to_ball.length() > 0.1:
		station = goal_side + to_ball.normalized() * 1.1
	# Blend with the shape so marking never drags the block apart, and go with a
	# man only as far as the ball makes him a threat. Away from the ball a
	# defender holds his zone and keeps half an eye on whoever is in it.
	var pull: float = tactics.mark_pull()
	pull *= mark_tightness(SimConsts.horizontal_length(opp_pos - ctx.ball.ground_pos()), tactics)
	if mark_full:
		pull = lerpf(pull, 1.0, _mark_tight(ctx, p) * tactics.mark_full_weight())
	var marked := shape.lerp(station, pull)
	if p.role == SimRole.CB or p.role == SimRole.FB:
		var dir := ctx.pitch.attack_dir(p.team)
		if ctx.ball.pos.x * dir < 0.0:
			var cap := shape.x * dir + LINE_STEP_OUT
			if marked.x * dir > cap:
				marked.x = cap * dir
	return SimDefending.trap_point(ctx, p, marked, lift)


## How near the ball a man has to be before his marker goes with him.
##
## Inside `SimTactics.mark_tight_ball` the ball can reach him at once, and that
## is the moment marking is for. Beyond `mark_loose_ball` he is not receiving
## the next pass and following him is how a block comes apart. The plan's
## `marking` sets both and what is left of the pull out there (`mark_zonal`).
##
## This was the largest single force taking the side out of its shape, and the
## instrument that found it is `diagnose`'s `Holding the shape`: marking was 40%
## of every outfielder-sample, the marker's own station stood 31.6 m from the
## ball and the marker stood 25.4 m from it, which is ten defenders each drawn a
## net six metres toward the ball for no reason but that somebody was standing
## there. Flat man-marking at any distance also has no answer to a side that
## simply moves: the block goes with it and the shape is whatever the opposition
## drew.
static func mark_tightness(opponent_to_ball: float, tactics: SimTactics) -> float:
	var near := tactics.mark_tight_ball()
	var t: float = clampf((opponent_to_ball - near) / (tactics.mark_loose_ball() - near), 0.0, 1.0)
	return lerpf(1.0, tactics.mark_zonal(), t)


## A marker matches his man's pace plus `MARK_CLOSE` of the gap a second, and
## keeps to `MARK_DEADBAND` of his point, scaled by how near the ball his man
## is (`mark_tightness`).
const MARK_CLOSE := 0.5
const MARK_DEADBAND := 1.2


## How far the ball makes a marker's man a threat, 0 (zonal) to 1 (tight).
static func _mark_tight(ctx: SimContext, p: SimPlayer) -> float:
	var man := ctx.players[p.marking_target]
	var tactics := ctx.tactics(p.team)
	var zonal := tactics.mark_zonal()
	return clampf((mark_tightness(SimConsts.horizontal_length(man.pos - ctx.ball.ground_pos()), tactics) - zonal)
		/ (1.0 - zonal), 0.0, 1.0)


static func _mark_follow_pace(ctx: SimContext, p: SimPlayer, gap: float) -> float:
	var man := ctx.players[p.marking_target]
	var follow: float = minf(SimConsts.horizontal_length(man.vel) + MARK_CLOSE * gap, p.max_speed())
	return lerpf(p.move_speed_cap, follow, _mark_tight(ctx, p))


## Experiment switch: near the ball a marker's point is his man's, goal-side
## of him, rather than the blend with his zone the press intensity sets
## (`pull`, 0.6 at the default plan): by `_mark_tight`, so the zone still
## rules where the ball cannot reach his man. On from 2026-10-24 (the
## owner's eye); off since 2026-10-27, against real tracking: on, the nearest
## of theirs to a man 10-20 m from the ball stood 5.1 m off him (real 5.9,
## off 6.05) and within 3 m 38% of the time (real 24%, off 23.5%); the side
## pressing up the pitch had 1.89 men within 10 m of the ball (real 1.09,
## off 1.39); a pass taken had one of theirs within 5 m 58% of the time
## (real 33%, off 48%) -- `tools/_marking_gap.gd`, `tools/_block_gap.gd`,
## `tools/_press_after_receive.gd --passes`. Scenario checks and `branch`
## unmoved. True is the tight marking.
static var mark_full := false


## A man already marked by a teammate is claimed, and skipped unless this
## player is `MARK_STEAL` metres nearer him than the man who has him.
const MARK_STEAL := 3.0
## How far from the centre of his zone a man can be and be his.
const MARK_ZONE := 22.0
## The man he has he keeps this much further out. The way into a zone and the
## way out of it have to differ, or a man on its edge is picked up and dropped
## with every step either of them takes.
const MARK_KEEP := 4.0


## Experiment switch: a marker's zone is centred on his station. Off, it was
## centred on the point he was last sent to. Marking a man draws that point
## toward him, so the zone went with the man it had picked and a marker near
## the ball had no zone at all; and after a press, a chase or his side's own
## attack it was wherever that had left him.
static var mark_zone_station := true


## Nearest unclaimed opponent in this player's zone, `MARK_ZONE` round his
## `station`. Deliberately simple: a strict assignment problem would be both
## slower and less football-like.
static func _assign_mark(ctx: SimContext, p: SimPlayer, station: Vector3) -> int:
	var best := -1
	var best_score := INF
	var shape := station
	if not mark_zone_station:
		shape = p.move_target if p.move_target != Vector3.ZERO else p.pos
	for oid in ctx.opponent_ids(p.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		# Prefer opponents in front of goal and near this player's station.
		var dx := o.pos.x - shape.x
		var dz := o.pos.z - shape.z
		var d2 := dx * dx + dz * dz
		var reach := MARK_ZONE
		if mark_zone_station and oid == p.marking_target:
			reach += MARK_KEEP
		if d2 > reach * reach:
			continue
		if _claimed_from(ctx, p, o):
			continue
		var score := sqrt(d2) - ctx.player_threat[oid] * 30.0
		# Stick with whoever you were already marking unless someone else is
		# clearly more dangerous. Reassigning every tenth of a second makes
		# defenders shuttle between two attackers and run twice as far as they
		# should.
		if oid == p.marking_target:
			score -= ctx.tactics(p.team).mark_stick()
		if score < best_score:
			best_score = score
			best = oid
	return best


## Experiment switch: a man is still his marker's for `MARK_HOLD` after that
## marker goes on another errand. Off, he was free the tick his marker stepped
## toward a loose ball: over 18 matches a marker left his man for a chase or a
## press 53 times a minute and was back on the same man inside a second 19 of
## them, and each time a neighbour could be sent to the man and called back
## (`tools/station_steps.sh`).
static var mark_claim_holds := true
## How long a man goes on being his marker's with that marker on another
## errand: a moment, long enough to see whether he has really gone.
const MARK_HOLD := 1.0


## Whether a teammate marks `o`, or did until a moment ago, and is not
## `MARK_STEAL` further from him than `p` is.
static func _claimed_from(ctx: SimContext, p: SimPlayer, o: SimPlayer) -> bool:
	var mine := p.dist_to(o.pos)
	for q in ctx.players:
		if q == p or q.team != p.team or not q.on_pitch or q.marking_target != o.id:
			continue
		if q.errand != Errand.MARK \
				and not (mark_claim_holds and float(ctx.tick_index - q.mark_tick) * SimConsts.DT <= MARK_HOLD):
			continue
		if q.dist_to(o.pos) < mine + MARK_STEAL:
			return true
	return false
