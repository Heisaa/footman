class_name SimStrikeModel
extends RefCounted
## How far a struck ball goes from where it was aimed: the error model, the foot and the body, curl, and the flight of a lofted ball.


# --- Error model ------------------------------------------------------------


## Experiment switch: every strike's aim and weight error scaled by this, in
## the ball struck and in the price alike. 1 is the football.
static var noise_scale := 1.0


## Angular error, in radians, for an action. Every source of difficulty in the
## game funnels through this function.
##
## `dir` is the line the ball is being played along, and passing it in is what
## charges the action for the body being turned away from it. Left out, the
## action is treated as one the body is set for -- which is right for a header, a
## hack clear or anything else struck wherever the player happens to be pointing.
static func aim_sigma(ctx: SimContext, player: SimPlayer, skill: float, distance: float, base: float, dir: Vector3 = Vector3.ZERO) -> float:
	var press := ctx.pressure_on(player)
	var speed_ratio: float = player.speed() / maxf(player.nominal_max_speed(), 1e-3)
	var sigma := base
	# The floor came down 0.45 -> 0.38 (owner, 2026-08-31): a 1.0-quality
	# side sprayed its passes more than its class should.
	sigma *= lerpf(1.9, 0.38, clampf(skill, 0.0, 1.0))
	sigma *= 1.0 + 0.16 * press
	# The tackle arriving is not the man standing near: pressure rates a
	# challenger at the carrier's back at nearly zero (`apply`'s own note), so a
	# man being tackled paid ~6% on his strike while the hold and the set touch
	# paid challenge at full rate -- and the 31 m diagonal priced within a
	# coin-flip of the safe touch exactly when a challenger arrived (owner's
	# bookmark seed3-t75, 2026-08-31). Charged here so the priced ball and the
	# struck ball stay one model.
	sigma *= 1.0 + CHALLENGE_AIM * ctx.challenge_on(player)
	# The strike a challenge rushed (`SimPlayer.rushed`): the share of the
	# swing he did not get is priced as a first-time ball forced square.
	sigma *= lerpf(1.0, SimTouch.FIRST_TIME_HARD, player.rushed)
	sigma *= 1.0 + 0.35 * speed_ratio * speed_ratio
	sigma *= 1.0 + 0.012 * maxf(distance - 12.0, 0.0)
	sigma *= lerpf(1.25, 0.9, player.attrs.composure)
	sigma *= body_penalty(player, dir)
	sigma /= maxf(player.fatigue_factor(), 0.5)
	return sigma * noise_scale


## How much having to play the ball away from the way the body is pointing
## multiplies aim error, at its worst — square across the body costs a quarter of
## this, straight back the whole of it.
##
## `PLAN.md` §3.3 lists body orientation as an error source on the pass and this
## is it. What it buys is that the *direction a player is facing becomes a fact
## about the game*: a midfielder turned upfield has a different set of options
## from the same midfielder with his back to play, and the difference is paid for
## rather than announced. Because the decision layer prices its passes through
## `execution_accuracy`, which shares this function, the blind ball back is not
## forbidden — it is simply worth less, so it gets played less often and by the
## players who can actually hit it.
const FACING_COST := 3.6


## Multiplier on aim error for playing the ball along `dir` rather than straight
## ahead of the body: 1.0 straight ahead, rising as the ball has to be worked
## across the body, and worst of all straight back.
##
## The skill it reads is deliberately not the skill of the action. Technique and
## agility are what let a player open his hips and strike a ball he is not
## looking at, so a gifted midfielder can clip one back off the outside of his
## foot at pace and a merely accurate passer has to take the extra touch first.
## Nothing here forbids the pass behind; it makes it a thing only some players
## can do well, which is the point.
static func facing_penalty(player: SimPlayer, dir: Vector3) -> float:
	# Squared, so playing it square across the body costs a quarter of turning it
	# all the way round rather than half: opening up to play the ball sideways is
	# ordinary football, and hitting one you cannot see is not.
	var off := off_axis(player, dir)
	return 1.0 + FACING_COST * off * off * lerpf(1.0, 0.28, deftness_of(player)) * momentum_of(player)


## How far off the way the body is pointing the ball is being played: 0 straight
## ahead, 0.5 square across him, 1 straight back.
##
## One measure, read by everything that prices the body -- the aim error above,
## the reach below, and through them the decision layer's own estimate of both.
## Two of anything here is two things that drift apart.
static func off_axis(player: SimPlayer, dir: Vector3) -> float:
	var d := SimConsts.horizontal(dir)
	var length := d.length()
	if length < 1e-6:
		return 0.0
	var ahead: float = player.heading_dir().dot(d / length)
	return (1.0 - clampf(ahead, -1.0, 1.0)) * 0.5


## Opening the hips and striking a ball you are not looking at: technique and
## agility, not the skill of whatever action it is.
static func deftness_of(player: SimPlayer) -> float:
	return clampf(player.attrs.technique * 0.6 + player.attrs.agility * 0.4, 0.0, 1.0)


## The pace a player carries *along his body*, as a share of his top speed:
## the run-up behind the strike. The body is its own state
## (`SimPlayer.look_target`), so a man shuffling across his hips at four metres
## a second has none of it and a man sprinting has all of it. One helper for
## `momentum_of` and `strike_scale`, so the two cannot drift apart.
static func drive_of(player: SimPlayer) -> float:
	var along: float = player.vel.x * cos(player.facing) + player.vel.z * sin(player.facing)
	return clampf(along / maxf(player.nominal_max_speed(), 1e-3), 0.0, 1.0)


## The share of that cost a player standing still still pays.
##
## On the spot he can plant and turn his hips; at a sprint he cannot, and the
## ball has to be dug out from under him. He is not charged nothing, and that is
## deliberate: the engine has no notion of *taking a moment* to turn, so a
## stationary player would otherwise get the turn for free and the whole mechanic
## would disappear the instant a carrier slowed down. This fraction is the price
## of the second he does not spend.
const FACING_STATIC_SHARE := 0.5


## The share of the facing cost a running player pays over a standing one. See
## `FACING_STATIC_SHARE`.
static func momentum_of(player: SimPlayer) -> float:
	return lerpf(FACING_STATIC_SHARE, 1.0, drive_of(player))


