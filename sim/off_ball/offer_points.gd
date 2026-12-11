class_name SimOfferPoints
extends RefCounted
## Where each kind of offer goes: the show, space, the run in behind, wide, the box, the decoy, the second ball and the pocket.


# --- The three ways of offering ---------------------------------------------


## How close a marker has to be to that spot before it is worth stepping off him.
const SHOW_MARKED := 5.0


## How far he steps off a defender sitting on the spot he is coming to. Across
## the line to the ball rather than along it, so he opens the angle without
## giving up the distance.
const SHOW_STEP := 3.2


## He has to be far enough out for coming short to mean anything, and near
## enough that he is a candidate to be found at all.
const SHOW_MIN := 13.0
const SHOW_MAX := 22.0


## Where a man showing for it stops.
##
## Deliberately outside ten metres: the swarm invariant counts bodies inside
## that radius, and a support run that reads as football must not be the thing
## that makes a team look like it is collapsing on the ball. What makes this
## read as coming to meet it is the movement -- brisk, on a tight deadband --
## and not the last metre and a half of the distance.
const SHOW_DISTANCE := 10.5


## With the man on the ball badly needing him (`SimOffBall.show_need_for`), a
## man nearer than `SHOW_MIN` shows too -- marked, he steps off to an angle
## with a clear line, which is the whole of showing that close -- and one a
## little further than `SHOW_MAX` comes.
const SHOW_MIN_TIGHT := 6.0
const SHOW_MAX_TIGHT := 26.0


## How far round from his own line a man showing looks for his angle, at
## `positioning` 1, in steps of `SHOW_ANGLE_STEP`; at 0 he comes straight at
## the ball. Under `SimOffBall.shows_by_need`.
const SHOW_ANGLE_MAX := PI / 4.0
const SHOW_ANGLE_STEP := PI / 9.0
## The room a show point wants from the nearest teammate, or from where the
## other man showing is going: closer, the two crowd one lane.
const SHOW_ROOM := 8.0
## What each step round from his own line costs: the run across.
const SHOW_ANGLE_COST := 0.1


## Coming to meet the man on the ball: a point a supporting distance out,
## stepped off whoever is sitting on it. On the line between them, or, the
## better his positioning, at an angle round it with a clearer line and room
## from his teammates.
static func show_point(ctx: SimContext, p: SimPlayer, team: int, ball: Vector3, tight := false) -> Vector3:
	var away := SimConsts.horizontal(p.pos - ball)
	var d := away.length()
	if d < (SHOW_MIN_TIGHT if tight else SHOW_MIN) or d > (SHOW_MAX_TIGHT if tight else SHOW_MAX):
		return Vector3.INF
	var dir := away / d
	var steps := 0
	if SimOffBall.shows_by_need:
		steps = int(floor(SHOW_ANGLE_MAX * p.attrs.positioning / SHOW_ANGLE_STEP + 1e-6))
	if steps == 0:
		return _show_on(ctx, team, ball, dir)
	var best := Vector3.INF
	var best_score := -INF
	for k in range(-steps, steps + 1):
		var point := _show_on(ctx, team, ball, dir.rotated(Vector3.UP, float(k) * SHOW_ANGLE_STEP))
		var score := SimOffBall.lane_open(ctx, ball, point, team) * _show_room(ctx, p, point) \
			* (1.0 - SHOW_ANGLE_COST * float(absi(k)))
		if score > best_score:
			best_score = score
			best = point
	return best


## How much room `point` has from `p`'s teammates, 0.3 to 1: the nearest of
## them, at where he is going if he is showing too.
static func _show_room(ctx: SimContext, p: SimPlayer, point: Vector3) -> float:
	var near := INF
	for mid in ctx.team_players[p.team]:
		var m := ctx.players[mid]
		if mid == p.id or not m.on_pitch or m.is_keeper:
			continue
		var at := ctx.offer_point[mid] if ctx.offer_intent[mid] == SimOffBall.SHOW else m.pos
		near = minf(near, SimConsts.horizontal_length(at - point))
	return clampf(near / SHOW_ROOM, 0.3, 1.0)


## The show point along `dir` from the ball.
static func _show_on(ctx: SimContext, team: int, ball: Vector3, dir: Vector3) -> Vector3:
	var point := ball + dir * SHOW_DISTANCE
	# Step across the line rather than along it: the angle opens, the distance
	# does not change, and he does not end up receiving it on the marker's toes.
	var marker := ctx.nearest_to(point, SimConsts.other_team(team))
	if marker != null and not marker.is_keeper and marker.dist_to(point) < SHOW_MARKED:
		var lateral := Vector3(-dir.z, 0.0, dir.x)
		var side: float = signf(lateral.dot(SimConsts.horizontal(point - marker.pos)))
		if is_zero_approx(side):
			side = 1.0
		point += lateral * side * SHOW_STEP
	# The lane, not just the marker. The filter on support measured as almost
	# entirely the lane --
	# the men were there and unmarked, and the ball could not reach them. So a
	# man showing into a blocked line takes one more lateral step, to whichever
	# side opens it. The quota is untouched: this is effort from the men
	# already coming, not more men coming.
	if SimOffBall.lane_open(ctx, ball, point, team) < 0.75:
		var lat := Vector3(-dir.z, 0.0, dir.x)
		var best_pt := point
		var best_open := SimOffBall.lane_open(ctx, ball, point, team)
		for step in [SHOW_STEP, SHOW_STEP * 1.6]:
			for sgn in [1.0, -1.0]:
				var cand := ctx.pitch.clamp_to_pitch(point + lat * (sgn * step), 1.5)
				var o := SimOffBall.lane_open(ctx, ball, cand, team)
				if o > best_open + 0.05:
					best_open = o
					best_pt = cand
			if best_open >= 0.85:
				break
		point = best_pt
	return ctx.pitch.clamp_to_pitch(Vector3(point.x, 0.0, point.z), 1.5)


