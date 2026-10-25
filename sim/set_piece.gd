class_name SimSetPiece
extends RefCounted
## The restart state machine (PLAN.md §3.5).
##
## A set piece suspends normal play, positions players from a routine, and
## releases after a delay. Routines are tactical assets: the roguelike layer
## unlocks them, so they are data-driven rather than hard-coded behaviour.

enum Kind { KICKOFF, THROW_IN, GOAL_KICK, CORNER, FREE_KICK, INDIRECT_FREE_KICK, PENALTY }

const KIND_NAMES := [
	"kick-off", "throw-in", "goal kick", "corner", "free kick", "indirect free kick", "penalty",
]


static func kind_name(kind: int) -> String:
	return KIND_NAMES[kind] if kind >= 0 and kind < KIND_NAMES.size() else "?"

## Minimum and maximum delay before a restart is taken, in ticks.
const MIN_DELAY := 36
const MAX_WAIT := SimConsts.TICK_HZ * 8
## The longer wait, for the restarts the kicking side reorganises around.
##
## A goal kick used to be struck six tenths of a second after the whistle, which
## is nobody's goal kick, and it made the push-out in `RESTART_SHAPE_DEPTH`
## invisible: the side was told to move thirteen metres up the pitch and the ball
## was gone before anyone had covered three of them. Three seconds is enough at a
## restart jog, and is still a quarter of what a goal kick takes in life.
const SETTLE_DELAY := SimConsts.TICK_HZ * 3
## Where the taker is asked to stand relative to the dead ball.
##
## `update` will not let him strike a ball he is not within CONTROL_RANGE of, and
## he was being asked to stand at 0.9 m for a free kick and 1.2 m for a goal
## kick -- at the boundary and outside it. He would arrive at his spot, stop, and
## never become ready, so every free kick and every goal kick sat there for the
## full eight-second timeout and was then taken by teleporting him onto the ball.
## Measured before the fix: goal kicks waited 7.6 s and free kicks 8.0 s, against
## a delay that was supposed to be six tenths of a second.
const TAKER_STANCE := SimConsts.CONTROL_RANGE * 0.7
## Ticks a thrower holds the ball over his head before he lets go of it. Half a
## second: long enough for the wind-up to be a wind-up on screen, short enough
## that a quick throw is still quick.
const THROW_WINDUP := SimConsts.TICK_HZ / 2
## How high off the grass a throw leaves the hands. A throw-in used to be
## launched from the ball's resting position at the touchline, which is a ball
## struck off the floor with somebody's arms waving above it; the solver then
## had to loft it from ground level and every throw came out as a scooped chip.
## Released from over the head it is a flatter ball over the same distance, which
## is what a throw is.
const THROW_HEIGHT := 2.1
## Required distance from the ball for the defending side.
const WALL_DISTANCE := 9.15
## How far the kicking side's outfielders stand off a goal kick, so that the
## keeper is visibly alone over the ball.
const KEEPER_CLEARANCE := 6.0
## How far outside the penalty area the defending side is put at a goal kick.
##
## The law says outside, and the spots have to say further than that or the rule
## reads as broken even when it is kept. At 1.5 m the diagnostic still found 0.2
## opponents a goal kick inside the area, which was not the gate failing -- that
## is exact, and it is checked at the instant of the strike -- but men standing
## on the paint with a 5 Hz trace catching them mid-stride. Two and a half metres
## puts the line between the two sides where an eye can see it.
const AREA_CLEARANCE := 2.5

## The deepest the ball may be, as a fraction of the half length, when the
## kicking side builds its restart shape around it.
##
## `SimShape.shape_position` slides the whole formation with the ball, which
## is right in open play and wrong over a dead ball in your own six-yard box. A
## goal kick pulled the back four onto the goal line they were defending -- the
## pull is 0.36 of the ball's own depth, so from 47 metres out it is nearly
## seventeen metres of it, and the clamp against the goal line was doing the rest
## -- and left the side stretched over eighty metres with the front three already
## at halfway. No football team stands like that, and anyone watching can see it.
##
## A restart in your own half is a moment with nobody pressing the ball and eight
## seconds to use it, and what a side does with those eight seconds is push out.
## So the shape is built around the ball no deeper than the top of the kicking
## side's own third. Nothing else changes: the same formation, the same tactical
## line height, the same widths, so a deep-block side is still deeper than a
## high-line one. The back four end up around the edge of their own box, the
## midfield in front of them and the front line at halfway, which is the shape
## and is also considerably more compact than what it replaces.
##
## Zero, so the line is the halfway line: the side builds its restart shape as
## though the ball were already in the middle of the pitch. Clamping at the top
## of its own third instead was tried first and left the back four ten metres
## off their own goal line, which is a shape for a short goal kick and not for
## anything else. At the halfway line the back four stand on the edge of their
## own box, the midfield is around thirty metres out and the front line is into
## the opposition half, which is what a side taking a goal kick looks like.
const RESTART_SHAPE_DEPTH := 0.0


static func kickoff(ctx: SimContext, team: int) -> void:
	_begin(ctx, Kind.KICKOFF, team, Vector3(0.0, SimConsts.BALL_RADIUS, 0.0))
	ctx.phase = SimConsts.Phase.KICKOFF
	# Everyone into their own half; the kicking side puts one player on the ball.
	for p in ctx.players:
		var spot := SimShape.shape_position(ctx, p)
		var dir := ctx.pitch.attack_dir(p.team)
		if spot.x * dir > -2.0:
			spot.x = -2.0 * dir
		ctx.restart_spots[p.id] = spot
	var taker := _nearest_of(ctx, team, Vector3.ZERO, true)
	if taker != null:
		ctx.restart_taker = taker.id
		ctx.restart_spots[taker.id] = Vector3(-0.6 * ctx.pitch.attack_dir(team), 0.0, 0.0)
	_snap_everyone(ctx)


## How far a throw can be sent, in metres, for the weakest and the strongest
## thrower. A footballer throws about fifteen; a specialist gets past twenty-five
## and is a tactical asset because of it.
const THROW_SHORT := 13.0
const THROW_LONG := 26.0

## The three men a thrower is entitled to, as offsets in a frame where +X is the
## way his team attacks and +Z is infield from the touchline he is standing on.
##
## A throw-in used to be taken into whatever shape happened to be standing there,
## and the shape has no idea a throw-in is happening: `SimShape.shape_position`
## slides the formation toward the ball, so the nearest men drifted *toward* the
## touchline and stood in each other's light while the thrower looked for someone
## to aim at. What he needs is what a real side gives him -- one short down the
## line to knock it back, one showing infield off the line, and one gone up the
## line behind the full-back -- and none of those three is a position the shape
## would ever produce on its own.
##
## They are offsets from the ball, so the same three exist at either end of
## either touchline, and they are only *offered*: the thrower still scores them
## against everyone else and can ignore all three.
## Spaced out rather than crowded on top of the thrower: the first cut had the
## short man five metres away, he won nearly every throw on pitch control alone,
## and the mean throw came out at seven metres, which is a tap and not a throw.
const THROW_SUPPORT := [
	Vector3(3.5, 0.0, 6.5),
	Vector3(-7.0, 0.0, 8.5),
	Vector3(16.0, 0.0, 4.0),
]


static func throw_in(ctx: SimContext, team: int, at: Vector3) -> void:
	var spot := Vector3(clampf(at.x, -ctx.pitch.half_length + 1.0, ctx.pitch.half_length - 1.0), SimConsts.BALL_RADIUS, at.z)
	_begin(ctx, Kind.THROW_IN, team, spot)
	_default_spots(ctx, spot, team, 3.0)
	_throw_support(ctx, spot, team)


## Assigns the three support positions to the three nearest outfielders who are
## not the taker, nearest man to nearest offer, so nobody crosses anybody.
static func _throw_support(ctx: SimContext, spot: Vector3, team: int) -> void:
	var dir := ctx.pitch.attack_dir(team)
	# Infield is whichever way the middle of the pitch is from this touchline.
	var infield := -signf(spot.z) if absf(spot.z) > 0.1 else 1.0
	var taken := {}
	for offset in THROW_SUPPORT:
		var point := ctx.pitch.clamp_to_pitch(
			spot + Vector3(offset.x * dir, 0.0, offset.z * infield), 1.5
		)
		var best: SimPlayer = null
		var best_d := INF
		for pid in ctx.team_players[team]:
			var p := ctx.players[pid]
			if p.is_keeper or not p.on_pitch or p.id == ctx.restart_taker or taken.has(p.id):
				continue
			var d := p.dist_to(point)
			if d < best_d:
				best_d = d
				best = p
		if best == null:
			return
		taken[best.id] = true
		ctx.restart_spots[best.id] = point


static func goal_kick(ctx: SimContext, team: int) -> void:
	var goal := ctx.pitch.own_goal(team)
	var spot := Vector3(goal.x + ctx.pitch.attack_dir(team) * ctx.pitch.goal_area_depth, SimConsts.BALL_RADIUS, 0.0)
	_begin(ctx, Kind.GOAL_KICK, team, spot)
	var keeper := ctx.teams[team].keeper()
	# The keeper takes it, so `_default_spots` must not also send the nearest
	# outfielder onto the ball — two players standing over a goal kick reads as
	# a bug to anyone watching.
	_default_spots(ctx, spot, team, 12.0, keeper == null, true, true)
	if goal_kick_shape:
		_goal_kick_shape(ctx, team)
	# And the law: the defending side waits outside the area. The radial clearance
	# above cannot say that -- twelve metres from a spot on the six-yard line is
	# still inside the box anywhere off the middle of it, which is where a striker
	# stands -- so the shape it produced is pushed out of the area as well.
	for p in ctx.players:
		if p.team == team or p.is_keeper or not ctx.restart_spots.has(p.id):
			continue
		ctx.restart_spots[p.id] = ctx.pitch.clamp_to_pitch(
			_out_of_penalty_area(ctx.pitch, team, ctx.restart_spots[p.id], AREA_CLEARANCE), 0.5
		)
	if keeper != null:
		ctx.restart_taker = keeper.id
		ctx.restart_spots[keeper.id] = spot - Vector3(ctx.pitch.attack_dir(team) * TAKER_STANCE, 0.0, 0.0)
		# A back three puts its middle centre-back on the spot's own line, so the
		# taker fix alone does not leave the keeper alone over the ball. Anyone
		# else on the kicking side stands off it.
		for p in ctx.players:
			if p.team != team or p.is_keeper or not ctx.restart_spots.has(p.id):
				continue
			var target: Vector3 = ctx.restart_spots[p.id]
			var away := target - spot
			away.y = 0.0
			var d := away.length()
			if d < KEEPER_CLEARANCE:
				var dir := away / d if d > 0.1 else Vector3(ctx.pitch.attack_dir(team), 0.0, 0.0)
				ctx.restart_spots[p.id] = ctx.pitch.clamp_to_pitch(spot + dir * KEEPER_CLEARANCE, 0.5)


