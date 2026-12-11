class_name SimAerial
extends RefCounted
## The ball above the grass: who can play it, and what heading it is worth
## (PLAN.md §3.3, `docs/THE_FOOTBALL.md` "In the air").
##
## Nothing here is a new kind of contact. A high ball is resolved by the same
## `SimDuel` contest as a low one, with different weights, and the winner plays
## `SimTouch.header` instead of choosing from `SimDecision`'s candidate list.
## That is the whole shape of the layer, and it is deliberate: a header is a
## reflex and not a deliberation. A man does not price six options while the ball
## is dropping on him -- he heads it at goal if there is a goal to head it at,
## clears it if it is dangerous, and finds a shirt if it is neither.
##
## The gap this fills was the largest single hole in the engine.
## `SimTouch.header` was written and nothing called it; heading and jumping were
## generated, priced into squad quality and read by nothing in a match; and a
## cross was met on the floor or not at all, so every ball in the air ended as a
## bounce nobody contested.

## What a header was for, carried on the touch so the log can tell four quite
## different acts apart. `docs/DIAGNOSTICS.md` reads them back.
enum { CLEAR, AT_GOAL, TO_A_MAN, DOWN_FOR_HIMSELF, GLANCED }

const INTENT_NAMES := ["cleared", "at goal", "to a man", "down for himself", "glanced on"]

## Where the body stops and the head begins.
##
## Above the shoulders, and measured off the drawn figure: the head sits at about
## 1.7 m, so a ball at 1.75 is one he has to get his forehead to. Below it he has
## a chest, a thigh and a shoulder, and `SimReceive.chest` is what he does with
## them.
##
## It was 1.45 — chest height — and every ball above that was headed, which is
## how a match ended up with a header in it every time the ball left the grass. A
## ball dropping onto a man's chest is not a header in football and it should not
## be one here. The band between this and `CHEST_FROM` is the commonest ball in
## the air, and it is now the commonest thing done with one: taken down.
const HEADER_FROM := 1.75

## Where a foot stops. Above this the ball is played with the body -- taken down
## off the chest, or headed if it is higher still -- and below it the ordinary
## decision has it, because it is a ball on the floor.
const CHEST_FROM := SimConsts.FOOT_REACH_HEIGHT
## How much grass a chest-down needs in front of him. Shorter than a hold: the
## ball drops about a metre away and he is standing over it when it lands, so the
## only thing this rules out is taking one down into a defender or over a line.
const CHEST_AHEAD := 1.2

# --- The head on the ball ---------------------------------------------------
#
# A header is a forehead on a ball, and three things follow from that
# (`docs/PLAN_MATCH.md`, batch 5): where the ball has to be for his head to be
# on it, which way a forehead can push it, and how fast it then leaves.
#
# The ball is at his head: within `HEAD_RANGE` of his centre, and he is sent
# to where it comes into that reach (`SimMovement.intercept_at`,
# `SimChase.leg_point`).
#
# The push comes off his forehead: within `NECK_ARC` of the way his body
# faces, whatever the header is for (`off_the_forehead`). A ball he cannot
# send where he wants off his forehead he sends where he can, and one that
# comes from behind his ear is glanced on (`_glance`). With the arc bounding
# only where the clearing header went, a header to a man left 118 degrees
# off his facing at the median and 165 at the worst.
#
# It leaves at the pace his neck gives the ball that met it (`header_pace`):
# the head is thrown at `neck_speed` on top of his own run, the ball keeps
# what it had across the push and comes back off it at `HEAD_GIVES`. So a
# ball turned across him keeps its pace, one sent back the way it came loses
# most of it, and a man running onto it heads it harder than one standing.
# With the pace his heading plus a third of the ball's, whichever way it
# went, one arrived at 21 m/s and left at 22, turned 138 degrees (`volley`).

## How far ahead of his feet a man leaning into a header has his head. Past
## it he is diving, and no outfielder dives.
const HEAD_LEAN := 0.6
const HEAD_RADIUS := 0.10
## How far from his centre a ball over his shoulders can be and be headed:
## where his head can be, a lean ahead of his feet, and the ball a radius of
## each beyond it. His run carries him to it, in the air as on the grass
## (`_leap`); what a leap adds to a lean is height (`leap_reach`). At 1.4 m
## of his centre the head had to be 1.1 m from his feet at the median header
## (`./run.sh act-audit`) and the drawn one missed the ball by 0.9 m.
const HEAD_RANGE := HEAD_LEAN + HEAD_RADIUS + SimConsts.BALL_RADIUS

## The fastest a head is thrown at a ball against the body it is on, m/s,
## from a man who cannot head one to one who can; `jumping` and tired legs
## scale it (`neck_speed`).
const HEAD_SPEED_LOW := 2.5
const HEAD_SPEED_HIGH := 6.5
## What a braced head gives a ball: the pace a still one leaves at over the
## pace the head met it at, one plus the bounce.
const HEAD_GIVES := 1.45
## No header leaves faster than this, m/s; the search's ceiling.
const HEADER_PACE_TOP := 40.0
## The least a glance changes the ball's velocity by, m/s: a touch.
const GLANCE_MIN := 0.5