## Which side of the body the ball is being played to: -1 hard to his left, 0
## straight ahead or straight behind, +1 hard to his right.
##
## The companion of `off_axis`, which measures the same line in the other plane,
## and it is one function for the same reason that one is: the aim error, the
## range, the decision layer's estimate of both and the direction the ball bends
## all have to be reading the same angle.
##
## `heading_dir` is `(cos, 0, sin)`, so a man facing +X has +Z on his right.
static func lateral_of(player: SimPlayer, dir: Vector3) -> float:
	var d := SimConsts.horizontal(dir)
	var length := d.length()
	if length < 1e-6:
		return 0.0
	return clampf(player.heading_dir().cross(Vector3.UP).dot(d / length), -1.0, 1.0)


## How awkward this foot finds a ball played along `dir`: 0 natural, 1 at full
## stretch across himself.
##
## Zero on the whole of the side the boot opens onto, because the inside of the
## foot plays that ball and there is no cost to it, and rising into the side the
## foot is on, where he has to use the outside of it or reach across.
static func foot_awkwardness(player: SimPlayer, dir: Vector3, foot: int) -> float:
	var lateral := lateral_of(player, dir)
	var across: float = maxf(lateral if foot == SimAttributes.FOOT_RIGHT else -lateral, 0.0)
	return across * across


## How far behind his good foot a one-footed player's other foot is, in the units
## `foot_cost` is measured in.
##
## Above 1.0 on purpose. At exactly 1.0 the worst angle for the strong foot and
## the best angle for a useless weak foot cost the same, so the man would swap
## feet rather than contort -- and the thing everyone has watched a one-footed
## player do is contort. Over 1.0, he wraps his good foot round it and pays for
## that instead, and only a player with a genuine other foot switches.
const WEAK_FOOT_GAP := 1.3


## Which foot he strikes this ball with and what it costs him, as
## `(foot, cost)` -- the cheaper of his two, once the weak one is charged for
## being the weak one.
##
## The two answers come out of one comparison on purpose. The foot the ball bends
## off has to be the foot he was charged for using, and computing them apart is
## the way that stops being true after the next edit to either.
##
## Note what is *not* here. `facing_penalty` lets technique buy back some of its
## cost, and this does not, because `weak_foot` is already the per-player dial and
## charging technique on top of it would be two attributes answering one
## question. A gifted one-footed player is a real thing and the engine should be
## able to produce him.
static func foot_choice(player: SimPlayer, dir: Vector3) -> Vector2:
	var strong := foot_awkwardness(player, dir, player.attrs.foot)
	var other := SimAttributes.other_foot(player.attrs.foot)
	var weak := foot_awkwardness(player, dir, other) \
		+ WEAK_FOOT_GAP * (1.0 - clampf(player.attrs.weak_foot, 0.0, 1.0))
	if strong <= weak:
		return Vector2(float(player.attrs.foot), clampf(strong, 0.0, 1.0))
	return Vector2(float(other), clampf(weak, 0.0, 1.0))


## What the ball being on the wrong side costs this player, 0 to 1.
static func foot_cost(player: SimPlayer, dir: Vector3) -> float:
	return foot_choice(player, dir).y


## Which foot actually strikes this ball.
static func striking_foot(player: SimPlayer, dir: Vector3) -> int:
	return int(foot_choice(player, dir).x)


## The same statement about the other axis of the body: which foot the ball is
## on.
##
## `FACING_COST` prices playing the ball somewhere the body is not pointing.
## This prices playing it to the side the body cannot open onto, and it is the
## half of a footballer's shape that was missing entirely: before this every man
## in the game struck the ball equally well in every direction, so no winger ever
## cut inside, nobody was ever shown onto a foot he could not use, and a full-back
## overlapped for reasons that had nothing to do with which foot he crossed with.
##
## The geometry is the inside of the boot. A right-footer's natural ball goes to
## his *left*, across his body -- which is why a right-footed corner from the left
## flag swings in, and why the inverted winger cutting onto his stronger foot is
## a shape and not a quirk. So the cost rises as the ball is played to the same
## side as the striking foot, and squared, for the reason `facing_penalty` squares
## its own: opening up a little is ordinary football and reaching right across
## yourself is not.
const FOOT_COST := 0.85


## Multiplier on aim error for the ball being on the wrong foot.
static func foot_penalty(player: SimPlayer, dir: Vector3) -> float:
	return 1.0 + FOOT_COST * foot_cost(player, dir)


## The ticks a wind-up of `seconds` takes. One rounding for the plant and for
## the turn it allows, so the two cannot come out a tick apart.
static func windup_ticks(seconds: float) -> int:
	return maxi(int(ceil(seconds * float(SimConsts.TICK_HZ) - 1e-6)), 1)


## The turn the wind-up gives the hips: signed radians toward `dir`, as far as
## the hips' rate at the pace he has now gets him over the wind-up. The run-up
## squares him onto the line, and a short wind-up barely turns him. One
## function for the price and the act: the decision prices the strike on the
## body this leaves him with (`faced_line`) and `SimExecution.wind_up` turns him
## by exactly it, so the body priced and the body that strikes are the same.
static func windup_turn(player: SimPlayer, dir: Vector3, seconds: float) -> float:
	var d := SimConsts.horizontal(dir)
	if seconds <= 0.0 or d.length_squared() < 1e-6:
		return 0.0
	var most: float = player.turn_rate(player.speed()) * float(windup_ticks(seconds)) * SimConsts.DT
	return clampf(angle_difference(player.facing, atan2(d.z, d.x)), -most, most)


## The strike line as the body meets it after the wind-up's turn: `dir` brought
## back toward the facing he has now by `windup_turn`, so the body penalties
## read the angle he will strike at without a facing threaded through them. A
## first-time strike (`seconds` 0) is priced on the body as it stands.
static func faced_line(player: SimPlayer, dir: Vector3, seconds: float) -> Vector3:
	var turn := windup_turn(player, dir, seconds)
	if turn == 0.0:
		return dir
	var d := SimConsts.horizontal(dir)
	var a := atan2(d.z, d.x) - turn
	return Vector3(cos(a), 0.0, sin(a)) * d.length()


## Everything the body costs an action played along `dir`: which way he is
## pointing, and which foot it is on.
##
## One function, because `aim_sigma` charges it and `facing_control` refunds it,
## and a strike priced by one and executed under the other is the bug the
## reciprocal exists to prevent.
static func body_penalty(player: SimPlayer, dir: Vector3) -> float:
	return facing_penalty(player, dir) * foot_penalty(player, dir)


