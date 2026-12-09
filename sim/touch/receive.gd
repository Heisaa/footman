class_name SimReceive
extends RefCounted
## The first touch: controlling an arriving ball with the foot or the chest, and where it goes.


## What a first touch is going to be, before it is played: the direction he can
## actually turn the ball in, and how well he takes it. Written into three
## statics rather than returned, so the decision layer can ask the question
## without allocating and without a second copy of the model.
##
## The decision layer has to ask it. `SimHoldOptions.add_hold` scores a first touch
## as keeping the ball, and where the ball ends up decides what that is worth --
## so the two layers have to agree about where that is. `docs/INVARIANTS.md` has
## the general case: the layer that scores an action and the layer that performs
## it holding separate opinions of it is this engine's most persistent bug, and
## the shared function is the only fix that stays fixed.
static var _ft_dir := Vector3.ZERO
static var _ft_wanted := Vector3.ZERO
static var _ft_quality := 0.0
## The angle the ball was turned through, signed; the body turns with it.
static var _ft_swing := 0.0


## The hardest a ball can be to take down: struck as firmly as anyone strikes
## one, dropping out of the air, arriving with a man on you, and needing to be
## turned back the way it came. Everything in `first_touch` is measured as a
## fraction of this, so it is a scale rather than a threshold -- nothing is
## clamped by it except a ball that is worse than all four at once.
const DIFFICULTY_MAX := 1.6


## Experiment switch: a first touch sets `look_target` and turns the hips at
## `SimPlayer.turn_rate` over the touch cooldown instead of snapping `facing` in
## a single tick. Off, `first_touch` added up to `TURN_MAX` (146 deg) directly
## to `facing` in one 1/60 s step (10.8x-23.0x turn rate in `act-audit`, causing
## hip snaps and instant perception/reach/shield turns). On since 2026-12-08;
## false is the instant snap.
static var turn_at_rate := true


## How far round a first touch can turn the ball from the line it arrived on, in
## radians, from a player with no touch to speak of to one who can take anything
## down facing anywhere. Beyond this he takes what he can now and turns with his
## second touch, which is what taking it on the half-turn means.
const TURN_MIN := 1.15
const TURN_MAX := 2.55