## How near the goal a man will head one at it, in metres.
const HEADER_SHOT_RANGE := 18.0
## What a header is worth against the same chance struck with a foot, from a
## player who cannot head a ball to one who can. `SimShotOptions.expected_goals` is
## calibrated on shots, and a header is a worse way of hitting the target than a
## shot is -- less pace, less placement, and no second look.
const HEADER_XG_WORST := 0.25
const HEADER_XG_BEST := 0.75
## Below this there is no attempt worth making and he plays it as a ball rather
## than as a chance. Lower than the shot floor in `SimShotOptions.add_shot`,
## because a header at goal costs nothing and keeps the ball in a dangerous
## place even when it misses.
const HEADER_SHOT_FLOOR := 0.015

## How far a headed ball can be aimed at a teammate. A neck and a set of
## shoulders is fifteen metres of pass at the outside, and that is a good one.
const HEADER_REACH := 16.0
## Nobody gets a head on a ball that is on top of him.
const HEADER_MIN := 4.0

## How much grass the direction is tested for, which is not how far the ball
## goes -- `SimTouch.header` has no solver, so nothing here names a distance and
## this is a room test like the chest-down's `CHEST_AHEAD`. Measured off the
## trace, the ball lands one to two metres away and is still moving; what this
## rules out is nodding it down into a man or over a line.
const KNOCK_AHEAD := 4.0
## How much of a header's pace is let through when it is not at goal -- see
## `SimTouch.header`'s `power_scale`. A header at goal is thrown at the ball;
## the ball a defender heads away and the ball nodded to a teammate are
## placed. At 1.0 the clearing header carried a mean of **29 m** against
## `tests/test_distances`'s football band of 4 to 26, and with the pace his
## neck's (`header_pace`) a cross turned away at full pace landed 30 m off at
## the median and 49 at the far end (`tools/header_drill.sh`).
const NOT_AT_GOAL_POWER := 0.72
## Down from 0.45 when the header's own band went up: the cushion is a fraction
## of his neck, so it moves whenever the neck does, and what 42 measured -- the
## ball landing one to two metres away and still moving -- is the thing to hold.
const KNOCK_POWER := 0.32
## And down, which is what makes it drop in front of him rather than fly.
const KNOCK_ANGLE := -0.25

## Pressure at which a man in his own half stops looking for a shirt and heads it
## away. `CHALLENGE_SIGHT` is 5.5 m, so this is somebody genuinely on him.
const CLEAR_PRESSURE := 0.8

# --- Letting it drop --------------------------------------------------------
#
# The behaviour that decides how much of a match is played in the air, and the
# one the engine was missing. Everything above head height was headed, so a ball
# floating down to an unmarked centre-half in acres of space was nodded twenty
# metres to nobody -- and it happened every time the ball left the grass, which is
# most of a match. A footballer heads a ball when he has to. Given a free ball
# dropping on him and nobody near, he watches it down and takes it on his chest,
# because the ball is then his and not a coin toss.
#
# So heading is what is left when he cannot wait: a man on him, his own box, a
# chance at goal, or somebody else about to get there first.

## Pressure at which he stops watching it down and attacks it. Well below
## `CLEAR_PRESSURE`: this is anybody in the neighbourhood at all, not a man on
## his back, because waiting under a dropping ball is the one thing you cannot do
## with company.
const DROP_PRESSURE := 0.45
## How near an opponent can be to the ball before it is a contest rather than a
## free ball. Wider than the reach either of them has, because the man arriving
## is still running and this is judged a second before the contact.
const DROP_CONTEST_RANGE := 4.5
## The longest he will stand under it, and how far off him it may land. A stride
## and a half: he can shuffle under a ball, he cannot follow one downfield.
const DROP_SECONDS := 1.1
const DROP_RANGE := 2.2
## How near the ball one of theirs has to get to play it before him: a head's
## reach (`HEAD_RANGE`), and this, the ball's own travel while it falls from
## there to his chest.
const DROP_BEATEN_FALL := 0.6
## How much sooner than the ball he may be there and still be too late.
const DROP_BEATEN_MARGIN := 0.08


## `lets_it_drop` by time (`drop_by_time`): it comes down to his chest soon,
## he is not where a header is the better act, and none of theirs can be in
## reach of it before it is there.
static func _drops_to_him_first(ctx: SimContext, player: SimPlayer) -> bool:
	if player.dist_to(ctx.pitch.target_goal(player.team)) <= HEADER_SHOT_RANGE:
		return false
	if _in_danger(ctx, player):
		return false
	var traj := ctx.trajectory_now()
	var read := SimTrajectory.bend_read(player)
	var i := traj.first_reachable_index(player.pos, DROP_RANGE, HEADER_FROM, read)
	if i < 0 or traj.time_of_index(i) > DROP_SECONDS:
		return false
	var at := traj.at(i, read)
	var spot := Vector3(at.x, 0.0, at.z)
	var by := traj.time_of_index(i) - DROP_BEATEN_MARGIN
	var beaten := HEAD_RANGE + DROP_BEATEN_FALL
	for pid in ctx.team_players[SimConsts.other_team(player.team)]:
		var o := ctx.players[pid]
		if not o.on_pitch:
			continue
		# A man of theirs who is closing him is not coming for the ball.
		if SimDefending.second_under(ctx, o).w > 0.5:
			continue
		var gap := SimConsts.horizontal(spot - o.pos)
		var d := gap.length()
		if d <= beaten:
			return false
		if d > beaten + o.max_speed() * (by + 0.5):
			continue
		if SimValueField.time_to_arrive(o, spot - gap / d * beaten, 0.0) <= by:
			return false
	return true