## Experiment switch: how both sides stand for a goal kick. Both shapes were
## built as if the ball were at halfway, so nobody of the kicking side stood
## near the keeper for a short one (0.3 men in the area, `tools/_restart_sheet.gd`)
## and the other side stood in its own half whatever its plan. With it the
## kicking side's centre-backs split to the edges of the area, its holding
## man drops just outside it, its full-backs go high and wide and the rest
## stand `GK_REST` of the way up; the other side's shape is built as high as
## its press line takes it, from halfway for a deep block to the edge of the
## area for a press. On since 2026-10-24; false is the engine before it.
static var goal_kick_shape := true
const GK_CB := Vector2(10.0, 19.0)  # metres out from the goal line, metres across
const GK_CB_MIDDLE := Vector2(17.0, 0.0)
const GK_PIVOT := Vector2(22.0, 0.0)
const GK_FB := Vector2(26.0, 29.0)
## Experiment switch: the centre-halves and full-backs where the DFL tracking
## has them at a short goal kick -- centre-halves 12-13 m out and 11-14 m off
## the middle, full-backs 24-25 m out and 26-27 m off it
## (`docs/REFERENCE_SHAPES.md`). `GK_CB` split the centre-halves 38 m apart,
## so against a press the man the kick reached was 35 m from his partner
## and 34 from the far full-back, and every ball out of it was long
## (`tools/_buildout_probe.gd`). Measured on (60 trials of `goal-kick`):
## against a press lost 45% -> 37%, out to the middle third 55% -> 63%, the
## ball to his partner priced 0.07 -> 0.44; against the balanced plan lost 37%
## -> 33%. On since 2026-10-25; false is the engine before it.
static var gk_shape_fit := true
const GK_CB_FIT := Vector2(12.5, 12.5)
const GK_FB_FIT := Vector2(24.5, 26.5)
const GK_REST := 0.3  # of the half length out of their own half's goal end
const GK_PRESS_DEEPEST := 0.6  # of the half length into the kicking side's half


static func _goal_kick_shape(ctx: SimContext, team: int) -> void:
	var hl := ctx.pitch.half_length
	var dir := ctx.pitch.attack_dir(team)
	var at := func(v: Vector2) -> Vector3:
		return ctx.pitch.clamp_to_pitch(Vector3((-hl + v.x) * dir, 0.0, v.y * dir), 0.5)
	var cbs: Array[SimPlayer] = []
	var pivot: SimPlayer = null
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		match p.role:
			SimRole.CB:
				cbs.append(p)
			SimRole.FB:
				var home := SimShape.shape_position(ctx, p)
				var across: float = signf(ctx.pitch.orient(team, home).z)
				var fb := GK_FB_FIT if gk_shape_fit else GK_FB
				ctx.restart_spots[p.id] = at.call(Vector2(fb.x, fb.y * across))
			SimRole.DM:
				if pivot == null:
					pivot = p
			_:
				# Built a third of the way up rather than at halfway.
				var build := ctx.pitch.orient(team, Vector3(-hl + GK_REST * hl * 2.0, 0.0, 0.0))
				ctx.restart_spots[p.id] = ctx.pitch.clamp_to_pitch(SimShape.shape_position(ctx, p, build), 0.5)
	cbs.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		return ctx.pitch.orient(team, SimShape.shape_position(ctx, a)).z < ctx.pitch.orient(team, SimShape.shape_position(ctx, b)).z)
	var cb := GK_CB_FIT if gk_shape_fit else GK_CB
	for i in cbs.size():
		var v := GK_CB_MIDDLE
		if i == 0:
			v = Vector2(cb.x, -cb.y)
		elif i == cbs.size() - 1:
			v = cb
		ctx.restart_spots[cbs[i].id] = at.call(v)
	if pivot != null:
		ctx.restart_spots[pivot.id] = at.call(GK_PIVOT)
	# The other side, as high as its press goes.
	var them := SimConsts.other_team(team)
	var press: float = clampf((ctx.tactics(them).press_line - 0.3) / 0.5, 0.0, 1.0)
	var build_them := ctx.pitch.orient(team, Vector3(-press * GK_PRESS_DEEPEST * hl, 0.0, 0.0))
	for pid in ctx.team_players[them]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		ctx.restart_spots[p.id] = ctx.pitch.clamp_to_pitch(SimShape.shape_position(ctx, p, build_them), 0.5)
	if gk_press_front:
		_press_front_at_engagement(ctx, team, them)


## Experiment switch: the other side stands a goal kick with its front on its
## line of engagement (`SimTactics.engagement`, where it starts to press),
## the rest of its shape behind it as the shape put them, and its back line no
## further up than its own half. Built off `GK_PRESS_DEEPEST` of a fraction
## of the press line, a balanced side's front man stood 46 m from the kicking
## goal and its back line 34 m from its own, against the Bundesliga's 22 and
## 47 (DFL tracking, `docs/REFERENCE_SHAPES.md`); a pressing plan now stands
## at the edge of the area and a balanced one some 37 m out; a deep block,
## whose shape already stands higher than its line, stays as it was. On since
## 2026-10-25; false is the engine before it.
static var gk_press_front := true
## How far inside its own half the back line holds at most.
const GK_LINE_HOLD := 3.0


static func _press_front_at_engagement(ctx: SimContext, team: int, them: int) -> void:
	var hl := ctx.pitch.half_length
	var tactics := ctx.tactics(them)
	# In the kicking side's frame, metres from its goal line: the engagement
	# line, but never inside the area the law keeps them out of.
	var line: float = maxf((1.0 - tactics.press_line - SimTactics.ENGAGE_RAMP) * hl * 2.0,
		ctx.pitch.penalty_depth + AREA_CLEARANCE)
	var front := INF
	var men: Array[SimPlayer] = []
	for pid in ctx.team_players[them]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper or not ctx.restart_spots.has(p.id):
			continue
		men.append(p)
		front = minf(front, ctx.pitch.orient(team, ctx.restart_spots[p.id]).x + hl)
	if men.is_empty():
		return
	# Up to it, never back from it: a deep block's line of engagement is in
	# its own half, and its shape already stands there or higher.
	var shift := minf(line - front, 0.0)
	for p in men:
		var c := ctx.pitch.orient(team, ctx.restart_spots[p.id])
		c.x += shift
		# Their own half begins at the halfway line, which in this frame is 0.
		if SimRole.is_defensive(p.role):
			c.x = maxf(c.x, GK_LINE_HOLD)
		ctx.restart_spots[p.id] = ctx.pitch.clamp_to_pitch(ctx.pitch.orient(team, c), 0.5)


## The nearest point outside the penalty area `team` defends, with `margin`
## metres to spare. Points already outside come back unchanged.
##
## The shortest way out, which is the way a player would walk it: forward past
## the eighteen-yard line if he is somewhere near the middle, sideways past the
## edge of the area if he is wide. Picking one of the two unconditionally is how
## a defending side ends up in a queue on the D or strung along the touchline.
static func _out_of_penalty_area(pitch: SimPitch, team: int, point: Vector3, margin: float) -> Vector3:
	if not pitch.in_own_penalty_area(team, point):
		return point
	var dir := pitch.attack_dir(team)
	var goal_x := -dir * pitch.half_length
	var front := goal_x + dir * (pitch.penalty_depth + margin)
	var flank := pitch.penalty_half_width + margin
	var out_front := absf(front - point.x)
	var side: float = signf(point.z) if absf(point.z) > 0.1 else 1.0
	var out_side := flank - absf(point.z)
	if out_front <= out_side:
		return Vector3(front, point.y, point.z)
	return Vector3(point.x, point.y, side * flank)


## True when every opponent is out of the area a goal kick is being taken from.
##
## Read as a condition on taking the kick rather than as a positioning rule,
## because positioning is a request and this is the law. The spots put them
## outside; this is what stops the ball being struck while somebody is still
## walking out.
static func _area_is_clear(ctx: SimContext) -> bool:
	for p in ctx.players:
		if p.team == ctx.restart_team or not p.on_pitch:
			continue
		if ctx.pitch.in_own_penalty_area(ctx.restart_team, p.pos):
			return false
	return true


static func corner(ctx: SimContext, team: int, side: float) -> void:
	var goal := ctx.pitch.target_goal(team)
	var spot := Vector3(goal.x - signf(goal.x) * 0.3, SimConsts.BALL_RADIUS, side * (ctx.pitch.half_width - 0.3))
	_begin(ctx, Kind.CORNER, team, spot)
	_corner_spots(ctx, team, spot)
	_corner_choose(ctx, team, spot)


static func free_kick(ctx: SimContext, team: int, at: Vector3, indirect: bool) -> void:
	var spot := ctx.pitch.clamp_to_pitch(Vector3(at.x, SimConsts.BALL_RADIUS, at.z), 0.6)
	spot.y = SimConsts.BALL_RADIUS
	_begin(ctx, Kind.INDIRECT_FREE_KICK if indirect else Kind.FREE_KICK, team, spot)
	# A free kick in your own half is a free eight seconds, same as a goal kick,
	# and the side takes it the same way: it pushes out. Past halfway the shape is
	# already where the ball is and the rule does nothing.
	_default_spots(ctx, spot, team, WALL_DISTANCE, true, true)
	if fk_by_station:
		_station_taker(ctx, team, spot)
	if SimConsts.horizontal_length(ctx.pitch.target_goal(team) - spot) < FK_DELIVERY_RANGE:
		_load_box(ctx, team, spot)
	elif fk_offers:
		_offer_for_free_kick(ctx, team, spot)
	if not indirect:
		_wall_spots(ctx, team, spot)
	if fk_box_defence and SimConsts.horizontal_length(ctx.pitch.target_goal(team) - spot) < FK_DELIVERY_RANGE:
		_defend_box(ctx, team, spot)


## Experiment switch: for a free kick out of delivering range the nearest
## `FK_OFFERS` teammates come for it, each to the most open point
## `FK_OFFER_NEAR`-`FK_OFFER_FAR` from the ball. Both sides stood on their
## shape and the shapes put men of the two sides on the same spot, so the
## taker had one man free (`tools/_restart_sheet.gd`, `fk-deep`). On since
## 2026-10-24; false is the engine before it.
static var fk_offers := true
## Experiment switch: a free kick's taker and the men who come for it are
## the side's nearest by where its shape stands them (`ctx.restart_spots`),
## not by where they were when the whistle went, and an offer point costs the
## ground a man gives up behind his own spot. Off, the first free kick of
## `view3d --world 4` (halfway, 00:30) was taken by the striker and three of
## the four forwards came back 7-9 m behind the ball to offer: everyone but a
## winger stood behind the taker (owner). On, the central midfielder took
## it and the forwards stayed up: ours in their own half 8 -> 4; `branch`
## parts 6% of moments, nothing moves. On since 2026-10-25; false is where
## they were.
static var fk_by_station := true
## With it, what a metre of ground a man gives up behind his own spot to come
## for it costs an offer point, against a metre of room around it.
const FK_OFFER_GIVE_UP := 0.5
const FK_OFFERS := 3
const FK_OFFER_NEAR := 10.0
const FK_OFFER_FAR := 24.0
const FK_OFFER_APART := 8.0