## Probe distances and directions for a move into space, in the canonical
## attacking frame.
##
## Two rings, and the far one is the point. At one ring of six metres the most
## ambitious thing this layer could express was a shuffle, and it measured as one:
## 545 moves into space in ten minutes, averaging *plus one point eight metres up
## the pitch*, found by the ball 3% of the time. That is not a man moving into
## space to give somebody an option, it is a man adjusting his footing, and it is
## the whole of why a side with the ball in its own half has nothing on but a
## square pass.
##
## The far ring only goes forward. Sideways at fourteen metres is a man leaving
## his station for no reason, and backwards at any distance is what the station
## already is -- holding it is scored as `NONE` from the same function, so a
## backward probe could only ever be a worse version of standing still. That is
## also why the near ring lost the one it had.
const SPACE_PROBE := 6.0
const SPACE_PROBE_FAR := 14.0
const SPACE_PROBES := [
	Vector3(SPACE_PROBE, 0.0, 0.0),
	Vector3(SPACE_PROBE * 0.7, 0.0, SPACE_PROBE * 0.7),
	Vector3(SPACE_PROBE * 0.7, 0.0, -SPACE_PROBE * 0.7),
	Vector3(0.0, 0.0, SPACE_PROBE),
	Vector3(0.0, 0.0, -SPACE_PROBE),
	Vector3(SPACE_PROBE_FAR, 0.0, 0.0),
	Vector3(SPACE_PROBE_FAR * 0.75, 0.0, SPACE_PROBE_FAR * 0.66),
	Vector3(SPACE_PROBE_FAR * 0.75, 0.0, -SPACE_PROBE_FAR * 0.66),
]


## Moving off into a pocket. A local ascent like the one in SimMovement, but
## over a value that includes whether the ball could be played there at all --
## which is the difference between finding space and standing in it.
##
## Probed around the station, so the pocket he finds is an offset from the shape
## and travels with it rather than a place he wanders off to and stays.
static func space_point(ctx: SimContext, p: SimPlayer, team: int, ball: Vector3, base: Vector3, lp: float = -1.0) -> Vector3:
	var lane_w := SimOffBall.lane_power(p) if lp < 0.0 else lp
	var best := Vector3.INF
	var best_value := -INF
	for i in SPACE_PROBES.size():
		var probe := ctx.pitch.clamp_to_pitch(base + ctx.pitch.orient(team, SPACE_PROBES[i]), 1.5)
		if SimConsts.horizontal_length(probe - ball) > SimOffBall.RANGE:
			continue
		var v := SimOffBall.value_of(ctx, p, team, ball, probe, 0.5, lane_w)
		if v > best_value:
			best_value = v
			best = probe
	# If the station's passing lane is shadowed, also probe stepping
	# perpendicular to the ball line so `SPACE` can open a clean passing angle
	# without drifting away from his band.
	var to_base := SimConsts.horizontal(base - ball)
	var bd := to_base.length()
	if bd >= 5.5 and bd <= 26.0 and SimOffBall.lane_open(ctx, ball, base, team) < 0.72:
		var lat := Vector3(-to_base.z / bd, 0.0, to_base.x / bd)
		for step in [3.5, 5.5]:
			for sgn in [1.0, -1.0]:
				var cand := ctx.pitch.clamp_to_pitch(base + lat * (sgn * step), 1.5)
				if SimConsts.horizontal_length(cand - ball) > SimOffBall.RANGE:
					continue
				var cv := SimOffBall.value_of(ctx, p, team, ball, cand, 0.5, lane_w)
				if cv > best_value:
					best_value = cv
					best = cand
	# Drop into the pocket between the lines: the one probe that is aimed at
	# the opponents' shape rather than at fixed offsets from his own.
	var pocket := pocket_point(ctx, p, team, base)
	if pocket != Vector3.INF and SimConsts.horizontal_length(pocket - ball) <= SimOffBall.RANGE:
		# The first man into the pocket is worth far more than the second, and the
		# value function cannot say so: it prices a patch of grass, and the grass
		# between the lines is just as good whether or not a teammate is already
		# standing in it. So a side with nobody linking and a side with two both
		# read the same, and the layer fills the pocket or leaves it empty by
		# accident.
		#
		# The owner's ask (2026-08-15) is exactly this shape: "one midfielder
		# dropping to meet the defenders is fine; there have to be link players."
		# Coming short is already rationed to one by `QUOTA`; being *between the
		# lines* was rationed by nothing and valued as ordinary space. Measured,
		# 78% of touches were in the middle third and 12% in the final third.
		#
		# Stated as a lift on the empty pocket rather than a quota, because the
		# football is that the pocket is worth occupying, not that a second man
		# there is illegal -- and because a lift keeps it a value the softmax can
		# still lose.
		var lift := POCKET_LIFT
		if not _anyone_between_the_lines(ctx, team, p.id, pocket):
			lift = POCKET_LIFT_FIRST
		var pv := SimOffBall.value_of(ctx, p, team, ball, pocket, 0.5, lane_w) * lift
		if pv > best_value:
			best_value = pv
			best = pocket
	if best == Vector3.INF:
		return best
	# Handed back as a displacement from the station, not as a place to stand.
	return best - base


## Dropping off. Who it is for: a defender whose station is level with the
## ball or behind it (`DROP_LEVEL` ahead at most), a short pass from it
## (`DROP_MIN` to `DROP_MAX`). When: a ball played to him now would be met at
## his station -- one of theirs on him within `DROP_MET` seconds of it
## (`time_on_it`). Where: the least step off his station (`DROP_STEPS`,
## canonical attacking frame, in order) that leaves him `DROP_TIME` seconds on
## it with the line from the ball open, or failing that the one that buys
## most, `DROP_GAIN` at least; never inside `DROP_FLOOR` of his own goal line.
const DROP_MIN := 9.0
const DROP_MAX := 24.0
const DROP_LEVEL := 3.0
const DROP_MET := 0.15
const DROP_TIME := 0.5
const DROP_GAIN := 0.4
const DROP_FLOOR := 14.0
const DROP_STEPS: Array[Vector3] = [
	Vector3(-5.0, 0.0, 0.0),
	Vector3(-5.0, 0.0, 4.0),
	Vector3(-5.0, 0.0, -4.0),
	Vector3(-8.0, 0.0, 0.0),
]
## The strike before the ball sets off, in `time_on_it`.
const DROP_STRIKE := 0.3


