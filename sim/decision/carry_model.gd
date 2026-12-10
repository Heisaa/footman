class_name SimCarryModel
extends RefCounted
## How far a carry goes and how long it takes, the room in front of the man, and whether he keeps the ball.


## The knock a carrier could get away with here, in metres of relative gap,
## given where the touchline is.
##
## The conversion is the point. A dribble touch is struck to leave the ball
## `push` metres clear of a player who keeps running, so the ball's own travel
## over the ground is far greater than `push` -- it has to outrun him first and
## then wait for him. Asking whether there is room for the *gap* rather than for
## the ball is how a carrier ends up knocking it into touch and calling it a
## run in behind.
static func room_ahead(ctx: SimContext, player: SimPlayer, dir: Vector3,
		round_keeper: bool = false) -> float:
	var along: float = maxf(player.vel.dot(dir), 0.0)
	var room := ctx.pitch.run_room(player.pos, dir, 1.0)
	# ...and it ends at the keeper, unless going past him is the act. See
	# `keeper_room`. The limit it returns is the ball's catch-up distance and
	# this inversion is its roll to a stop, which is the longer of the two, so
	# feeding one to the other errs toward the shorter knock -- the right way
	# round for a ball being knocked at a goalkeeper.
	if not round_keeper:
		room = minf(room, keeper_room(ctx, player.pos, dir, player.team, along))
	if is_inf(room):
		return SimDecision.BURST_DISTANCE
	# Undo the overshoot: ball travel is roughly its launch speed squared over
	# twice the rolling deceleration, and the launch speed is the carrier's own
	# pace plus whatever opens the gap.
	#
	# Inverted properly, which it was not. It used to check the full nine-metre
	# knock against the room and, when it did not fit, scale the knock by the
	# ratio `room / travel` -- but travel goes as the *square* of the launch speed
	# and the launch speed has the carrier's own pace already in it, so scaling
	# the gap by that ratio does not make the ball fit the room, it merely makes
	# it a bit less wrong. Worked through: a man running at 6 m/s with 20 m of
	# grass was allowed a 5 m knock, which leaves the ball travelling at 9.5 m/s
	# and rolling 28 m -- eight metres out of play, from a test whose entire job
	# was to stop that.
	#
	# It is the only thing in the engine that puts a carried ball out from the
	# middle of the pitch, and it is why. Measured, the dribble touches that ended
	# in a throw-in or a goal kick were played on average 16.6 m inside the
	# nearest line, at 10.7 m/s -- nowhere near the paint, and far too hard to be
	# an ordinary carry.
	#
	# The launch speed the ball can afford is the one that brings it to rest on
	# the line, `sqrt(2 * decel * room)`; what the knock is worth is whatever is
	# left of that after his own pace, converted back through the relative
	# deceleration the way `carry_room` does it.
	if SimBall.ground_drag:
		# The same two steps on the ball as it rolls: the hardest it can be
		# struck and still stop in the room, and the gap that opens on him.
		var curve := SimBallistics.roll_curve(ctx.env)
		var most := curve.pace_to_stop_in(maxf(room, 0.0))
		if most <= along:
			return 0.0
		return minf(SimDecision.BURST_DISTANCE, curve.gap(most, along))
	var decel: float = maxf(ctx.env.roll_decel, 0.1)
	var delta: float = sqrt(2.0 * decel * maxf(room, 0.0)) - along
	if delta <= 0.0:
		return 0.0  # Running this fast, the ball is out of play before he is.
	return minf(SimDecision.BURST_DISTANCE, delta * delta / (2.0 * decel))


