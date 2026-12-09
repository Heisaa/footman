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
enum { CLEAR, AT_GOAL, TO_A_MAN, DOWN_FOR_HIMSELF }

const INTENT_NAMES := ["cleared", "at goal", "to a man", "down for himself"]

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

## How far a man can get to a ball in the air, horizontally.
##
## Wider than `CONTROL_RANGE`, which is the reach of a boot from a standing
## body. Meeting a ball at head height is a leap into it: he comes off one foot,
## his head arrives ahead of his centre, and the contact happens further from
## where he was standing than any touch on the floor.
const AERIAL_RANGE := 1.4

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
## How much of his neck goes into it -- see `SimTouch.header`'s `power_scale`.
## What is left of a man's neck when he is not heading at goal.
##
## `SimTouch.header`'s band was raised for the one header the owner watched --
## the attempt on goal, which was leaving the forehead too slowly to beat a
## goalkeeper (2026-08-23). Nothing else about heading was wrong, and the ball a
## defender puts into the stand and the ball nodded to a teammate both hold where
## they were measured: 0.72 is the old band over the new one. Left at 1.0 the
## clearing header carried a mean of **29 m** against `tests/test_distances`'s
## football band of 4 to 26.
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
## How near the ball one of theirs has to get to play it before him: a leap's
## reach, and the ball's own travel while it falls from there to his chest.
const DROP_BEATEN_REACH := AERIAL_RANGE + 0.6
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
	for pid in ctx.team_players[SimConsts.other_team(player.team)]:
		var o := ctx.players[pid]
		if not o.on_pitch:
			continue
		# A man of theirs who is closing him is not coming for the ball.
		if SimDefending.second_under(ctx, o).w > 0.5:
			continue
		var gap := SimConsts.horizontal(spot - o.pos)
		var d := gap.length()
		if d <= DROP_BEATEN_REACH:
			return false
		if d > DROP_BEATEN_REACH + o.max_speed() * (by + 0.5):
			continue
		if SimValueField.time_to_arrive(o, spot - gap / d * DROP_BEATEN_REACH, 0.0) <= by:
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
	return AERIAL_RANGE if ball_y > HEADER_FROM else SimConsts.CONTROL_RANGE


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


## How far off his facing a man can glance or flick a header at goal. Matches
## `ActAudit`'s 120-degree direction flag: a runner meeting a cross across the
## face of goal can glance or flick it on past square, while refusing true
## backwards headers out of the back of the head.
const HEADER_GOAL_ARC := deg_to_rad(120.0)


## Expected goals of a header struck immediately from `from` toward `aim`,
## reading `SimTouch.header`'s own speed and aim error (no foot wind-up and no
## footed `strike_scale`). Used by both `SimAerial._head` and `SimPassOptions.add_crosses`.
static func header_xg(ctx: SimContext, player: SimPlayer, from: Vector3, aim: Vector3,
		incoming_speed: float, delay := 0.0, keeper_run := NAN) -> float:
	var kr := delay if is_nan(keeper_run) else keeper_run
	var line := SimConsts.horizontal(aim - from)
	var d: float = maxf(line.length(), 1.0)
	var speed: float = (lerpf(8.0, 18.0, player.attrs.heading) \
		+ minf(incoming_speed * 0.35, SimTouch.HEADER_PACE_BONUS_MAX)) \
		* lerpf(0.8, 1.1, player.attrs.jumping) * player.fatigue_factor()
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
		incoming_speed: float, delay := 0.0, keeper_run := NAN) -> float:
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
			incoming_speed, delay, keeper_run)
	var left := header_xg(ctx, player, from, Vector3(goal.x, 0.65, goal.z - offset),
		incoming_speed, delay, keeper_run)
	var right := header_xg(ctx, player, from, Vector3(goal.x, 0.65, goal.z + offset),
		incoming_speed, delay, keeper_run)
	return (left + right) * 0.5


static func _head(ctx: SimContext, player: SimPlayer) -> void:
	var goal := ctx.pitch.target_goal(player.team)
	if player.dist_to(goal) <= HEADER_SHOT_RANGE:
		var aim := _goal_aim(ctx, player, goal)
		if SimPassOptions.cross_priced:
			var to_goal := SimConsts.horizontal(aim - ctx.ball.pos)
			var face := SimConsts.horizontal(player.heading_dir())
			var angle_ok := to_goal.length_squared() < 1e-6 or face.length_squared() < 1e-6 \
				or face.normalized().dot(to_goal.normalized()) >= cos(HEADER_GOAL_ARC)
			if angle_ok:
				var quality := header_xg(ctx, player, ctx.ball.pos, aim, ctx.ball.vel.length())
				if quality >= HEADER_SHOT_FLOOR:
					_note(ctx, player, "header at goal, xG %.2f" % quality)
					_head_at_goal(ctx, player, aim, quality)
					return
		else:
			var quality := SimShotOptions.expected_goals(ctx, player, ctx.ball.pos, aim) \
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
		_note(ctx, player, "nodded down for himself")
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
	var distance: float = maxf(line.length(), 1.0)
	# The angle he heads it at, from the geometry rather than from a solver: the
	# ball is above his eyes and the goal is below them, so a header at goal is
	# a downward one, which is why it is the one that beats a keeper.
	var up: float = clampf(atan2(aim.y - ctx.ball.pos.y, distance), -0.5, 0.35)
	SimTouch.header(ctx, player, line, up, AT_GOAL, aim, quality)


## How far off the way his body faces a man can send a header: the neck and
## the shoulders turned into it. Past this he cannot meet it square, so a
## clearing header goes where his body allows rather than where the pitch
## wants it. Without it, a man running back toward his own goal headed a
## cross 140 degrees behind him, upfield, at full power: 29% of clearing
## headers in the crossing and corner scenarios went more than 100 degrees off
## his facing (`tools/_cross_defence_probe.gd`).
const NECK_ARC := deg_to_rad(80.0)
## Heading it behind is lifted, so it goes over the line rather than along it.
const BEHIND_LIFT_LOW := 0.6
const BEHIND_LIFT_HIGH := 0.8


## Heading it away along the line his body allows (`SimTouch.clear_line`,
## `NECK_ARC`). The same act as `SimTouch.clearance`, which this is the
## airborne half of.
static func head_clear(ctx: SimContext, player: SimPlayer) -> void:
	var line := SimTouch.clear_line(ctx, player, NECK_ARC)
	var lift := ctx.rng.range_float(0.45, 0.7)
	if int(line[1]) == SimTouch.CLEAR_BEHIND:
		lift = ctx.rng.range_float(BEHIND_LIFT_LOW, BEHIND_LIFT_HIGH)
	SimTouch.header(ctx, player, line[0], lift, CLEAR,
		Vector3.INF, 0.0, NOT_AT_GOAL_POWER)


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
	var up: float = clampf(0.1 + distance * 0.022, 0.1, 0.5)
	SimTouch.header(ctx, player, line, up, TO_A_MAN, Vector3.INF, 0.0, NOT_AT_GOAL_POWER)