static func _offer_for_free_kick(ctx: SimContext, team: int, spot: Vector3) -> void:
	var them := SimConsts.other_team(team)
	var dir := ctx.pitch.attack_dir(team)
	var near: Array[SimPlayer] = []
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if p.on_pitch and not p.is_keeper and p.id != ctx.restart_taker and ctx.restart_spots.has(p.id):
			near.append(p)
	if fk_by_station:
		near.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
			return SimConsts.horizontal_length(ctx.restart_spots[a.id] - spot) \
				< SimConsts.horizontal_length(ctx.restart_spots[b.id] - spot))
	else:
		near.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
			return a.dist_to(spot) < b.dist_to(spot))
	var taken: Array[Vector3] = []
	for i in mini(FK_OFFERS, near.size()):
		var best := Vector3.INF
		var best_score := -INF
		for r in [FK_OFFER_NEAR, (FK_OFFER_NEAR + FK_OFFER_FAR) * 0.5, FK_OFFER_FAR]:
			for k in 16:
				var a := TAU * float(k) / 16.0
				var point := ctx.pitch.clamp_to_pitch(spot + Vector3(cos(a) * r, 0.0, sin(a) * r), 2.0)
				point.y = 0.0
				var apart := true
				for q in taken:
					if SimConsts.horizontal_length(point - q) < FK_OFFER_APART:
						apart = false
						break
				if not apart:
					continue
				# Grass of his own, a clear lane, and a little further forward.
				var room := 12.0
				var lane := 6.0
				var road := SimConsts.horizontal(point - spot)
				var length := road.length()
				for oid in ctx.team_players[them]:
					var o := ctx.players[oid]
					if not o.on_pitch or o.is_keeper or not ctx.restart_spots.has(o.id):
						continue
					var at: Vector3 = ctx.restart_spots[o.id]
					room = minf(room, SimConsts.horizontal_length(at - point))
					var u: float = clampf(SimConsts.horizontal(at - spot).dot(road) / maxf(length * length, 1e-4), 0.0, 1.0)
					lane = minf(lane, SimConsts.horizontal_length(at - (spot + road * u)))
				var score := room + lane * 1.5 + (point.x - spot.x) * dir * 0.1
				if fk_by_station:
					# Ground he gives up behind his own spot.
					var own: Vector3 = ctx.restart_spots[near[i].id]
					score -= maxf((own.x - point.x) * dir, 0.0) * FK_OFFER_GIVE_UP
				if score > best_score:
					best_score = score
					best = point
		if not is_inf(best.x):
			taken.append(best)
			ctx.restart_spots[near[i].id] = best


## `fk_by_station`: the taker is the outfielder whose shape spot is nearest
## the ball, and the man `_default_spots` picked goes back to his own.
## Those who come for it pay for ground given up (`FK_OFFER_GIVE_UP`).
static func _station_taker(ctx: SimContext, team: int, spot: Vector3) -> void:
	var best: SimPlayer = null
	var best_d := INF
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		var at: Vector3 = ctx.restart_spots[p.id] if p.id != ctx.restart_taker \
			else ctx.pitch.clamp_to_pitch(_restart_shape(ctx, p, spot, team, true), 0.5)
		var d := SimConsts.horizontal_length(at - spot)
		if d < best_d:
			best_d = d
			best = p
	if best == null or best.id == ctx.restart_taker:
		return
	if ctx.restart_taker >= 0:
		var was := ctx.players[ctx.restart_taker]
		ctx.restart_spots[was.id] = ctx.pitch.clamp_to_pitch(_restart_shape(ctx, was, spot, team, true), 0.5)
	ctx.restart_taker = best.id
	ctx.restart_spots[best.id] = _taker_stance(ctx, spot, team)


## The wall. A direct free kick inside `WALL_RANGE` and in front of the goal
## gets a wall: the nearest outfielders of the defending side, `WALL_MEN` of
## them by distance, shoulder to shoulder on the law's 9.15 m, across the line
## from the ball to the near post so the wall takes that side and the keeper
## the other. `SimDuel.block_chance` reads `in_wall`: a standing body that
## jumps, at the wall's distance, with no read and no lunge. Before it, a free
## kick from twenty-one metres scored 21% with nobody in front of it.
const WALL_RANGE := 32.0
const WALL_MEN := [5, 4, 3, 2]
const WALL_MEN_AT := [18.0, 24.0, 28.0, 32.0]
const WALL_GAP := 0.6
## How far outside the near post the wall's outer man stands.
const WALL_OVERLAP := 0.7


static func _wall_spots(ctx: SimContext, team: int, spot: Vector3) -> void:
	var goal := ctx.pitch.target_goal(team)
	var to_goal := SimConsts.horizontal(goal - spot)
	var distance := to_goal.length()
	if distance > WALL_RANGE or distance < 3.0:
		return
	# In front of the goal: inside the angle a shot has.
	var dx: float = absf(goal.x - spot.x)
	if absf(spot.z) > dx * 1.4 + 4.0:
		return
	var men := 0
	for i in WALL_MEN.size():
		if distance <= WALL_MEN_AT[i]:
			men = WALL_MEN[i]
			break
	if men == 0:
		return
	var them := SimConsts.other_team(team)
	# The near post, and the line from the ball to it: the wall stands across
	# it, `WALL_DISTANCE` out, its outer man a little outside the post's line.
	var near_z: float = signf(spot.z) * ctx.pitch.goal_half_width if absf(spot.z) > 0.3 else ctx.pitch.goal_half_width
	var post := Vector3(goal.x, 0.0, near_z)
	var to_post := SimConsts.horizontal(post - spot).normalized()
	var centre := spot + to_post * WALL_DISTANCE
	var across := Vector3(-to_post.z, 0.0, to_post.x)
	# Which way along `across` is "outside" the post: away from the goal's centre.
	if across.dot(Vector3(0.0, 0.0, near_z)) < 0.0:
		across = -across
	# Nearest defenders to the ball take the wall.
	var order: Array[SimPlayer] = []
	for pid in ctx.team_players[them]:
		var d := ctx.players[pid]
		if d.on_pitch and not d.is_keeper:
			order.append(d)
	order.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		return a.dist_sq_to(spot) < b.dist_sq_to(spot))
	ctx.restart_wall.clear()
	for i in mini(men, order.size()):
		var d := order[i]
		var offset: float = WALL_OVERLAP - float(i) * WALL_GAP
		ctx.restart_spots[d.id] = ctx.pitch.clamp_to_pitch(centre + across * offset, 0.3)
		d.in_wall = true
		ctx.restart_wall.append(d.id)


## Every wall stands down: after the kick, and at any new restart.
static func _clear_wall(ctx: SimContext) -> void:
	for pid in ctx.restart_wall:
		if pid >= 0 and pid < ctx.players.size():
			ctx.players[pid].in_wall = false
	ctx.restart_wall.clear()


## How far from goal a free kick is one the side loads the box for, and how many
## it sends. The range is `_take_free_kick`'s own delivery threshold, so the men
## are sent exactly when the ball can be put on their heads.
const FK_DELIVERY_RANGE := 42.0
const FK_BOX_MEN := 4


## Attackers into the box for a free kick that can be delivered into it.
##
## `_default_spots` stands both sides on their ordinary shape for a ball at the
## spot, and for a free kick twenty metres out that shape leaves the box empty --
## while `_take_free_kick` lofts the ball to nine metres from goal whatever is in
## there. Measured on `fk-shot`: the delivery came down **20.8 m from the nearest
## of ours**. A corner has had `_corner_spots` for this since it was written; the
## free kick never had the equivalent.
##
## A side loads the box for a free kick in the final third whether the ball ends
## up shot or delivered, so this does not have to know which the taker will pick.
## The men sent are the four the shape already had nearest the goal, which is the
## forwards without having to name them.
static func _load_box(ctx: SimContext, team: int, spot: Vector3) -> void:
	var goal := ctx.pitch.target_goal(team)
	var dir := ctx.pitch.attack_dir(team)
	# Mirrored onto the side the ball is coming from, as a corner is.
	var side: float = signf(spot.z) if absf(spot.z) > 1e-3 else 1.0
	var order: Array[SimPlayer] = []
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if p.is_keeper or not p.on_pitch or p.id == ctx.restart_taker:
			continue
		if not ctx.restart_spots.has(p.id):
			continue
		order.append(p)
	order.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		var da: float = SimConsts.horizontal_length(goal - ctx.restart_spots[a.id])
		var db: float = SimConsts.horizontal_length(goal - ctx.restart_spots[b.id])
		return da < db)
	var offsets := [
		Vector3(-5.5, 0.0, -3.5), Vector3(-9.0, 0.0, 2.5),
		Vector3(-4.0, 0.0, 4.5), Vector3(-12.0, 0.0, -1.0),
	]
	for i in mini(FK_BOX_MEN, order.size()):
		var o: Vector3 = offsets[i]
		ctx.restart_spots[order[i].id] = ctx.pitch.clamp_to_pitch(
			goal + Vector3(o.x * dir, 0.0, o.z * side), 0.5)


## Experiment switch: the side defending a free kick within delivering range
## defends its box. It stood on its ordinary shape round the ball, so a wide
## free kick put 3.4 of theirs in the box against 2.6 defenders
## (`tools/_restart_sheet.gd --scenario fk-wide`), where the DFL tracking has
## 5.1 against 7.8. Out of the wall: a man on each attacker in the box,
## goal-side of him as at a corner (`CORNER_MARK_GAP`), the spare men across
## the box `FK_LINE` from goal, one at the edge for the second ball and the
## most attacking at the outlet. Nobody inside `WALL_DISTANCE` of the ball.
## Measured on: `fk-wide` 6.5 in the box, `fk-shot` 8.1 (5.7 off). On since
## 2026-10-25; false is the engine before it.
static var fk_box_defence := true
const FK_LINE := 12.0
const FK_LINE_Z := [0.0, -7.0, 7.0, -13.0, 13.0]