## How far a carried ball may travel this way before the goalkeeper is the man
## who ends it.
##
## The room tests below measure to the paint, and the paint is the wrong end of
## a run at goal. A ball knocked that way comes to rest in the keeper's hands
## twenty metres before it reaches the line, and every metre between him and the
## line is grass the touch may not spend. Nothing else in the engine said so:
## `carry_room` and `room_ahead` both invert the ball's travel against
## `SimPitch.run_room`, and `close_control` shrinks the touch by where the ball
## is *now*, which on a run from thirty metres is nowhere near where this one
## ends up.
##
## Measured before it existed, `./run.sh scenario --only 1v1-clear --trace 1`:
## seed 4001 is a single 6.4 m knock from thirty metres out, the ball runs 24 m
## untouched, and the keeper collects it at 2.6 s -- the carrier's only touch of
## the whole situation. The row read `touch` 3.4 and `gap s` 2.84 where a carry
## that keeps the ball is under half a second (`docs/THE_FOOTBALL.md` 39).
##
## A hard test rather than a priced one, which is the right shape here: this is
## a line he is running *at*, not one he is running beside (`docs/INVARIANTS.md`,
## "a hard room test is the wrong shape for a line you are running beside").
##
## The race is between the keeper and the carrier for the ball's own resting
## place, and it is linear. The carrier meets it at `L / along` -- the carry is
## his and he has been running onto it the whole way. The keeper needs
## `a / vk + reaction`, where `a` is how far he stands along the touch. Setting
## the two equal gives `L = (a / vk + reaction) / (1 / along + 1 / vk)`, and no
## square roots: the ball may run as far as the last metre the keeper cannot
## beat him to.
##
## **Only inside his own penalty area**, which is the whole of what keeps this
## from banning the forward carry. A ball coming to rest thirty metres from goal
## is not a keeper's ball -- he has no hands out there and does not leave his
## line for it -- so the limit is never shorter than the distance to the edge of
## his area. What the rule bites on is the touch that would put the ball *past*
## that edge, unattended, with him waiting for it. A carry that never reaches
## the box is untouched by it, and so is a walking carrier: at low `along` the
## race is his by a distance.
##
## His offset from the line of the touch is charged as time rather than as
## distance -- the seconds it costs him to come across. A ball down the wing has
## him a long way off it, the limit goes out with him, and the winger carries as
## before.
## How far past the edge of his area to look when the pitch itself sets no
## bound, and how many halvings the race is solved in. Four puts the answer
## inside a metre over a sixteen-metre span, which is finer than the touch it
## sizes.
const KEEPER_RACE_SPAN := 16.0
const KEEPER_RACE_STEPS := 4


static func keeper_room(ctx: SimContext, from: Vector3, dir: Vector3, team: int, along: float) -> float:
	var keeper: SimPlayer = ctx.teams[SimConsts.other_team(team)].keeper()
	if keeper == null or not keeper.on_pitch or along <= 0.01:
		return INF
	var d := SimConsts.horizontal(dir)
	if d.length() < 1e-4:
		return INF
	d = d.normalized()
	# Where the touch first enters the area his hands work in. Outside it the
	# ball is nobody's in particular, and this says nothing about it.
	#
	# **Both bounds of the area, and the width one is not decoration.** Tested on
	# the depth alone -- which is what this was -- a ball carried up the touchline
	# thirty metres from the middle is "inside the box" the moment it passes the
	# eighteen-yard line, and the race below then cut a winger's knock up the line
	# from seven metres to under five, which is under the size that makes it a
	# foot race, so `SimCarryOptions.add_dribbles` stopped offering the take-on at all. A ball at
	# rest on the touchline is not a goalkeeper's whatever its x.
	var attack: float = ctx.pitch.attack_dir(team)
	var edge_x: float = ctx.pitch.target_goal(team).x - attack * ctx.pitch.penalty_depth
	var toward: float = d.x * attack
	if toward < 1e-4:
		return INF  # Not going his way at all.
	var box_entry: float = maxf((edge_x - from.x) / d.x, 0.0)
	# ...and the stretch of the touch that is between the two edges of the area,
	# which for a ball going straight down the line is nothing at all.
	var half_w: float = ctx.pitch.penalty_half_width
	if absf(d.z) > 1e-4:
		var t_a: float = (half_w - from.z) / d.z
		var t_b: float = (-half_w - from.z) / d.z
		var enter: float = minf(t_a, t_b)
		var leave: float = maxf(t_a, t_b)
		if leave <= box_entry:
			return INF  # Out of the area's width before it is deep enough.
		box_entry = maxf(box_entry, enter)
	elif absf(from.z) > half_w:
		return INF  # Straight down a line the area never reaches.
	var to_him := SimConsts.horizontal(keeper.pos - from)
	if to_him.dot(d) <= 0.0:
		return INF  # Behind the touch; not his ball.
	# The furthest along this line the ball can come to rest with the carrier
	# still beating him to it, solved against `SimValueField.time_to_arrive`
	# rather than in closed form.
	#
	# A closed form cannot see the keeper's *velocity*, and a keeper who has
	# already set off is the whole case this exists for: measured on `1v1-clear`,
	# a knock that the standing-keeper arithmetic said was won by three metres
	# was collected by an onrushing one. `time_to_arrive` charges him for the
	# momentum he has and the momentum he has to shed, which is the same function
	# every other race in the engine is settled by.
	var lo := box_entry
	var edge := ctx.pitch.run_room(from, d, SimDecision.LINE_MARGIN)
	var hi: float = maxf(edge, box_entry) if not is_inf(edge) else box_entry + KEEPER_RACE_SPAN
	hi = minf(hi, box_entry + KEEPER_RACE_SPAN)
	for _i in KEEPER_RACE_STEPS:
		var mid: float = (lo + hi) * 0.5
		var at := from + d * mid
		if SimValueField.time_to_arrive(keeper, at, keeper.reaction) > mid / along:
			lo = mid
		else:
			hi = mid
	return maxf(lo, box_entry)