## The sidespin a strike is *meant* to have, in rad/s of yaw.
##
## The engine has always been able to bend a ball -- `SimBall` carries a
## three-axis spin and a Magnus term that is `spin.cross(vel)` -- and no strike
## in open play has ever meant to. Every curl was zero-mean noise scaled by
## technique, so the better a player was the harder he bent it in a direction
## `ctx.rng` chose, and half of every cross in the game curled into the keeper's
## hands. The physics was free and the intention was missing.
##
## The intention is the foot. The inside of the boot turns the ball away from the
## foot that struck it: right-footed it bends to his left, left-footed to his
## right. That single sign is the inswinging corner, the whipped cross from the
## wrong flank and the finish bent round the far post, and it is why an inverted
## winger is a shape somebody chose rather than a player standing on the wrong
## side.
##
## `mean` is the intended bend and `sigma` the part he does not control, so a man
## still occasionally steers one the other way with the outside of the foot --
## which is what the old comment here described and the old code could not tell
## apart from the ball he meant to whip.
##
## `spin` along +UP deflects the ball toward `UP.cross(vel)`, which is the
## striker's left when he is facing down the line of the ball. Only worth putting
## on a ball whose launch is *solved* with the spin in hand: the shot, the lofted
## pass and the cross all are, and the driven ground pass is not -- see
## `ground_pass`.
static func curl_for(ctx: SimContext, player: SimPlayer, dir: Vector3, mean: float, sigma: float) -> float:
	var sign: float = 1.0 if striking_foot(player, dir) == SimAttributes.FOOT_RIGHT else -1.0
	return (sign * mean + ctx.rng.gauss_clamped(0.0, sigma, 2.0)) \
		* clampf(player.attrs.technique, 0.0, 1.0)


## How much bend each struck ball is meant to have, and how much of it is noise.
##
## The cross is the biggest because whipping one is the whole act; the shot bends
## less because it is hit harder and travels less far; the lofted pass least,
## because a ball clipped over a line into space is not trying to curve round
## anything.
## **The cross was barely spinning and it is the reason nothing bent.** 3.4 rad/s
## is half a turn a second, where a footballer whips one at five to ten, and the
## flight bowed **0.28 m** over twenty-five metres -- a straight ball with a
## number on it. It was not raised before because the solver could not put it
## back: sidespin pushed the ball off its target and nothing corrected for it
## (`SimBallistics.solve_lofted`, now fixed). Measured with that in hand, the same
## cross bows **1.3 to 1.8 m** and still lands where it was aimed.
const CROSS_CURL := 40.0
const CROSS_CURL_SIGMA := 9.0
const SHOT_CURL := 1.9
const SHOT_CURL_SIGMA := 1.3
## And the bend a shot *means*, when the decision layer has found a blocker the
## curl takes out of the corridor (`SimShotOptions.add_shot`). `SHOT_CURL` is
## shape -- the small bend every strike carries; this is intent, a footballer's
## whip, and it bows a 20 m shot about half a metre (`SimBallistics.curl_bow`)
## -- a ball around a body. Technique scales it before it gets here. Starting
## value, unturned (`PLAN.md` 11.1.1).
const SHOT_CURL_BENT := 45.0
## What is left of a shot's pace when it is bent with the inside of the boot:
## the ball is wrapped, not struck through, and it arrives later. The trivela
## pays none of it -- the outside of the boot is struck through the ball, the
## owner's reading (`docs/THE_FOOTBALL.md`) -- and pays in control instead.
## Starting value, unturned.
const SHOT_BENT_PACE := 0.85
## The topspin a free kick over a wall is struck with, in rad/s before
## technique scales it: the ball has to be up at the wall's heads nine metres
## out and under the bar twenty metres out, and only a dip does both at pace.
## Measured on the ball (`test_ball`): a dipped strike clears a wall a straight
## one of the same pace to the same point hits. Starting value, unturned.
const FK_DIP := 40.0
const LOFT_CURL := 1.2
const LOFT_CURL_SIGMA := 1.2


## What is left of a full-blooded strike when the ball has to be played along
## `dir` rather than out in front of the body, as a fraction.
##
## Aim error used to be the whole of the body-facing model, and error alone
## cannot say the thing anyone watching sees. A man with his back to play does
## not hit a forty-metre diagonal *wide of the mark* -- he does not hit it at
## all. There is no backlift behind him and no hips to swing through the ball, so
## what comes off his boot is a flick or a scoop that travels a fraction of the
## distance. The option is not a worse pass; it is not that pass, and the answer
## a footballer uses is to turn first and hit it properly a moment later.
##
## Read as a fraction of *range* rather than of speed, which is what makes it
## legible: a man who can find somebody forty-five metres away in front of him
## can find somebody ten metres behind him. Squared in the off-axis measure, the
## same shape `facing_penalty` uses -- square across the body is ordinary and
## costs a quarter of what turning it all the way round costs. Technique buys
## some of it back, and standing still buys the rest, which is the same statement
## `FACING_STATIC_SHARE` makes about the second he does not spend turning.
##
## `SimDecision` gates its pass candidates on this and the touch primitives clamp
## to it, so the ball the engine scores is the ball it can actually strike.
const STRIKE_BEHIND := 0.22
## The share of that cost a player standing still pays.
##
## Deliberately higher than `FACING_STATIC_SHARE`, which is the same idea about
## aim. A man on the spot can plant, look and get most of his *accuracy* back;
## what he cannot get back is the swing, because there is no run-up behind a ball
## played past his own heel whether he is moving or not. Standing still is worth
## something here and it is not worth half.
const STRIKE_STATIC_SHARE := 0.75


## What is left of a full-blooded strike played off the weaker foot, as a
## fraction of range -- the same currency `STRIKE_BEHIND` is in, and for the same
## reason. Nobody hits a forty-metre diagonal with his wrong foot; he hits a
## fifteen-metre one and looks for someone closer.
const FOOT_STRIKE := 0.62


## The two costs are separate factors rather than one blended one, because they
## are different sentences about the strike. Behind him there is no backlift;
## on the wrong foot there is a backlift and no boot worth swinging. A man
## turning to hit one off his weaker foot is charged both, and should be.
## A strike a challenge rushed (`SimPlayer.rushed`) has that share of its
## backlift missing, and no backlift is `STRIKE_BEHIND`: the same number for
## the same fact.
static func strike_scale(player: SimPlayer, dir: Vector3) -> float:
	var scale := _body_scale(player, dir)
	if swing_reach:
		scale *= lerpf(PUSH_SHARE, 1.0, swing_share(player, dir))
	return scale