static func _defend_box(ctx: SimContext, team: int, spot: Vector3) -> void:
	var goal := ctx.pitch.target_goal(team)
	var dir := ctx.pitch.attack_dir(team)
	var side: float = signf(spot.z) if absf(spot.z) > 1e-3 else 1.0
	var at := func(o: Vector3) -> Vector3:
		return goal + Vector3(o.x * dir, 0.0, o.z * side)
	# Theirs in the box, the best in the air first.
	var men: Array[SimPlayer] = []
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if p.on_pitch and not p.is_keeper and ctx.restart_spots.has(p.id) \
				and ctx.pitch.in_own_penalty_area(SimConsts.other_team(team), ctx.restart_spots[p.id]):
			men.append(p)
	men.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool: return _aerial_rank(a) > _aerial_rank(b))
	var free: Array[SimPlayer] = []
	for pid in ctx.team_players[SimConsts.other_team(team)]:
		var p := ctx.players[pid]
		if p.on_pitch and not p.is_keeper and not p.in_wall:
			free.append(p)
	# The outlet and the edge: the most attacking, the quickest first.
	free.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		var aa := SimRole.is_attacking(a.role)
		var ab := SimRole.is_attacking(b.role)
		if aa != ab:
			return aa
		return a.attrs.pace > b.attrs.pace)
	var spots := {}
	if free.size() > men.size() + 1:
		spots[free.pop_front().id] = at.call(CORNER_OUTLET)
	if free.size() > men.size():
		spots[free.pop_front().id] = at.call(CORNER_CLEAR)
	free.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool: return _aerial_rank(a) > _aerial_rank(b))
	for i in free.size():
		var p := free[i]
		if i < men.size():
			var man: Vector3 = ctx.restart_spots[men[i].id]
			var to_goal := SimConsts.horizontal(goal - man)
			var d := to_goal.length()
			spots[p.id] = man + (to_goal / d * minf(CORNER_MARK_GAP, d - 0.5) if d > 1.0 else Vector3.ZERO)
		else:
			var k := (i - men.size()) % FK_LINE_Z.size()
			spots[p.id] = at.call(Vector3(-FK_LINE, 0.0, FK_LINE_Z[k]))
	for id in spots:
		var where: Vector3 = spots[id]
		# The law: ten yards from the ball.
		var away := SimConsts.horizontal(where - spot)
		if away.length() < WALL_DISTANCE:
			where = spot + (away.normalized() if away.length() > 0.1 else SimConsts.horizontal(goal - spot).normalized()) * WALL_DISTANCE
		ctx.restart_spots[id] = ctx.pitch.clamp_to_pitch(where, 0.5)


static func penalty(ctx: SimContext, team: int) -> void:
	var spot := ctx.pitch.penalty_spot(team)
	spot.y = SimConsts.BALL_RADIUS
	_begin(ctx, Kind.PENALTY, team, spot)
	# Everyone outside the box except the taker and the keeper.
	for p in ctx.players:
		if p.is_keeper:
			var own := ctx.pitch.own_goal(p.team)
			ctx.restart_spots[p.id] = Vector3(own.x + signf(-own.x) * 0.4, 0.0, 0.0)
			continue
		var dir := ctx.pitch.attack_dir(team)
		var edge := ctx.pitch.half_length - ctx.pitch.penalty_depth - 2.5
		ctx.restart_spots[p.id] = Vector3(edge * dir, 0.0, ctx.rng.range_float(-14.0, 14.0))
	var taker := _best_finisher(ctx, team)
	if taker != null:
		ctx.restart_taker = taker.id
		ctx.restart_spots[taker.id] = spot - Vector3(dir_of(ctx, team) * TAKER_STANCE, 0.0, 0.0)
	_snap_everyone(ctx)


static func dir_of(ctx: SimContext, team: int) -> float:
	return ctx.pitch.attack_dir(team)


# --- Shared machinery -------------------------------------------------------


## Whether a restart sets the shape's ball on the spot and each side's phase
## from who takes it (`_begin`). On since 2026-10-24; false is the engine
## before it.
static var restart_phase := true


static func _begin(ctx: SimContext, kind: int, team: int, spot: Vector3) -> void:
	ctx.in_play = false
	ctx.phase = SimConsts.Phase.SET_PIECE
	ctx.restart_kind = kind
	ctx.restart_team = team
	ctx.restart_pos = spot
	ctx.restart_ticks = 0
	ctx.restart_hold = 0
	ctx.restart_taker = -1
	ctx.restart_spots.clear()
	SimExecution.cancel_all(ctx)
	_clear_wall(ctx)
	ctx.corner_target = Vector3.INF
	ctx.corner_planted = false
	ctx.restart_set_since = -1
	ctx.restart_run_up = false
	ctx.restart_cut = false
	ctx.ball.reset(spot)
	ctx.ball.last_touch_team = team
	ctx.ball.last_touch_player = -1
	if restart_phase:
		# A restart is a fact: the side taking it has the ball and the other
		# does not, and the ball is on the spot. The spots below are built off
		# the shape, which read whatever the two sides were doing before the
		# whistle -- a side fouled the moment it won the ball stood its free
		# kick in its defending shape, behind the ball (owner, 2026-10-24), and
		# the side that had just scored stood the kick-off in its attacking
		# one, every man pushed onto halfway. At a kick-off neither side has it
		# yet, so both stand in their defending shape.
		ctx.shape_ball = Vector3(spot.x, 0.0, spot.z)
		for t in ctx.shape_phase.size():
			ctx.shape_phase[t] = 1.0 if t == team and kind != Kind.KICKOFF else 0.0
		ctx.sync_man_phase()
	ctx.offside_pending = -1
	ctx.log_event(SimTelemetry.Ev.SET_PIECE, {
		"kind": kind,
		"team": team,
		"pos": spot,
		"minute": ctx.minute(),
	})


## Where a player stands for a restart.
##
## The kicking side's outfielders push out, on the rule in `RESTART_SHAPE_DEPTH`.
## The keeper does not -- he is either taking it or minding the goal.
##
## `push_defenders` gives the other side the same imaginary ball, and it is what
## a goal kick needs. The rule above was written for the kicking side alone, and
## the missing half is what put an opponent's chest in front of the ball.
## `SimShape.shape_position` slides a shape toward the ball; measured in the
## frame the defending side attacks in, a ball on the six-yard line sits
## forty-seven metres up the pitch, so `BALL_PULL_X` carried their whole team
## seventeen metres onto it. A front line standing seventeen metres inside the
## opposition half by formation ended up on the edge of the penalty area, which
## is exactly where a goal kick struck along the grass hits somebody.
##
## With it on, both sides build their shape around the same point and the point
## is the halfway line: the kicking side comes up off its own goal line, the
## defending side drops back off the box, and the forty metres between the two
## banks is the picture a goal kick makes. It is off for an own-half free kick,
## where the defending side pressing high is a choice it is entitled to make.
static func _restart_shape(ctx: SimContext, p: SimPlayer, spot: Vector3, team: int, push_up: bool, push_defenders: bool = false) -> Vector3:
	if p.is_keeper:
		return SimKeeper.station(ctx, p, spot)
	var mine := p.team == team
	if not push_up or (not mine and not push_defenders):
		return SimShape.shape_position(ctx, p)
	var canonical := ctx.pitch.orient(p.team, spot)
	var limit := -ctx.pitch.half_length * RESTART_SHAPE_DEPTH
	# Deep in his own half for the kicking side, far up it for the defending one:
	# the same line, met from either direction, and the shape is built at it.
	if (canonical.x >= limit) if mine else (canonical.x <= -limit):
		return SimShape.shape_position(ctx, p)
	canonical.x = limit if mine else -limit
	canonical.y = 0.0
	return SimShape.shape_position(ctx, p, ctx.pitch.orient(p.team, canonical))


## Puts everyone at their shape position, pushes the defending side back the
## required distance, and picks the nearest attacker as the taker.
static func _default_spots(ctx: SimContext, spot: Vector3, team: int, clearance_radius: float, pick_taker := true, push_up := false, push_defenders := false) -> void:
	for p in ctx.players:
		var target := _restart_shape(ctx, p, spot, team, push_up, push_defenders)
		if p.team != team:
			var away := target - spot
			away.y = 0.0
			var d := away.length()
			if d < clearance_radius:
				var dir := away / d if d > 0.1 else (ctx.pitch.own_goal(p.team) - spot).normalized()
				target = spot + dir * clearance_radius
		ctx.restart_spots[p.id] = ctx.pitch.clamp_to_pitch(target, 0.5)
	if not pick_taker:
		return
	var taker := _nearest_of(ctx, team, spot, true)
	if taker != null:
		ctx.restart_taker = taker.id
		ctx.restart_spots[taker.id] = _taker_stance(ctx, spot, team)


## Where the two sides stand for a corner.
##
## **The z offsets are mirrored onto the flag the corner is taken from.** They
## were not, and the same near-post/far-post pattern was therefore laid out the
## same way round whichever side the ball came from -- so one flank's corner put
## the bodies where the ball swings and the other put them where it does not,
## from one list. Measured on the scenario pair, which is the same corner twice
## and differs in nothing else: `corner-left` won 0.4 headers a trial and scored
## 20%, `corner-right` 0.1 and 10%, and 28% of right corners ran the clock out
## with nobody having attacked the ball at all.
##
## **And the defenders are dealt in order rather than by `p.id % 7`.** Ten
## outfielders onto seven offsets by their id meant three spots held two men
## each, standing on the same square metre, while other spots stood empty.
static func _corner_spots(ctx: SimContext, team: int, spot: Vector3) -> void:
	if corner_roles:
		_corner_role_spots(ctx, team, spot)
		return
	var goal := ctx.pitch.target_goal(team)
	var dir := ctx.pitch.attack_dir(team)
	# Positive on the flag the corner is being taken from, so the first offset of
	# each list is the near post whichever side it comes from.
	var side: float = signf(spot.z) if absf(spot.z) > 1e-3 else 1.0
	var attackers := 0
	var defenders := 0
	for p in ctx.players:
		if p.team == team:
			if p.is_keeper:
				ctx.restart_spots[p.id] = ctx.pitch.own_goal(p.team) + Vector3(dir * 14.0, 0.0, 0.0)
				continue
			# Attackers fill the box; one stays out for the second ball.
			var offsets := [Vector3(-6.0, 0.0, -4.0), Vector3(-9.0, 0.0, 2.0), Vector3(-4.5, 0.0, 5.0), Vector3(-12.0, 0.0, -1.0), Vector3(-16.0, 0.0, 4.0), Vector3(-2.5, 0.0, -1.0)]
			var o: Vector3 = offsets[attackers % offsets.size()]
			attackers += 1
			ctx.restart_spots[p.id] = ctx.pitch.clamp_to_pitch(goal + Vector3(o.x * dir, 0.0, o.z * side), 0.5)
		else:
			if p.is_keeper:
				ctx.restart_spots[p.id] = ctx.pitch.own_goal(p.team) + Vector3(-dir * 1.0, 0.0, 0.0)
				continue
			# Defenders mark, spread across the six-yard area and the spot.
			var d_offsets := [Vector3(-5.0, 0.0, -3.0), Vector3(-7.5, 0.0, 1.0), Vector3(-4.0, 0.0, 4.5), Vector3(-11.0, 0.0, -2.0), Vector3(-3.0, 0.0, 0.5), Vector3(-14.0, 0.0, 3.0), Vector3(-9.0, 0.0, 6.0)]
			var d: Vector3 = d_offsets[defenders % d_offsets.size()]
			defenders += 1
			ctx.restart_spots[p.id] = ctx.pitch.clamp_to_pitch(goal + Vector3(d.x * dir, 0.0, d.z * side), 0.5)
	var taker := _nearest_of(ctx, team, spot, true)
	if taker != null:
		ctx.restart_taker = taker.id
		ctx.restart_spots[taker.id] = _taker_stance(ctx, spot, team)
	# The keeper of the defending side stands on the line.
	_snap_nobody(ctx)