static func _resolve_first_touch(ctx: SimContext, player: SimPlayer, intent_dir: Vector3) -> void:
	var incoming := ctx.ball.vel
	var incoming_speed := incoming.length()
	var dir := SimConsts.horizontal(intent_dir)
	if dir.length_squared() < 1e-6:
		dir = player.heading_dir()
	dir = dir.normalized()

	# How much of the incoming pace the player kills. Difficulty rises with the
	# speed of the ball, with height, and with how far the ball has to be turned
	# from the line it arrived on.
	#
	# That last term had its sign the wrong way round, and it was worth more than
	# everything else in the function put together. `-incoming` points back up the
	# ball's path, toward whoever played it, so dotting *that* against the way the
	# receiver wants to go scores a man who lets the ball run on in its own line
	# -- the easiest touch there is, and the commonest, a ball rolled into his
	# path that he carries on with -- at the maximum penalty of 1.0, and scores
	# turning it back where it came from at nothing. Exactly inverted.
	#
	# Measured on seed 7 at ten minutes, `quality` came out at 0.02 to 0.10 for
	# every first touch in the match, in all three of the bands the report prints.
	# `first_touch` and `technique` were dead weight: every footballer in the
	# engine controlled every pass like the worst player on the pitch, took 55% of
	# the pace with it, and then had to chase it. Nothing counts that -- a touch
	# taken cleanly and one that runs away from a man are one event in the log --
	# which is why it survived this long.
	var angle_penalty := 0.0
	if incoming_speed > 0.1:
		angle_penalty = 0.5 * (1.0 - (incoming / incoming_speed).dot(dir))
	var difficulty := touch_difficulty(incoming_speed, angle_penalty, ctx.ball.pos.y, ctx.pressure_on(player))
	# Difficulty discounts the skill; it used to be subtracted from it. The
	# difference is not a coefficient, it is whether the attributes survive at
	# all: subtracted, a difficulty of 0.8 wiped out every player in the squad,
	# because `first_touch * technique` for an ordinary footballer is about 0.44
	# and the subtraction was 0.55 of the difficulty. An ordinary firm pass is
	# 0.55 of that scale before anybody has to turn with it, so the function
	# returned zero for nearly every touch in the match and both attributes might
	# as well not have been read.
	#
	# It is also the disagreement `docs/INVARIANTS.md` warns about, in its clearest form
	# yet: `SimPassOptions.shortlist` prices the same man's control of the same ball
	# at `lerpf(0.72, 0.99, first_touch)` when deciding whether to pass it to him,
	# while this graded what he then did with it at 0.02. One of the two was
	# wrong, and it was not the one calibrated against a footballer.
	var skill: float = player.attrs.first_touch * lerpf(0.75, 1.0, player.attrs.technique)
	var quality := touch_quality(skill, difficulty)
	var wanted := dir
	_ft_swing = 0.0
	# And he does not try to reverse a firm ball in one touch, because nobody
	# does. The decision layer hands down where he would *like* to be going --
	# `safe_direction`, which is at the goal unless somebody is in the way -- and
	# asking for that literally is how a man receiving a ball played back to him
	# ends up attempting a 180 degree turn on a ball travelling at ten metres a
	# second, failing it, and chasing it back the way it came. He takes it on the
	# half-turn instead: as much of the turn as he can manage now, the rest with
	# his second touch. The same limit `locomote` puts on a body, put on the ball.
	if incoming_speed > 0.1:
		var line := SimConsts.horizontal(incoming)
		if line.length() > 0.1:
			line /= line.length()
			var swing := atan2(line.x * dir.z - line.z * dir.x, line.x * dir.x + line.z * dir.z)
			var most: float = lerpf(TURN_MIN, TURN_MAX, skill)
			var applied: float = clampf(swing, -most, most)
			_ft_swing = applied
			var ca := cos(applied)
			var sa := sin(applied)
			dir = Vector3(line.x * ca - line.z * sa, 0.0, line.x * sa + line.z * ca)
			# The difficulty was priced against the turn he was asked for; charge
			# him for the one he is actually attempting.
			angle_penalty = 0.5 * (1.0 - cos(applied))
			difficulty = touch_difficulty(incoming_speed, angle_penalty, ctx.ball.pos.y, ctx.pressure_on(player))
			quality = touch_quality(skill, difficulty)
	_ft_dir = dir
	_ft_wanted = wanted
	_ft_quality = quality * player.fatigue_factor()


## How much of the difficulty a good touch shrugs off.
##
## Difficulty used to be discounted from skill flat -- `skill * (1 - difficulty /
## DIFFICULTY_MAX)` -- and flat means *the same in relative terms for everybody*.
## A 1.0 receiver and a 0.5 receiver both lost the same 62% of what they had to
## the same ball, so the gap between them never widened where it should widen
## most. The two attributes were read and then made not to matter.
##
## Work through what that cost the best player you can build. A completely
## ordinary pass -- 9 m/s, met square, on the floor, nobody near him -- is
## `9/18 + 0.5`, a difficulty of 1.0 against a maximum of 1.6. So a perfect first
## touch came out at 0.375, a residual of 0.37, and the ball left his foot at
## 3.3 m/s. The finest receiver in the game could not take a normal pass cleanly,
## and the match average sat at 0.14 to 0.25 with balls arriving at 9 and leaving
## at 3.5.
##
## Difficulty is the thing skill exists to overcome. Taking a firm ball on the
## half-turn *is* what a good first touch is, so a good one is charged 0.45 of the
## difficulty and a poor one all of it. The same ordinary pass now comes back at
## 0.72 for the 1.0 receiver -- residual 0.20, the ball set in his stride at
## 1.8 m/s -- and 0.27 for the 0.5 one, which is still a scramble.
##
## This is also the passing fix. `SimPassModel.arrival_pace` was deliberately
## slowed because the first touch could not handle pace, and slow balls are what
## interceptions eat.
const TOUCH_RESIST_BEST := 0.45