static func _body_scale(player: SimPlayer, dir: Vector3) -> float:
	var off := off_axis(player, dir)
	var momentum: float = lerpf(STRIKE_STATIC_SHARE, 1.0, drive_of(player))
	var cost: float = clampf(off * off * lerpf(1.0, 0.75, deftness_of(player)) * momentum, 0.0, 1.0)
	return lerpf(1.0, STRIKE_BEHIND, cost) * lerpf(1.0, FOOT_STRIKE, foot_cost(player, dir)) \
		* lerpf(1.0, STRIKE_BEHIND, player.rushed)


# --- The leg on the ball ----------------------------------------------------
#
# No ball leaves a boot faster than the leg behind it can send it
# (`docs/PLAN_MATCH.md`, batch 5). A boot swung at `boot_speed`, on top of his
# own run, gives the ball that came `BOOT_GIVES` of the pace the two met at
# (`strike_most`), so a still ball leaves at his hardest shot's pace at the
# most, one coming onto the boot a little faster and one running away from it
# slower. Three things read it. A lofted ball or a cross is flown no flatter
# than that pace carries it (`strikable_flight`, `SimBallistics.loft_flight`):
# the solver strikes a ball as hard as the flight asked of it needs, and a
# flight set by the distance alone had a 40 m cross leave at 32 m/s and a
# corner at 44, against a hardest shot of 23 to 27. The price reads the same
# flight (`SimPassOptions`), and a point past the furthest his pace carries is
# not his to cross to. And the error in the weight of a strike cannot add to a
# leg already giving all it has (`struck`): it only costs, as a header's does.

## What a boot gives a ball: the pace a still ball leaves at over the pace the
## boot met it at, one plus the bounce over one plus the ball's share of the
## leg's mass. A boot swung through a ball sends it about a fifth faster than
## the boot was going.
const BOOT_GIVES := 1.2


## How fast a boot has to move, against a body moving at `body`, for the ball
## that came as `incoming` to leave as `out`. The push is along the change in
## the ball's velocity; the ball closes on the boot at its own pace along
## that line, and leaves with `BOOT_GIVES` of the two together. Negative is a
## foot that gives: the cushion. The header's law (`SimAerial.head_speed_for`)
## for the other part.
static func boot_speed_for(incoming: Vector3, out: Vector3, body: Vector3) -> float:
	var push := out - incoming
	var size := push.length()
	if size < 1e-6:
		return -INF
	return (incoming - body).dot(push) / size + size / BOOT_GIVES


## The pace his hardest strike leaves at off a still ball, standing, with his
## body behind it: the top of the shot's range by his `power`.
static func top_pace(player: SimPlayer) -> float:
	return lerpf(SimConsts.SHOT_SPEED_MIN, SimConsts.SHOT_SPEED_MAX, lerpf(0.65, 1.0, player.attrs.power))


## The fastest his leg swings a boot against his own body, m/s: the swing
## behind his hardest shot.
static func boot_speed(player: SimPlayer) -> float:
	return top_pace(player) / BOOT_GIVES


## No strike leaves faster than this, m/s; the search's ceiling.
const STRIKE_PACE_TOP := 60.0


## The pace a strike leaves at along `dir`, a unit vector with its lift in
## it: the most a boot swung at `boot` buys from the ball that came as
## `incoming`, against a body moving at `body`. Never under what the ball
## already had along `dir`, which is the ball let run. The header's law
## (`SimAerial.header_pace`) for the other part.
static func strike_most(incoming: Vector3, dir: Vector3, boot: float, body: Vector3) -> float:
	var low := maxf(incoming.dot(dir), 0.0)
	var high := STRIKE_PACE_TOP
	if boot_speed_for(incoming, dir * high, body) <= boot:
		return high
	if boot_speed_for(incoming, dir * low, body) > boot:
		return low
	for i in 24:
		var mid := (low + high) * 0.5
		if boot_speed_for(incoming, dir * mid, body) <= boot:
			low = mid
		else:
			high = mid
	return low


## `vel` as his leg can send the ball that came as `incoming`: itself, or
## along the same line at the most his boot gives it.
static func struck(player: SimPlayer, incoming: Vector3, vel: Vector3) -> Vector3:
	var pace := vel.length()
	if pace < 1e-6:
		return vel
	var boot := boot_speed(player)
	if boot_speed_for(incoming, vel, player.vel) <= boot:
		return vel
	var dir := vel / pace
	return dir * minf(pace, strike_most(incoming, dir, boot, player.vel))


## The flight a lofted ball over `distance`, coming down `rise` above where
## it is struck, is given when `wanted` is asked for: no shorter than the
## flattest his hardest strike carries that far. INF where his pace does not
## carry it at all.
static func strikable_flight(player: SimPlayer, distance: float, wanted: float, rise := 0.0) -> float:
	return maxf(wanted, SimBallistics.loft_flight(distance, top_pace(player), rise))


## Experiment switch: the leg swings along the hips, so a ball played across
## them is pushed with the side of the foot, not struck. Within `SWING_ARC`
## of the hips the swing goes through it; by `PUSH_ARC` only the push is
## left -- `PUSH_REACH` metres on the grass or in the air, `PUSH_SHARE` of a
## shot's pace -- and behind him the back-heel of the curve above is less
## again. A wound-up strike has its hips turned onto the line first
## (`windup_turn`), so this bites on the ball met first time and the strike a
## challenge rushed. Off, a ball square across him kept about 85% of its
## range: on seed 1, 26 of the 28 balls that left more than 70 degrees off
## his hips were met first time, a 34 m lofted pass at 125 degrees and 24 m
## ground passes at 99-123 among them. On an arriving ball, a long ball
## past the first-time reach is credited to taking it down
## (`SimPassOptions._after_touch_only`). On since 2026-10-27; false is the
## curve alone.
static var swing_reach := true
## Experiment switch: a set ball pays real hip-turn time in `SimExecution.plant_wait`
## and gates candidate reach on that turned body, while an unturned push behind
## `PUSH_ARC` tapers from `PUSH_REACH` down to `BACK_REACH` by `BACK_ARC` (and
## cannot be driven). Off, set passes > 14 m behind the hips were deleted before
## `plant_wait` ran (15.5% of nearby teammates on pressed decisions), while
## first-time balls up to 14 m were blasted 150-175 deg off facing at 15+ m/s.
const SWING_ARC := deg_to_rad(60.0)
const PUSH_ARC := deg_to_rad(95.0)
const PUSH_REACH := 14.0
const PUSH_SHARE := 0.45
const BACK_ARC := deg_to_rad(135.0)
const BACK_REACH := 5.0