## True while the ball is one that has to be headed. Asked of the ball, not of a
## player: the ball is either over his head or it is not.
static func is_aerial(ctx: SimContext) -> bool:
	return ctx.ball.pos.y > HEADER_FROM


## True while the ball is off the grass far enough that a foot is not the thing
## that plays it. Everything above this line comes through `play`.
static func above_boot(ctx: SimContext) -> bool:
	return ctx.ball.pos.y > CHEST_FROM


## How far from a player the ball can be and still be contested this tick.
static func contact_range(ball_y: float) -> float:
	return HEAD_RANGE if ball_y > HEADER_FROM else SimConsts.CONTROL_RANGE


## The fastest this man throws his head at a ball, against his own body.
static func neck_speed(p: SimPlayer) -> float:
	return lerpf(HEAD_SPEED_LOW, HEAD_SPEED_HIGH, p.attrs.heading) \
		* lerpf(0.8, 1.1, p.attrs.jumping) * p.fatigue_factor()


## How fast a head has to move, against a body moving at `body`, for the
## ball that came as `incoming` to leave as `out`. The push is along the
## change in the ball's velocity; the ball closes on the head at its own pace
## along that line, and leaves with `HEAD_GIVES` of the two together.
## Negative is a head that gives: the cushion.
static func head_speed_for(incoming: Vector3, out: Vector3, body: Vector3) -> float:
	var push := out - incoming
	var size := push.length()
	if size < 1e-6:
		return -INF
	return (incoming - body).dot(push) / size + size / HEAD_GIVES


## The pace a header leaves at along `dir`, a unit vector with its lift in
## it: the most a head thrown at `neck` buys from that ball. Never under what
## the ball already had along `dir`, which is the ball let run.
static func header_pace(incoming: Vector3, dir: Vector3, neck: float, body: Vector3) -> float:
	var low := maxf(incoming.dot(dir), 0.0)
	var high := HEADER_PACE_TOP
	if head_speed_for(incoming, dir * high, body) <= neck:
		return high
	if head_speed_for(incoming, dir * low, body) > neck:
		return low
	for i in 24:
		var mid := (low + high) * 0.5
		if head_speed_for(incoming, dir * mid, body) <= neck:
			low = mid
		else:
			high = mid
	return low


## Whether the ball that came as `incoming` and leaves as `out` was pushed
## off his forehead: the push within `NECK_ARC` of the way his body faces.
static func off_the_forehead(p: SimPlayer, incoming: Vector3, out: Vector3) -> bool:
	var push := out - incoming
	return push.dot(p.heading_dir()) >= push.length() * cos(NECK_ARC)


## Whether any part of his forehead can get to this ball: the side of it
## nearest the ball's way has to close on the ball, and his neck is all it
## has to do that with. A ball going away from his face faster than his neck
## throws his head is over him and gone.
static func can_head(p: SimPlayer, incoming: Vector3) -> bool:
	var closing := incoming - p.vel
	var pace := closing.length()
	if pace < 1e-6:
		return true
	var off := minf(closing.angle_to(p.heading_dir()) + NECK_ARC, PI)
	return pace * cos(off) < neck_speed(p)


## `v` turned the least it has to be to lie within `NECK_ARC` of `axis`, as a
## unit vector.
static func _onto_forehead(v: Vector3, axis: Vector3) -> Vector3:
	var unit := v.normalized()
	var along := unit.dot(axis)
	if along >= cos(NECK_ARC):
		return unit
	var across := unit - axis * along
	if across.length_squared() < 1e-8:
		across = Vector3.UP
	return axis * cos(NECK_ARC) + across.normalized() * sin(NECK_ARC)


## `out` as his forehead can send it: the push turned the least it has to be
## to come off his forehead, at the size it had. The error in a header is
## drawn on the ball as it leaves, and can carry a push at the edge of his
## neck's arc past it.
static func kept_on_forehead(p: SimPlayer, incoming: Vector3, out: Vector3) -> Vector3:
	var push := out - incoming
	if push.length_squared() < 1e-8:
		return out
	return incoming + _onto_forehead(push, p.heading_dir()) * push.length()