## How big a touch this direction has room for, capped at `wanted`.
##
## Nothing else in the engine can see this. Every candidate point is clamped back
## inside the touchline before it is scored, so a touch played *along* the line
## and one played *over* it come back with the same expected threat, the same
## pitch control and the same everything else -- and the ball goes out. Measured
## on one seed, 19 of the 24 balls that went out of play in ten minutes were put
## there by a dribble, 11 of them carried over the goal line the carrier was
## running at.
##
## The distance to price it against is not where the touch puts the ball relative
## to the carrier: the ball is struck to be `ahead` metres clear of a man who
## keeps running, so in the world frame it travels much further. `carry_travel`
## is the figure, and this is that inversion.
##
## It used to charge the ball only as far as the point where it has slowed to his
## pace, on the reasoning that the carrier catches it there so it never gets to
## stop. He does not catch it there. That is the moment he *starts* closing, with
## the gap still open and the ball still doing his own speed; he reaches it most
## of the way to where it would have stopped anyway. At a sprint the two figures
## are 16 metres and 25, and the ten metres in between is where the ball crosses
## the line -- measured before this, carries that went out were struck 16.8 m
## inside the nearest line at 11.2 m/s, which passes a 16 m test and rolls 26.
##
## Nothing in between could have caught it either. The ball is beyond his reach
## for that whole stretch, so there is no second touch to shorten it with: the
## decision that put it there is the only one that could have known.
static func carry_room(ctx: SimContext, player: SimPlayer, dir: Vector3, wanted: float) -> float:
	var along: float = maxf(player.vel.dot(dir), 0.0)
	var allowed := wanted
	# The line is a hard end: past it the ball is out, so the touch shrinks to
	# fit and a direction with no room at all is not a direction.
	var room := ctx.pitch.run_room(ctx.ball.ground_pos(), dir, SimDecision.LINE_MARGIN)
	if not is_inf(room):
		allowed = minf(allowed, carry_push_for(ctx, player, dir, maxf(room, 0.0)))
	# The keeper's ground is not that kind of end. He owns the grass a long
	# knock would run to and he does not stop a man taking a one-metre touch in
	# front of him, so this shortens the touch and never removes the direction.
	#
	# Floored for a specific reason. `SimCarryOptions.add_dribbles` drops a probe whose horizon
	# is under `DRIBBLE_AHEAD_FLOOR`, and unfloored this drove the forward probe
	# under it everywhere inside about sixteen metres -- so a man through on goal
	# had no goal-ward carry on his list at all and nothing to do but strike it
	# from wherever he happened to be. Measured on `./run.sh box`, the `carry`
	# column was empty in every row of the eleven- and seven-metre blocks. The
	# owner watched the same thing from the stand and called it shooting from too
	# far out.
	var his := keeper_room(ctx, ctx.ball.ground_pos(), dir, player.team, along)
	if not is_inf(his):
		allowed = minf(allowed, maxf(carry_push_for(ctx, player, dir, maxf(his, 0.0)),
			SimTouch.DRIBBLE_AHEAD_FLOOR))
	return minf(wanted, allowed)