## Experiment switch: a corner is stood for by role, not by dealing every
## outfielder of both sides onto six or seven spots in the box, which put the
## whole of both teams in the area with two men to some spots and nobody back
## (`tools/_restart_sheet.gd`: nine of theirs and ten of ours in the box). With
## it the attacking side sends its `CORNER_BOX` best in the air into the box,
## puts one on the D for the second ball and one short, and keeps the rest
## back at halfway; the defending side keeps its keeper on the line, leaves a
## forward up, puts a man on the edge of the box, marks each man in the box
## goal-side with its best in the air and covers the near post and the six-yard
## area with the rest. On since 2026-10-24; false is the engine before it.
static var corner_roles := true
const CORNER_BOX := 5
## The attackers' places in the box, near post first (goal-relative, x out of
## the goal, z toward the flag the corner comes from), and where the two at the
## edge stand. The routine sends the two the spots put deepest to the posts.
const CORNER_BOX_SPOTS := [Vector3(-5.5, 0.0, 3.5), Vector3(-6.5, 0.0, -4.0), Vector3(-3.0, 0.0, 0.5),
	Vector3(-11.0, 0.0, 0.0), Vector3(-9.5, 0.0, -7.0)]
const CORNER_EDGE := Vector3(-20.0, 0.0, -2.0)
const CORNER_SHORT := Vector3(-10.0, 0.0, 25.0)
## How far goal-side of his man a marker stands, and the zones.
const CORNER_MARK_GAP := 1.2
const CORNER_ZONES := [Vector3(-1.0, 0.0, 3.0), Vector3(-4.5, 0.0, 1.8), Vector3(-4.5, 0.0, -2.2)]
const CORNER_CLEAR := Vector3(-19.0, 0.0, 0.0)


## A man's worth in the air, for who goes into the box and who marks there.
## Experiment switch: nobody is left on halfway at a corner. The defending
## side left its forward there and the attacking side kept two men back for
## him; in the DFL tracking the defending side kept every man within 30 m of
## its goal at 49 corners of 51, and the attacking side's last man stood 33 m
## from the goal it attacked, not on halfway (`docs/REFERENCE_SHAPES.md`).
## The forward stands at `CORNER_OUTLET`, outside the box on the far side,
## for the ball out; the two kept back stand `CORNER_REST` from goal,
## `CORNER_REST_Z` either side of the middle. On since 2026-10-25; false is
## the engine before it.
static var corner_rest := true
const CORNER_OUTLET := Vector3(-21.0, 0.0, -14.0)
const CORNER_REST := 33.0
const CORNER_REST_Z := 9.0


## Experiment switch: a corner is taken by the side's best crosser on the
## pitch, not by whoever stood nearest the flag. Off, in `view3d --world 4`
## the corners went to wingers and strikers with crossing 0.16-0.28 while the
## side had better on the pitch, and 3 of 7 went out untouched. With
## `SimTouch.curl_margin`, three matches: out untouched 5 of 15 -> 1 of 11;
## `corner-right` cleared 12% -> 88%, `corner-left` 62% -> 38% (8 trials).
## On since 2026-10-25; false is the nearest man.
static var corner_taker_best := true


## The outfielder on the pitch with the best crossing.
static func _best_crosser(ctx: SimContext, team: int) -> SimPlayer:
	var best: SimPlayer = null
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if p.on_pitch and not p.is_keeper and (best == null or p.attrs.crossing > best.attrs.crossing):
			best = p
	return best


static func _aerial_rank(p: SimPlayer) -> float:
	return p.attrs.heading + (SimAerial.leap_reach(p) - SimAerial.LEAP_REF)


static func _corner_role_spots(ctx: SimContext, team: int, spot: Vector3) -> void:
	var goal := ctx.pitch.target_goal(team)
	var dir := ctx.pitch.attack_dir(team)
	var side: float = signf(spot.z) if absf(spot.z) > 1e-3 else 1.0
	var at := func(o: Vector3) -> Vector3:
		return ctx.pitch.clamp_to_pitch(goal + Vector3(o.x * dir, 0.0, o.z * side), 0.5)
	var taker := _best_crosser(ctx, team) if corner_taker_best else _nearest_of(ctx, team, spot, true)
	if taker != null:
		ctx.restart_taker = taker.id
		ctx.restart_spots[taker.id] = _taker_stance(ctx, spot, team)
	# The attacking side.
	var ours: Array[SimPlayer] = []
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if not p.on_pitch:
			continue
		if p.is_keeper:
			ctx.restart_spots[p.id] = ctx.pitch.own_goal(team) + Vector3(dir * 14.0, 0.0, 0.0)
		elif taker == null or p.id != taker.id:
			ours.append(p)
	ours.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool: return _aerial_rank(a) > _aerial_rank(b))
	var box: Array[SimPlayer] = ours.slice(0, mini(CORNER_BOX, ours.size()))
	var rest: Array[SimPlayer] = ours.slice(box.size())
	# The most defensive of the rest stay back, the others go to the edge.
	rest.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		var da := SimRole.is_defensive(a.role)
		var db := SimRole.is_defensive(b.role)
		if da != db:
			return da
		return a.attrs.passing < b.attrs.passing)
	var back := mini(2, rest.size())
	for i in rest.size():
		var p := rest[i]
		if i < back:
			# At halfway, either side of the middle, where their forward is left;
			# with `corner_rest` nobody is, and they stand `CORNER_REST` out.
			var z := (6.0 + 8.0 * float(i)) * (1.0 if i % 2 == 0 else -1.0)
			var x := dir * 2.0
			if corner_rest:
				x = goal.x - dir * CORNER_REST
				z = CORNER_REST_Z * (1.0 if i % 2 == 0 else -1.0)
			ctx.restart_spots[p.id] = ctx.pitch.clamp_to_pitch(Vector3(x, 0.0, z), 0.5)
		elif i == back:
			ctx.restart_spots[p.id] = at.call(CORNER_EDGE)
		else:
			ctx.restart_spots[p.id] = at.call(CORNER_SHORT)
	for i in box.size():
		ctx.restart_spots[box[i].id] = at.call(CORNER_BOX_SPOTS[i % CORNER_BOX_SPOTS.size()])
	# The defending side.
	var them: Array[SimPlayer] = []
	for pid in ctx.team_players[SimConsts.other_team(team)]:
		var p := ctx.players[pid]
		if not p.on_pitch:
			continue
		if p.is_keeper:
			ctx.restart_spots[p.id] = ctx.pitch.own_goal(p.team) + Vector3(-dir * 1.0, 0.0, 0.0)
		else:
			them.append(p)
	# The forward left up and the man on the edge: the most attacking, the
	# quickest first.
	them.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		var aa := SimRole.is_attacking(a.role)
		var ab := SimRole.is_attacking(b.role)
		if aa != ab:
			return aa
		return a.attrs.pace > b.attrs.pace)
	if them.size() > 0:
		var outlet := Vector3(dir * 1.0, 0.0, 0.0)
		if corner_rest:
			outlet = at.call(CORNER_OUTLET)
		ctx.restart_spots[them[0].id] = ctx.pitch.clamp_to_pitch(outlet, 0.5)
	if them.size() > 1:
		ctx.restart_spots[them[1].id] = at.call(CORNER_CLEAR)
	var markers: Array[SimPlayer] = them.slice(mini(2, them.size()))
	markers.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool: return _aerial_rank(a) > _aerial_rank(b))
	for i in markers.size():
		var p := markers[i]
		if i < box.size():
			# Goal-side of the man at that spot.
			var man: Vector3 = ctx.restart_spots[box[i].id]
			var to_goal := SimConsts.horizontal(goal - man)
			var d := to_goal.length()
			ctx.restart_spots[p.id] = ctx.pitch.clamp_to_pitch(
				man + (to_goal / d * minf(CORNER_MARK_GAP, d - 0.5) if d > 1.0 else Vector3.ZERO), 0.5)
		else:
			var zones := CORNER_ZONES + [CORNER_CLEAR + Vector3(4.0, 0.0, 8.0)]
			ctx.restart_spots[p.id] = at.call(zones[(i - box.size()) % zones.size()])
	_snap_nobody(ctx)


## Teleports everyone to their restart spot: at the whistle for kickoffs and
## penalties, where play has genuinely stopped, and at the cut for the rest
## (`cut`), facing the ball rather than the goal they attack.
static func _snap_everyone(ctx: SimContext, face_ball := false) -> void:
	for p in ctx.players:
		# A man sent off has a spot from the shape like anyone, and is not on it.
		if p.on_pitch and ctx.restart_spots.has(p.id):
			p.pos = ctx.restart_spots[p.id]
			p.vel = Vector3.ZERO
			var goal := ctx.restart_pos if face_ball else ctx.pitch.target_goal(p.team)
			if face_ball and p.dist_to(goal) < 0.5:
				goal = ctx.pitch.target_goal(p.team)
			p.facing = atan2(goal.z - p.pos.z, goal.x - p.pos.x)
			p.look_target = Vector3.INF
			p.body_slaved = true


## For restarts where players jog into position rather than appearing there.
static func _snap_nobody(_ctx: SimContext) -> void:
	pass


static func _nearest_of(ctx: SimContext, team: int, point: Vector3, exclude_keeper: bool) -> SimPlayer:
	var best: SimPlayer = null
	var best_d := INF
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if not p.on_pitch or (exclude_keeper and p.is_keeper):
			continue
		var d := p.dist_to(point)
		if d < best_d:
			best_d = d
			best = p
	return best


static func _best_finisher(ctx: SimContext, team: int) -> SimPlayer:
	var best: SimPlayer = null
	var best_score := -INF
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		var score: float = p.attrs.finishing + p.attrs.composure * 0.5
		if score > best_score:
			best_score = score
			best = p
	return best


# --- Ticking ----------------------------------------------------------------


## How long the ball sits before this restart may be taken.
##
## The long wait is for the restarts where both sides have somewhere to be: a
## goal kick and an own-half free kick, where the kicking side is pushing out on
## the rule in `RESTART_SHAPE_DEPTH`, and a corner or a penalty, where the box
## has to fill up. Everything else -- a throw-in, a kickoff, a free kick already
## high up the pitch -- is taken as soon as the taker reaches the ball, which is
## the difference between a quick restart and a slow one and is worth keeping.
## Floors for the compressed delays below, in ticks at 60 Hz: 0.3 s, 1.2 s, 2 s.
const MIN_DELAY_FLOOR := 18
const SETTLE_FLOOR := 72
## And the free kick near their goal, whose box men come from further. See
## `_min_delay`.
const FK_BOX_SETTLE := SimConsts.TICK_HZ * 6
const FK_BOX_FLOOR := SimConsts.TICK_HZ * 3
const MAX_WAIT_FLOOR := 120