## Whether this man lets the ball come down to him instead of heading it.
##
## Asked by `SimDuel` before he is a contender at all, and that is deliberate:
## declining a header has to happen before the bookkeeping, or the log records a
## recovery and a completed pass for a touch that never happened.
##
## Read the conditions as the four reasons a footballer does not wait. Somebody
## is on him. He is in front of their goal, where the header *is* the chance.
## He is in his own box, where waiting is how goals are conceded. Or somebody
## else is close enough to get there first, and a ball you let drop with a man
## arriving is a ball you have given away.
static func lets_it_drop(ctx: SimContext, player: SimPlayer) -> bool:
	var ball := ctx.ball
	# A ball a teammate has just sent up is left to go over, unless it was meant
	# for him.
	if ball.vel.y > 0.0 and ball.last_touch_team == player.team \
			and ball.last_touch_player != player.id and ball.intended_target != player.id:
		return true
	# Still going up, or going past him: it is not a ball that is coming to him.
	if ball.vel.y > 0.0:
		return false
	return _drops_to_him_first(ctx, player)


## Whether this man has taken the ball down on his chest and is waiting for it
## to arrive at his feet.
##
## A chest-down cushions the ball to under a metre a second of drop -- that is
## the whole act, and `SimReceive.chest` is right to do it -- so from chest height
## it is most of half a second in the air afterwards. His touch cooldown is a
## quarter of that. Without this he is a contender again while his own ball is
## still falling, `above_boot` sends him back through `_play_off_the_body`, and
## he chests it a second and a third time on the way down: measured in
## `goal-kick`, three chest touches at 5.08, 5.32 and 5.55 s from one square
## metre, the ball at 1.65 m, 1.23 m and 0.79 m.
##
## `lets_it_drop` is the same idea one band higher and cannot cover this, because
## `SimDuel` only asks it of a ball over head height. Below that the question is
## not whether to head it -- it is that the act he has already chosen is not
## finished until the ball is on the floor.
static func settling_a_chest(ctx: SimContext, player: SimPlayer) -> bool:
	var ball := ctx.ball
	if ball.last_touch_player != player.id:
		return false
	if ball.last_touch_kind != SimTelemetry.Touch.CHEST:
		return false
	if not above_boot(ctx):
		return false
	return ball.vel.y <= 0.0


## What decides a ball in the air, in place of dribbling and tackling.
##
## Nobody is carrying a ball over his own head, so the contest is not the
## holder's to defend: both men are arriving at it, and what settles it is who
## gets up to it. Strength is counted by `SimDuel` on top of this, as it is for a
## contest on the floor, and it belongs in both.
## The timing of a header: the skill in an aerial contest. Who gets up to the
## ball is `leap_reach`, which `SimDuel` weighs separately.
static func duel_skill(p: SimPlayer) -> float:
	return p.attrs.heading


## How high his head gets: standing head reach, which his height sets, and the
## leap, which `jumping` does. The man who gets his head highest meets a
## dropping ball first, and `SimDuel` weighs a contest by it
## (`LEAP_EDGE`): added to a skill instead, a man 13 cm taller was worth about
## 2% of the contest, and the taller man won 47% of `aerial`'s first headers.
static func leap_reach(p: SimPlayer) -> float:
	return p.head_reach() + p.attrs.jumping * LEAP

## The leap's range across `jumping`, in metres.
const LEAP := 0.55
## Metres of reach that multiply a man's weight in an aerial contest by e: ten
## centimetres is about two to one, the sixty-five to seventy per cent a
## clearly taller centre-half wins in the air.
const LEAP_EDGE := 0.15
## The reach the weights are read against. Only differences matter.
const LEAP_REF := 2.2


# --- The duel in the air ----------------------------------------------------
#
# A ball in the air is fought for by every man going up for it, not only by
# the first whose head it reaches. A header is played the tick the ball comes
# into a man's reach, and a duel was two men within a head's reach of it on
# that one tick, a sixtieth of a second: a cross moves a third of a metre in
# it, so the first man along its way had it alone. Of 179 headers in the
# twelve rows that put a ball in the air, 16 were a duel; in 70 an opponent
# could have had his head on it within 0.3 s, and in 60% of those he
# out-leapt the man who headed it (`tools/header_drill.sh`).
#
# So the first head on it opens the duel, and a man of the other side who
# could have his head on the same ball a moment later, where it is or further
# along its way, is up with him by how late he is (`duel_join`). The weights
# then decide it as they do any duel (`SimDuel.contest_weight`). The cross's
# price reads the same law (`SimPassModel._drop_survival`).

## How late a man under a ball another has reached first can be and still be
## in the air with him, seconds: up with him at nought, about half the time
## at a sixth of a second, one time in eight at half a second. The margin the
## cross's price already gave a man first under it to have the ball clean.
const DUEL_TAU := 0.24
## Past this, seconds, he is not looked for.
const DUEL_LATE_MAX := 0.75


## The chance a man `late` seconds behind the first head on a ball is up with
## him for it.
static func duel_join(late: float) -> float:
	return exp(-maxf(late, 0.0) / DUEL_TAU)