## The share of the leg's swing a ball along `dir` gets: 1 within
## `SWING_ARC` of the hips, 0 past `PUSH_ARC`. `swing_reach`.
static func swing_share(player: SimPlayer, dir: Vector3) -> float:
	var d := SimConsts.horizontal(dir)
	if d.length_squared() < 1e-6:
		return 1.0
	return 1.0 - smoothstep(SWING_ARC, PUSH_ARC, player.heading_dir().angle_to(d))


## The longest ball this player can strike along `dir`, given that he could hit
## it `full_range` metres out in front of himself. With `swing_reach`, read on
## the hips a wind-up of `seconds` turns him to (`faced_line`), and no further
## across them than the push.
static func strike_range(player: SimPlayer, dir: Vector3, full_range: float, seconds := 0.0) -> float:
	if not swing_reach:
		return full_range * strike_scale(player, dir)
	var line := faced_line(player, dir, seconds)
	var flat := SimConsts.horizontal(line)
	var ang := player.heading_dir().angle_to(flat) if flat.length_squared() >= 1e-6 else 0.0
	var arc_cap: float
	if ang <= PUSH_ARC:
		arc_cap = lerpf(minf(PUSH_REACH, full_range), full_range, 1.0 - smoothstep(SWING_ARC, PUSH_ARC, ang))
	else:
		arc_cap = lerpf(minf(PUSH_REACH, full_range), minf(BACK_REACH, full_range), smoothstep(PUSH_ARC, BACK_ARC, ang))
	return minf(full_range * _body_scale(player, line), arc_cap)


## Experiment switch: the aim error a moment adds is length as well as line.
## `perturb` tilts the launch by `ELEVATION_SHARE` of the aim error, and a ball
## in the air comes down where its launch angle sends it. `long_sigma` is the
## bench's strike -- a man set, standing, facing it, nobody on him -- so the
## length it has is his weight and that calm angle; what the moment adds to
## his aim (a ball met first time, the press, his body across it) was priced
## across the line only. On the bench (`./run.sh strike`) a long ball met
## first time off a firm pass square across him rolled 10.8 and 12.1 m long of
## 30 and 40 m, hung onto its man 9.4 and 10.1, and came up 3 to 6 m short of
## its aim, against 8.0 and 9.2 said, hung 7.0 and 8.0. On since 2026-12-07;
## The aim error of a strike by a man set and unhurried: standing, fresh,
## facing it on his foot, nobody on him. `aim_sigma` less everything the
## moment adds, and what the bench's long sigmas were struck at.
static func calm_sigma(player: SimPlayer, skill: float, distance: float, base: float) -> float:
	return base * lerpf(1.9, 0.38, clampf(skill, 0.0, 1.0)) * (1.0 + 0.012 * maxf(distance - 12.0, 0.0)) \
		* lerpf(1.25, 0.9, player.attrs.composure) * noise_scale


## `sig_long` with the length the aim error past `calm` adds
## (`long_reads_aim`): a ball of `distance` to its aim that touches down
## `down` metres out after `flight` seconds, struck with `sigma` of aim error.
## The launch angle is off by `ELEVATION_SHARE` of it (`elevation`, the
## cross's share of that), and the touchdown moves with the angle as the
## range of a thrown ball does: by its slope, and short either way near
## forty-five degrees. A run-on carries the touchdown's miss to the aim.
static func with_aim_length(sig_long: float, sigma: float, calm: float, distance: float, down: float,
		flight: float, elevation := 1.0) -> float:
	var s := sqrt(maxf(sigma * sigma - calm * calm, 0.0)) * ELEVATION_SHARE * elevation
	if s <= 0.0:
		return sig_long
	var rise := 9.81 * flight * flight / (2.0 * maxf(down, 1.0))
	var slope := 1.0 / maxf(rise, 1e-3) - rise
	var added := distance * sqrt(slope * slope * s * s + 12.0 * s * s * s * s)
	return sqrt(sig_long * sig_long + added * added)


## Pulls an aim point back to a distance the striker can actually reach. What
## comes out is the ball falling short, which is what a hooked clearance off the
## back foot does.
static func clamp_to_reach(player: SimPlayer, from: Vector3, target: Vector3, full_range: float, seconds := 0.0) -> Vector3:
	var line := SimConsts.horizontal(target - from)
	var distance := line.length()
	var reach := strike_range(player, line, full_range, seconds)
	if distance <= reach or distance < 1e-3:
		return target
	var pulled := from + line / distance * reach
	return Vector3(pulled.x, target.y, pulled.z)


## The share of a touch's control that survives being played along `dir`: 1.0
## straight ahead, falling away behind.
##
## The reciprocal of `body_penalty`, and it exists so that a candidate priced
## with this and a touch struck with `aim_sigma` are talking about the same
## thing. A decision layer that scores a turn it cannot execute is the same bug
## as one that scores a nine-metre knock and then plays a four-metre touch.
##
## The name is still the facing's because that is what its one caller is asking
## about; what it refunds is everything the body costs, the foot included, which
## is what `aim_sigma` charges.
static func facing_control(player: SimPlayer, dir: Vector3) -> float:
	return 1.0 / body_penalty(player, dir)


## Multiplicative weight error on a struck ball.
static func weight_sigma(player: SimPlayer, skill: float) -> float:
	return lerpf(0.19, 0.055, clampf((skill + player.attrs.technique) * 0.5, 0.0, 1.0)) * noise_scale