## A restart delay under a compressed clock.
##
## Dead time is denominated in real seconds while the match budget is not, so
## compression multiplies what a restart costs as a share of the match: three
## seconds over a goal kick is a twentieth of a percent of a real ninety and a
## fiftieth of a three-minute one. Forty restarts a match at that price is most
## of the football.
##
## It does not divide all the way down, and the floors are the point. Part of
## every delay is players physically going somewhere — the kicking side pushing
## thirteen metres up the pitch on `RESTART_SHAPE_DEPTH`, the box filling for a
## corner — and no clock rate makes a body cover that ground faster. A settle
## compressed to a tenth of a second is the bug `SETTLE_DELAY` was written to
## fix, arriving from the other direction. What pays for the shorter window is
## the players being sent to their spots at a sprint instead of a jog, in
## `update`.
static func _compress(ctx: SimContext, ticks: int, floor_ticks: int) -> int:
	var rate: float = maxf(ctx.config.clock_rate, 1.0)
	return maxi(int(round(float(ticks) / rate)), mini(floor_ticks, ticks))


static func _min_delay(ctx: SimContext) -> int:
	match ctx.restart_kind:
		Kind.GOAL_KICK, Kind.PENALTY, Kind.CORNER:
			return _compress(ctx, SETTLE_DELAY, SETTLE_FLOOR)
		Kind.FREE_KICK, Kind.INDIRECT_FREE_KICK:
			var canonical := ctx.pitch.orient(ctx.restart_team, ctx.restart_pos)
			if canonical.x < -ctx.pitch.half_length * RESTART_SHAPE_DEPTH:
				return _compress(ctx, SETTLE_DELAY, SETTLE_FLOOR)
			# And a free kick near their goal, for the same reason a corner gets
			# it: the box has to fill. Nobody takes one of these in two thirds of
			# a second, and the engine did -- measured on `fk-shot`, the delivery
			# was struck at 0.68 s with the nearest of ours still 34 m from goal
			# and walking, so `_load_box` had sent four men into a box the ball
			# reached before they did. The wall going up costs the same wait
			# whether the taker ends up shooting or crossing.
			#
			# It gets a longer floor than the goal kick's, for the reason the
			# floor exists at all: the ground is different. A goal kick's push-out
			# is thirteen metres, and `_load_box` brings men from midfield -- 25 to
			# 35 of them, measured on the same row -- which no clock rate makes
			# them cover faster.
			if canonical.x > ctx.pitch.half_length - FK_DELIVERY_RANGE:
				return _compress(ctx, FK_BOX_SETTLE, FK_BOX_FLOOR)
			return _compress(ctx, MIN_DELAY, MIN_DELAY_FLOOR)
		_:
			return _compress(ctx, MIN_DELAY, MIN_DELAY_FLOOR)


## The cut. A restart was taken off how far men had walked: a goal kick after
## 1.2 s at the default clock, with the shape still on its way out (owner,
## 2026-10-24). Instead the ball lies dead for `CUT_AFTER`, everyone is put on
## his spot at once (the picture cuts, as a broadcast does), and the kick waits
## from there: a corner or a free kick for the signal, anything else for
## `CUT_SET`. Both are the deliberate part of a restart and compress with the
## clock, to their floors. Kick-offs and penalties snap at the whistle already.
## On since 2026-10-24; false is the engine before it.
static var cut := true
const CUT_AFTER := SimConsts.TICK_HZ * 2
const CUT_AFTER_FLOOR := 45
const CUT_SET := SimConsts.TICK_HZ * 2
const CUT_SET_FLOOR := 45
## Experiment switch: at the cut everyone looks round (`SimPerception.look_round`).
## Perception does not run over a dead ball, so a taker priced his kick off
## where his teammates stood before the cut put them on their spots: at a
## free kick on halfway every man he believed in was behind him, and he
## lofted it back to where the full-back had been. Paired over 138 moments
## it parted 5% and moved nothing. On since 2026-10-25; false is the engine
## before it.
static var cut_looks := true


static func _cuts(ctx: SimContext) -> bool:
	return cut and ctx.restart_kind != Kind.KICKOFF and ctx.restart_kind != Kind.PENALTY


static func update(ctx: SimContext) -> void:
	ctx.restart_ticks += 1
	if _cuts(ctx) and not ctx.restart_cut and ctx.restart_ticks >= _compress(ctx, CUT_AFTER, CUT_AFTER_FLOOR):
		_snap_everyone(ctx, true)
		if cut_looks:
			SimPerception.look_round(ctx)
		ctx.restart_cut = true
	for p in ctx.players:
		if not p.on_pitch:
			continue
		if ctx.restart_spots.has(p.id):
			# Three quarter pace is a side walking back into shape, which is what
			# a restart looks like when there is time for it. A compressed match
			# has correspondingly less, and the delays above come down with it,
			# so the same reorganisation has to be covered at a hurry instead.
			var pace: float = lerpf(0.75, 1.0, clampf((ctx.config.clock_rate - 1.0) / 9.0, 0.0, 1.0))
			p.steer_to(ctx.restart_spots[p.id], p.max_speed() * pace)
			if p.in_wall:
				p.look_target = ctx.restart_pos
		else:
			p.desired_vel = Vector3.ZERO

	var taker: SimPlayer = null
	if ctx.restart_taker >= 0 and ctx.restart_taker < ctx.players.size():
		taker = ctx.players[ctx.restart_taker]
	# The planted foot over a dead ball: the taker is at the ball and winding
	# up (`_take`), the ball is dead until the strike, and the corner's runners
	# keep going to their posts meanwhile.
	if taker != null and taker.strike_at >= 0:
		if ctx.restart_kind == Kind.CORNER and ctx.corner_planted:
			_steer_corner_runners(ctx)
		SimExecution.tick_windups(ctx)
		return
	if taker == null or not taker.on_pitch:
		taker = _nearest_of(ctx, ctx.restart_team, ctx.restart_pos, ctx.restart_kind != Kind.GOAL_KICK)
	if taker == null:
		ctx.in_play = true
		return
	# Restarts do not go through `SimDuel`, so this is the only thing stopping a
	# taker striking the ball from out of reach. It was a loose 1.4 m, which is
	# now visibly a stride short of the ball.
	var ready := taker.dist_to(ctx.restart_pos) <= SimConsts.CONTROL_RANGE
	if ready:
		ctx.restart_hold += 1
	# The corner routine: as the taker comes to the flag the runs go, and he
	# strikes it a moment later so they arrive with the ball. Off his distance
	# rather than off `ready`: a corner taker stops a stride short and is taken
	# by the timeout, so `ready` never came. The movement ladder does not run
	# over a dead ball, so the runners are steered from here until it does.
	# A corner or a free kick waits for the referee: everyone at his spot,
	# then `SIGNAL_DELAY` of standing there, then the kick. The two-second
	# timeout used to take every corner before a man had crossed the box
	# (owner, 2026-09-02); the cap is `SET_PIECE_WAIT` now.
	var waited: bool
	if _cuts(ctx) and not ctx.restart_cut:
		return
	if _waits_for_the_signal(ctx.restart_kind):
		if ctx.restart_set_since < 0 and _everyone_set(ctx):
			ctx.restart_set_since = ctx.restart_ticks
		var cap := _compress(ctx, SET_PIECE_WAIT, SET_PIECE_WAIT)
		var signal_at: int = cap if ctx.restart_set_since < 0 else mini(ctx.restart_set_since + _compress(ctx, SIGNAL_DELAY, SIGNAL_DELAY), cap)
		if not ctx.restart_run_up:
			# Waiting at his run-up, facing the ball.
			taker.look_target = ctx.restart_pos
			if ctx.restart_ticks < signal_at:
				return
			# The signal: he goes to the ball, and the corner routine's runs go
			# with him -- his run-up is their head start.
			ctx.restart_run_up = true
			var back := SimConsts.horizontal(ctx.restart_pos - _taker_target(ctx, ctx.restart_pos, taker.team)).normalized()
			ctx.restart_spots[taker.id] = ctx.restart_pos + back * TAKER_STANCE
			if ctx.restart_kind == Kind.CORNER:
				_corner_plant(ctx)
		taker.look_target = Vector3.INF
		taker.steer_to(ctx.restart_spots[taker.id], taker.max_speed(), 0.15)
		if ctx.restart_kind == Kind.CORNER and ctx.corner_planted:
			_steer_corner_runners(ctx)
		ready = taker.dist_to(ctx.restart_pos) <= SimConsts.CONTROL_RANGE
		waited = ctx.restart_ticks >= cap
	else:
		var due := _min_delay(ctx)
		if _cuts(ctx):
			due = _compress(ctx, CUT_AFTER, CUT_AFTER_FLOOR) + _compress(ctx, CUT_SET, CUT_SET_FLOOR)
		if ctx.restart_ticks < due:
			return
		waited = ctx.restart_ticks >= maxi(due, _compress(ctx, MAX_WAIT, MAX_WAIT_FLOOR))
	if not ready and not waited:
		return
	# A goal kick is not taken while an opponent is still in the area. He is
	# already walking out of it -- `goal_kick` put his spot outside -- so this
	# only ever holds the ball for the second or two that takes, and the timeout
	# above is still the backstop against a restart that never happens.
	if ctx.restart_kind == Kind.GOAL_KICK and not waited and not _area_is_clear(ctx):
		return
	if not ready:
		# Nobody got there. Put the taker on the ball rather than stalling.
		taker.pos = ctx.restart_pos - (ctx.restart_pos - ctx.pitch.own_goal(taker.team)).normalized() * (SimConsts.CONTROL_RANGE * 0.7)
		taker.vel = Vector3.ZERO
	_take(ctx, taker)


## The corner's runners are steered from here: the movement ladder does not
## run over a dead ball.
static func _steer_corner_runners(ctx: SimContext) -> void:
	for pid in ctx.corner_runners:
		if pid >= 0 and pid < ctx.players.size():
			var runner := ctx.players[pid]
			var point := SimOffBall.destination_for(ctx, runner)
			if not is_inf(point.x):
				runner.steer_to(point, runner.max_speed() * 0.9, 0.6)