## The same question for a settling touch, which does not carry his pace at all:
## `SimTouch.settle` strikes it to travel `ahead` over the grass, so the room test
## is the plain one. Asking `carry_room` -- which assumes a moving frame -- refused
## a sprinting player a forward settle he could comfortably make.
static func settle_room(ctx: SimContext, player: SimPlayer, dir: Vector3, wanted: float) -> float:
	var room := ctx.pitch.run_room(ctx.ball.ground_pos(), dir, SimDecision.LINE_MARGIN)
	return wanted if is_inf(room) else minf(wanted, maxf(room, 0.0))


## How far in front of himself a carrier puts the ball, in seconds of his own
## running. `SimTouch.dribble` has claimed since it was written that the touch is
## "matched to stride", and nothing in it ever was: the size came off the room and
## the score and never once off the speed of the man playing it.
##
## Measured on seed 7, that is the whole of the complaint that the ball gets away
## from them. A carry pushed it 2.3 m in front while the carrier was travelling at
## about 2.9 m/s -- the ball leaves his foot at 5.3 -- so a jogging player struck
## every touch as though he were sprinting onto it, and then had to sprint onto
## it. A footballer's touch is about half a second of his own running ahead, and
## that is a *rate*: it is what makes a man at full pace push it four metres and
## the same man shifting it inside his own body length keep it under his sole,
## from one rule rather than two.
##
## It bootstraps rather than locking, which is the thing to watch. A standing
## player gets the floor, the floor is enough of a gap for `SimMovement` to pace
## him at it, and the touch after that is bigger because he is quicker. That is
## also how a footballer starts a run.
const TOUCH_SECONDS := 0.55


## How big a touch this direction is worth at the pace he is going.
##
## His speed *along the touch*, not his speed: a man running at eight metres a
## second who shifts it square across himself has none of that pace going where
## the ball is going, and the touch that comes back is the short one it should
## be. Turning and carrying on are told apart by the geometry, with nothing
## authored about either.
static func stride_room(player: SimPlayer, dir: Vector3, seconds: float = TOUCH_SECONDS) -> float:
	var along: float = maxf(player.vel.x * dir.x + player.vel.z * dir.z, 0.0)
	return maxf(along * seconds, SimTouch.DRIBBLE_AHEAD_FLOOR)


## The same measure for a run he starts now: the ground his legs cover in
## `seconds` from the pace he has, accelerating under the body's own law,
## floored like `stride_room`. The knock past a man is sized by this, because
## the man running onto it is not the man who struck it.
static func stride_run(player: SimPlayer, dir: Vector3, seconds: float) -> float:
	var along: float = maxf(player.vel.x * dir.x + player.vel.z * dir.z, 0.0)
	return maxf(SimValueField.ground_in(along, player.max_speed(), player.max_accel(), seconds),
		SimTouch.DRIBBLE_AHEAD_FLOOR)


## Shrinks an intended touch by how close to goal it is being played.
##
## A knock four metres in front of you is a way of covering ground, and inside
## the penalty area there is no ground left to cover -- the ball has to stay
## somewhere it can be struck. A carrier who arrives in the box and pushes it
## another four metres has given the keeper the ball and himself no shot, which
## is the shape of every attack that gets that far and produces nothing.
##
## Nothing else in the engine shortens it. `carry_room` charges the touch for the
## grass it needs, and a man running *across* the six-yard box has all the grass
## in the world by that test while knocking the ball past the near post; the
## value function scores the point the ball ends up at, and four metres closer to
## goal always scores better. Neither can see that the act itself is the wrong
## one this close in.
##
## Applied to the long knock past a challenger as well, where it has a second
## effect worth naming: shortened below the size that made it a foot race, the
## burst fails its own gate in `SimCarryOptions.add_dribbles` and is not offered at all. That is
## the intention. Knocking it nine metres past a man and running is football at
## twenty metres from goal and is a ball given to the keeper at eight.
static func close_control(ctx: SimContext, player: SimPlayer, wanted: float) -> float:
	var goal := ctx.pitch.target_goal(player.team)
	var d := SimConsts.horizontal_length(goal - ctx.ball.pos)
	var t: float = clampf((d - SimDecision.CLOSE_CONTROL_NEAR) / (SimDecision.CLOSE_CONTROL_FAR - SimDecision.CLOSE_CONTROL_NEAR), 0.0, 1.0)
	return minf(wanted, lerpf(SimDecision.CLOSE_CONTROL_TOUCH, wanted, t))