## How soon `p` could have his head on the ball, seconds from now: where it
## is, or further along its way while it is still over his shoulders and
## under his leap. INF past `horizon`. Read off the forecast as he reads it.
static func head_late(ctx: SimContext, p: SimPlayer, horizon: float) -> float:
	var best := INF
	if ctx.ball.pos.y <= leap_reach(p):
		best = _head_on(p, ctx.ball.pos)
	var traj := ctx.trajectory_now()
	var read := SimTrajectory.bend_read(p)
	for i in traj.count:
		var t := traj.time_of_index(i)
		if t >= best or t > horizon:
			break
		var at := traj.at(i, read)
		if at.y <= HEADER_FROM:
			break
		if at.y > leap_reach(p):
			continue
		best = minf(best, maxf(t, _head_on(p, at)))
	return best if best <= horizon else INF


## Seconds until the ball at `at` is within his head's reach, from where he
## stands and as he is moving.
static func _head_on(p: SimPlayer, at: Vector3) -> float:
	var gap := SimConsts.horizontal(at - p.pos)
	var d := gap.length()
	if d <= HEAD_RANGE:
		return 0.0
	return SimValueField.time_to_arrive(p, p.pos + gap / d * (d - HEAD_RANGE), 0.0)


## The chance a ball at chest height has to be worth before a man strikes it as
## it comes rather than taking it down.
##
## Twice the floor `SimShotOptions.add_shot` puts under a shot on the floor, and
## that gap is the whole of the rule. Hitting a dropping ball first time is the
## hardest thing on this list and a footballer only does it when the chance is
## actually there; anywhere else he kills it and shoots off the deck a moment
## later, which is the same chance taken properly.
const VOLLEY_XG_FLOOR := 0.05


## The winner of a ball off the grass plays it with his body: with his head if it
## is over his shoulders, off his chest if it is not.
static func play(ctx: SimContext, player: SimPlayer) -> void:
	if not is_aerial(ctx):
		_play_off_the_body(ctx, player)
		return
	var ball_y := ctx.ball.pos.y
	_head(ctx, player)
	_leap(ctx, player, ball_y)


## The leap. A ball above his standing reach was met off the ground, and a
## body in the air keeps the velocity it left the ground with until it lands
## (`SimPlayer.commit_move`): the height over his head is what he jumped, and
## the way down takes what gravity says.
static func _leap(ctx: SimContext, player: SimPlayer, ball_y: float) -> void:
	var rise: float = ball_y - player.head_reach()
	if rise <= 0.0:
		return
	player.commit_move(player.vel, sqrt(2.0 * rise / SimConsts.GRAVITY), true, 0.0)


## Expected goals of a header struck immediately from `from` toward `aim`,
## reading `SimTouch.header`'s own speed and aim error (no foot wind-up and no
## footed `strike_scale`). Used by both `SimAerial._head` and `SimPassOptions.add_crosses`.
##
## `incoming` is the ball as it reaches him and `body` his own run then, for
## the pace his neck gives it (`header_pace`); a caller with only
## the ball's pace prices the header as one sent back the way it came.
static func header_xg(ctx: SimContext, player: SimPlayer, from: Vector3, aim: Vector3,
		incoming_speed: float, delay := 0.0, keeper_run := NAN,
		incoming := Vector3.INF, body := Vector3.ZERO) -> float:
	var kr := delay if is_nan(keeper_run) else keeper_run
	var line := SimConsts.horizontal(aim - from)
	var d: float = maxf(line.length(), 1.0)
	var up := goal_lift(from, aim)
	var out := line / d * cos(up) + Vector3(0.0, sin(up), 0.0)
	var came := incoming if not is_inf(incoming.x) else -(line / d) * incoming_speed
	var speed := header_pace(came, out, neck_speed(player), body)
	var sigma := SimStrikeModel.aim_sigma(ctx, player, player.attrs.heading, 10.0, 0.13)
	if delay > 0.0:
		var later := SimShotOptions._pressure_after(ctx, player, from, delay)
		sigma *= (1.0 + 0.16 * maxf(later, ctx.pressure_on(player))) / (1.0 + 0.16 * ctx.pressure_on(player))
	var keeper := ctx.teams[SimConsts.other_team(player.team)].keeper()
	var stand := Vector3.INF
	if delay > 0.0 and keeper != null and keeper.on_pitch:
		stand = SimKeeper.priced_stand(ctx, keeper, from, kr, kr == delay)
	elif keeper != null and keeper.on_pitch:
		stand = keeper.pos
	var on := SimStrikeModel.on_target(ctx, from, aim, sigma, 1.0, speed)
	var beat := SimKeeper.beaten_chance(ctx, keeper, from, aim, speed, 0.0, 0.0, sigma * d, stand,
		0.16, sigma * SimStrikeModel.ELEVATION_SHARE * d)
	var dir := line / d
	var lunge := 1.0
	for oid in ctx.opponent_ids(player.team):
		var o := ctx.players[oid]
		var standing := SimDuel.standing_block(o, from, dir, d, speed, sigma, delay, aim.y, 0.0, false)
		lunge *= 1.0 - standing
	return clampf(on * beat * lunge, 0.002, 0.92)