## The taker is at the ball: what he plays is decided now, and the kick is
## either struck at once (a throw, a knock-off) or wound up for
## (`SimExecution.wind_up`), the ball dead until `release` strikes it.
static func _take(ctx: SimContext, taker: SimPlayer) -> void:
	ctx.ball.reset(ctx.restart_pos)
	ctx.restart_taker = taker.id
	if ctx.restart_kind == Kind.THROW_IN:
		# It leaves his hands, not the grass. Over his own head rather than over
		# the spot, because that is where his hands are; he is standing behind the
		# line, so the ball is still behind it.
		ctx.ball.pos = Vector3(taker.pos.x, THROW_HEIGHT, taker.pos.z)
	taker.touch_cooldown = 0.0
	# A man standing over a dead ball has set his body, and the aim error charged
	# by `SimStrikeModel.facing_penalty` should not be reading whichever way he happened
	# to be jogging when he arrived. A throw-in taker walks out to the line facing
	# the touchline, so without this every throw is played over his own shoulder.
	# He is set looking upfield, which is what a taker does; a restart he then
	# plays backwards is still charged for it, and should be.
	var upfield := SimConsts.horizontal(ctx.pitch.target_goal(taker.team) - taker.pos)
	if upfield.length() > 1e-3:
		taker.facing = atan2(upfield.z, upfield.x)
	var act := {}
	match ctx.restart_kind:
		Kind.KICKOFF:
			act = _plan_kickoff(ctx, taker)
		Kind.THROW_IN:
			act = {"throw": true}
		Kind.GOAL_KICK:
			act = _plan_goal_kick(ctx, taker)
		Kind.CORNER:
			act = _plan_corner(ctx, taker)
		Kind.PENALTY:
			act = _plan_penalty(ctx, taker)
		_:
			act = _plan_free_kick(ctx, taker)
	var seconds := 0.0
	if act.has("action"):
		seconds = SimExecution.windup_of(ctx, taker, act)
	if seconds > 0.0:
		SimExecution.wind_up(ctx, taker, act, seconds, true)
		# A priced pass is the open-play act, and its man is told as in open
		# play (`SimExecution.execute`).
		if act.get("priced", false):
			SimReceiving.announce(ctx, taker, act, seconds)
		return
	if act.get("priced", false):
		SimReceiving.announce(ctx, taker, act, 0.0)
	release(ctx, taker, act)


## The ball comes into play: struck as planned, the wall going up with a
## shot, and the restart is over. Called by `SimExecution.fire` at the end of
## the taker's wind-up, or by `_take` at once for a kick with none.
static func release(ctx: SimContext, taker: SimPlayer, act: Dictionary) -> void:
	ctx.in_play = true
	ctx.phase = SimConsts.Phase.BUILD_UP
	taker.touch_cooldown = 0.0
	if ctx.restart_kind == Kind.KICKOFF:
		ctx.log_event(SimTelemetry.Ev.KICKOFF, {"team": taker.team, "minute": ctx.minute()})
	if act.has("throw"):
		_take_throw(ctx, taker)
	elif act.has("dribble"):
		SimTouch.dribble(ctx, taker, act["dribble"], 0.4)
	elif int(act.get("action", -1)) == SimDecision.Action.CLEAR:
		SimTouch.clearance(ctx, taker)
	else:
		SimExecution.strike(ctx, taker, act)
		if int(act["action"]) == SimDecision.Action.SHOOT:
			# The wall goes up with the strike. `SimDuel.block_chance` already
			# judges it as a body that jumps; this is the body doing it.
			for pid in ctx.restart_wall:
				ctx.players[pid].play_anim(SimConsts.Anim.JUMP, 0.5)
	ctx.restart_kind = -1
	ctx.restart_taker = -1
	ctx.restart_spots.clear()
	# The wall has done its job the tick the ball is struck (`commit_blocks`
	# runs inside the strike); from here they are footballers again.
	_clear_wall(ctx)


static func _plan_kickoff(ctx: SimContext, taker: SimPlayer) -> Dictionary:
	var mate := _pass_option(ctx, taker, 24.0, -1.0)
	if mate == null:
		return {"dribble": ctx.pitch.target_goal(taker.team) - taker.pos}
	return {"action": SimDecision.Action.GROUND_PASS, "point": mate.pos, "pace": 3.5, "target": mate.id}


## How far this man can throw it.
static func throw_range(taker: SimPlayer) -> float:
	return lerpf(THROW_SHORT, THROW_LONG, taker.attrs.strength * 0.7 + taker.attrs.technique * 0.3)


## Who to throw it to.
##
## The old rule was "the nearest teammate ahead of me with the most space around
## him", and it is wrong in both halves. Nearest-with-space picks the man
## standing in an empty corner behind the play as readily as the man who has come
## to meet it, because it never asks what the ball would be worth when it got
## there; and requiring him to be forward of the taker throws away the ball back
## down the line, which is the safest throw in football and the one a side under
## pressure actually wants.
##
## So it is scored the way an open-play pass is scored, in the same units: what
## the team is worth with the ball there, times the chance of it arriving. Pitch
## control answers the second part and now counts the crowd, so a man with two
## opponents around him prices below a man with one. Retention is on the books
## through `SimPossessionValue.possession_value`, which is what keeps the short throw
## competitive with the hopeful one up the line -- and, since that term stopped
## being flat, what stops the safe throw back down the line being free.
##
## Deliberately not softmaxed. A throw-in is taken by a man standing still with
## the game stopped and as long as he likes to look, which is the one moment in a
## match where the best option genuinely should be taken.
static func _throw_target(ctx: SimContext, taker: SimPlayer) -> SimPlayer:
	var reach := throw_range(taker)
	var best: SimPlayer = null
	var best_score := -INF
	for pid in ctx.team_players[taker.team]:
		var p := ctx.players[pid]
		if p.id == taker.id or not p.on_pitch or p.is_keeper:
			continue
		var d := p.dist_to(taker.pos)
		if d < 2.5 or d > reach:
			continue
		# A throw-in cannot be offside, but the man who is offside from it is
		# about to be in an offside position for whatever comes next, and a ball
		# thrown to him is a ball thrown away.
		var arrival := p.pos + p.vel * 0.35
		var control := ctx.value.control_at(ctx, arrival, taker.team, taker.id)
		var threat := ctx.value.xt_at(taker.team, arrival, ctx.pitch)
		# The ball is in the air and slow, and every metre of it is a metre the
		# defence has to close him down in. Longer throws are worth less than
		# their landing point says they are.
		var flight: float = 1.0 - clampf(d / reach, 0.0, 1.0) * 0.25
		var score := control * (threat + SimPossessionValue.possession_value(ctx, taker.team, arrival)) * flight
		if score > best_score:
			best_score = score
			best = p
	return best


static func _take_throw(ctx: SimContext, taker: SimPlayer) -> void:
	if priced_throws:
		var priced := _priced_kick(ctx, taker, THROW_ACTS, throw_range(taker))
		if not priced.is_empty() and int(priced.get("target", -1)) >= 0:
			var to: Vector3 = priced["point"]
			var span := SimConsts.horizontal_length(to - ctx.ball.pos)
			SimTouch.lofted_pass(ctx, taker, to, clampf(0.45 + span * 0.035, 0.45, 1.25), int(priced["target"]),
				SimTelemetry.Touch.THROW_IN)
			return
	var mate := _throw_target(ctx, taker)
	if mate == null:
		SimTouch.clearance(ctx, taker, Vector3.INF, true)
		return
	var d := taker.dist_to(mate.pos)
	# Every throw-in is a ball out of the hands and over the head, so every one of
	# them is lofted. It used to be rolled along the floor under nine metres,
	# which is not a throw-in and cannot be animated as one.
	var lead := mate.pos + mate.vel * 0.3
	SimTouch.lofted_pass(ctx, taker, lead, clampf(0.45 + d * 0.035, 0.45, 1.25), mate.id, SimTelemetry.Touch.THROW_IN)


static func _plan_goal_kick(ctx: SimContext, taker: SimPlayer) -> Dictionary:
	if priced_restarts and not SimPatterns.keeper_plays_short(ctx, taker.team):
		var priced := _priced_kick(ctx, taker, GOAL_KICK_ACTS)
		if not priced.is_empty():
			return priced
	var tactics := ctx.tactics(taker.team)
	var go_long := ctx.rng.unit_float() < clampf(0.25 + tactics.directness * 0.7, 0.0, 0.95)
	# A named routine overrides the default: "keeper plays short" is a thing the
	# player installed, so it should visibly happen and be counted.
	if SimPatterns.keeper_plays_short(ctx, taker.team) and _pass_option(ctx, taker, 26.0, 0.0) != null:
		go_long = false
		SimPatterns.note_keeper_short(ctx, taker.team)
	if go_long:
		var target := _long_ball_target(ctx, taker.team)
		var mate := ctx.nearest_to(target, taker.team, taker.id)
		return {"action": SimDecision.Action.LOFTED_PASS, "point": target, "flight": 2.2,
			"target": mate.id if mate != null else -1}
	var mate := _pass_option(ctx, taker, 26.0, 0.0)
	if mate == null:
		return {"action": SimDecision.Action.CLEAR}
	return {"action": SimDecision.Action.GROUND_PASS, "point": mate.pos, "pace": 4.0, "target": mate.id}


## Experiment switch: a goal kick and a free kick out of shooting and
## delivering range (`FK_DELIVERY_RANGE`; inside it the box is loaded and the
## ball goes in) are chosen from the open-play list, priced as any pass is
## (the lane, the man it is for, the plan's directness), instead of scripted:
## a goal kick went long to the furthest man up 60% of the time whatever was
## around him, and a free kick to the teammate with the most grass round him
## whatever stood in the lane. On since 2026-10-24; false is the engine
## before it.
static var priced_restarts := true
const GOAL_KICK_ACTS := [SimDecision.Action.GROUND_PASS, SimDecision.Action.LOFTED_PASS,
	SimDecision.Action.THROUGH_BALL]
const FREE_KICK_ACTS := [SimDecision.Action.GROUND_PASS, SimDecision.Action.LOFTED_PASS,
	SimDecision.Action.THROUGH_BALL, SimDecision.Action.CROSS]
## Experiment switch: a throw-in goes where the open-play list prices best,
## to a man within `throw_range`, and is thrown there. It went to whoever
## scored best on control and the grass's worth, with length charged a
## quarter at the most and a ball back never weighed against what it keeps,
## so the throw went 6 m and forward 97% of the time against real football's
## 15 m and forward 45%, back 44% (`tools/_restart_acts.gd`,
## `docs/reference/set_piece_acts.md`). With it 9 m, forward 52%, back 48%
## over eight matches. On since 2026-10-25; false is the engine before it.
static var priced_throws := true
const THROW_ACTS := [SimDecision.Action.GROUND_PASS, SimDecision.Action.THROUGH_BALL,
	SimDecision.Action.LOFTED_PASS]


## The taker's pick among `acts` from the list open play would offer him, or
## empty when it offers none; with `reach`, only balls to a man that ends
## within it.
static func _priced_kick(ctx: SimContext, taker: SimPlayer, acts: Array, reach := INF) -> Dictionary:
	SimDecision._generate(ctx, taker)
	var kept: Array[Dictionary] = []
	for c in SimDecision.candidates:
		if acts.has(int(c["action"])) and (is_inf(reach) or (int(c.get("target", -1)) >= 0
				and SimConsts.horizontal_length(c.get("point", Vector3.INF) - ctx.ball.pos) <= reach)):
			kept.append(c)
	if kept.is_empty():
		return {}
	SimDecision.candidates.clear()
	SimDecision.candidates.append_array(kept)
	var chosen := SimDecision._softmax_pick(ctx, taker)
	chosen["priced"] = true
	return chosen


## The referee's signal. A corner or a free kick is not taken until everyone
## is within `SET_TOLERANCE` of his spot, and then not for `SIGNAL_DELAY`
## more; `SET_PIECE_WAIT` is the cap for a side that never gets there. Not
## compressed: dead time is priced in real seconds (INVARIANTS), and two
## seconds of a referee's arm is two seconds.
const SIGNAL_DELAY := SimConsts.TICK_HZ * 2
const SET_TOLERANCE := 1.5
const SET_PIECE_WAIT := SimConsts.TICK_HZ * 10