## The ground a carry of this size covers before the carrier gets to it.
##
## Two stages, and leaving out the second is what let carries run off the pitch.
## The ball beats him by `delta` and that decays at the rolling rate, so after
## `delta / decel` seconds it is down to his pace with the gap fully open at
## `ahead` -- and he has closed nothing. Only then does he start gaining, and
## closing `ahead` metres on a ball that is still rolling takes as long again.
## The two stages come to `2 * along * delta / decel`, which at a sprint is 25 m
## against the 16 the first stage alone reports.
##
## Floored at `ahead`, which is the standing case: no pace to add, so the ball
## goes exactly as far as the touch was struck to send it. That is the sprint's
## arithmetic; the man accelerates, and `_meet_ball` is the model.
static func carry_travel(ctx: SimContext, player: SimPlayer, dir: Vector3, ahead: float) -> float:
	return maxf(ahead, _meet_ball(ctx, player, dir, ahead).x)


## Where and when a carrier meets the ball he has pushed `ahead` clear, as
## `(travel, seconds)` measured from the ball.
##
## The ball leaves at his pace plus `delta` and slows at the roll; he runs on
## under the body's own law, accelerating from the pace he has
## (`SimValueField.ground_in`). The meeting is the first moment he has covered
## as much ground as the ball. At a sprint there is nothing left to accelerate
## with and this is the closed form the engine had, `2 * along * delta /
## decel`, to the last decimal. At a jog it is not: read off his standing pace,
## a man at 3.5 m/s who pushed it six metres clear was modelled running fifteen
## metres for 4.2 s to reach it, when his legs have him on it in about two --
## and every term that prices the end of a knock (who owns that grass, whose
## leg is in the lane) was charged for the longer journey. Measured with the
## knock forced, it was priced 0.18 and kept 68%.
##
## If the ball stops before he catches it, the meeting is where it stops, when
## he gets there.
static func _meet_ball(ctx: SimContext, player: SimPlayer, dir: Vector3, ahead: float) -> Vector2:
	var along: float = maxf(player.vel.dot(dir), 0.0)
	var decel: float = maxf(ctx.env.roll_decel, 0.1)
	# The same `delta` the strike uses, off the same function, or this is a model
	# of `SimTouch.dribble` that `SimTouch.dribble` does not obey.
	var delta: float = SimTouch.knock_delta(ctx, SimTouch.dribble_opening(ctx, player, dir, ahead), along)
	var launch: float = along + delta
	# The ball as it rolls, with the air on it (`SimBall.ground_drag`): where
	# it is on its curve, read wherever the closed form below was.
	var curve: SimBallistics.RollCurve = SimBallistics.roll_curve(ctx.env) if SimBall.ground_drag else null
	var u: float = curve.at(launch) if curve != null else 0.0
	var stop_t: float = curve.time_from(u) if curve != null else launch / decel
	var stop_d: float = curve.range_from(u) if curve != null else launch * launch / (2.0 * decel)
	var vmax: float = maxf(player.max_speed(), 1.0)
	var a0: float = maxf(player.max_accel(), 0.5)
	if delta <= 1e-3 or stop_t <= 1e-3:
		return Vector2(0.0, 0.0)
	# f(t) is his ground less the ball's: zero at the strike, falling at
	# `-delta`, and rising again as the ball slows. The first root is the
	# meeting; none before the ball stops means he walks up to it.
	var lo: float = 0.02
	var hi: float = stop_t
	if _ground_gap(along, vmax, a0, launch, decel, hi, curve, u) < 0.0:
		return Vector2(stop_d, maxf(stop_t, SimValueField.arrive_time(stop_d, along, vmax, a0)))
	for _i in 24:
		var mid: float = 0.5 * (lo + hi)
		if _ground_gap(along, vmax, a0, launch, decel, mid, curve, u) < 0.0:
			lo = mid
		else:
			hi = mid
	if curve != null:
		return Vector2(curve.run(u, hi), hi)
	return Vector2(launch * hi - 0.5 * decel * hi * hi, hi)