## The seconds `p` would have on a ball played from `ball` to `point` now: the
## first of theirs he knows of to the point, less the ball's way there or his
## own, the later. `SimPassModel.receiver_time`'s question, asked by the man
## the ball would be for.
static func time_on_it(ctx: SimContext, p: SimPlayer, team: int, ball: Vector3, point: Vector3) -> float:
	var travel := SimDecision._pass_travel(ctx, SimConsts.horizontal_length(point - ball), team) + DROP_STRIKE
	var there := maxf(travel, SimValueField.time_to_arrive(p, point, 0.0))
	var soonest := INF
	for oid in ctx.opponent_ids(team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		var seen := SimPerception.believed_pos(ctx, p, o)
		if SimConsts.horizontal_length(seen - point) > SimPassModel.RECEIVER_TIME_RANGE:
			continue
		soonest = minf(soonest, SimValueField.time_to_arrive_from(o, seen, point, o.reaction))
	return soonest - there


static func drop_point(ctx: SimContext, p: SimPlayer, team: int, ball: Vector3, base: Vector3) -> Vector3:
	if p.role != SimRole.CB and p.role != SimRole.FB and p.role != SimRole.DM:
		return Vector3.INF
	var dir := ctx.pitch.attack_dir(team)
	if (base.x - ball.x) * dir > DROP_LEVEL:
		return Vector3.INF
	var d := SimConsts.horizontal_length(base - ball)
	if d < DROP_MIN or d > DROP_MAX:
		return Vector3.INF
	var now := time_on_it(ctx, p, team, ball, base)
	var lane_shut := SimOffBall.lane_open(ctx, ball, base, team) < 0.65
	if now >= DROP_MET and not lane_shut:
		return Vector3.INF
	var best := Vector3.INF
	var best_time := now + DROP_GAIN
	var best_open := SimOffBall.lane_open(ctx, ball, base, team) if lane_shut else 1.0
	for step in DROP_STEPS:
		var point := ctx.pitch.clamp_to_pitch(base + ctx.pitch.orient(team, step), 1.5)
		if point.x * dir < -(ctx.pitch.half_length - DROP_FLOOR):
			continue
		var lo := SimOffBall.lane_open(ctx, ball, point, team)
		if lo < 0.7:
			continue
		var t := time_on_it(ctx, p, team, ball, point)
		if now < DROP_MET:
			if t >= DROP_TIME:
				return point
			if t > best_time:
				best_time = t
				best = point
		elif t >= DROP_MET and lo > best_open + 0.15:
			best_open = lo
			best = point
	return best


## How much of a break is on for this side, read off the man who won the ball.
##
## `SimPossessionValue.break_on` is the one measurement, so the pass and the run cannot
## disagree about whether the counter is available: it is the regain window
## times how far up the pitch the side that just lost it had committed. Nobody
## exposed, no break, and the whole thing is a no-op.
static func break_lift(ctx: SimContext, team: int, carrier: int) -> float:
	if carrier < 0 or carrier >= ctx.players.size():
		return 0.0
	var c := ctx.players[carrier]
	if c.team != team:
		return 0.0
	return SimPossessionValue.break_on(ctx, c, SimPossessionValue.regain_urgency(ctx, c))


## And what the pressure gate below relaxes to while it is on. A regain happens
## in the most crowded pocket on the pitch, so `BEHIND_MAX_PRESSURE` refuses the
## run at exactly the moment football makes it. The gate is right in settled
## play -- a striker peeling off under pressure with no way of reaching him is a
## man lost -- and the counter is the case it was not written for.
const BEHIND_MAX_PRESSURE_BREAK := 2.2


## The longest run in behind worth setting off on: a sprinter covers about this
## in the window below, and a run that outlasts its own commitment is a man
## chasing a ball that went somewhere else two seconds ago.
const BEHIND_MAX_RUN := 18.0


## How far beyond the line he may already be and still start a run. Past this he
## is not making a run, he is standing offside.
const BEHIND_ONSIDE_SLACK := 1.0


## A runner only goes when the man on the ball can see him go. Above this the
## carrier has his head down and the run is wasted, which is exactly the
## complaint about engines where strikers sprint in behind on a metronome.
const BEHIND_MAX_PRESSURE := 1.05


## Setting off past the last defender.
##
## The line is taken as this player believes it to be, not as it is, which is
## where being caught offside comes from. He must start from onside; the target
## is beyond the line, so whether he is onside when the ball is actually struck
## is a question about the release, and the referee answers it.
static func behind_point(ctx: SimContext, p: SimPlayer, team: int, ball: Vector3, urgency: float, breaking: float = 0.0) -> Vector3:
	if not SimRole.is_attacking(p.role) and p.role != SimRole.CM:
		ctx.tallies.off_ball.behind_why[0] += 1
		return Vector3.INF
	if urgency > lerpf(BEHIND_MAX_PRESSURE, BEHIND_MAX_PRESSURE_BREAK, breaking):
		ctx.tallies.off_ball.behind_why[1] += 1
		return Vector3.INF
	if p.dist_to(ball) > SimOffBall.BEHIND_RANGE:
		ctx.tallies.off_ball.behind_why[2] += 1
		return Vector3.INF
	var dir := ctx.pitch.attack_dir(team)
	# Not worth it from deep in one's own half: the ball cannot be played that
	# far, and a striker who makes the run anyway has left the team a man short
	# for ninety minutes.
	if ball.x * dir < -ctx.pitch.half_length * 0.25:
		ctx.tallies.off_ball.behind_why[3] += 1
		return Vector3.INF
	# Level with the ball or ahead of it. A run in behind from behind the ball is
	# a different move and one the overlap patterns already make.
	if (p.pos.x - ball.x) * dir < -8.0:
		ctx.tallies.off_ball.behind_why[4] += 1
		return Vector3.INF
	var line := SimReferee.believed_offside_line(ctx, p) * dir
	if p.pos.x * dir > line + BEHIND_ONSIDE_SLACK:
		ctx.tallies.off_ball.behind_why[5] += 1
		return Vector3.INF
	var depth: float = minf(line + SimOffBall.BEHIND_DEPTH, ctx.pitch.half_length - 3.0)
	var run: float = depth - p.pos.x * dir
	# Long enough to be a run, short enough to be finished inside the window he
	# is committing to. A "run" he could never complete is a striker jogging
	# hopefully at a spot the ball has long since left. Counted apart because
	# the refusals name different men: too short is the striker already on the
	# shoulder, too long is a midfielder forty metres back.
	if run < 2.0:
		ctx.tallies.off_ball.behind_why[6] += 1
		return Vector3.INF
	if run > BEHIND_MAX_RUN:
		ctx.tallies.off_ball.behind_why[7] += 1
		return Vector3.INF
	ctx.tallies.off_ball.behind_why[8] += 1
	var point := Vector3(depth * dir, 0.0, _channel_z(ctx, p, team, line, dir))
	point = ctx.pitch.clamp_to_pitch(point, 2.0)
	ctx.tallies.off_ball.note_channel(ctx, team, point, line, dir)
	return point


## The run bends into a channel: the gap between two defenders on the line
## nearest to where he already stands. Before this the point was
## `p.pos.z * 0.85` -- his own lane, drifting toward goal -- which aims the run
## at whichever centre-back holds that lane; the through-ball scenario found
## the same fault standing its forwards on fixed lanes (`SimScenarios._gap_lanes`).
## Interior gaps only, for the reason recorded there: in any back four the two
## widest gaps are outside the full-backs, and a ball played there is past the
## through ball's range cap. Wide of the last full-back is the outlet's ground,
## not this run's.
##
## How ragged a line still counts as the line. The scenario uses 2 m against a
## back four it just built flat; a match's line sags a few metres around the
## man the shape is watching.
const BEHIND_LINE_BAND := 4.0
## How far off his own lane a run will bend, and the narrowest gap worth
## bending into: wider than a body with a stride either side.
const BEHIND_CHANNEL_DRIFT := 10.0
const BEHIND_CHANNEL_MIN := 4.0


static func _channel_z(ctx: SimContext, p: SimPlayer, team: int, line: float, dir: float) -> float:
	var fallback: float = p.pos.z * 0.85
	var zs: Array[float] = []
	for oid in ctx.opponent_ids(team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		if absf(o.pos.x * dir - line) > BEHIND_LINE_BAND:
			continue
		zs.append(o.pos.z)
	if zs.size() < 2:
		return fallback
	zs.sort()
	var best := INF
	var best_z := fallback
	for i in zs.size() - 1:
		var width: float = zs[i + 1] - zs[i]
		if width < BEHIND_CHANNEL_MIN:
			continue
		var mid: float = (zs[i] + zs[i + 1]) * 0.5
		var away: float = absf(mid - p.pos.z)
		if away < best:
			best = away
			best_z = mid
	if best > BEHIND_CHANNEL_DRIFT:
		return fallback
	return best_z


## How far a man will run to attack a cross -- a late run from midfield
## included, whose lateness `box_reach` charges -- and how far from the goal
## he can start it.
const BOX_MAX_RUN := 36.0
const BOX_RANGE := 45.0
## Whether he is there for it: 1 if he arrives inside the window, decaying to 0
## across `BOX_LATE`. One function, so the target he picks and the score the run
## gets are the same question asked once.
## Holding width: the outlet on the touchline.
##
## The stations already put a full-back at 23 m and a winger at 25, and off the
## trace they stand there -- in possession a winger is in the wide fifth two
## samples in three. What they were not was *found*: the touch heatmap read no
## touches at all in either wide fifth, because the only offers a wide man could
## make were `show` and `space`, and both bring him inside. Coming to meet the
## ball from the touchline is a run toward the middle.
##
## This is the opposite offer: he goes to the line and stays on it, a few metres
## ahead of the ball, on the side the lane from the ball is open. It is what a
## full-back does while his centre-half has the ball and what a winger does while
## the midfield is being pressed, and it is the ball a switch of play is aimed at.
## Ahead of the ball because a level outlet is a square pass and a side that plays
## square is what the owner watched; but not past the last defender, which would
## make it a run in behind wearing a different name (`point_for` clamps it onside
## the same way).
##
## No test on where the ball is along the pitch. In its own half this is the
## outlet out of the back; in the final third it is the winger holding the width
## for the cross and the cut-back, which are the two acts the engine has from
## there and could not reach because nobody was standing where they start.
const WIDE_MARGIN := 4.0
const WIDE_AHEAD := 8.0
## The ball has to be at least this much nearer the middle than the point, or he
## is not an outlet -- he is the man beside the ball.
const WIDE_INBOARD := 8.0
const WIDE_MIN := 8.0
const WIDE_MAX_RUN := 16.0
## How far he drops back along the line to open a shut lane.
const WIDE_DROP := 5.0


static func wide_point(ctx: SimContext, p: SimPlayer, team: int, ball: Vector3) -> Vector3:
	if p.role != SimRole.FB and p.role != SimRole.WIDE:
		ctx.tallies.off_ball.wide_why[0] += 1
		return Vector3.INF
	var dir := ctx.pitch.attack_dir(team)
	# His flank is the station's, not the patch of grass he is on: a winger who
	# has come inside still belongs to the side he came from.
	var side: float = signf(SimShape.shape_position(ctx, p).z)
	if side == 0.0:
		side = signf(p.pos.z)
	if side == 0.0:
		side = 1.0
	var margin := WIDE_MARGIN
	if SimShape.touchline_margin:
		margin = SimShape.margin_of(ctx, p)
	var z: float = side * (ctx.pitch.half_width - margin)
	if signf(ball.z) == side and absf(ball.z) > absf(z) - WIDE_INBOARD:
		ctx.tallies.off_ball.wide_why[1] += 1
		return Vector3.INF
	var line := SimReferee.believed_offside_line(ctx, p) * dir
	var x: float = minf(ball.x * dir + WIDE_AHEAD, line - ONSIDE_MARGIN)
	x = clampf(x, -ctx.pitch.half_length + 6.0, ctx.pitch.half_length - 4.0)
	var point := Vector3(x * dir, 0.0, z)
	# A shut lane is answered by dropping a few metres along the line, which is
	# what the man does: he comes back to the angle rather than in to the ball.
	if SimOffBall.lane_open(ctx, ball, point, team) < 0.7:
		var back := Vector3((x - WIDE_DROP) * dir, 0.0, z)
		if SimOffBall.lane_open(ctx, ball, back, team) > SimOffBall.lane_open(ctx, ball, point, team):
			point = back
	if p.dist_to(point) > WIDE_MAX_RUN or SimConsts.horizontal_length(point - ball) < WIDE_MIN:
		ctx.tallies.off_ball.wide_why[2] += 1
		return Vector3.INF
	ctx.tallies.off_ball.wide_why[3] += 1
	return ctx.pitch.clamp_to_pitch(point, 1.5)


static func box_reach(p: SimPlayer, point: Vector3) -> float:
	var arrive := SimValueField.time_to_arrive(p, point, 0.0)
	return clampf(1.0 - maxf(arrive - BOX_WINDOW, 0.0) / BOX_LATE, 0.0, 1.0)


## How long a man has to get there, from the moment he sets off.
##
## Not the flight of the cross, and that mistake cost a whole measurement: scored
## against the flight alone -- about 1.25 s -- the run was worthless to anybody
## further than a dozen metres out, and the gate opened 29 times a match while
## **no player ever attacked a cross**. A run into the box is made before the
## ball is struck. The striker goes when he sees the winger's head come up, and
## what he has is that lead plus the flight.
const BOX_WINDOW := 3.0
## And how much later than that a run is still worth making. A ball at the back
## post is often met by a man still running on to it.
const BOX_LATE := 1.2


## Where a man attacks a cross.
##
## The other half of `SimPassOptions.add_crosses`, and neither is worth anything
## without it. The cross was built to be aimed at the grass rather than at a
## shirt, precisely so it would not need a body standing in the area first --
## but a ball into an area with nobody arriving is still a ball to the
## goalkeeper, and that is what it measured: eleven crosses over three seeds,
## one completed, no shots, with 0.12 players beyond the last defender at any
## moment in the match.
##
## So this is the run that meets it, and the geometry is deliberately the same
## geometry. The three targets are the three the cross is aimed at, and the
## situation that triggers the run is the situation that generates the ball:
## a teammate on it, wide, in the final third.
##
## **The three points are claimed, one man each, and that is the other half of
## `docs/THE_FOOTBALL.md` 29.** Each man scoring his own race was the first
## version, on the argument that the near man would win the near post and the far
## man the far one without anybody coordinating them. Measured, they do spread --
## near post 33-38%, penalty spot around half, far post 15% -- but that is a tally
## over a match and not over a moment: nothing stopped two men racing the same
## point at the same time, and nothing sent anybody to the far post when the spot
## was worth more to all of them. Half of every run went to the penalty spot,
## which is eleven metres, and a headed attempt was struck from a median of twelve.
##
## Football authors the box: one man attacks the near post, one the spot, one the
## far post, and the value of each is that the *set* is covered rather than that
## the point is worth more than the grass beside it. So the assignment is made
## once for the side, best pair first, and each man reads off his own share of it
## -- a pure function of where everybody is standing, so every man computes the
## same one and nobody needs to be told.
static func box_point(ctx: SimContext, p: SimPlayer, team: int, ball: Vector3) -> Vector3:
	if not SimRole.is_attacking(p.role) and p.role != SimRole.CM:
		ctx.tallies.off_ball.box_why[0] += 1
		return Vector3.INF
	# Near enough to the box, not to the ball: the far winger forty-odd metres
	# from a ball on the other flank is twenty from the far post, which is the
	# run he makes. `BOX_MAX_RUN` in the claims and `box_reach` decide.
	if SimConsts.horizontal_length(p.pos - ctx.pitch.target_goal(team)) > BOX_RANGE:
		ctx.tallies.off_ball.box_why[1] += 1
		return Vector3.INF
	var dir := ctx.pitch.attack_dir(team)
	# The ball in the final third, and that is the whole trigger.
	#
	# It used to be `SimPassOptions.add_crosses`'s own test — final third *and* wide — on the
	# argument that a run to meet a ball nobody is going to play is worse than
	# holding shape. Measured, that argument was being made twice. `and which idea
	# he was allowed to have` says the box run was a candidate on 0.1% of the
	# 7824 men considered in a match and that **every man whose job it was, was
	# refused here**: 43% of all of them, against 57% taken by the role test above
	# and nothing left over. Six box runs got made in ninety-three minutes, and the
	# opposition area saw 4.6 touches a team.
	#
	# And the argument it was making is already made, better, one layer down: the
	# run is scored against `none`, which is holding station and is a candidate
	# 100% of the time, and `QUOTA` allows two. Whenever the option did survive to
	# be scored it took 97.2% of the softmax and won — the value layer has never
	# disagreed that attacking the box is the right idea, it was only ever asked in
	# the one situation where the ball was already going there.
	#
	# So the width test goes and the third stays. A cross is one ball that finds a
	# man in the six-yard box; the cutback, the second ball and the through ball
	# are the others, and none of them starts wide.
	#
	# **And now the third goes too, for the same reason, one measurement later.**
	# At the third the run reached the list on 0.6% of the men considered in a full
	# match and **won 90.3% of the times it got there**: the value layer has never
	# once disagreed, and the only thing deciding whether a man attacks the box was
	# this line. The gate it was making is a timing argument -- do not set off
	# before there is a ball to attack -- and timing is what `box_reach` prices,
	# with a window that scores a man at zero if he cannot be there inside
	# `BOX_WINDOW` plus `BOX_LATE`. A man on halfway is refused by that on his legs
	# rather than by a line on the pitch, which is the right refusal: it is his
	# distance from the six-yard box that decides, not the ball's.
	#
	# The football says the same. The striker goes when he sees the winger's head
	# come up, and the winger's head comes up before he crosses the line into the
	# final third -- a run started only once the ball is 35 m from goal is a run
	# started too late, which is `docs/THE_FOOTBALL.md` 29 and the 13 m median a
	# headed attempt is struck from.
	if ball.x * dir <= 0.0:
		var wp_ok := false
		if SimOffBall.box_handshake:
			var wp: Vector3 = wide_pass_target(ctx, team)[0]
			wp_ok = not is_inf(wp.x) and wp.x * dir > 0.0
		if not wp_ok:
			ctx.tallies.off_ball.box_why[2] += 1
			return Vector3.INF
	# Not from a standing start beyond the last man: that is not attacking a
	# cross, it is waiting offside for one. Behind the ball is always onside (Law 11).
	var line := SimReferee.believed_offside_line(ctx, p) * dir
	if SimOffBall.box_handshake:
		line = maxf(line, ctx.ball.pos.x * dir)
	if p.pos.x * dir > line + BEHIND_ONSIDE_SLACK:
		ctx.tallies.off_ball.box_why[3] += 1
		return Vector3.INF
	var claims := _box_claims(ctx, team, ball)
	if not claims.has(p.id):
		ctx.tallies.off_ball.box_why[4] += 1
		return Vector3.INF
	var claim: Array = claims[p.id]
	ctx.tallies.off_ball.box_why[5] += 1
	ctx.tallies.off_ball.box_target[int(claim[1])] += 1
	return ctx.pitch.clamp_to_pitch(claim[0], 2.0)


## What the run into the box is worth when there is a man wide with the ball,
## about to cross it, against when there is not.
##
## This is the trigger the box run used to carry as a *gate* -- `SimPassOptions.add_crosses`'s
## own test, a teammate on it, wide, in the final third -- and removing it was
## right: it refused every man whose job it was, and a cross is not the only ball
## that finds the six-yard box. Removing it also disconnected the two, and the
## measurement says so: box runs went from 6 a match to 44-77, and **the man a
## cross was aimed at was 6 to 16 m off it when it came down**, because the run
## and the ball were being decided in different moments.
##
## So the same fact, kept as timing rather than as worth. Priced -- the run into
## the box lifted while a man is wide -- it was measured at 6 headed attempts for
## 23 shots and 13 goals and struck; `docs/BACKLOG.md`, "Reverted". What is
## left is when the striker goes: he sets off as the winger's head comes up, and
## on any other phase he holds, because where a man should be standing is not what
## a value knob answers.
## Latched per side (`SimContext.cross_until`), because the question is about a
## moment and the answer was being thrown away every tick.


## How long "a cross is coming" outlives the tick that said so.
##
## The run is committed seconds before the ball is struck and this was recomputed
## from nothing every tick, so a carrier a stride off the wide line -- or the
## strike itself, which takes the ball off him -- put the runner straight back to
## holding six metres short, including as the ball came down. Measured before it:
## the release fired on 2, 4 and 31 ticks of a match against 392, 702 and 508
## held.
const CROSS_COMING_HOLD := 1.0


static func cross_coming(ctx: SimContext, team: int) -> bool:
	if ctx.cross_tick[team] != ctx.tick_index:
		ctx.cross_tick[team] = ctx.tick_index
		var wide_now := _wide_on_the_ball(ctx, team)
		if not wide_now and SimOffBall.box_handshake:
			wide_now = not is_inf((wide_pass_target(ctx, team)[0] as Vector3).x)
		if wide_now:
			ctx.cross_until[team] = ctx.tick_index \
				+ int(CROSS_COMING_HOLD * float(SimConsts.TICK_HZ))
	return ctx.tick_index <= int(ctx.cross_until[team])


## Experiment switch: a lofted switch's wind-up is read off the candidate he
## is winding up, so the box runs start at the plant.
static var windup_seen := true


## Whether a pass of `team` is agreed or in flight to a wide final-third
## crossing point: returns `[point, receiver_id]` or `[Vector3.INF, -1]`.
## Fires at the plant (`SimReceiving`) or lofted switch strike/wind-up so box
## runs start while the ball is travelling wide rather than after the winger
## traps it.
static func wide_pass_target(ctx: SimContext, team: int) -> Array:
	var dir := ctx.pitch.attack_dir(team)
	var min_x := ctx.pitch.half_length / 3.0
	var min_z := ctx.pitch.half_width * SimPassOptions.CROSS_WIDE
	# 1. Ground or through pass agreed via `SimReceiving` (plant through flight).
	if SimReceiving.active(ctx) and ctx.receive_for >= 0 and ctx.receive_for < ctx.players.size():
		var rec := ctx.players[ctx.receive_for]
		if rec.team == team and not rec.is_keeper and rec.on_pitch:
			var pt := ctx.receive_point
			if pt.x * dir > min_x and absf(pt.z) > min_z:
				return [pt, rec.id]
	# 2. Lofted switch being wound up by a teammate. The act he is winding up
	# is the candidate under `strike_act["c"]` (`SimExecution.wind_up`); read
	# off `strike_act` itself, this arm never fired.
	for pid in ctx.team_players[team]:
		var passer := ctx.players[pid]
		if passer.strike_at < 0 or not passer.on_pitch:
			continue
		var act: Dictionary = passer.strike_act
		if windup_seen:
			if bool(act.get("restart", false)):
				continue
			act = act.get("c", {})
		if int(act.get("action", -1)) == SimDecision.Action.LOFTED_PASS:
			var pt: Vector3 = act.get("point", Vector3.INF)
			var tid := int(act.get("target", -1))
			if not is_inf(pt.x) and pt.x * dir > min_x and absf(pt.z) > min_z:
				return [pt, tid]
	# 3. Lofted switch already in flight to a wide teammate in the final third.
	if ctx.ball.last_touch_team == team \
			and ctx.ball.last_touch_kind == SimTelemetry.Touch.LOFTED_PASS \
			and ctx.ball.intended_target >= 0 and ctx.ball.intended_target < ctx.players.size():
		var mate := ctx.players[ctx.ball.intended_target]
		if mate.team == team and not mate.is_keeper and mate.on_pitch:
			var dest := SimOffBall.destination_for(ctx, mate)
			var pt := dest if not is_inf(dest.x) else mate.pos
			if pt.x * dir > min_x and absf(pt.z) > min_z:
				return [pt, mate.id]
	return [Vector3.INF, -1]


## How near the ball a man has to be for it to be his, for the release below.
##
## The same three metres `SimContext.update_possession` calls the ball leaving
## him, and asked here rather than reading `ctx.possession_player` because that
## field is -1 the moment an opponent is within 2.2 m of the ball. A full-back
## closing the man about to cross is the situation, not the absence of one, and
## it was reading as nobody being on the ball at all.
const CROSS_CARRIER_REACH := 3.0


## A man of this side on the ball, wide, in the final third.
##
## The gates are `SimPassOptions.add_crosses`'s own and are asked of the ball rather than of
## the man, for the reason they are there: the cross is generated from where the
## ball is.
static func _wide_on_the_ball(ctx: SimContext, team: int) -> bool:
	var carrier := ctx.ball.last_touch_player
	if carrier < 0 or carrier >= ctx.players.size():
		return false
	var c: SimPlayer = ctx.players[carrier]
	if c.team != team or c.is_keeper or not c.on_pitch:
		return false
	var at := ctx.ball.ground_pos()
	if c.dist_to(at) > CROSS_CARRIER_REACH:
		return false
	if at.x * ctx.pitch.attack_dir(team) <= ctx.pitch.half_length / 3.0:
		return false
	return absf(at.z) > ctx.pitch.half_width * SimPassOptions.CROSS_WIDE


## Where the near and far balls are put, as fractions of the six-yard box -- so
## they scale with the pitch, and so they can be named: the near one is across
## the near corner of it, the far one hangs past the far post.
##
## **They used to be the posts themselves**, 3.7 m either side of the middle and
## five and eight metres off the line, which is inside the goal frame. A ball
## nobody met came down in the goal mouth in front of the keeper, and that is
## what it looked like -- *aimed too much towards the goal, so it reads like a
## weak shot* (owner, 2026-08-23). The points are outside the frame now and the
## ball crosses the face of goal instead of arriving in it. Both halves move
## together, because this is the geometry the run uses as well as the ball.
const CROSS_NEAR_WIDE := 0.72
const CROSS_FAR_OUT := 1.7
const CROSS_FAR_WIDE := 0.82


## The three points of the box, in the frame of the side attacking it.
static func box_targets(ctx: SimContext, team: int, ball: Vector3) -> Array:
	var dir := ctx.pitch.attack_dir(team)
	var goal := ctx.pitch.target_goal(team)
	var side: float = signf(ball.z)
	if side == 0.0:
		side = 1.0
	var six := ctx.pitch.goal_area_half_width
	return [
		Vector3(goal.x - dir * ctx.pitch.goal_area_depth, 0.0, side * six * CROSS_NEAR_WIDE),
		Vector3(goal.x - dir * ctx.pitch.penalty_spot_dist, 0.0, 0.0),
		Vector3(goal.x - dir * ctx.pitch.goal_area_depth * CROSS_FAR_OUT, 0.0,
			-side * six * CROSS_FAR_WIDE),
	]


## Who is attacking a given one of the three points, or -1 if nobody is.
##
## The cross asks this. Before it did, `SimPassOptions.add_crosses` picked its target on which
## teammate *could* reach each point -- a race the man had not agreed to run --
## and the man was meanwhile running to a different one of the three, so the ball
## and the run went to different places: measured over three matches, nobody was
## ever within three metres of a cross coming down and the man it was aimed at was
## 6 to 16 m off it, while making a box run.
static func box_claimant(ctx: SimContext, team: int, ball: Vector3, index: int) -> int:
	for pid in _box_claims(ctx, team, ball):
		if int(_box_claims(ctx, team, ball)[pid][1]) == index:
			return pid
	return -1


## Experiment switch: men worth the same at a box point are ranked by who
## arrives first, not by squad number.
static var claim_by_arrival := true


static func _box_claims(ctx: SimContext, team: int, ball: Vector3) -> Dictionary:
	if ctx.box_claim_tick[team] == ctx.tick_index:
		return ctx.box_claims[team]
	var claim_ball := ball
	var wide_tid := -1
	if SimOffBall.box_handshake:
		var wt := wide_pass_target(ctx, team)
		if not is_inf((wt[0] as Vector3).x):
			claim_ball = wt[0]
			wide_tid = int(wt[1])
	var targets := box_targets(ctx, team, claim_ball)
	# Every pair of a man who could go and a point he could take, worth first.
	# The worth is the point's, the race is his, and both belong in the ranking:
	# a man who can only just reach the far post still takes it if nobody better
	# is going, and does not take it off a man who is arriving on time.
	var pairs: Array = []
	# The man on the ball is the one delivering it: a point he claims is a
	# point nobody attacks. Measured in `cross-right`, the winger held one of
	# the three on every trial he was nearest to it.
	var carrier := ctx.ball.last_touch_player
	for pid in ctx.team_players[team]:
		var m: SimPlayer = ctx.players[pid]
		if m.is_keeper or not m.on_pitch or pid == carrier or pid == wide_tid:
			continue
		if not SimRole.is_attacking(m.role) and m.role != SimRole.CM:
			continue
		# The same offside test the caller applies to himself, so a man who would
		# be refused it cannot stand on a point and keep somebody else off it.
		var dir := ctx.pitch.attack_dir(team)
		var line := SimReferee.believed_offside_line(ctx, m) * dir
		if SimOffBall.box_handshake:
			line = maxf(line, ctx.ball.pos.x * dir)
		if m.pos.x * dir > line + BEHIND_ONSIDE_SLACK:
			continue
		for i in targets.size():
			var point: Vector3 = targets[i]
			var run := m.dist_to(point)
			# Long enough to be a run and short enough to be finished while the
			# ball is still worth arriving for, as `BEHIND_MAX_RUN`.
			if run < 2.0 or run > BOX_MAX_RUN:
				continue
			var worth := ctx.value.xt_at(team, point, ctx.pitch) * box_reach(m, point)
			if worth <= 0.0:
				continue
			pairs.append([worth, i, pid, point,
				SimValueField.time_to_arrive(m, point, 0.0) if claim_by_arrival else 0.0])
	# Best pair first. Everyone inside `BOX_WINDOW` of a point is worth the
	# same there, so a tie is the rule and not the exception: it goes to the
	# man who gets there first, and only then to the point and the man so that
	# the order is a fact about the positions rather than about the array.
	# Broken on the id alone, the lower squad number took the point off a man
	# standing beside it.
	pairs.sort_custom(func(a, b):
		if not is_equal_approx(a[0], b[0]):
			return a[0] > b[0]
		if not is_equal_approx(a[4], b[4]):
			return a[4] < b[4]
		if a[1] != b[1]:
			return a[1] < b[1]
		return a[2] < b[2])
	var claims := {}
	var taken := {}
	for pair in pairs:
		var i: int = pair[1]
		var pid: int = pair[2]
		if taken.has(i) or claims.has(pid):
			continue
		taken[i] = true
		claims[pid] = [pair[3], i]
	ctx.box_claim_tick[team] = ctx.tick_index
	ctx.box_claims[team] = claims
	return claims


## The second ball: how far under the duel the man stands, how far away he can
## be and still get there, and what winning the loose ball is worth.
const SECOND_SHORT := 8.0
const SECOND_RANGE := 28.0
const SECOND_WORTH := 1.3
## The pocket between the lines: the least gap between the opponents' back
## line and their midfield line worth dropping into, and the lift the pocket
## carries over an ordinary probe -- the map cannot see "between the lines",
## and the lift is the football statement that a man there is playable and
## facing their goal while nobody's job is to press him.
const POCKET_GAP := 8.0
## How far onside a runner checks back to, and it is not a tuning number.
##
## It was 0.4 m. The line he is checking against is
## `SimReferee.believed_offside_line` -- his *belief*, carrying `SimPerception`'s
## positional noise of 0.35 m for a defender in view and 1.5 m for one behind him
## -- and the flag is thrown against the truth. Holding forty centimetres off a
## line he knows to within a metre and a half is not timing a run finely, it is
## being flagged by arithmetic: about half of those checks put him level or beyond
## the real line.
##
## A metre and a quarter is the noise, near enough, and it is what a striker
## actually does -- he starts from a stride onside, not from the same blade of
## grass. Measured, offsides ran at 12.8 to 13.3 a team per football-90 against a
## §11 ceiling of 12 once the runs this week were given triggers, and the owner had
## already asked for fewer of them by eye.
const ONSIDE_MARGIN := 1.25
const POCKET_LIFT := 1.15
## And what the *first* man in is worth, when nobody is linking yet. See the note
## where it is applied.
const POCKET_LIFT_FIRST := 1.9
## How near the pocket a man has to be to count as already occupying it.
const POCKET_HELD := 9.0


## Where a decoy goes: forward and across the front of the defence, up to the
## line, away from the channel the ball is in -- the dart that drags a marker
## out of the middle without asking for the ball.
static func decoy_point(ctx: SimContext, p: SimPlayer, team: int, ball: Vector3) -> Vector3:
	if not SimRole.is_attacking(p.role):
		return Vector3.INF
	var dir := ctx.pitch.attack_dir(team)
	if ball.x * dir < ctx.pitch.half_length * 0.2:
		return Vector3.INF
	if p.dist_to(ball) > 30.0:
		return Vector3.INF
	var line: float = SimReferee.believed_offside_line(ctx, p) * dir
	if p.pos.x * dir > line + BEHIND_ONSIDE_SLACK:
		return Vector3.INF
	var across: float = -signf(p.pos.z - ball.z)
	if is_zero_approx(across):
		across = 1.0
	var pt := Vector3(minf(p.pos.x * dir + 7.0, line + 2.0) * dir, 0.0, p.pos.z + across * 6.0)
	return ctx.pitch.clamp_to_pitch(pt, 2.0)


## Experiment switch: the second-ball man reads the drop as the forecast's
## first landing (`SimTrajectory.ground_index`), not its last sample.
static var second_at_drop := true


## Where the second-ball man stands: under the drop of our own high ball,
## goal-side of the contest, when the drop is actually contested. Nobody's
## errand when the ball is on the grass, aimed at nobody's duel, or already
## his own to meet.
static func second_ball_point(ctx: SimContext, p: SimPlayer, team: int) -> Vector3:
	if ctx.ball.grounded or ctx.ball.last_touch_team != team:
		return Vector3.INF
	if ctx.ball.pos.y < 1.5:
		return Vector3.INF
	if ctx.ball.intended_target == p.id:
		return Vector3.INF
	var traj := ctx.trajectory_now()
	if traj.count == 0:
		return Vector3.INF
	# Where it comes down, not where the forecast stops: the last sample is
	# 2.5 s on, past the first bounce for most balls and metres from the duel.
	var drop := traj.ground_index if second_at_drop else -1
	var land := traj.at(drop if drop >= 0 else traj.count - 1, SimTrajectory.bend_read(p))
	if p.dist_to(land) > SECOND_RANGE:
		return Vector3.INF
	# Contested, or the man it is for simply takes it and this run is a body
	# in his way.
	var rival := ctx.nearest_to(land, SimConsts.other_team(team))
	if rival == null or rival.dist_to(land) > 7.0:
		return Vector3.INF
	var dir := ctx.pitch.attack_dir(team)
	var pt := Vector3(land.x - dir * SECOND_SHORT, 0.0, lerpf(p.pos.z, land.z, 0.7))
	return ctx.pitch.clamp_to_pitch(pt, 1.5)


## The pocket between the opponents' lines, as a point in this player's own
## channel, or INF when the lines are too close to hold one.
## Is anybody already linking? Counted off where men actually are rather than off
## their intents, because a man holding station between the lines is linking just
## as much as one who has decided to move there.
static func _anyone_between_the_lines(ctx: SimContext, team: int, exclude: int, pocket: Vector3) -> bool:
	for pid in ctx.team_players[team]:
		if pid == exclude:
			continue
		var m: SimPlayer = ctx.players[pid]
		if m.is_keeper or not m.on_pitch:
			continue
		if m.dist_to(pocket) <= POCKET_HELD:
			return true
	return false


## The opponents' midfield line: the mean of their central midfielders, in
## metres up the pitch the way `team` attacks. INF with none on the pitch.
## Read by the pocket below and by `SimTempo.between_the_lines`.
static func opponents_midfield_line(ctx: SimContext, team: int) -> float:
	var dir := ctx.pitch.attack_dir(team)
	var mid_sum := 0.0
	var n := 0
	for oid in ctx.opponent_ids(team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper:
			continue
		if o.role == SimRole.DM or o.role == SimRole.CM or o.role == SimRole.AM:
			mid_sum += o.pos.x * dir
			n += 1
	if n == 0:
		return INF
	return mid_sum / float(n)


static func pocket_point(ctx: SimContext, p: SimPlayer, team: int, base: Vector3) -> Vector3:
	if not SimRole.is_attacking(p.role) and p.role != SimRole.CM:
		return Vector3.INF
	var dir := ctx.pitch.attack_dir(team)
	var line: float = SimReferee.believed_offside_line(ctx, p) * dir
	var mid_line := opponents_midfield_line(ctx, team)
	if is_inf(mid_line):
		return Vector3.INF
	if line - mid_line < POCKET_GAP:
		return Vector3.INF
	var pt := Vector3((line + mid_line) * 0.5 * dir, 0.0, base.z)
	if (pt.x - base.x) * dir < 2.0:
		return Vector3.INF
	if SimConsts.horizontal_length(pt - base) > 16.0:
		return Vector3.INF
	return ctx.pitch.clamp_to_pitch(pt, 1.5)