## The base aim error of each strike, in one place, because the model and the
## strike have to read the same number or `execution_accuracy` is describing a
## ball nobody hits. They did not: the lofted model used 0.085 and the lofted
## strike 0.07, and nothing could see it.
##
## The two air numbers still differ, and now on purpose. `./run.sh strike` rolls
## the real ball against the integrator and says the *model* is right on the
## sideways axis — 4.19 m said against 4.52 m at thirty metres — because a ball in
## the air lands further out than the yaw at the boot implies: it inherits the
## spread of its own range. `AIR_MODEL_AIM_BASE` is that, and the bench is what
## keeps it honest. If it were pulled down to `AIR_AIM_BASE` for tidiness the one
## axis that works would stop working.
##
## **And it came down anyway, 2026-08-23, because the ball changed under it.**
## `SimBallistics.solve_lofted` now corrects the launch heading for the spin on
## the ball, so the sideways spread a curled ball used to inherit is gone: the
## same bench rows that read 4.19 said against 4.52 rolled now read 5.05 against
## **3.83**, and the model was overstating by about a quarter at every distance on
## both air kinds. 0.085 to 0.066 is that quarter. The lesson is the one in the
## sentence above -- the bench is what keeps it honest -- and it caught this the
## first time it was asked.
const GROUND_AIM_BASE := 0.055
const AIR_AIM_BASE := 0.07
const AIR_MODEL_AIM_BASE := 0.066

## And how much of the elevation error a cross carries, against the same man's
## lofted pass.
##
## **Because the range error it turns into is enormous.** Measured on
## `cross-loaded`, a ten per cent error in the weight of the strike came out as
## **nine metres** of range: trial after trial the ball either dropped nine metres
## short of the aim or sailed nine past it onto the goalkeeper, which is what the
## owner watched -- *the crosses are almost always hit too far or far forward,
## close to the goal, so the attacking players do not really have a chance*
## (2026-08-23). The amplification is physical and stays: a fast, flat ball
## overhit by a tenth crosses heading height a long way later.
##
## What is not physical is charging a winger a generic lofted ball's error on the
## one strike he hits fifty times a day at the same three targets. **And it is
## the elevation and not the weight**: halving the weight error moved the rolled
## range scatter 8.1 m to 6.9 and no further, because a five-degree error in the
## angle a flat ball leaves at is worth more range than a tenth of its speed.
## `perturb` has carried the scale for exactly this since it was written --
## "flat balls are far less sensitive to it than lofted ones" -- and the cross is
## the flattest ball the engine strikes.
const CROSS_ELEVATION_SCALE := 0.5
const ELEVATION_SHARE := 0.75


## The flight time a lofted ball is asked for. A function of the distance alone,
## which is what lets the model work out the angle it leaves the boot at.
##
## There is a floor under it and it is not a taste question: below a certain
## flight time the only way to cover the ground is to strike the ball harder than
## a person can, and the solver will do it. Measured against the integrator, the
## knee where launch speed runs away sits at about 0.2 + 0.045 d.
static func lofted_flight(distance: float) -> float:
	return clampf(0.35 + distance * 0.055, 0.8, 2.4)


## The flight a lofted ball flighted onto its man is asked for
## (`SimTouch.loft_onto`): `lofted_flight`'s own line carried on past its
## ceiling, which is the flight of a ball that touches down at 37 m and no
## further. Held to 2.4 s a ball of 50 m is a drive; `solve_lofted` takes
## three seconds and no more.
static func onto_flight(distance: float) -> float:
	return clampf(0.35 + distance * 0.055, 0.8, 3.0)


## And the flight a *cross* is asked for, which is a shorter one.
##
## A cross is whipped and a lofted pass is clipped: they are the same primitive
## and they are not the same ball. Asked for the lofted flight, a twenty-five
## metre cross hung for **1.73 s** and came down through heading height at 11.8
## m/s, which is a floated ball -- long enough for the goalkeeper to leave his
## line and take it, which is what the owner watched (2026-08-23). Football's is
## about 1.2 s over that distance and it arrives before he gets there.
##
## The floor is the same statement `lofted_flight`'s is: below it the only way to
## cover the ground is to strike the ball harder than a person can. Measured
## against the integrator at the arrival height a cross is solved for, a 25 m ball
## at 1.25 s leaves the boot at 24 m/s and a 40 m one at 1.7 s at 31 -- a
## full-blooded strike and no more, which is what this ball is.
static func cross_flight(distance: float) -> float:
	return clampf(0.30 + distance * 0.038, 0.7, 1.7)


## And the other end of it: the ball hung up rather than whipped in.
##
## A cross has two flights and the engine had one. The whipped one above beats
## the goalkeeper to the spot; this one buys a man time to get there, and it is
## the ball that goes over a defender's head onto somebody arriving at the far
## post. Which of them is struck is not a taste -- `SimPassOptions.add_crosses`
## fits the flight to how long the man it is for actually needs, so the ball is
## aimed at where he is going to be in time as well as in space (owner,
## 2026-08-23: *they should be aimed at where team mates are going to end up*).
##
## Higher, because the solver has to keep it in the air longer over the same
## ground. That is where the high cross went and where it comes back from.
static func cross_hang(distance: float) -> float:
	return clampf(0.45 + distance * 0.060, 1.0, 2.5)


## Where a cross of this length sits between the two: 1 whipped, 0 hung.
static func cross_whip_share(distance: float, flight: float) -> float:
	var whipped := cross_flight(distance)
	var hung := cross_hang(distance)
	if hung - whipped < 1e-3:
		return 1.0
	return clampf((hung - flight) / (hung - whipped), 0.0, 1.0)


## The height a cross is aimed to arrive at, and the other half of the exemption
## above.
##
## "It is attacked in the air at the point it drops" was the argument, and the
## ball was still solved to arrive at **grass level** on the aim point, which is
## not the same thing: it comes down through a forehead's height several metres
## before it gets there. Measured on the bench once the bench was reading the
## right point — a cross aimed 20, 30 and 40 m is headable **5.3, 4.2 and 3.6 m
## short** of where it was aimed, every time, which puts it behind a man attacking
## the near post rather than on him. That is `docs/THE_FOOTBALL.md` 29 in one
## number, and it is why a headed attempt is struck from a median of 13 m.
##
## Solved rather than fudged: the aim keeps its point and gains a height, and
## `SimBallistics.solve_lofted` already takes the target height and already
## insists the ball be falling when it reaches it. `SimAerial.HEADER_FROM` is 1.75
## m, so a ball arriving here is one a man can actually head.
const CROSS_ARRIVE := 1.9