## Expected header xG from `from` matching `_goal_aim`'s actual mean placement
## (away from the keeper's station, 67.5% toward the post, 0.65 m high).
static func header_xg_best(ctx: SimContext, player: SimPlayer, from: Vector3,
		incoming_speed: float, delay := 0.0, keeper_run := NAN,
		incoming := Vector3.INF, body := Vector3.ZERO) -> float:
	var goal := ctx.pitch.target_goal(player.team)
	if SimConsts.horizontal_length(goal - from) > HEADER_SHOT_RANGE:
		return 0.0
	var kr := delay if is_nan(keeper_run) else keeper_run
	var keeper := ctx.teams[SimConsts.other_team(player.team)].keeper()
	var kz := 0.0
	if keeper != null and keeper.on_pitch:
		var stand := SimKeeper.priced_stand(ctx, keeper, from, kr, kr == delay) if delay > 0.0 else keeper.pos
		kz = stand.z
	var offset: float = (ctx.pitch.goal_half_width - 0.6) * 0.675
	if absf(kz) > 0.3:
		var side: float = -signf(kz)
		return header_xg(ctx, player, from, Vector3(goal.x, 0.65, goal.z + side * offset),
			incoming_speed, delay, keeper_run, incoming, body)
	var left := header_xg(ctx, player, from, Vector3(goal.x, 0.65, goal.z - offset),
		incoming_speed, delay, keeper_run, incoming, body)
	var right := header_xg(ctx, player, from, Vector3(goal.x, 0.65, goal.z + offset),
		incoming_speed, delay, keeper_run, incoming, body)
	return (left + right) * 0.5


## A cross as it reaches `at`, `flight` seconds after it left `from`: along
## the grass at the pace it averaged, dropping as a flight that long ends.
## What the price of the header on the end of it is read against
## (`header_xg`), for a man standing under it: he gets there as fast as he
## can and waits, and at a header at goal his body moves into the ball at
## 0.1 m/s at the median and 1.7 at the ninetieth (`tools/header_drill.sh`).
## Priced with the run that would have him arrive as it drops, the header
## was worth twice what was played, and the man at the byline crossed where
## he had cut it back. A run timed to arrive with the ball is priced when it
## is played.
static func cross_arriving(from: Vector3, at: Vector3, flight: float) -> Vector3:
	var t := maxf(flight, 0.5)
	return SimConsts.horizontal(at - from) / t \
		+ Vector3(0.0, (at.y - from.y) / t - 0.5 * SimConsts.GRAVITY * t, 0.0)


## Whether a header at `aim` comes off his forehead.
static func _fits_goal(ctx: SimContext, player: SimPlayer, aim: Vector3) -> bool:
	return off_the_forehead(player, ctx.ball.vel, SimTouch.header_velocity(ctx, player,
		SimConsts.horizontal(aim - ctx.ball.pos), goal_lift(ctx.ball.pos, aim)))


static func _head(ctx: SimContext, player: SimPlayer) -> void:
	var goal := ctx.pitch.target_goal(player.team)
	if player.dist_to(goal) <= HEADER_SHOT_RANGE:
		var aim := _goal_aim(ctx, player, goal)
		# The post his forehead can find: the one he picked, or the other
		# when that one is behind his ear.
		var fits := true
		if not _fits_goal(ctx, player, aim):
			aim.z = 2.0 * goal.z - aim.z
			fits = _fits_goal(ctx, player, aim)
		if fits:
			var quality: float
			if SimPassOptions.cross_priced:
				quality = header_xg(ctx, player, ctx.ball.pos, aim, ctx.ball.vel.length(),
					0.0, NAN, ctx.ball.vel, player.vel)
			else:
				quality = SimShotOptions.expected_goals(ctx, player, ctx.ball.pos, aim) \
					* lerpf(HEADER_XG_WORST, HEADER_XG_BEST, player.attrs.heading)
			if quality >= HEADER_SHOT_FLOOR:
				_note(ctx, player, "header at goal, xG %.2f" % quality)
				_head_at_goal(ctx, player, aim, quality)
				return
	if _in_danger(ctx, player):
		_note(ctx, player, "header clear")
		head_clear(ctx, player)
		return
	var mate := _header_target(ctx, player)
	if mate == null:
		_head_down(ctx, player)
		return
	_note(ctx, player, "header to #%d" % mate.shirt)
	_head_to(ctx, player, mate)


## A ball above the boot and below the head: chest, thigh or shoulder.
##
## Three things a footballer does with one, in the order he considers them.
##
## He hits it, if there is a chance there. That is the volley and the side-foot
## finish from a cross, and it is the only reason this path ever goes back to the
## decision layer -- with the ball off the grass, everything else `SimDecision`
## can offer is a pass or a carry played as though the ball were at his feet,
## which is the magnetic touch this whole module exists to remove.
##
## He hacks it away, if it is in a place where a mistake is a goal. `clearance`
## rather than `head_clear`: at chest height it is a boot through it, not a
## forehead.
##
## Otherwise he takes it down. That is the common case by a distance, and it is
## the one the engine did not have.
static func _play_off_the_body(ctx: SimContext, player: SimPlayer) -> void:
	var goal := ctx.pitch.target_goal(player.team)
	if player.dist_to(goal) <= HEADER_SHOT_RANGE:
		var chance := SimShotOptions.expected_goals(ctx, player, ctx.ball.pos, goal)
		if chance >= VOLLEY_XG_FLOOR:
			_note(ctx, player, "on the volley, xG %.2f" % chance)
			SimDecision.choose_and_execute(ctx, player)
			return
	if _in_danger(ctx, player):
		_note(ctx, player, "hacked clear")
		SimTouch.clearance(ctx, player)
		return
	var dir := SimExecution.safe_direction(ctx, player, CHEST_AHEAD)
	_note(ctx, player, "taken down on the chest")
	SimReceive.chest(ctx, player, dir)