static func _ground_gap(along: float, vmax: float, a0: float, launch: float, decel: float, t: float,
		curve: SimBallistics.RollCurve = null, u: float = 0.0) -> float:
	if curve != null:
		return SimValueField.ground_in(along, vmax, a0, t) - curve.run(u, t)
	return SimValueField.ground_in(along, vmax, a0, t) - (launch * t - 0.5 * decel * t * t)


## The knock, in metres of *gap*, that sends the ball `travel` metres over the
## grass. `carry_travel` read backwards, and the same inversion `carry_room`
## does inline.
##
## It exists because the two frames are not interchangeable and the burst's own
## size gate was written in the wrong one. A knock is specified as a gap between
## the ball and a man who keeps running; everything it has to clear -- a
## defender, a touchline, a goalkeeper -- is a distance over the grass; and at
## any real running pace the second is three or four times the first.
static func carry_push_for(ctx: SimContext, player: SimPlayer, dir: Vector3, travel: float) -> float:
	# `carry_travel` has no closed inverse now that the man accelerates, and it
	# is monotone in the push, so the largest push whose ball he meets inside
	# `travel` is found by halving. Twenty steps on forty metres is a centimetre.
	travel = maxf(travel, 0.0)
	var lo := 0.0
	var hi := 40.0
	if carry_travel(ctx, player, dir, hi) <= travel:
		return hi
	for _i in 20:
		var mid: float = 0.5 * (lo + hi)
		if carry_travel(ctx, player, dir, mid) <= travel:
			lo = mid
		else:
			hi = mid
	return lo


## Where the ball is when the carrier plays it again, which for every touch but
## the burst is a long way short of `carry_travel`.
##
## `carry_travel` answers "where would the ball be if he never touched it again".
## That is the *burst's* question -- not re-touching is what makes a burst a
## burst -- and it was being used as the horizon for the ordinary carry too,
## which is re-taken the moment his cooldown lapses and the ball is inside
## `CONTROL_RANGE`.
##
## The two had never been run against each other, which is `docs/INVARIANTS.md`'s
## own trap: a function whose name is a claim about another function is unchecked
## until something runs both. Run: `carry_travel` claims 11 m for a 1.08 m touch
## at a sprint and 4.3 m at the mean speed of a match, and `./run.sh diagnose` --
## counting the ball's own position at consecutive dribble touches in that same
## match -- reports **0.55 m** between them, longest 0.78. Eight to twenty times
## out, and it was the point every carry probe was scored at.
##
## Near goal that is the whole of "he shoots from too far out" (owner, watching
## the one-on-one). The probe sat past the goal line, so `in_play_odds` charged
## an unpressured striker for putting the ball out and `control_at_time` handed
## the grass to the keeper: a four-metre touch with nobody within twenty metres
## came back at `success` 0.28, nothing could beat the shot, and the shot was
## taken from wherever he happened to be standing.
##
## The gap opens to `ahead` and comes back, and he plays it at the first moment
## his cooldown has lapsed *and* the ball is within his reach. A touch smaller
## than his reach never leaves it, so that is simply the cooldown. Capped at
## `carry_travel`, which is the same journey with nobody interrupting it.
static func touch_travel(ctx: SimContext, player: SimPlayer, dir: Vector3, ahead: float) -> float:
	var along: float = maxf(player.vel.dot(dir), 0.0)
	var decel: float = maxf(ctx.env.roll_decel, 0.1)
	# Off the same opening the strike uses, so the two cannot disagree.
	var opening: float = SimTouch.dribble_opening(ctx, player, dir, ahead)
	if SimBall.ground_drag:
		return _touch_travel_rolled(ctx, player, along, opening, ahead)
	var delta: float = sqrt(2.0 * decel * opening)
	var peak: float = delta / decel
	var wait: float = player.touch_cooldown_length()
	if ahead > SimConsts.CONTROL_RANGE:
		# It is out of his reach between these two moments, so if the cooldown
		# lapses inside that window he waits for it to come back.
		#
		# Measured against the *total* gap and not against the opening, which is
		# the whole of it. The ball a carrier plays is not at his feet -- it lies
		# most of a metre in front, right at the edge of `CONTROL_RANGE` -- so a
		# touch that opens only a few centimetres still puts it beyond his reach,
		# and he cannot play it again until friction has brought the whole gap
		# back inside. Asked about the opening alone this said a man at nine
		# metres a second would meet his ball 2.6 m on; the ball ran **seven
		# metres** into the keeper's hands, and `keeper_room` and
		# `control_at_time` were both being handed the short answer
		# (`docs/THE_FOOTBALL.md` 48).
		var span: float = sqrt(2.0 * decel * (ahead - SimConsts.CONTROL_RANGE)) / decel
		if wait > peak - span:
			wait = maxf(wait, peak + span)
	# The ball has stopped by then whatever happens, and cannot travel further
	# than its own roll.
	var launch: float = along + delta
	var t: float = minf(wait, launch / decel)
	return clampf(launch * t - 0.5 * decel * t * t, 0.0, launch * launch / (2.0 * decel))