## The spread of where a struck ball finishes, along its own line.
##
## This was `weight_sigma * distance` — a linear map from a weight error to a
## range error — and range is not linear in the strike. A ball in the air carries
## `v^2 sin(2t)/g` and a ball on the grass decays as `v^2/2a`, so a weight factor
## `w` moves the finishing point by `w^2`. It is the same square the `arrival_pace`
## note records for the pace at the far end, in the other axis, and it was missed
## in the same place twice.
##
## Rolled against the integrator by `./run.sh strike`, 300 strikes a row, the old
## term was out by three on the floor and by four in the air:
##
##     lofted 20 m   said 2.12 m   rolled 10.22 m
##     lofted 30 m   said 3.18 m   rolled 14.12 m
##     lofted 40 m   said 4.24 m   rolled 17.28 m
##
## on the axis a ball in the air fails on, while the sideways axis was right the
## whole time. That is why no aggregate ever showed it: the two errors are in
## different directions and a single `struck` is their product.
##
## **`AIR_RANGE_SPREAD` is measured, not derived, and that is deliberate.** The
## first version of this was a closed form — the square law plus the launch angle
## the ball leaves at, `dR/R = 2 dt / tan(2t)` — and it reproduced the total at
## thirty and forty metres. It was still wrong: cutting the elevation error to a
## third moved the real ball by 7% where the formula said 60%, so the split was
## wrong even though the sum was right. Drag, the solver and the `vel.y` floor all
## live in that number and no closed form survived its own check. The bench is the
## authority, and re-running it is what says whether this is still true after
## anything in `perturb` moves.
static func long_sigma(player: SimPlayer, skill: float, distance: float, axis: int,
		whip := 1.0) -> float:
	# The floor's spread is measured, not the square law's 2.0 it used to be.
	# The square law prices the ball's roll to rest, and a pass is not measured
	# there: it finishes where it has decayed to its arrival pace, and the
	# excess of an overhit ball is shed in the slowest part of the decay -- on a
	# driven ball, in the skim, where there is almost no friction to shed it
	# with. `DRIVE_BACKSPIN` going 0.2 to 0.5 gave the skim its bite back and
	# tightened the ball itself (22 m: 8.0 m long down to 6.5); re-rolled at 8,
	# 14, 22 and 30 m the implied scale is 3.1, 2.3, 2.6 and 2.1 times the
	# weight error, and a flat number in the middle is again closer than any
	# shape. Before the pair of fixes the decision layer was told a 25 m ball
	# in behind lands inside tolerance at nearly three times its real rate,
	# which is the giveaway the owner watched.
	var scale := GROUND_RANGE_SPREAD
	# And in the air it does not grow with the length of the ball the way a
	# straight line says. Measured on `./run.sh strike`, the lofted pass rolls
	# **6.1, 8.5 and 9.0 m** long at 20, 30 and 40 m, where a line through the
	# first of those puts 12 at forty: drag limits how far an overhit long ball
	# actually travels, and the model was charging a 42 m switch a quarter more
	# scatter than the ball has. It then told the decision layer the ball lands
	# inside its tolerance 39% of the time while the ball managed 52%, which is
	# the difference between a switch being on the list and being on it at zero.
	#
	# One knee for both air axes and a scale each, fitted to the six bench rows.
	var reach := distance / (1.0 + distance / AIR_RANGE_KNEE) if axis != LONG_GROUND else distance
	match axis:
		LONG_AIR:
			scale = AIR_RANGE_SPREAD
		LONG_AIR_CROSS:
			# And a cross is charged by how flat it is. The whipped ball's spread
			# is the one the bench measured after `cross_flight` landed; a hung
			# one is the ball that was there before it and scatters like the
			# lofted pass it flies like. Flat by default, so every caller that
			# does not know the flight asks about the ball the bench rolls.
			scale = lerpf(CROSS_HANG_SPREAD, CROSS_RANGE_SPREAD, clampf(whip, 0.0, 1.0))
		LONG_AIR_ONTO:
			scale = ONTO_RANGE_SPREAD
	return scale * weight_sigma(player, skill) * reach


## How many times his weight error a ball in the air finishes off its mark by.
##
## Two numbers since `LOFT_RUNON_SHARE`, because the two balls finish
## differently. The lofted pass is aimed to sit down at its man, so the hops
## that used to amplify a weight error into rest-position scatter are spent
## short of him: re-rolled on the bench after the change, 2.6, 2.9 and 1.9
## times the weight error at twenty, thirty and forty metres, and a flat
## number in the middle is again closer than any shape.
##
## **The cross was 4.4 and is 2.3, because the bench was reading the wrong point
## of its flight.** `tools/strike_bench.gd` took an air ball's finish to be where
## it stops, which is right for the lofted pass and wrong for the one ball that is
## attacked before it ever gets there: it was charging the cross with 10.4, 13.0
## and 16.0 m of scatter measured at rest, tens of metres past the far post. Read
## where a cross is actually met -- coming down through heading height, which is
## what `CROSS_ARRIVE` now solves for -- the same strike rolls **5.8, 6.5 and
## 7.7 m**, or 2.8, 2.1 and 1.9 times the weight error, and a flat 2.3 is again
## closer than any shape.
##
## This is the two models being made to share one again rather than a softening:
## at 4.4 the decision layer was told a thirty-metre cross lands inside its
## tolerance 36% of the time when the ball manages 69%, so it turned down crosses
## it could hit. `docs/THE_FOOTBALL.md` 29.
## Where the air's range error stops growing with the length of the ball, in
## metres. See `long_sigma`: the three scales below are all measured against it,
## so moving it means re-reading the bench.
##
## The scales are the strike of a fresh man, set and facing it
## (`calm_sigma`); what a moment adds to his aim is `with_aim_length`'s.
const AIR_RANGE_KNEE := 30.0
const AIR_RANGE_SPREAD := 4.3
## The floor's own, fitted to the same bench. See the note in `long_sigma`.
const GROUND_RANGE_SPREAD := 2.5
## **And the cross's own went 2.3 to 3.2 when the ball was whipped rather than
## floated** (`cross_flight`, 2026-08-23). A flatter, faster ball overhit by the
## same fraction of its weight sails much further before it drops back through
## heading height, and the bench says so: at 20, 30 and 40 m the same strike
## rolled 8.1, 9.5 and 12.2 m against a model still claiming 4.7, 7.0 and 9.3.
## The two models have to share one number or the decision layer is pricing a
## ball nobody hits -- which is the whole reason `./run.sh strike` exists.
const CROSS_RANGE_SPREAD := 4.7
## And what the same ball hung up rather than whipped scatters by, which is what
## the cross measured before it was given a flight of its own.
const CROSS_HANG_SPREAD := 3.4
## And the ball flighted onto its man (`SimTouch.loft_onto`), read where it
## lands: `tools/_loft_bench.gd --onto --strikes 400` rolls 6.7 m along its
## line at 30 m and 8.0 m at 40.
const ONTO_RANGE_SPREAD := 4.2