## How hard a ball is to take: its pace, the turn asked of it, its height and
## the man on him. One formula for the touch and for the pass that prices it
## (`SimPassModel.receiver_touch`).
static func touch_difficulty(pace: float, angle_penalty: float, height: float, pressure: float) -> float:
	return clampf(pace / 18.0 + angle_penalty + height * 0.22 + pressure * 0.15, 0.0, DIFFICULTY_MAX)


static func touch_quality(skill: float, difficulty: float) -> float:
	var resist: float = lerpf(1.0, TOUCH_RESIST_BEST, clampf(skill, 0.0, 1.0))
	return clampf(skill * (1.0 - resist * difficulty / DIFFICULTY_MAX), 0.0, 1.0)


## The most pace a first touch can leave on the ball however hard it arrived, in
## m/s, from a player who cannot control it at all to one who can take anything
## down dead. See `first_touch`: this is what makes killing a driven ball
## possible, which a purely proportional residual cannot express at any setting.
##
## The best figure is deliberately not zero. A ball stopped stone dead under the
## sole is a thing footballers do and mostly do not want -- the touch that gets
## used is the one that leaves it rolling into the next stride, and `settle`
## above pushes it there. This is the ceiling on what survives, not the target.
const CUSHION_WORST := 6.0
const CUSHION_BEST := 0.8


## A damping impulse opposing the incoming ball. What is left over is the loose
## ball -- and a large share of the game's drama comes from here, so it is never
## clamped away.
static func first_touch(ctx: SimContext, player: SimPlayer, intent_dir: Vector3) -> void:
	_resolve_first_touch(ctx, player, intent_dir)
	var incoming := ctx.ball.vel
	var incoming_speed := incoming.length()
	var dir := _ft_dir
	# A touch turns the body. With `turn_at_rate`, `look_target` drives the hips
	# round at `SimPlayer.turn_rate` over the touch cooldown rather than snapping
	# `facing` in a single tick.
	if not turn_at_rate:
		var run := atan2(dir.z, dir.x)
		var most := absf(_ft_swing)
		player.facing += clampf(angle_difference(player.facing, run), -most, most)
	player.look_target = player.pos + dir * 4.0
	var wanted := _ft_wanted
	var quality := _ft_quality
	var residual: float = lerpf(0.55, 0.06, quality) * (1.0 + ctx.rng.gauss_clamped(0.0, 0.28, 2.5))
	residual = clampf(residual, 0.02, 0.95)

	# The ball keeps some of its own momentum and gains a small push in the
	# direction the player wanted to take it.
	#
	# A first touch is a redirection and not only a brake, and until this was
	# written it was only a brake: whatever pace survived `residual` survived
	# along the ball's own line, so a man who came to meet a pass and wanted to
	# turn with it watched it carry on past him at a couple of metres a second
	# and then had to turn round and chase it. A twelve-metre ball met square, at
	# an ordinary residual of 0.3, left him going one way at 3.6 m/s and the ball
	# going the other -- which is exactly the complaint that the ball ends up
	# behind the man receiving it, and the small circle he runs afterwards is not
	# a locomotion problem, it is this.
	#
	# How much of the surviving pace gets turned into the direction he wanted is
	# `quality`, the same number that decides how much survives. Both halves of a
	# good first touch are then the one attribute: he takes the sting out of it
	# *and* he sets it where he is going. A poor one does neither, and the ball
	# runs on along the line it arrived at, which is what it always did.
	var settle: float = lerpf(0.4, 1.9, quality)
	var kept := incoming * residual
	var horiz := SimConsts.horizontal(kept)
	# And a touch is a cushion as well as a brake.
	#
	# `residual` is purely proportional, and proportional alone cannot express
	# the act. It says a ball arriving twice as fast leaves twice as fast however
	# well it is controlled, so a driven ball taken down by the best receiver on
	# the pitch still ran away from him: at a good quality of 0.4 a 15 m/s ball
	# left his foot at 5.4, which is faster than he can run. There is no value of
	# `residual` that fixes that without also making a bad touch gentle, and a bad
	# touch on a firm ball *should* spray it -- that is where the loose balls come
	# from.
	#
	# What is missing is the other half of the physics. A footballer does not
	# scale the ball's pace down, he absorbs it: the foot, thigh or chest gives
	# way with the ball and takes the sting out, and how much sting a man can take
	# out is a fact about his technique, not about how hard it arrived. So the two
	# models are each half right, and the touch keeps the *lesser* of them --
	# proportional for an ordinary ball, absorbed for a fierce one.
	#
	# It is a cushion and not a clamp: it is keyed on `quality`, so it barely
	# exists for a poor touch, and `quality` carries the skill, the difficulty and
	# the noise on `residual` before it. Nothing is clamped away.
	var cushion: float = lerpf(CUSHION_WORST, CUSHION_BEST, quality)
	if horiz.length() > cushion:
		horiz *= cushion / horiz.length()
	var vel := horiz.lerp(dir * horiz.length(), quality)
	vel.y = kept.y
	vel += dir * settle
	# The touch carries part of his own run with it: the foot moves with him, so
	# a man taking it at pace sets it where he will be rather than where he was.
	vel += SimConsts.horizontal(player.vel) * lerpf(0.3, 0.85, quality)
	vel.y = minf(vel.y * 0.35, 2.0)
	var sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.first_touch, 2.0, 0.16, dir)
	vel = SimStrikeModel.perturb(ctx, vel, sigma, 0.14, 0.0)
	var spin := -Vector3.UP.cross(vel.normalized() if vel.length() > 0.1 else dir) * (vel.length() / SimConsts.BALL_RADIUS * 0.4)

	# `set` is where the ball ended up relative to where he was trying to go: 1
	# into his stride, 0 square across him, -1 left behind him. Nothing else in
	# the log can see it -- a first touch that sets the ball up and one that
	# leaves it behind are the same event, by the same player, in the same place.
	var flat := SimConsts.horizontal(vel)
	# Against what he *wanted*, not against the half-turn he settled for, or the
	# instrument would be measuring its own compromise and always approve of it.
	var set_dot: float = flat.normalized().dot(wanted) if flat.length() > 0.05 else 1.0
	SimTouch.apply(ctx, player, SimTelemetry.Touch.FIRST_TOUCH, vel, spin, -1, {
		"quality": quality, "residual": residual, "set": set_dot, "pace": flat.length(),
		"in": incoming_speed, "press": ctx.pressure_on(player),
	})