## How far behind the ball the taker of a corner or free kick waits, on the
## line from where he is going to send it: a run-up, facing the ball, rather
## than a man standing over it with his back to the goal.
const RUN_UP := 3.5
## How far inside the touchline a thrower stands.
const THROW_INSIDE := 0.3


## Where the taker stands over a dead ball: at his run-up for a corner or a
## free kick, a stride behind it otherwise.
static func _taker_stance(ctx: SimContext, spot: Vector3, team: int) -> Vector3:
	# A thrower stands at the line. Behind it, the ball leaves his hands out of
	# play (`SimBall.over_touch_line`) and the throw goes to the other side;
	# walking there he stopped a stride short and never showed it, but the cut
	# (`cut`) puts him on his spot exactly.
	if ctx.restart_kind == Kind.THROW_IN:
		return spot - Vector3(0.0, 0.0, signf(spot.z) * THROW_INSIDE)
	var back := SimConsts.horizontal(spot - _taker_target(ctx, spot, team))
	if back.length() < 1e-3:
		back = SimConsts.horizontal(spot - ctx.pitch.target_goal(team))
	back = back.normalized()
	if _waits_for_the_signal(ctx.restart_kind):
		return spot + back * RUN_UP
	return spot + back * TAKER_STANCE


## Where the taker is sending it, as far as his stance is concerned.
static func _taker_target(ctx: SimContext, spot: Vector3, team: int) -> Vector3:
	var goal := ctx.pitch.target_goal(team)
	if ctx.restart_kind == Kind.CORNER:
		return goal - Vector3(ctx.pitch.attack_dir(team) * 6.0, 0.0, 0.0)
	return goal


static func _waits_for_the_signal(kind: int) -> bool:
	return kind == Kind.CORNER or kind == Kind.FREE_KICK or kind == Kind.INDIRECT_FREE_KICK


static func _everyone_set(ctx: SimContext) -> bool:
	for p in ctx.players:
		if not p.on_pitch or not ctx.restart_spots.has(p.id):
			continue
		if p.dist_to(ctx.restart_spots[p.id]) > SET_TOLERANCE:
			return false
	return true

## One corner routine, so a corner is not whatever the box happens to do. The
## delivery names a post; the two men the spots put deepest for it are sent
## to that post and the other on the signal (`SimOffBall.plant`, a `BOX`
## run), so the ball and the runs are aimed at the same point and the man
## arrives rather than stands. Near post `CORNER_NEAR_SHARE` of the time,
## far post the rest.
const CORNER_NEAR_SHARE := 0.6
const CORNER_NEAR := Vector3(-5.5, 0.0, 3.2)
const CORNER_FAR := Vector3(-6.5, 0.0, -4.0)
const CORNER_RUN_SECONDS := 3.0


## Chooses the routine at the restart: which post, and which two go.
static func _corner_choose(ctx: SimContext, team: int, spot: Vector3) -> void:
	var goal := ctx.pitch.target_goal(team)
	var dir := ctx.pitch.attack_dir(team)
	var side: float = signf(spot.z) if absf(spot.z) > 1e-3 else 1.0
	var near_post := goal + Vector3(CORNER_NEAR.x * dir, 0.0, CORNER_NEAR.z * side)
	var far_post := goal + Vector3(CORNER_FAR.x * dir, 0.0, CORNER_FAR.z * side)
	var to_near := ctx.rng.chance(CORNER_NEAR_SHARE)
	ctx.corner_target = near_post if to_near else far_post
	ctx.corner_other = far_post if to_near else near_post
	ctx.corner_planted = false
	# The runners: the two attackers the spots put deepest in the box.
	var runners: Array[SimPlayer] = []
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if p.is_keeper or not p.on_pitch or p.id == ctx.restart_taker:
			continue
		if not ctx.restart_spots.has(p.id):
			continue
		if SimConsts.horizontal_length(goal - ctx.restart_spots[p.id]) > 20.0:
			continue
		runners.append(p)
	runners.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		return SimConsts.horizontal_length(goal - ctx.restart_spots[a.id]) \
			> SimConsts.horizontal_length(goal - ctx.restart_spots[b.id]))
	ctx.corner_runners.clear()
	for i in mini(2, runners.size()):
		ctx.corner_runners.append(runners[i].id)


## Sends the routine's runners, once.
static func _corner_plant(ctx: SimContext) -> void:
	if ctx.corner_planted or is_inf(ctx.corner_target.x):
		return
	ctx.corner_planted = true
	var points := [ctx.corner_target, ctx.corner_other]
	for i in ctx.corner_runners.size():
		var pid := ctx.corner_runners[i]
		if pid >= 0 and pid < ctx.players.size():
			SimOffBall.plant(ctx, ctx.players[pid], SimOffBall.BOX, points[i], CORNER_RUN_SECONDS)


## The swing on a corner is the taker's foot, and it used to be the flag he
## stood at: `-signf(taker.pos.z)`, which reads the same for both ends of the
## pitch while the goal being attacked does not. `SimStrikeModel.curl_for` asks the
## only question that decides it -- `docs/THE_FOOTBALL.md` 36 -- and a
## right-footer at the left flag whips it in; `SimExecution.strike` draws it.
static func _plan_corner(ctx: SimContext, taker: SimPlayer) -> Dictionary:
	if is_inf(ctx.corner_target.x):
		_corner_choose(ctx, taker.team, ctx.restart_pos)
	_corner_plant(ctx)
	var target := ctx.corner_target
	var aim := Vector3(target.x, 2.1, target.z + ctx.rng.range_float(-0.8, 0.8))
	var mate: SimPlayer = null
	if ctx.corner_runners.size() > 0 and ctx.corner_runners[0] < ctx.players.size():
		mate = ctx.players[ctx.corner_runners[0]]
	if mate == null:
		mate = ctx.nearest_to(target, taker.team, taker.id)
	ctx.corner_target = Vector3.INF
	return {"action": SimDecision.Action.CROSS, "point": aim, "flight": 1.35,
		"target": mate.id if mate != null else -1}


static func _plan_penalty(ctx: SimContext, taker: SimPlayer) -> Dictionary:
	var goal := ctx.pitch.target_goal(taker.team)
	var side: float = 1.0 if ctx.rng.chance(0.5) else -1.0
	var aim := Vector3(goal.x, ctx.rng.range_float(0.3, 1.5), side * (ctx.pitch.goal_half_width - 0.6) * ctx.rng.range_float(0.55, 0.95))
	return {"action": SimDecision.Action.SHOOT, "aim": aim, "power": 0.72, "first_time": false, "success": 0.78}


static func _plan_free_kick(ctx: SimContext, taker: SimPlayer) -> Dictionary:
	var goal := ctx.pitch.target_goal(taker.team)
	var distance := SimConsts.horizontal_length(goal - ctx.restart_pos)
	var direct_allowed := ctx.restart_kind == Kind.FREE_KICK
	if direct_allowed and distance < 30.0 and ctx.rng.chance(0.6):
		var z: float = ctx.rng.range_float(-1.0, 1.0) * (ctx.pitch.goal_half_width - 0.5)
		if not ctx.restart_wall.is_empty():
			# Round the wall: the side the keeper has, not the one the wall
			# stands across. The wall covers the near post.
			var near_z: float = signf(ctx.restart_pos.z) if absf(ctx.restart_pos.z) > 0.3 else 1.0
			z = -near_z * (ctx.pitch.goal_half_width - 0.5) * ctx.rng.range_float(0.45, 1.0)
		var aim := Vector3(goal.x, ctx.rng.range_float(0.6, 2.0), z)
		# Whipped, the way a free kick taker strikes it: his foot's own bend,
		# and over a wall the dip that gets it up at their heads and down under
		# the bar (`SimStrikeModel.FK_DIP`).
		var technique := clampf(taker.attrs.technique, 0.0, 1.0)
		var sign: float = 1.0 if SimStrikeModel.striking_foot(taker, aim - ctx.restart_pos) \
			== SimAttributes.FOOT_RIGHT else -1.0
		return {"action": SimDecision.Action.SHOOT, "aim": aim, "power": 0.8, "first_time": false,
			"success": 0.08, "curl": SimStrikeModel.SHOT_CURL_BENT * technique * sign,
			"dip": SimStrikeModel.FK_DIP * technique if not ctx.restart_wall.is_empty() else 0.0}
	if distance < 42.0:
		var aim := goal - Vector3(ctx.pitch.attack_dir(taker.team) * 9.0, -2.0, 0.0)
		var mate := ctx.nearest_to(Vector3(aim.x, 0.0, aim.z), taker.team, taker.id)
		return {"action": SimDecision.Action.CROSS, "point": aim, "flight": 1.5,
			"target": mate.id if mate != null else -1}
	# Out of delivering range: no box was loaded, and the kick is a pass.
	if priced_restarts:
		var priced := _priced_kick(ctx, taker, FREE_KICK_ACTS)
		if not priced.is_empty():
			return priced
	var option := _pass_option(ctx, taker, 30.0, 0.1)
	if option == null:
		return {"action": SimDecision.Action.CLEAR}
	return {"action": SimDecision.Action.GROUND_PASS, "point": option.pos, "pace": 4.0, "target": option.id}


## Nearest teammate within range, optionally requiring them to be forward of the
## taker (`forwardness` > 0) or behind (`< 0`).
static func _pass_option(ctx: SimContext, taker: SimPlayer, max_range: float, forwardness: float) -> SimPlayer:
	var dir := ctx.pitch.attack_dir(taker.team)
	var best: SimPlayer = null
	var best_score := -INF
	for pid in ctx.team_players[taker.team]:
		var p := ctx.players[pid]
		if p.id == taker.id or not p.on_pitch:
			continue
		var d := p.dist_to(taker.pos)
		if d < 3.0 or d > max_range:
			continue
		var relative := (p.pos.x - taker.pos.x) * dir
		if forwardness > 0.0 and relative < 0.0:
			continue
		if forwardness < 0.0 and relative > 4.0:
			continue
		# Prefer a teammate with space.
		var opponent := ctx.nearest_opponent(p)
		var space := opponent.dist_to(p.pos) if opponent != null else 20.0
		var score: float = space - d * 0.2
		if score > best_score:
			best_score = score
			best = p
	return best


static func _long_ball_target(ctx: SimContext, team: int) -> Vector3:
	var dir := ctx.pitch.attack_dir(team)
	var best: SimPlayer = null
	var best_x := -INF
	for pid in ctx.team_players[team]:
		var p := ctx.players[pid]
		if not p.on_pitch or p.is_keeper:
			continue
		if p.pos.x * dir > best_x:
			best_x = p.pos.x * dir
			best = p
	if best == null:
		return Vector3(dir * 10.0, 0.0, 0.0)
	return Vector3(best.pos.x + dir * 4.0, 0.0, best.pos.z)