## Probability that a struck ball actually lands within `tolerance` of where it
## was aimed, given the same error model the execution uses.
##
## The decision layer needs this: without it, a value function happily picks a
## forty-metre ball because the target square looks good, having no idea the
## player cannot hit it. Sharing `aim_sigma` means tuning the error model
## automatically retunes what the engine is willing to attempt.
static func execution_accuracy(ctx: SimContext, player: SimPlayer, skill: float, distance: float, base_sigma: float, tolerance: float, dir: Vector3 = Vector3.ZERO, long_axis: int = LONG_NONE, whip := 1.0) -> float:
	var sigma := aim_sigma(ctx, player, skill, distance, base_sigma, dir)
	var lateral := _within(tolerance, sigma * distance)
	if long_axis == LONG_NONE:
		return lateral
	return lateral * _within(tolerance,
		long_sigma(player, skill, distance, long_axis, whip))


## Whether a ball misses by being the wrong length, and by which law.
##
## Not every ball does, and charging them all alike is what this used to do. A
## ball rolled at a man's feet and overhit by five metres has not missed him -- it
## runs through him on the same line and he takes it moving. What that costs is
## the pace it arrives at, which is real and is priced where it belongs, in
## `arrival_pace` and the through ball's `arriving faster than the man can run`.
##
## A ball aimed at *grass* is the opposite. Nobody is standing on the spot to
## catch a long one, so five metres past is five metres the runner has to make up,
## and the ball in behind fails exactly this way. Same for anything in the air,
## which stops where it lands.
##
## `LONG_GROUND` is the rolling law, `LONG_AIR` the flying ball that finishes
## at its man, and `LONG_AIR_CROSS` the cross, which lands hot on its spot and
## scatters accordingly; `long_sigma` has all three.
const LONG_NONE := 0
const LONG_GROUND := 1
const LONG_AIR := 2
const LONG_AIR_CROSS := 3
const LONG_AIR_ONTO := 4


## Multiplier per unit of `challenge_on` (0 to 2) on every strike's aim error.
const CHALLENGE_AIM := 0.35


## P(|X| < r) for a zero-mean normal, via the usual logistic approximation to
## the normal CDF. Accurate to about one part in a hundred, and far cheaper.
static func _within(r: float, sigma: float) -> float:
	if sigma < 1e-4:
		return 1.0
	return clampf(2.0 / (1.0 + exp(-1.702 * r / sigma)) - 1.0, 0.0, 1.0)


## The flattest a shot meets the goal line at, as the cosine, for the spread.
const ANGLE_SPREAD_MIN := 0.25


## The chance a ball struck from `from` at `aim` with `sigma_rad` of aim error
## (`perturb`'s yaw, and its pitch at `elevation_scale`) crosses the line inside
## the frame. The error at the goal is read along the goal line through the
## angle the shot meets it at; a ball driven into the grass is still on target,
## so only the bar bounds it above. Read as a ratio of two strikes at the same
## aim, which is how the decision prices what a harder strike costs
## (`SimShotOptions.add_shot`). Given the `speed` it leaves the boot at, the
## bar is read through the flight's own curve (`SimBallistics.bar_margin`).
static func on_target(ctx: SimContext, from: Vector3, aim: Vector3, sigma_rad: float,
		elevation_scale: float, speed := 0.0) -> float:
	var d: float = maxf(SimConsts.horizontal_length(aim - from), 1.0)
	# The miss is across the line it was struck on, and the goal line is
	# met at an angle: from out wide the same miss lands further along it.
	var sz: float = maxf(sigma_rad * d, 1e-3) / maxf(absf(aim.x - from.x) / d, ANGLE_SPREAD_MIN)
	var half := ctx.pitch.goal_half_width
	var across := normal_cdf((half - aim.z) / sz) - normal_cdf((-half - aim.z) / sz)
	var under: float
	if speed > 0.0:
		under = normal_cdf(ctx.ballistics.bar_margin(ctx.env, from.y, d, aim.y, ctx.pitch.goal_height, speed)
			/ maxf(sigma_rad * ELEVATION_SHARE * elevation_scale, 1e-4))
	else:
		var sy: float = maxf(sigma_rad * ELEVATION_SHARE * elevation_scale * d, 1e-3)
		under = normal_cdf((ctx.pitch.goal_height - aim.y) / sy)
	return clampf(across * under, 0.0, 1.0)


## The standard normal's distribution function (Abramowitz and Stegun 7.1.26,
## good to 1.5e-7).
static func normal_cdf(x: float) -> float:
	var z := absf(x) / sqrt(2.0)
	var t := 1.0 / (1.0 + 0.3275911 * z)
	var erf := 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t
		- 0.284496736) * t + 0.254829592) * t * exp(-z * z)
	return 0.5 * (1.0 + (erf if x >= 0.0 else -erf))


static func perturb(ctx: SimContext, vel: Vector3, sigma_rad: float, weight_sigma_v: float, elevation_scale: float = 1.0) -> Vector3:
	var yaw: float = ctx.rng.gauss_clamped(0.0, sigma_rad, 2.8)
	var out := vel.rotated(Vector3.UP, yaw)
	if elevation_scale > 0.0:
		# Elevation error tilts the launch in the vertical plane containing the
		# shot. Flat balls are far less sensitive to it than lofted ones.
		var horiz := SimConsts.horizontal(out)
		var hl := horiz.length()
		if hl > 1e-4:
			var axis := horiz.cross(Vector3.UP) / hl
			var pitch_err: float = ctx.rng.gauss_clamped(0.0, sigma_rad * ELEVATION_SHARE * elevation_scale, 2.8)
			out = out.rotated(axis, pitch_err)
	var weight: float = 1.0 + ctx.rng.gauss_clamped(0.0, weight_sigma_v, 2.5)
	return out * clampf(weight, 0.45, 1.7)