## `touch_travel` on the ball as it rolls (`SimBallistics.roll_curve`). The
## same moments, read off the curve where the constant's parabola gave them
## in closed form: the gap is `ahead - opening` at the touch, opens to `ahead`
## as the ball slows to his pace and closes again, and between leaving his
## reach and coming back into it he cannot play it.
static func _touch_travel_rolled(ctx: SimContext, player: SimPlayer, along: float, opening: float,
		ahead: float) -> float:
	var curve := SimBallistics.roll_curve(ctx.env)
	var launch: float = curve.launch_for_gap(opening, along)
	var u: float = curve.at(launch)
	var wait: float = player.touch_cooldown_length()
	if ahead > SimConsts.CONTROL_RANGE:
		var peak: float = (curve.at(along) - u) * SimConsts.DT
		# How much of the opening takes it out of his reach; none, if the
		# ball lay beyond it already.
		var need: float = SimConsts.CONTROL_RANGE - (ahead - opening)
		var out: float = _gap_time(curve, u, along, need, 0.0, peak, true) if need > 0.0 else 0.0
		if wait > out:
			wait = maxf(wait, _gap_time(curve, u, along, need, peak, peak + GAP_BACK_SPAN, false))
	var t: float = minf(wait, curve.time_from(u))
	return clampf(curve.run(u, t), 0.0, curve.range_from(u))


## How long after the gap's peak to look for the ball coming back into reach.
const GAP_BACK_SPAN := 12.0


## When the ground a ball at `u` on its curve has gained on a man holding
## `along` is `need`, between `lo` and `hi` seconds on, by halving: on the way
## out (`rising`) or on the way back.
static func _gap_time(curve: SimBallistics.RollCurve, u: float, along: float, need: float,
		lo: float, hi: float, rising: bool) -> float:
	for _i in 20:
		var mid: float = 0.5 * (lo + hi)
		if (curve.run(u, mid) - along * mid < need) == rising:
			lo = mid
		else:
			hi = mid
	return 0.5 * (lo + hi)


## How long that takes -- the other half of `carry_travel`, and the half the
## engine kept implicit.
##
## A knock has a duration and it is not small. Nine metres in front of a man at
## 7.9 m/s puts the ball 43 m down the pitch and him on it five and a half
## seconds later, which is longer than most passing moves. Anything that prices
## the end of a carry -- who owns that grass, what it is worth by the time he
## gets there -- is answering a question about a board five seconds from now, and
## has to be told so.
##
## Read off the runner, not off the ball. The ball rolls further than this and
## stops later; the contest is where he meets it. `_meet_ball` is the model.
static func carry_time(ctx: SimContext, player: SimPlayer, dir: Vector3, ahead: float) -> float:
	return _meet_ball(ctx, player, dir, ahead).y