## The ceiling on what a chest or a thigh leaves on the ball, in m/s.
##
## Tighter than `CUSHION_BEST` for a boot, and that is the point of the act. A
## chest is the largest, softest surface a footballer has and it is the one he
## uses when the ball is dropping on him: he leans back, gives with it, and the
## ball dies at his feet. A boot at the same height is a volley, which is a
## different thing entirely and not what he is doing here.
const CHEST_CUSHION_WORST := 4.5
const CHEST_CUSHION_BEST := 0.55
## How hard the ball is driven into the grass, worst touch to best. A chest that
## works ends with the ball on the floor in front of him; one that does not lets
## it drop where it likes and somebody else gets there.
const CHEST_DROP_WORST := 0.3
const CHEST_DROP_BEST := 2.2


## Taken down off the body: chest, thigh, whatever is in the way of a ball that
## is too high to play with a foot and too low to head.
##
## Football's other answer to a ball in the air, and the engine had only the one.
## Every ball above the boot was headed, so a cross met at chest height was nodded
## on, a ball dropping over a shoulder was nodded on, and a match had a header in
## it every time the ball left the ground -- which is not what a match looks like.
## The commonest thing a footballer does with a ball at that height is kill it and
## put it on the floor.
##
## It is the first touch with the same skill, the same difficulty and the same
## dice, held to two changes. The cushion is tighter, because the chest absorbs
## what a boot cannot; and the ball goes *down*, never up, so what it buys him is
## the ball at his feet a moment later rather than a metre of ground now.
static func chest(ctx: SimContext, player: SimPlayer, intent_dir: Vector3) -> void:
	_resolve_first_touch(ctx, player, intent_dir)
	var incoming_speed := ctx.ball.vel.length()
	var dir := _ft_dir
	var quality := _ft_quality
	var residual: float = lerpf(0.5, 0.05, quality) * (1.0 + ctx.rng.gauss_clamped(0.0, 0.28, 2.5))
	residual = clampf(residual, 0.02, 0.95)
	var horiz := SimConsts.horizontal(ctx.ball.vel) * residual
	var cushion: float = lerpf(CHEST_CUSHION_WORST, CHEST_CUSHION_BEST, quality)
	if horiz.length() > cushion:
		horiz *= cushion / horiz.length()
	# Same shape as the first touch: what survives, turned toward where he wants
	# to go by however good the touch was, plus the small push that sets it.
	var vel := horiz.lerp(dir * horiz.length(), quality) + dir * lerpf(0.3, 1.1, quality)
	vel.y = -lerpf(CHEST_DROP_WORST, CHEST_DROP_BEST, quality)
	var sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.first_touch, 2.0, 0.16, dir)
	# No elevation error: the one thing this touch decides is that the ball comes
	# down, and a tilt that sent it back up would be a header by another name.
	vel = SimStrikeModel.perturb(ctx, vel, sigma, 0.14, 0.0)
	var flat := SimConsts.horizontal(vel)
	SimTouch.apply(ctx, player, SimTelemetry.Touch.CHEST, vel, Vector3.ZERO, -1, {
		"quality": quality, "residual": residual, "pace": flat.length(),
		"in": incoming_speed, "height": ctx.ball.pos.y,
	})