## `./run.sh replay` reads these. A header does not go through the candidate list,
## so without them the one act in the match that skips `SimDecision` is also the
## one the replay cannot explain.
static func _note(ctx: SimContext, player: SimPlayer, label: String) -> void:
	if SimDebug.enabled:
		SimDebug.capture_choice(ctx, player, label, PackedStringArray())


## Whether this is a ball to get rid of rather than a ball to use: in his own
## penalty area, or in his own half with somebody on him. A defender who tries to
## find a shirt from inside his own six-yard box is the goal nobody can explain.
static func _in_danger(ctx: SimContext, player: SimPlayer) -> bool:
	if ctx.pitch.in_own_penalty_area(player.team, player.pos):
		return true
	var own_half := player.pos.x * ctx.pitch.attack_dir(player.team) < 0.0
	return own_half and ctx.pressure_on(player) > CLEAR_PRESSURE


## Where in the goal to head it. Down and across is the header that goes in, and
## it is the one a centre-forward is taught: the keeper's feet are the hardest
## place for him to get to from a set position.
static func _goal_aim(ctx: SimContext, player: SimPlayer, goal: Vector3) -> Vector3:
	var keeper := ctx.teams[SimConsts.other_team(player.team)].keeper()
	var half := ctx.pitch.goal_half_width - 0.6
	var side: float = 1.0 if ctx.rng.chance(0.5) else -1.0
	if keeper != null:
		# Away from wherever he is standing, which for a cross is usually the near
		# post -- so the ball goes back across him.
		side = -signf(keeper.pos.z) if absf(keeper.pos.z) > 0.3 else side
	return Vector3(goal.x, ctx.rng.range_float(0.2, 1.1), side * half * ctx.rng.range_float(0.4, 0.95))


static func _head_at_goal(ctx: SimContext, player: SimPlayer, aim: Vector3, quality: float) -> void:
	var line := SimConsts.horizontal(aim - ctx.ball.pos)
	SimTouch.header(ctx, player, line, goal_lift(ctx.ball.pos, aim), AT_GOAL, aim, quality)


## The angle a header at goal leaves at, from the geometry rather than from a
## solver: the ball is above his eyes and the goal is below them, so a header
## at goal is a downward one, which is why it is the one that beats a keeper.
static func goal_lift(from: Vector3, aim: Vector3) -> float:
	var distance: float = maxf(SimConsts.horizontal(aim - from).length(), 1.0)
	return clampf(atan2(aim.y - from.y, distance), -0.5, 0.35)


## How far off the way his body faces a man can push a header: the neck and
## the shoulders turned into it. Past this he cannot meet it square, so a
## header goes where his body allows rather than where the pitch wants it.
## Without it, a man running back toward his own goal headed a
## cross 140 degrees behind him, upfield, at full power: 29% of clearing
## headers in the crossing and corner scenarios went more than 100 degrees off
## his facing (`tools/_cross_defence_probe.gd`).
const NECK_ARC := deg_to_rad(80.0)
## Heading it behind is lifted, so it goes over the line rather than along it.
const BEHIND_LIFT_LOW := 0.6
const BEHIND_LIFT_HIGH := 0.8


## Heading it away: the first of the ways a defender wants it
## (`SimTouch.clear_wants`) that his forehead can send it
## (`off_the_forehead`), each at its own lift, and failing all of them a
## glance toward the first. The same act as `SimTouch.clearance`, which this
## is the airborne half of.
static func head_clear(ctx: SimContext, player: SimPlayer) -> void:
	var wants := SimTouch.clear_wants(ctx, player)
	var dirs: Array = wants[0]
	var ways: Array = wants[1]
	var lift := ctx.rng.range_float(0.45, 0.7)
	var behind := ctx.rng.range_float(BEHIND_LIFT_LOW, BEHIND_LIFT_HIGH)
	for i in dirs.size():
		var up: float = behind if int(ways[i]) == SimTouch.CLEAR_BEHIND else lift
		if off_the_forehead(player, ctx.ball.vel,
				SimTouch.header_velocity(ctx, player, dirs[i], up, NOT_AT_GOAL_POWER)):
			SimTouch.header(ctx, player, dirs[i], up, CLEAR, Vector3.INF, 0.0, NOT_AT_GOAL_POWER)
			return
	_glance(ctx, player, SimTouch.header_velocity(ctx, player, dirs[0], lift, NOT_AT_GOAL_POWER))