## Probability this carry leaves the ball on the field of play.
##
## The room test above is a hard floor -- it stops a carrier walking the ball
## over a line he is running straight at -- and a hard floor is the wrong shape
## for the rest of the problem. A winger carrying it up the touchline has all
## the grass in the world along his direction and none at all beside it, so no
## test of the direction can fault the touch; what puts it out is the aim error,
## and the only honest answer is that his touch up the line is a riskier act than
## the same touch played infield. Priced, not forbidden: the softmax then turns
## him inside on its own, which is the behaviour that was wanted.
##
## Shortening the touch instead, which was the first attempt, does not help and
## may well hurt: he stays beside the line for longer and takes more touches
## there, each with its own chance of the same mistake. The measurement that
## rejected it was a single seed and too noisy to put a number on, but the
## mechanism is plain enough, and pricing the option is the engine's idiom
## anyway.
##
## Both channels of the execution model count. The yaw error opens sideways with
## distance; the weight error stretches or shortens the travel, which only
## matters for a line the touch is heading at. Sharing them with `SimTouch`
## means tuning the error model retunes what the engine is willing to try.
## `commits` is whether this is a touch he runs to the end of. The burst is the
## one that is -- not re-touching is the act -- so its ball really does travel
## the whole of `carry_travel`. Every other carry is re-taken while the ball is
## still nowhere near stopping, and asking this term about the longer journey
## charged an ordinary touch for a line the ball was never going to reach.
## Measured at eleven metres from goal with nobody recovering, that alone was
## the difference between `success` 0.19 and a carry a striker would actually
## play. See `touch_travel`.
static func in_play_odds(ctx: SimContext, player: SimPlayer, dir: Vector3, ahead: float,
		commits: bool = false) -> float:
	var travel: float = carry_travel(ctx, player, dir, ahead) if commits \
		else touch_travel(ctx, player, dir, ahead)
	if travel < 0.1:
		return 1.0
	var yaw := SimStrikeModel.aim_sigma(ctx, player, player.attrs.dribbling, ahead, SimTouch.DRIBBLE_AIM_BASE, dir)
	# Travel goes as the square of the launch speed, so a relative error in how
	# firmly it is struck arrives roughly doubled in how far it runs.
	var stretch: float = 2.0 * SimStrikeModel.weight_sigma(player, player.attrs.dribbling) * 1.25
	var ball := ctx.ball.ground_pos()
	var pitch := ctx.pitch
	var odds := 1.0
	odds *= _line_odds(pitch.half_length - SimDecision.LINE_MARGIN - ball.x, -dir.x, travel, yaw, stretch)
	odds *= _line_odds(ball.x + pitch.half_length - SimDecision.LINE_MARGIN, dir.x, travel, yaw, stretch)
	odds *= _line_odds(pitch.half_width - SimDecision.LINE_MARGIN - ball.z, -dir.z, travel, yaw, stretch)
	odds *= _line_odds(ball.z + pitch.half_width - SimDecision.LINE_MARGIN, dir.z, travel, yaw, stretch)
	return clampf(odds, 0.02, 1.0)


## One line's share of that: how much grass is left between the touch's landing
## point and the line, against how far the two errors can move it that way.
##
## `closing` is the component of the direction moving *away* from the line, so
## it is negative for a touch played at it -- which is also the only case where
## striking it too firmly matters.
static func _line_odds(clearance: float, closing: float, travel: float, yaw: float, stretch: float) -> float:
	var margin := clearance + travel * closing
	var sideways := yaw * travel
	var lengthways: float = stretch * travel * maxf(-closing, 0.0)
	var spread := sqrt(sideways * sideways + lengthways * lengthways)
	if spread < 1e-4:
		return 1.0 if margin >= 0.0 else 0.0
	# The same logistic approximation to a normal tail that the execution model
	# uses, one-sided.
	return clampf(1.0 / (1.0 + exp(-1.702 * margin / spread)), 0.0, 1.0)


## Which way a touch is played relative to the man closing: 1 straight away from
## him, 0 square across him, -1 straight into him.
##
## Carried on the touch for the log only. The escape value cannot stand in for
## it: that is a probability, and it comes back high for almost every direction
## the softmax would ever pick, so bucketing on it says nothing. Whether the
## carrier turned away from his man is a fact about the geometry, and it is the
## fact the complaint was about.
static func awayness(challenger: SimPlayer, player: SimPlayer, dir: Vector3) -> float:
	if challenger == null:
		return 0.0
	var from_him := SimConsts.horizontal(player.pos - challenger.pos)
	if from_him.length() < 1e-3:
		return 0.0
	return SimConsts.horizontal(dir).normalized().dot(from_him.normalized())


## Shielding. The challenge above which a hold is played as a shield, what a
## strong shielder pays per unit of challenge instead of the bare 0.30, and the
## blend of attributes that holding a man off actually is.
const SHIELD_ON := 0.35
const SHIELD_CHALLENGE_COST := 0.16


static func shield_skill(player: SimPlayer) -> float:
	return clampf(player.attrs.strength * 0.65 + player.attrs.agility * 0.35, 0.0, 1.0)