## Where a first touch here would leave the ball, as a displacement from where it
## is struck.
##
## `first_touch` with the dice taken out: the same direction, the same quality,
## the mean residual rather than a sample of it, and no aim error. What comes
## back is the ball's own journey from his foot to where it stops rolling.
##
## Two things it is not. It is not where the ball will be when he next plays it
## -- he chases it and touches it again well before it stops -- so this is the
## far end of the range rather than the middle of it. And it is not a promise: a
## first touch is the one act in the engine whose whole point is that it
## sometimes gets away from a man, and the spread around this is wide by design.
##
## It exists because `SimHoldOptions.add_hold` scores a first touch as *not moving
## the ball*, which was true of nothing: measured on seed 7 at ten minutes, an
## ordinary one leaves 2.6 to 3.5 m/s on it, which is one to two and a half
## metres of grass. The same frame confusion the settling touch had, a quarter
## the size, and with a real model underneath it rather than an accident.
## Experiment switch: `first_touch_drift` includes the receiver's own velocity
## carry (`player.vel * lerpf(0.3, 0.85, quality)`), matching `first_touch`.
## Off, `SimHoldOptions._receive_worth` scored moving first touches as though
## the receiver were standing still, under-predicting drift near touchlines and
## defenders by 3-5 m at sprint speed. On since 2026-12-08; false omits velocity.
static var drift_with_vel := true


static func first_touch_drift(ctx: SimContext, player: SimPlayer, intent_dir: Vector3) -> Vector3:
	_resolve_first_touch(ctx, player, intent_dir)
	var dir := _ft_dir
	var quality := _ft_quality
	var residual: float = lerpf(0.55, 0.06, quality)
	var horiz := SimConsts.horizontal(ctx.ball.vel) * residual
	var cushion: float = lerpf(CUSHION_WORST, CUSHION_BEST, quality)
	if horiz.length() > cushion:
		horiz *= cushion / horiz.length()
	var vel := horiz.lerp(dir * horiz.length(), quality) + dir * lerpf(0.4, 1.9, quality)
	if drift_with_vel:
		vel += SimConsts.horizontal(player.vel) * lerpf(0.3, 0.85, quality)
	var speed := vel.length()
	if speed < 0.05:
		return Vector3.ZERO
	return vel / speed * (speed * speed / (2.0 * maxf(ctx.env.roll_decel, 0.1)))