## The header nothing he wanted allows: his forehead turned as near the push
## he wanted as his neck turns it, and as much of that push as it can give.
## Where the ball then goes is mostly the ball's own business. With that side
## of his head unable to reach it at all, the side that can.
static func _glance(ctx: SimContext, player: SimPlayer, wanted: Vector3) -> void:
	var incoming := ctx.ball.vel
	var closing := incoming - player.vel
	var face := player.heading_dir()
	var neck := neck_speed(player)
	var push := wanted - incoming
	var off := _onto_forehead(push, face)
	var most := HEAD_GIVES * (neck - closing.dot(off))
	if most <= GLANCE_MIN:
		off = _onto_forehead(-closing, face)
		most = HEAD_GIVES * (neck - closing.dot(off))
	most = maxf(most, GLANCE_MIN)
	var size := clampf(push.dot(off), GLANCE_MIN, most)
	_note(ctx, player, "glanced on")
	# The error is in the push, and stays on his forehead: a glance mistimed
	# is a glance the other way a little, not a ball slowed.
	var given := SimTouch.header_error(ctx, player, off * size, most)
	SimTouch.header_off(ctx, player, kept_on_forehead(player, incoming, incoming + given), GLANCED)


## Nodding it down for himself, which is what a man with nobody to find does.
##
## The act the module did not have, and its absence was a giveaway by
## construction. `head_clear` is a *defender's* header -- it aims at the far
## goal and wide, which is the right ball from your own six-yard box and the
## wrong one from anywhere else -- and it was the fallback for every man who won
## a header with no teammate inside `HEADER_REACH`. Played by a striker thirty
## metres from the opposition goal it is the ball hoofed toward the corner flag
## that nobody of ours is running to.
##
## Measured, that is the whole of `aerial`: 25 trials, 25 headers won, **25
## losses**, every one of them `cleared` and every one of them landing eight to
## twenty-five metres away with an opponent nearest to it
## (`docs/THE_FOOTBALL.md` 42).
##
## `SimExecution.safe_direction` is the same function the chest-down asks, and
## the same question: not where the goal is, but where the ball is still his.
## The pace is `KNOCK_POWER` of his neck because the act is a cushion -- taking
## the pace off a dropping ball is the whole skill in it, and at full power the
## direction does not matter, it is a clearance either way.
static func _head_down(ctx: SimContext, player: SimPlayer) -> void:
	var dir := SimExecution.safe_direction(ctx, player, KNOCK_AHEAD)
	var out := SimTouch.header_velocity(ctx, player, dir, KNOCK_ANGLE, KNOCK_POWER)
	if not off_the_forehead(player, ctx.ball.vel, out):
		_glance(ctx, player, out)
		return
	_note(ctx, player, "nodded down for himself")
	SimTouch.header(ctx, player, dir, KNOCK_ANGLE, DOWN_FOR_HIMSELF,
		Vector3.INF, 0.0, KNOCK_POWER)


## Who to head it to.
##
## Scored the way a throw-in is scored, and for the same reason: it is the same
## question. What is the team worth with the ball there, times the chance of it
## being theirs when it lands. A knock-down is a short pass made with the head,
## so it is priced as one rather than being given its own currency.
static func _header_target(ctx: SimContext, player: SimPlayer) -> SimPlayer:
	var best: SimPlayer = null
	var best_score := 0.0
	for pid in ctx.team_players[player.team]:
		var p := ctx.players[pid]
		if p.id == player.id or not p.on_pitch or p.is_keeper:
			continue
		var d := p.dist_to(ctx.ball.pos)
		if d < HEADER_MIN or d > HEADER_REACH:
			continue
		# Where he will be when it comes down, not where he is standing now: a
		# headed ball hangs, and everybody keeps moving under it.
		var arrival := p.pos + p.vel * 0.45
		if SimReferee.would_be_offside(ctx, player.team, arrival):
			continue
		# A man behind his ear is not one he can head it to.
		var line := SimConsts.horizontal(arrival - ctx.ball.pos)
		if not off_the_forehead(player, ctx.ball.vel, SimTouch.header_velocity(ctx, player,
				line, _lift_to(line.length()), NOT_AT_GOAL_POWER)):
			continue
		var control := ctx.value.control_at(ctx, arrival, player.team, player.id)
		var threat := ctx.value.xt_at(player.team, arrival, ctx.pitch)
		var score := control * (threat + SimPossessionValue.possession_value(ctx, player.team, arrival))
		if score > best_score:
			best_score = score
			best = p
	return best


static func _head_to(ctx: SimContext, player: SimPlayer, mate: SimPlayer) -> void:
	var arrival := mate.pos + mate.vel * 0.45
	var line := SimConsts.horizontal(arrival - ctx.ball.pos)
	var distance := line.length()
	# Cushioned into his feet from close range, looped over the man in front of
	# him from further out. There is no solver here -- see `SimTouch.header` --
	# so this is the angle and the distance is whatever his neck buys.
	SimTouch.header(ctx, player, line, _lift_to(distance), TO_A_MAN, Vector3.INF, 0.0, NOT_AT_GOAL_POWER)


static func _lift_to(distance: float) -> float:
	return clampf(0.1 + distance * 0.022, 0.1, 0.5)
