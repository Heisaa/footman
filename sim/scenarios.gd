class_name SimScenarios
extends RefCounted
## The library of named situations. See `SimScenario` for what one is and why.
##
## Every entry here is a situation the owner can name from the stand, because
## that is the whole point: a row in the table and a thing on screen have to be
## the same thing or the two halves cannot argue. Add one when there is a
## question about a moment that a whole match answers too slowly.
##
## **Every row says what is supposed to happen** (`expect`, the third argument
## of every constructor here, required): one line of football the eye can check
## against the screen, written before the row is first run. `view3d --scenario`
## shows it under the scoreboard and `./run.sh scenario` prints it, so a watcher
## knows what a trial was meant to look like without opening this file. Keep
## it to the football -- what the men should do -- not to a number.
##
## **The one-on-one first** (owner, 2026-08-23). It is four variants rather than
## one because "one-on-one" is not one situation -- a keeper set on his line and
## a keeper committed to closing are opposite problems, a striker with a man on
## his shoulder is a third, and the channel he came through is a fourth.
## Splitting them is what lets a change say *which* of them it moved.

## The striker, and the man square with him. Slots rather than roles, so a
## scenario is reproducible: `SimSquadGen` fills the formation in slot order.
const _STRIKER := 9
const _SUPPORT := 10

## How fast the striker is running at goal when the situation starts.
const PACE := 5.5

## How fast a defender the ball has gone past is already running back. Below
## `PACE` because he has had to turn, which is the half-second the striker's
## head start is actually made of.
const RECOVERY_PACE := 4.5

## Where a man already attacking the box starts, and how fast he is going: this
## far short of the point he is running at, moving at it.
##
## Short of it and moving, never standing on it. A man on the penalty spot when
## the ball is struck measures the delivery and nothing else, which is what the
## empty-box rows are for; this is the other half of the same chain -- the ball
## into an area that is being attacked -- and the pair differ in exactly this.
## Twelve metres is about three seconds, which is `SimOfferPoints.BOX_WINDOW`: the
## lead the engine's own run is priced against.
const ARRIVAL_BACK := 12.0
const ARRIVAL_PACE := 4.0
## And where `cross-open`'s men start, which is a stride short of the ball rather
## than a run short of it. See that scenario for why.
const OPEN_ARRIVAL_BACK := 3.0
## How far into its own flight a scenario's struck ball starts, in seconds.
const CROSS_FOLLOW_THROUGH := 0.3


static func all() -> Array[SimScenario]:
	var list: Array[SimScenario] = [
		plant_pass(),
		one_v_one_clear(),
		one_v_one_onrushing(),
		one_v_one_angle(),
		one_v_one_chased(),
		cross_early(),
		cross_right(),
		cross_left(),
		cross_loaded(),
		cross_byline(),
		cross_deep(),
		cross_pullback(),
		cross_open(),
		through_ball(),
		offside_trap(),
		switch_play(),
		build_up(),
		pocket(),
		shot_edge(),
		volley(),
		long_range(),
		off_the_post(),
		race_behind(),
		aerial_duel(),
		hold_up(),
		take_on(),
		curl_blocked(),
		curl_wrong(),
		corner_right(),
		corner_left(),
		free_kick_shot(),
		free_kick_wide(),
		free_kick_deep(),
		free_kick_middle(),
		penalty(),
		throw_final_third(),
		goal_kick(),
		rondo(),
		two_v_one(),
		three_v_two(),
		overlap_drill(),
		wall_pass(),
		third_man(),
		counter_press(),
		jockey_drill(),
		late_chase(),
	]
	for s in list:
		s.checks = SimScenarioChecks.for_name(s.name)
		if PLAY_ON.has(s.name):
			s.play_on = PLAY_ON_SECONDS
	return list


## The rows the defence's next act is asked of (`SimScenario.play_on`): the
## ball into the box, where a clearance to nobody is a second ball and a
## clearance behind is a corner, and the trial used to stop at the touch.
const PLAY_ON := ["cross-early", "cross-right", "cross-left", "cross-loaded", "cross-deep",
	"cross-byline", "cross-pullback", "corner-right", "corner-left", "fk-wide", "volley",
	"shot-edge", "aerial"]
const PLAY_ON_SECONDS := 4.0


static func by_name(name: String) -> SimScenario:
	for s in all():
		if s.name == name:
			return s
	return null


static func names() -> PackedStringArray:
	var out := PackedStringArray()
	for s in all():
		out.append(s.name)
	return out


## A fixed action for judging the approach, contact and recovery together.
static func plant_pass() -> SimScenario:
	return _make("plant-pass", "jog onto a rolling ball, pass and run on",
		"He brakes into his supporting leg, meets the ball and steps through the pass.", 3.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var passer := _one(ctx, team, [SimRole.CM, SimRole.DM, SimRole.AM])
			var mate := ctx.players[ctx.teammate_ids(team)[_SUPPORT]]
			var at := Vector3(-8.0 * dir, 0.0, 8.0)
			sc.settle(ctx, at + Vector3(0.6 * dir, 0.0, 0.0), passer)
			for p in ctx.players:
				if p != passer and p != mate and not p.is_keeper:
					p.pos = Vector3((-30.0 if p.team == team else 24.0) * dir,
						0.0, -20.0 + float(p.id))
			passer.pos = at
			passer.vel = Vector3(2.0 * dir, 0.0, 0.0)
			passer.facing = 0.0 if dir > 0.0 else PI
			mate.pos = at + Vector3(18.0 * dir, 0.0, 3.0)
			ctx.ball.vel = passer.vel
			ctx.update_possession()
			var c := {"action": SimDecision.Action.GROUND_PASS, "point": mate.pos,
				"target": mate.id, "pace": 0.55, "first_time": false}
			SimExecution.wind_up(ctx, passer, c, SimExecution.windup_of(ctx, passer, c)))


# --- The one-on-one ---------------------------------------------------------


## The plain version: through on goal, a keeper set on his line, nobody chasing.
##
## This is the one the engine should be best at and the one an eye judges most
## harshly, because everybody watching knows what a striker is supposed to do
## with it.
static func one_v_one_clear() -> SimScenario:
	return _one_v_one("1v1-clear", "clean through the middle, keeper on his line",
		"Runs on, picks a corner and scores past a keeper set on his line.",
		30.0, 0.0, 1.0, 60.0, 6.0)


## The keeper has committed and is closing the space down. The chip and going
## round him are the football answers, and both are built acts
## (`SimShotOptions.add_chip`, `_round_the_keeper`).
static func one_v_one_onrushing() -> SimScenario:
	return _one_v_one("1v1-onrushing", "through, and the keeper has left his line",
		"Chips him or goes round him. A shot into his body is the failure.",
		26.0, -6.0, 11.0, 60.0, 5.0)


## The same ball into the right channel, where the goal is a narrow target by the
## time he arrives and the ball across is a real option.
static func one_v_one_angle() -> SimScenario:
	return _one_v_one("1v1-angle", "in behind down the right channel, support coming inside",
		"Squares it to the man coming inside, or goes for the near post.",
		24.0, 17.0, 2.0, 60.0, 4.0)


## A defender recovered onto his shoulder, which is what most of them actually
## are.
static func one_v_one_chased() -> SimScenario:
	return _one_v_one("1v1-chased", "away down the left with a defender on his shoulder",
		"Keeps the ball on the far side of the man and gets the shot away first.",
		32.0, -14.0, 1.0, 2.5, 7.0)


## `from_goal` and `across` place the striker, `keeper_out` puts the keeper off
## his line, `trail` is the gap to the nearest recovering defender -- a large
## number meaning nobody is near enough to matter -- and `line_gap` is how far
## behind him the defensive line was left.
##
## **He starts a long way out on purpose** (owner, 2026-08-23). The first version
## of these put him fourteen metres from goal with the shape settled around him,
## which meant the whole defence was already goal-side and the situation was a
## penalty with a run-up: nothing was decided in it except where he put his
## shot. A one-on-one is a man who has *just* gone through, with the ground
## between him and the keeper still to be covered and men coming back at him,
## and that is what `from_goal` and `line_gap` together make.
static func _one_v_one(name: String, title: String, expect: String, from_goal: float,
		across: float, keeper_out: float, trail: float, line_gap: float) -> SimScenario:
	var s := SimScenario.new()
	s.name = name
	s.title = title
	s.expect = expect
	# Long enough to cover the ground. He has twenty-odd metres to run before
	# there is anything to decide, and a clock that stopped before he got there
	# would be measuring its own length.
	s.seconds = 7.0
	s.attacking_team = SimConsts.TEAM_HOME
	s.place = func(sc: SimScenario, ctx: SimContext) -> void:
		var team := sc.attacking_team
		var dir := ctx.pitch.attack_dir(team)
		var striker := ctx.players[_STRIKER]
		var at := Vector3(ctx.pitch.half_length * dir - dir * from_goal, 0.0, across)

		# The whole side stands where its own shape says it should for a ball
		# there, and then the handful this scenario is about are moved.
		sc.settle(ctx, at + Vector3(dir * 0.8, 0.0, 0.0), striker)

		striker.pos = at
		striker.vel = Vector3(dir * PACE, 0.0, 0.0)
		var to_goal := SimConsts.horizontal(ctx.pitch.target_goal(team) - at)
		striker.facing = atan2(to_goal.z, to_goal.x)

		# The ball is played through the line rather than the striker being
		# dropped behind it, so the defence starts *higher up the pitch than he
		# is* and has to turn and chase. Everyone deeper than the line is pulled
		# up to it, which leaves nobody between him and the keeper -- the
		# difference between a man in behind and a man running at a back four.
		_raise_line(ctx, SimConsts.other_team(team), at.x - dir * line_gap, dir)

		# The defending keeper, off his line by `keeper_out` along the line from
		# the goal to the ball, which is where a keeper closing one down is.
		var keeper := _keeper_of(ctx, SimConsts.other_team(team))
		if keeper != null:
			var goal := ctx.pitch.target_goal(team)
			var out := SimConsts.horizontal(at - goal)
			if out.length() > 1e-3:
				keeper.pos = goal + out.normalized() * keeper_out
			else:
				keeper.pos = goal + Vector3(-dir * keeper_out, 0.0, 0.0)

		# A man coming inside off the far side for the ball across, and the
		# nearest defender put on his shoulder or left in the recovering line.
		var mate := ctx.players[_SUPPORT]
		mate.pos = Vector3(at.x - dir * 6.0, 0.0, at.z + (12.0 if across <= 0.0 else -12.0))
		mate.vel = Vector3(dir * 4.0, 0.0, 0.0)
		var chaser := _nearest_outfielder(ctx, SimConsts.other_team(team), at)
		if chaser != null and trail < 30.0:
			chaser.pos = at - Vector3(dir * trail, 0.0, 0.6)
			chaser.vel = Vector3(dir * PACE, 0.0, 0.0)

		ctx.update_possession()
	return s


## Pulls every outfielder of `team` who is deeper than `line_x` up onto it, and
## turns them for their own goal.
##
## Only the deep ones move: a midfielder already ahead of the line is a man who
## did not need to be part of this, and dragging him back would be authoring a
## shape instead of describing a moment. The z of each is left alone, so the
## line keeps the spacing the side's own shape gave it.
static func _raise_line(ctx: SimContext, team: int, line_x: float, attack_dir: float) -> void:
	for p in ctx.players:
		if p.team != team or p.is_keeper:
			continue
		if p.pos.x * attack_dir <= line_x * attack_dir:
			continue
		p.pos.x = line_x
		# Already turned and running back, which is what makes the chase a race
		# rather than a standing start.
		p.vel = Vector3(attack_dir * RECOVERY_PACE, 0.0, 0.0)
		p.facing = 0.0 if attack_dir > 0.0 else PI


static func _keeper_of(ctx: SimContext, team: int) -> SimPlayer:
	for p in ctx.players:
		if p.team == team and p.is_keeper:
			return p
	return null


static func _nearest_outfielder(ctx: SimContext, team: int, to: Vector3) -> SimPlayer:
	var best: SimPlayer = null
	var best_d := INF
	for p in ctx.players:
		if p.team != team or p.is_keeper:
			continue
		var d := p.dist_to(to)
		if d < best_d:
			best_d = d
			best = p
	return best


# --- The cross into the box -------------------------------------------------


## A wide man in the final third with the ball up, and nobody in the box yet.
##
## The box is deliberately *empty at the start*. Placing three men on the penalty
## spot would measure the delivery and nothing else, and the delivery is the half
## that already works: `docs/THE_FOOTBALL.md` 29 found the ball arriving at the
## right height for a box that had 0.00 of ours within three metres of it. The
## question this scenario is for is the whole chain -- does he cross, do the runs
## get made, is anybody there when it comes down -- so the runners have to be the
## engine's own.
##
## That is also why it gets seven seconds where the one-on-one gets five. A man
## has to cover thirty metres to attack a cross, and a scenario that ends before
## he can is measuring its own clock.
##
## **The two flanks are separate rows because they are no longer the same
## situation.** Since footedness landed (35, 36), a right-footed man wide right
## is crossing off his stronger foot and bending it away from the keeper, and the
## same man wide left is either wrapping his weaker foot round it or whipping it
## in off his right. If those two rows read alike, either the draw is not putting
## left-footers on the left or the foot is not reaching the cross.
## **Where the ball is crossed from is the variation, and it is three depths on
## one flank plus the byline.** A cross from thirty metres out and a cross from
## beside the goal line are different balls -- different flight, different angle
## across the keeper, a different run to meet them -- and one row at one depth
## cannot say which of them the engine is bad at (owner, 2026-08-23). The right
## flank carries `cross-early` at 24 m, `cross-right` at 30 and `cross-deep` at
## 49, all at the same width, so depth is the only thing that differs between
## them.
static func cross_early() -> SimScenario:
	return _cross("cross-early", "the early ball, hit from the edge of the final third",
		"Crosses early, before the line drops, and a runner meets it as it comes down.",
		24.0, 26.0)


static func cross_right() -> SimScenario:
	return _cross("cross-right", "wide on the right in the final third, box to be attacked",
		"Runs are made, the cross goes in off his right foot, and somebody attacks it.",
		30.0, 26.0)


static func cross_left() -> SimScenario:
	return _cross("cross-left", "the same ball from the left, which is a different foot",
		"The same ball from the left, whipped in off the left foot or wrapped in with the right.",
		30.0, -26.0)


## The same ball as `cross-right`, into a box three men are already attacking.
##
## The pair is the measurement: everything about the two rows is identical except
## whether anybody is coming, so the difference between them is what the runs are
## worth -- and `docs/THE_FOOTBALL.md` 29 has spent its whole life unable to
## separate a delivery nobody attacks from a delivery that is wrong.
static func cross_loaded() -> SimScenario:
	return _cross("cross-loaded", "the same ball, into a box already being attacked",
		"One of the three arriving is found and finishes in one touch.",
		30.0, 26.0, 3)


## From the byline, where the cut-back is the football answer and the ball across
## the face is the other one.
static func cross_byline() -> SimScenario:
	return _cross("cross-byline", "to the byline, where the pull-back is on",
		"Reaches the line and cuts it back to a man arriving for the shot.",
		46.0, 20.0)


## Beside the goal line and wide, which is the ball across the face of goal.
##
## Three and a half metres from the line: the keeper cannot come, the defenders
## are turned toward their own goal, and every man attacking it is running the
## right way. The most dangerous cross in football and the one the engine had no
## row for.
static func cross_deep() -> SimScenario:
	return _cross("cross-deep", "beside the goal line, the ball across the face",
		"Plays it across the face of goal for a man running in at the far post.",
		49.0, 27.0, 0, true)


## On the goal line, cut back, with two men arriving.
##
## The pull-back is a different act from a cross -- backwards, along the floor,
## to a man running on to it -- and it is the one that produces the shot from the
## edge of the area. It gets bodies because there is nobody to cut it back to
## otherwise, which is the whole point of the act.
static func cross_pullback() -> SimScenario:
	return _cross("cross-pullback", "on the goal line, cut back to men arriving",
		"Pulls it back along the floor to a man running on; struck first time.",
		50.0, 18.0, 2, true)


## A cross already in the air, an empty box, and nobody defending it at all: no
## back line, no goalkeeper (owner, 2026-08-23).
##
## It answers the one question every other row on this page can only answer with
## the defence's help -- **can the side finish a cross, in one touch**. A ball met
## in front of an empty net that does not go in is a fault in the header or the
## first touch, and nothing to do with the defending the attacking pass has not
## built yet.
##
## **The ball starts struck, and that is not a shortcut.** Given the ball at his
## feet in an unopposed box a footballer does not cross it -- he walks it in, and
## so does the engine: measured, the same situation played from the wide man's
## feet produced **0.05 crosses a trial**, 2.4 dribbles and a goal in 55% of
## trials, which is a correct decision and answers nothing about heading. The
## cross has to be a given for the finish to be the question.
##
## **And the runs are timed by hand, for the same reason.** Each man starts the
## flight's own distance short of the point he is attacking, so he arrives with
## the ball. Whether the engine's own runs are timed is `cross-loaded`'s question
## and **29**'s; this row is about what happens when they are.
static func cross_open() -> SimScenario:
	var s := _make("cross-open", "a cross already in the air, an empty box, nobody defending",
		"Met in one touch, header or volley, and it goes in. Anything else is the finish's fault.", 5.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3(34.0 * dir, 0.0, 25.0)
			var ball_at := at + Vector3(dir * 0.6, 0.0, 0.0)
			var crosser := _widest(ctx, team, 25.0, ball_at)
			sc.settle(ctx, ball_at, crosser)
			crosser.pos = at
			# The ball, struck the way `SimPassOptions.add_crosses` would strike it:
			# at one of the three points the cross is aimed at, hung up rather
			# than whipped, with the bend a cross carries.
			var targets := SimOfferPoints.box_targets(ctx, team, ball_at)
			var aim: Vector3 = targets[1]
			aim.y = SimStrikeModel.CROSS_ARRIVE
			var from := Vector3(ball_at.x, SimConsts.BALL_RADIUS + 0.1, ball_at.z)
			var flight: float = SimStrikeModel.cross_hang(
				SimConsts.horizontal_length(aim - from))
			var spin := Vector3.UP * SimStrikeModel.CROSS_CURL * crosser.attrs.technique
			var vel := ctx.ballistics.solve_lofted(from, aim, flight, ctx.env, spin)
			# Each man a stride short of his point and moving on to it.
			#
			# Not the flight's own distance short, which is what a timed run
			# would be: measured that way the ball came down **14.8 m** from the
			# nearest of ours, because nothing keeps a man running at a point
			# once the trial starts -- the off-ball layer only re-assigns an
			# intent when somebody on the ball is deciding, and while the ball is
			# in the air nobody is. That is `docs/THE_FOOTBALL.md` 29 in its
			# purest form and it is not what this row is asking. Placed a stride
			# out, the finish is the question and the run is a given.
			_arrivals(ctx, team, 3, ball_at, crosser, OPEN_ARRIVAL_BACK)
			for p in ctx.players:
				if p.team != team:
					p.on_pitch = false
			ctx.offside_on = false
			# And the ball starts a quarter of a second into its flight, above
			# and past the man who struck it.
			#
			# Left on his boot it never leaves: the crosser is standing over the
			# ball, `SimDuel.resolve_contacts` hands a ball inside his reach
			# straight back to him, and measured, every trial had it taken down
			# again three metres from where it was struck. A follow-through is a
			# man behind the ball, not on it.
			var lead := SimBall.new()
			lead.pos = from
			lead.launch(vel, spin)
			for _i in int(CROSS_FOLLOW_THROUGH / SimConsts.DT):
				lead.integrate(SimConsts.DT, ctx.env)
			ctx.ball.pos = lead.pos
			ctx.ball.launch(lead.vel, lead.spin)
			ctx.ball.grounded = false
			ctx.update_possession())
	s.starts_in_flight = true
	return s


## `along` is how far up the pitch the crosser stands, `across` how wide. Both
## have to clear `SimPassOptions.add_crosses`'s own gate -- past a third of the
## pitch and outside 45% of the half-width -- or the act is never a candidate and
## the row would be measuring a mechanic that cannot fire.
##
## `arriving` is how many of ours are already attacking the box (`_arrivals`), and
## `turned` is whether the crosser is running at the goal line or has got there
## and turned infield -- a man beside the byline still running forward is out of
## play in half a second, and the row would be measuring its own placement.
static func _cross(name: String, title: String, expect: String, along: float,
		across: float, arriving := 0, turned := false, unopposed := false) -> SimScenario:
	var s := SimScenario.new()
	s.name = name
	s.title = title
	s.expect = expect
	s.seconds = 7.0
	s.attacking_team = SimConsts.TEAM_HOME
	s.place = func(sc: SimScenario, ctx: SimContext) -> void:
		var team := sc.attacking_team
		var dir := ctx.pitch.attack_dir(team)
		var at := Vector3(along * dir, 0.0, across)
		var ball_at := at + Vector3(dir * 0.6, 0.0, 0.0)
		# The widest man on that flank takes it, which is who would have it.
		var crosser := _widest(ctx, team, across, ball_at)
		sc.settle(ctx, ball_at, crosser)
		crosser.pos = at
		crosser.vel = Vector3(dir * 3.0, 0.0, 0.0)
		if turned:
			crosser.vel = Vector3(dir * 1.0, 0.0, -signf(across) * 2.5)
		var up := SimConsts.horizontal(ctx.pitch.target_goal(team) - at)
		crosser.facing = atan2(up.z, up.x)
		_arrivals(ctx, team, arriving, ball_at, crosser)
		if unopposed:
			# Off the pitch rather than moved away: a defence standing on the
			# halfway line is still a defence, and `control_at_time` would price
			# it. And with nobody to hold a line the referee's own fallback puts
			# the offside line on halfway, so every man in the box would be
			# flagged -- see `SimContext.offside_on`.
			for p in ctx.players:
				if p.team != team:
					p.on_pitch = false
			ctx.offside_on = false
		ctx.update_possession()
	return s


## `n` of ours already running at the box, held short of the points the ball is
## aimed at.
##
## The points are `SimOfferPoints.box_targets`, which is where the cross is aimed and
## where the engine's own run goes, so a loaded row asks about the ball and the
## finish rather than about a geometry nothing else uses. Nearest the goal first,
## because that is who would be in the move; the crosser is never one of them.
static func _arrivals(ctx: SimContext, team: int, n: int, ball_at: Vector3,
		crosser: SimPlayer, back := ARRIVAL_BACK) -> void:
	if n <= 0:
		return
	var dir := ctx.pitch.attack_dir(team)
	var targets := SimOfferPoints.box_targets(ctx, team, ball_at)
	var pool: Array[SimPlayer] = []
	for p in ctx.players:
		if p.team != team or p.is_keeper or p.id == crosser.id:
			continue
		if not SimRole.is_attacking(p.role) and p.role != SimRole.CM:
			continue
		pool.append(p)
	pool.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool:
		return a.pos.x * dir > b.pos.x * dir)
	for i in mini(n, mini(pool.size(), targets.size())):
		var p: SimPlayer = pool[i]
		var point: Vector3 = targets[i]
		var from: Vector3 = point - Vector3(dir * back, 0.0, 0.0)
		from.y = 0.0
		p.pos = from
		var to := SimConsts.horizontal(point - from)
		if to.length() > 1e-3:
			p.vel = to.normalized() * ARRIVAL_PACE
		_face(p, point)
		# Committed to the box, not just aimed at it: the velocity alone is
		# erased by the first off-ball retarget and the "arriving" premise dies
		# on tick one. See `SimOffBall.plant`.
		SimOffBall.plant(ctx, p, SimOffBall.BOX, point, 3.5)


## The outfielder whose shape station is furthest over on the given flank, for a
## ball at `ball_at`.
##
## Asked of `shape_position` and not of `p.pos`, because at the moment this runs
## nobody has been placed yet -- the side is still standing in the kick-off the
## scenario is replacing, where the flanks mean nothing. This is the same
## function `settle` is about to put everyone on, so the man it names is the man
## who would have been there.
static func _widest(ctx: SimContext, team: int, across: float, ball_at: Vector3) -> SimPlayer:
	var best: SimPlayer = null
	var best_z := -INF
	var side := signf(across)
	for p in ctx.players:
		if p.team != team or p.is_keeper:
			continue
		var z: float = SimShape.shape_position(ctx, p, ball_at).z * side
		if z > best_z:
			best_z = z
			best = p
	return best

# --- Shared placement helpers ----------------------------------------------


## The boilerplate every scenario below repeats, in one place.
# --- The bent lane ----------------------------------------------------------


## A driven ball up the flank through a closing window: a defender sliding
## across from the outside who reaches the straight lane exactly as the ball
## does, where the passer's natural bend -- a right foot forced onto him, so
## the ball turns infield -- buys the quarter-second that beats him. The
## margin is the point. A set man with the ball's whole journey in hand covers
## the half-metre a bend buys every time (`SimPassModel.cut_chance` gives a leg its first
## `CONTROL_RANGE` free, and the first cut of these rows proved it at 0/25);
## the man a bend beats is the man arriving *just* in time, which is the
## football too -- the window closing is what the whipped ball is for. The
## pair with `curl-wrong` is the measurement: identical except one extra body
## closing from the bend side, so the difference between the rows is what
## choosing the right side of a man is worth. Read `lost` first; watch with
## `view3d --scenario curl-blocked` for the turn.
##
## The flank scales with the attack direction so the infield side *is* the
## natural-bend side in both halves: left of travel is `UP.cross(vel)`, which
## is -z going +x and +z going -x.
static func curl_blocked() -> SimScenario:
	return _curl("curl-blocked", "a leg on the line, the bend side open",
		"Bends it infield round the closing leg and it reaches the man.", false)


## The same ball with a second man closing from the natural-bend side: bending
## in is bending into his window, and the football answers are the outside of
## the boot or not playing it. The trivela tally says which the engine took.
static func curl_wrong() -> SimScenario:
	return _curl("curl-wrong", "the same leg, and the bend side closed",
		"The bend side is closed: the outside of the boot, or he does not play it.", true)


static func _curl(name: String, title: String, expect: String, second_body: bool) -> SimScenario:
	return _make(name, title, expect, 5.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var side_z := 24.0 * dir
			var at := Vector3(-4.0 * dir, 0.0, side_z)
			var passer := ctx.players[_SUPPORT]
			sc.settle(ctx, at + Vector3(dir * 0.4, 0.0, 0.0), passer)
			passer.pos = at
			passer.facing = 0.0 if dir > 0.0 else PI
			# The man must be able to mean the bend, and the row must not
			# change its question with the draw: a right foot and the
			# technique to whip one, every seed.
			passer.attrs.foot = SimAttributes.FOOT_RIGHT
			passer.attrs.weak_foot = 0.2
			passer.attrs.technique = 0.9
			var receiver := ctx.players[_STRIKER]
			receiver.pos = at + Vector3(20.0 * dir, 0.0, 0.0)
			receiver.facing = PI if dir > 0.0 else 0.0
			var other := SimConsts.other_team(team)
			# The closing defender: halfway along, a stride and a half off the
			# chord on the outside, facing the lane. He makes the straight
			# ball's station with almost nothing to spare, so the bend's extra
			# half-metre is the difference -- the closing window, placed.
			var d1 := _nearest_outfielder(ctx, other, at)
			if d1 != null:
				d1.pos = at + Vector3(10.0 * dir, 0.0, dir * 2.3)
				d1.facing = atan2(-dir, 0.0)
			if second_body:
				# A second window closing from the bend side (left of travel).
				# Chosen by hand rather than by `_nearest_outfielder`, which
				# would answer with the man already posed on the chord.
				var mid := at + Vector3(8.0 * dir, 0.0, -dir * 2.3)
				var d2: SimPlayer = null
				var d2_d := INF
				for p in ctx.players:
					if p.team != other or p.is_keeper or p == d1:
						continue
					if p.dist_to(mid) < d2_d:
						d2_d = p.dist_to(mid)
						d2 = p
				if d2 != null:
					d2.pos = mid
					d2.facing = atan2(dir, 0.0)
			ctx.update_possession())


static func _make(name: String, title: String, expect: String, seconds: float,
		place: Callable) -> SimScenario:
	var s := SimScenario.new()
	s.name = name
	s.title = title
	s.expect = expect
	s.seconds = seconds
	s.attacking_team = SimConsts.TEAM_HOME
	s.place = place
	return s


## Players of a role, in slot order.
##
## Asked by role rather than by slot because the formation is not fixed: slot 10
## is a second striker in a 4-4-2 and a winger in a 4-3-3, and a scenario that
## meant "the striker" would be describing a different situation on every seed.
static func _of_role(ctx: SimContext, team: int, role: int) -> Array:
	var out := []
	for p in ctx.players:
		if p.team == team and p.role == role:
			out.append(p)
	return out


## One player of the first role in `roles` that the side actually has, `idx`-th
## in slot order. Falls back through the list, then to the man whose formation
## home is furthest forward, so no scenario can end up with a null.
static func _one(ctx: SimContext, team: int, roles: Array, idx := 0) -> SimPlayer:
	for role in roles:
		var found := _of_role(ctx, team, role)
		if found.size() > idx:
			return found[idx]
		if not found.is_empty():
			return found[found.size() - 1]
	return _furthest_forward(ctx, team)


## The outfielder whose formation home is highest up the pitch.
static func _furthest_forward(ctx: SimContext, team: int) -> SimPlayer:
	var best: SimPlayer = null
	var best_x := -INF
	var dir := ctx.pitch.attack_dir(team)
	for p in ctx.players:
		if p.team != team or p.is_keeper:
			continue
		var home: float = ctx.teams[team].formation.home_for(p.slot, ctx.pitch, team).x * dir
		if home > best_x:
			best_x = home
			best = p
	return best


## The defending side's back line, flattened onto `line_x`.
##
## `running` turns them for their own goal at `RECOVERY_PACE`, which is a line
## the ball has gone past; without it they are simply standing higher, which is a
## line that has not been broken yet.
static func _flatten_line(ctx: SimContext, team: int, line_x: float, attack_dir: float,
		running: bool) -> void:
	for p in ctx.players:
		if p.team != team or p.is_keeper:
			continue
		if p.pos.x * attack_dir <= line_x * attack_dir:
			continue
		p.pos.x = line_x
		if running:
			p.vel = Vector3(attack_dir * RECOVERY_PACE, 0.0, 0.0)
			p.facing = 0.0 if attack_dir > 0.0 else PI


## The midpoints of the `count` widest gaps in a back line, so a forward on the
## shoulder stands in a gap rather than on a defender.
##
## `_flatten_line` pulls the line back in x and leaves every man's z where his own
## shape put it, so the spacing is the formation's and a scenario cannot know it
## in advance. Fixed lanes therefore land where they land: measured on
## `through-ball`, the forward at z +6 stood **1.35 m from a centre-back**, and
## the ball in behind came back at `space` 0.000 -- which is the pass model being
## right about a marked man, on a row whose whole question is the grass behind
## the line. A scenario that places the bodies badly produces a bug report about
## the scenario (`docs/DIAGNOSTICS.md`).
static func _gap_lanes(ctx: SimContext, team: int, line_x: float, attack_dir: float,
		count: int) -> Array[float]:
	var zs: Array[float] = []
	for p in ctx.players:
		if p.team != team or p.is_keeper:
			continue
		if absf(p.pos.x - line_x) > 2.0:
			continue
		zs.append(p.pos.z)
	# Interior gaps only. The first cut counted the touchline ends as edges,
	# and in any back four the two widest gaps are then the ones outside the
	# full-backs -- both runners went to z about +-20, the ball in behind was
	# 32 m, and 32 m is past the through ball's range cap: `./run.sh behind`
	# reads "out of striking range" at that distance, `--acts` read 0.0 through
	# balls a trial, and the row was scoring a lofted hoof priced as one. The
	# channel outside the full-back is real football, but it is not a ball this
	# passer can play, and a lane the named act cannot reach measures nothing.
	zs.sort()
	var gaps: Array = []
	for i in zs.size() - 1:
		gaps.append([zs[i + 1] - zs[i], (zs[i] + zs[i + 1]) * 0.5])
	gaps.sort_custom(func(a, b): return a[0] > b[0])
	var out: Array[float] = []
	for i in mini(count, gaps.size()):
		out.append(float(gaps[i][1]))
	return out


## Puts the ball in the air on its way somewhere, keeping whose it is.
##
## `settle` has already handed it to a man; this only changes where it is and
## what it is doing, so the situation is "his ball, in flight" rather than a
## loose ball nobody struck.
static func _put_in_flight(ctx: SimContext, at: Vector3, vel: Vector3) -> void:
	ctx.ball.pos = at
	ctx.ball.vel = vel
	ctx.ball.grounded = at.y <= SimConsts.BALL_RADIUS + 1e-3


## Turns a player to face a point.
static func _face(p: SimPlayer, at: Vector3) -> void:
	var to := SimConsts.horizontal(at - p.pos)
	if to.length() > 1e-3:
		p.facing = atan2(to.z, to.x)


# --- The pass ---------------------------------------------------------------


## A midfielder on the ball sixteen metres behind a flat back line, the midfield
## beaten behind him, runners committed in the gaps, and grass behind the line.
##
## The question is whether the ball in behind is ever *generated*, which
## `./run.sh behind` answers in a set geometry without ticking the clock and
## `docs/THE_FOOTBALL.md` 33 says has been the hole twice. Here the same ball has
## to survive a real defence and a real runner.
##
## Every distance in it was moved once, each for a measured reason written where
## it sits: the passer to the bench's own sixteen metres, the runners to the
## gaps in front of him and six metres onside, the runs to committed intents,
## the midfield behind the ball. The first version failed the row's own
## question five different ways at once, and each looked like the next one
## until it was probed -- the row went 0.0 through balls a trial to 1.6.
static func through_ball() -> SimScenario:
	return _make("through-ball", "midfielder on the ball, forwards ahead, a line to play past",
		"Slipped between the centre-backs to a runner who stays onside and goes through.", 7.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var line_x: float = (ctx.pitch.half_length - 24.0) * dir
			# Sixteen metres behind the line, which is the `behind` bench's own
			# passer distance and the nearest of its three that is offered a
			# ball everywhere. The first cut stood him 22 m back at the halfway
			# line, and from there the ball in behind is thirty metres along
			# the floor: probed, `lane` read 0.000-0.005 -- every body between
			# him and the line takes a rolled thirty-metre ball -- so the act
			# was generated, priced at succ 0.01, and never once won. That is
			# the pass model being right about a Hollywood ball, on a row whose
			# question is the ordinary one.
			var at := Vector3(line_x - 16.0 * dir, 0.0, -4.0)
			var passer := _one(ctx, team, [SimRole.CM, SimRole.DM, SimRole.AM])
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), passer)
			passer.pos = at
			_face(passer, ctx.pitch.target_goal(team))
			# The line at twenty-two metres from their goal, standing rather than
			# recovering: it has not been broken, and whether it can be is the
			# question.
			_flatten_line(ctx, SimConsts.other_team(team), line_x, dir, false)
			# And the midfield beaten, because that is what "a line to play
			# past" means. Left to the shape, their holding midfielder stands
			# a metre off the lane between the centre-backs -- probed, cut
			# 0.99, `lane` 0.003 on every ball in behind -- and the row
			# measures playing through a set midfield instead, which no
			# through ball beats and no through ball is asked to. Everybody
			# who is not the back line is a stride behind the ball, chasing.
			for d in ctx.players:
				if d.team == team or d.is_keeper:
					continue
				if absf(d.pos.x - line_x) <= 2.0:
					continue
				d.pos.x = at.x - 4.0 * dir
				d.vel = Vector3(dir * RECOVERY_PACE, 0.0, 0.0)
				d.facing = 0.0 if dir > 0.0 else PI
			# Two forwards on the shoulder of it, moving, and standing in the two
			# widest gaps in it rather than on fixed lanes. See `_gap_lanes`.
			var forwards := _of_role(ctx, team, SimRole.ST) + _of_role(ctx, team, SimRole.WIDE)
			# Nearest gap to the passer first, not widest first. The ball is
			# struck from where he stands, so a wide gap across the pitch is a
			# diagonal that crosses the line short of the gap it was aimed at:
			# probed, a ball aimed at the gap midpoint at z +8 crossed the line
			# at z +3.7 -- on the centre-back -- and `lane` read 0.005. The gap
			# in front of the passer is the one his ball actually goes through,
			# which is the ball between the centre-backs.
			var lanes := _gap_lanes(ctx, SimConsts.other_team(team), line_x, dir, 3)
			lanes.sort_custom(func(a, b): return absf(a - at.z) < absf(b - at.z))
			for i in mini(2, forwards.size()):
				var f: SimPlayer = forwards[i]
				var lane: float = lanes[i] if i < lanes.size() else 0.0
				# Six metres onside, not a stride: a runner starting on the
				# shoulder crossed the line in a third of a second, so any pass
				# after the passer's settle beat was to a man already gone --
				# seed 1's one through ball was flagged. The run is timed to
				# hit the line as the passer is ready, which means starting it
				# a stride-and-a-half back.
				f.pos = Vector3(ctx.pitch.half_length * dir - 30.0 * dir, 0.0, lane)
				f.vel = Vector3(dir * 4.0, 0.0, 0.0)
				_face(f, ctx.pitch.target_goal(team))
				# A committed run, not a velocity wearing one. The velocity
				# alone is erased by the first off-ball retarget, and with it
				# the "is he moving on" gate in front of the ball in behind --
				# `./run.sh behind` reads "not moving forward yet" for exactly
				# this man. The intent is what `destination_for` reads, so the
				# runner keeps going and the passer knows where.
				SimOffBall.plant(ctx, f, SimOffBall.BEHIND,
					Vector3((ctx.pitch.half_length - 15.0) * dir, 0.0, lane), 4.0)
			ctx.update_possession())


## The offside trap, sprung. Their back line with the trap turned right up, the
## ball played *back* to a midfielder twelve metres in front of it -- the
## trigger `SimDefending.consider_trap` reads -- and two forwards a stride
## onside, moving. What the row measures is whether the line steps and whether
## the runner is caught: `--acts` prints offsides per trial.
static func offside_trap() -> SimScenario:
	return _make("offside-trap", "the ball played back in front of a line that steps up",
		"The line steps up as the ball goes back; the through ball is refused or the runner is flagged.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var them := SimConsts.other_team(team)
			var dir := ctx.pitch.attack_dir(team)
			var line_x: float = (ctx.pitch.half_length - 26.0) * dir
			var at := Vector3(line_x - 12.0 * dir, 0.0, -2.0)
			var passer := _one(ctx, team, [SimRole.CM, SimRole.DM, SimRole.AM])
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), passer)
			passer.pos = at
			_face(passer, ctx.pitch.target_goal(team))
			ctx.teams[them].ensure_tactics().offside_trap = 1.0
			_flatten_line(ctx, them, line_x, dir, false)
			for d in ctx.players:
				if d.team == team or d.is_keeper:
					continue
				if absf(d.pos.x - line_x) <= 2.0:
					continue
				d.pos.x = at.x - 4.0 * dir
				d.vel = Vector3(dir * RECOVERY_PACE, 0.0, 0.0)
				d.facing = 0.0 if dir > 0.0 else PI
			var forwards := _of_role(ctx, team, SimRole.ST) + _of_role(ctx, team, SimRole.WIDE)
			var lanes := _gap_lanes(ctx, them, line_x, dir, 3)
			lanes.sort_custom(func(a, b): return absf(a - at.z) < absf(b - at.z))
			for i in mini(2, forwards.size()):
				var f: SimPlayer = forwards[i]
				var lane: float = lanes[i] if i < lanes.size() else 0.0
				f.pos = Vector3(line_x - 2.0 * dir, 0.0, lane)
				f.vel = Vector3(dir * 3.0, 0.0, 0.0)
				_face(f, ctx.pitch.target_goal(team))
				SimOffBall.plant(ctx, f, SimOffBall.BEHIND,
					Vector3((ctx.pitch.half_length - 12.0) * dir, 0.0, lane), 4.0)
			# The ball played back to him: rolling in from six metres ahead, off
			# the first forward's boot, so the line reads a pass played back.
			var from: SimPlayer = forwards[0] if not forwards.is_empty() else passer
			_put_in_flight(ctx, at + Vector3(dir * 6.0, SimConsts.BALL_RADIUS, 0.0),
				Vector3(-dir * 6.0, 0.0, 0.0))
			ctx.ball.last_touch_player = from.id
			ctx.ball.last_touch_team = team
			ctx.ball.last_touch_tick = ctx.tick_index
			ctx.ball.intended_target = passer.id
			ctx.update_possession())


## The ball held on one flank with the whole shape shifted onto it, and a free
## man on the other.
##
## A side that never switches plays in one third of the pitch, which is
## `docs/THE_FOOTBALL.md` 30's picture from the other side.
##
## **The first version put the two men 54 m apart and measured its own placement**
## (owner, 2026-08-23). `SimPassOptions.MAX_LOFTED_PASS` is 45, so the ball the row
## is named for was never generated: the candidate list at the first decision was
## twelve carries and a hold, with no pass to anybody on it at all. The fourth
## scenario to do this, and the fourth time the answer was that a value knob
## cannot create an option that was never on the list.
##
## Both men are 20 m off the middle now -- 14 m from their own touchlines, which
## is where a winger holding width actually stands -- and the ball is 42 m from
## him. **Whether 45 m is the right ceiling is a separate question and a real
## one**: a touchline-to-touchline switch on a 68 m pitch is fifty-odd metres and
## footballers play it. That is a decision about every long ball in the game, so
## it is not settled from here.
const SWITCH_WIDTH := 20.0


static func switch_play() -> SimScenario:
	return _make("switch", "ball held on the left, the right wide man free",
		"One long diagonal to the free man on the right, taken down and carried on.", 7.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3(14.0 * dir, 0.0, -SWITCH_WIDTH)
			var holder := _widest(ctx, team, -SWITCH_WIDTH, at)
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), holder)
			holder.pos = at
			_face(holder, ctx.pitch.target_goal(team))
			# The far winger held wide and high, where a switch would find him.
			var far := _widest(ctx, team, SWITCH_WIDTH, at)
			if far != holder:
				far.pos = Vector3(26.0 * dir, 0.0, SWITCH_WIDTH)
				_face(far, ctx.pitch.target_goal(team))
			ctx.update_possession())


## A centre-back on the ball in his own third with the opposition front line
## twelve metres away.
##
## `none` is the good outcome here and `lost` the bad one, which is the one row
## in this table where that is true. It is worth the exception: playing out is
## the commonest thing a defence does with the ball and nothing else here asks
## whether the engine can do it.
static func build_up() -> SimScenario:
	return _make("build-up", "centre-back on it in his own third, pressed",
		"Plays through the press with short passes and reaches the middle third with the ball.", 7.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((-ctx.pitch.half_length + 22.0) * dir, 0.0, -7.0)
			var cb := _one(ctx, team, [SimRole.CB])
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), cb)
			cb.pos = at
			_face(cb, ctx.pitch.target_goal(team))
			# Their front line twelve metres off him and closing.
			var pressers := _of_role(ctx, SimConsts.other_team(team), SimRole.ST) \
				+ _of_role(ctx, SimConsts.other_team(team), SimRole.WIDE)
			var lane := -10.0
			for q in pressers.slice(0, 3):
				q.pos = at + Vector3(dir * 12.0, 0.0, lane)
				q.vel = Vector3(-dir * 4.0, 0.0, 0.0)
				_face(q, at)
				lane += 10.0
			sc.escape_x = -ctx.pitch.half_length / 3.0
			ctx.update_possession())


## A midfielder receiving between the lines with his back to goal and a man on
## him.
##
## The pocket is built (`SimOfferPoints.pocket_point`); what is untested is what
## happens to a man who gets there. Turning is `SimReceive.first_touch` and the
## half-turn is `SimMovement.orient_receiver`, and neither has ever been watched
## in the one situation they exist for.
static func pocket() -> SimScenario:
	return _make("pocket", "receiving between the lines, back to goal, marked",
		"Receives on the half-turn and goes forward, or lays it off first time. No turn into the marker.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 32.0) * dir, 0.0, 3.0)
			var man := _one(ctx, team, [SimRole.AM, SimRole.CM])
			sc.settle(ctx, at + Vector3(-dir * 0.6, 0.0, 0.0), man)
			man.pos = at
			# Back to goal: facing his own keeper, which is how the ball arrives.
			_face(man, ctx.pitch.own_goal(team))
			var marker := _nearest_outfielder(ctx, SimConsts.other_team(team), at)
			if marker != null:
				marker.pos = at + Vector3(dir * 1.6, 0.0, 0.4)
				_face(marker, at)
			ctx.update_possession())


# --- The shot ---------------------------------------------------------------


## The ball at the top of the box with bodies between it and the goal.
##
## A shot from here is a real football option and so is the ball wide; what this
## row is for is the third case, the man who does neither because the lane is
## blocked and there is nothing else priced.
##
## Since the block landed he carries into the two men instead. Probed
## (`tools/_shot_edge_probe.gd`): the shot is 0.03 and gone inside a quarter
## second, a yard sideways opens nothing against two lunges 5 m apart, and the
## carry is credited with the shot past them at a success the row's own shares
## bear out. The defenders let him; that is the row's question now.
static func shot_edge() -> SimScenario:
	return _make("shot-edge", "at the top of the box, bodies in front",
		"Shifts it a yard and shoots through the gap, or plays wide. Not a carry into two men.", 5.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 19.0) * dir, 0.0, -2.0)
			var man := _one(ctx, team, [SimRole.CM, SimRole.AM])
			sc.settle(ctx, at + Vector3(dir * 0.5, 0.0, 0.0), man)
			man.pos = at
			_face(man, ctx.pitch.target_goal(team))
			# Two of theirs across the lane, four metres off him.
			var block := _of_role(ctx, SimConsts.other_team(team), SimRole.CB)
			var lane := -2.5
			for q in block.slice(0, 2):
				q.pos = at + Vector3(dir * 4.0, 0.0, lane)
				_face(q, at)
				lane += 5.0
			ctx.update_possession())


## A ball dropping to a striker inside the box, off a teammate.
##
## The volley is built (`SimTouch.VOLLEY_FULL`) and has never been watched. The
## ball is put in flight rather than crossed so the row is about the strike and
## not about the delivery, which `cross-*` already asks.
static func volley() -> SimScenario:
	return _make("volley", "a ball dropping to him in the box",
		"Struck first time as it drops, on target. Not taken down and carried.", 5.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 12.0) * dir, 0.0, 2.0)
			var st := _one(ctx, team, [SimRole.ST])
			var from := at + Vector3(-dir * 14.0, 0.0, -16.0)
			sc.settle(ctx, from, _widest(ctx, team, -16.0, from))
			st.pos = at
			_face(st, ctx.pitch.target_goal(team))
			# Dropping onto his boot rather than his head: at six metres up it
			# arrived at heading height every time and `SimTouch.VOLLEY_FULL` was
			# never once exercised in twenty-five situations.
			_put_in_flight(ctx, at + Vector3(-dir * 4.0, 1.9, -4.5),
				Vector3(dir * 4.0, -1.6, 4.5))
			ctx.update_possession())


## A shot already struck at a post, the striker who struck it following in.
##
## What the goal frame does (`SimBall.goal_frame`) and what both sides do
## about it, which no other row reaches often enough to watch: a ball off the
## woodwork is one or two a match. The ball starts struck, like `cross-open`'s,
## so the frame is the question and not the shot. Where across the post it is
## sent moves with the seed, a hand at a time from the post's inside half to
## its outside: in off it, back out into the box, and behind off it.
static func off_the_post() -> SimScenario:
	return _make("off-the-post", "a shot struck against a post, the striker following in",
		"Comes off the post, never through it: in off the inside, back into the box, or behind. Somebody reacts to the rebound.", 5.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 15.0) * dir, 0.0, -4.0)
			var st := _one(ctx, team, [SimRole.ST])
			sc.settle(ctx, at + Vector3(dir * 0.7, 0.0, 0.0), st)
			st.pos = at
			_face(st, ctx.pitch.target_goal(team))
			# The far post from where he stands, a hand lower than knee height.
			var r := SimConsts.GOAL_FRAME_RADIUS
			var across := -0.2 + 0.1 * float(ctx.config.seed_value % 5)
			var aim := Vector3((ctx.pitch.half_length - r) * dir, 0.5, ctx.pitch.goal_half_width + r + across)
			var from := Vector3(at.x + dir * 0.7, SimConsts.BALL_RADIUS + 0.05, at.z)
			var vel := ctx.ballistics.solve_direct(from, aim, 21.0, ctx.env)
			# A quarter of a second into its flight, past the man who struck
			# it: see `cross_open`.
			var lead := SimBall.new()
			lead.meets_frame = false
			lead.pos = from
			lead.launch(vel, Vector3.ZERO)
			for _i in int(CROSS_FOLLOW_THROUGH / SimConsts.DT):
				lead.integrate(SimConsts.DT, ctx.env)
			_put_in_flight(ctx, lead.pos, lead.vel)
			st.touch_cooldown = 0.4
			ctx.update_possession())


## Twenty-eight metres out, square on, with the space in front of him to hit it.
##
## Whether the engine ever strikes one from range at all. The format's fit is
## part of what decides it (`SimMatchConfig.fit_by_range`), so a zero here is a
## fact about the format as much as about the striker.
static func long_range() -> SimScenario:
	return _make("long-range", "twenty-eight metres, square on, space in front",
		"Hits it from range with the space in front of him, on target.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 28.0) * dir, 0.0, 0.0)
			var line_x: float = (ctx.pitch.half_length - 16.0) * dir
			var man := _one(ctx, team, [SimRole.CM, SimRole.AM])
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), man)
			man.pos = at
			_face(man, ctx.pitch.target_goal(team))
			# Their line dropped off him, which is what leaves the shot on.
			_flatten_line(ctx, SimConsts.other_team(team), line_x, dir, false)
			# And their midfield behind the ball, beaten, as in `through-ball`
			# and for the same reason: left to the shape, their holding
			# midfielder stands 5.5 m in front of him dead on the lane to goal
			# -- probed, `off_lane` 0.0 on every seed -- and the row read 78%
			# lost at 0.2 shots a trial. That is a man shooting through a body,
			# on the row named for the space in front of him.
			for d in ctx.players:
				if d.team == team or d.is_keeper:
					continue
				if absf(d.pos.x - line_x) <= 2.0:
					continue
				d.pos.x = at.x - 4.0 * dir
				d.vel = Vector3(dir * RECOVERY_PACE, 0.0, 0.0)
				d.facing = 0.0 if dir > 0.0 else PI
			ctx.update_possession())


# --- The duel ---------------------------------------------------------------


## The ball knocked in behind and two men running at it, level.
##
## Pace, the turn and `SimDuel` decide this and nothing else does. It is the
## cleanest test on this page of whether a foot race looks like a foot race.
static func race_behind() -> SimScenario:
	return _make("race", "a ball knocked in behind, striker and defender level",
		"A foot race won by pace; the faster man reaches it a stride ahead and keeps it.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 30.0) * dir, 0.0, 6.0)
			var passer := _one(ctx, team, [SimRole.CM, SimRole.DM])
			sc.settle(ctx, at + Vector3(-dir * 12.0, 0.0, 0.0), passer)
			# Nobody of theirs ahead of the ball. Measured before this line: the
			# nearest defender to a ball knocked in behind was a defensive
			# midfielder the shape had left standing in its path, and the race
			# the row is named for was decided by a third man at 1.5 m/s.
			_flatten_line(ctx, SimConsts.other_team(team), at.x - dir * 5.0, dir, true)
			var st := _one(ctx, team, [SimRole.ST])
			st.pos = at + Vector3(-dir * 4.0, 0.0, 1.2)
			st.vel = Vector3(dir * PACE, 0.0, 0.0)
			_face(st, ctx.pitch.target_goal(team))
			var cb := _one(ctx, SimConsts.other_team(team), [SimRole.CB])
			cb.pos = at + Vector3(-dir * 4.0, 0.0, -1.2)
			cb.vel = Vector3(dir * PACE, 0.0, 0.0)
			_face(cb, ctx.pitch.target_goal(team))
			# The ball already running away from both of them, far enough that
			# pace decides it. Knocked 9 m/s from level with them it was a
			# thirteen-metre race, which the striker's head start -- he knows
			# where it is going, the defender reacts -- settled whoever was
			# quicker.
			_put_in_flight(ctx, Vector3(at.x + dir * 4.0, SimConsts.BALL_RADIUS, at.z),
				Vector3(dir * 11.0, 0.0, 0.0))
			ctx.update_possession())


## A long ball dropping between a striker and a centre-back.
##
## The aerial duel, the header and the knock-down all exist; 22 headers in a
## match produced none at goal (**29**), and this is where that is watchable.
static func aerial_duel() -> SimScenario:
	return _make("aerial", "a long ball dropping between striker and centre-back",
		"Both go up; the header is won cleanly, a knock-down or a clearance. No bounce between them.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 28.0) * dir, 0.0, -3.0)
			var passer := _one(ctx, team, [SimRole.CB, SimRole.DM])
			sc.settle(ctx, at + Vector3(-dir * 30.0, 0.0, 0.0), passer)
			var st := _one(ctx, team, [SimRole.ST])
			st.pos = at + Vector3(-dir * 1.2, 0.0, 0.8)
			_face(st, ctx.pitch.target_goal(team))
			var cb := _one(ctx, SimConsts.other_team(team), [SimRole.CB])
			cb.pos = at + Vector3(dir * 1.2, 0.0, -0.8)
			_face(cb, at)
			# Coming down on the two of them from a long ball's height.
			_put_in_flight(ctx, at + Vector3(-dir * 8.0, 9.0, 0.0),
				Vector3(dir * 8.0, -5.0, 0.0))
			ctx.update_possession())


## A striker with his back to goal, a centre-back tight, and midfield arriving.
##
## Shielding is built and `SimExecution.play_hold` sets it. What has never been looked at is
## whether the ball can be *held* until help arrives, which is the whole point of
## the act.
static func hold_up() -> SimScenario:
	return _make("hold-up", "back to goal, marked tight, runners coming from deep",
		"Shields it with his back to goal until a runner arrives, then lays it off.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 28.0) * dir, 0.0, 0.0)
			var st := _one(ctx, team, [SimRole.ST])
			sc.settle(ctx, at + Vector3(-dir * 0.6, 0.0, 0.0), st)
			st.pos = at
			_face(st, ctx.pitch.own_goal(team))
			var cb := _one(ctx, SimConsts.other_team(team), [SimRole.CB])
			cb.pos = at + Vector3(dir * 1.3, 0.0, 0.3)
			_face(cb, at)
			# Two coming through from midfield.
			var lane := -8.0
			for mid in (_of_role(ctx, team, SimRole.CM) + _of_role(ctx, team, SimRole.AM)).slice(0, 2):
				mid.pos = at + Vector3(-dir * 14.0, 0.0, lane)
				mid.vel = Vector3(dir * 4.5, 0.0, 0.0)
				_face(mid, ctx.pitch.target_goal(team))
				lane += 16.0
			ctx.update_possession())


## A wide man facing a full-back in the final third, one against one, with the
## touchline on one side and the box on the other.
##
## `SimCarryOptions.try_beat` exists and the last line of the watching list says a carrier
## running into a defender is the softmax declining it. This row is where that
## claim can be checked rather than repeated.
static func take_on() -> SimScenario:
	return _make("take-on", "wide man against the full-back, final third",
		"Knocks it past the full-back on the outside and races him, or cuts inside.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 26.0) * dir, 0.0, 24.0)
			var w := _widest(ctx, team, 24.0, at)
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), w)
			w.pos = at
			# Running, and the figure is not free: `SimCarryOptions.BURST_PACE` is
			# 3.5, below which the engine holds that knocking it past a man is
			# not a foot race but a giveaway. Set at 3.0 the row sat under that
			# gate, so the take-on was never a candidate and `take-on` was
			# measuring its own placement rather than the act it is named for --
			# the third of these to do it. A winger receiving in the final third
			# with a full-back in front of him is running.
			w.vel = Vector3(dir * 5.0, 0.0, 0.0)
			_face(w, ctx.pitch.target_goal(team))
			var fb := _one(ctx, SimConsts.other_team(team), [SimRole.FB])
			if fb != null:
				fb.pos = at + Vector3(dir * 2.2, 0.0, 0.8)
				_face(fb, at)
			ctx.update_possession())


# --- The restarts -----------------------------------------------------------


## Every set piece is the engine's own routine, started rather than authored:
## `SimSetPiece` positions the two sides, waits, and takes it. A scenario that
## placed the bodies itself would be measuring a corner nobody plays.
##
## They get twelve seconds because a restart is a delay and then a situation.
## `SimSetPiece.MAX_WAIT` is eight seconds before a taker is teleported onto the
## ball, compressed by the clock rate, and a scenario shorter than that would be
## scoring the wait.
static func corner_right() -> SimScenario:
	return _restart("corner-right", "a corner from the right",
		"A ball to the near or far post and a header on it; the defence heads it clear or behind.",
		func(ctx: SimContext, team: int) -> Vector3:
			return _corner_spot(ctx, team, 1.0),
		func(ctx: SimContext, team: int) -> void:
			SimSetPiece.corner(ctx, team, 1.0))


static func corner_left() -> SimScenario:
	return _restart("corner-left", "the same corner from the left",
		"The same corner from the left, bending the other way.",
		func(ctx: SimContext, team: int) -> Vector3:
			return _corner_spot(ctx, team, -1.0),
		func(ctx: SimContext, team: int) -> void:
			SimSetPiece.corner(ctx, team, -1.0))


static func _corner_spot(ctx: SimContext, team: int, side: float) -> Vector3:
	var goal := ctx.pitch.target_goal(team)
	return Vector3(goal.x - signf(goal.x) * 0.3, 0.0, side * (ctx.pitch.half_width - 0.3))


## Twenty-one metres out and central, which is a shot.
static func free_kick_shot() -> SimScenario:
	return _restart("fk-shot", "free kick, twenty-one metres, central",
		"Over or round the wall, on target.",
		func(ctx: SimContext, team: int) -> Vector3:
			return Vector3((ctx.pitch.half_length - 21.0) * ctx.pitch.attack_dir(team), 0.0, -1.0),
		func(ctx: SimContext, team: int) -> void:
			SimSetPiece.free_kick(ctx, team,
				Vector3((ctx.pitch.half_length - 21.0) * ctx.pitch.attack_dir(team), 0.0, -1.0), false))


## Wide and deep enough that the ball into the box is the act, not the shot.
static func free_kick_wide() -> SimScenario:
	return _restart("fk-wide", "free kick wide, a ball into the box",
		"A ball into the box, met with a header.",
		func(ctx: SimContext, team: int) -> Vector3:
			return Vector3((ctx.pitch.half_length - 30.0) * ctx.pitch.attack_dir(team), 0.0, 24.0),
		func(ctx: SimContext, team: int) -> void:
			SimSetPiece.free_kick(ctx, team,
				Vector3((ctx.pitch.half_length - 30.0) * ctx.pitch.attack_dir(team), 0.0, 24.0), false))


## In their own half, twenty-five metres out from their own goal and off the
## middle: nothing to shoot at or put in the box, a pass to keep the ball.
static func free_kick_deep() -> SimScenario:
	return _restart("fk-deep", "free kick in their own half, played on",
		"A pass to a man who came for it, and kept.",
		func(ctx: SimContext, team: int) -> Vector3:
			return Vector3((-ctx.pitch.half_length + 25.0) * ctx.pitch.attack_dir(team), 0.0, 12.0),
		func(ctx: SimContext, team: int) -> void:
			SimSetPiece.free_kick(ctx, team,
				Vector3((-ctx.pitch.half_length + 25.0) * ctx.pitch.attack_dir(team), 0.0, 12.0), false))


## A free kick on halfway: the side comes up around it and offers.
static func free_kick_middle() -> SimScenario:
	return _restart("fk-middle", "free kick on halfway, played on",
		"A pass forward or to a man who came for it, and kept.",
		func(ctx: SimContext, team: int) -> Vector3:
			return Vector3(0.0, 0.0, -10.0),
		func(ctx: SimContext, team: int) -> void:
			SimSetPiece.free_kick(ctx, team, Vector3(0.0, 0.0, -10.0), false))


static func penalty() -> SimScenario:
	return _restart("penalty", "a penalty",
		"Placed past the keeper; scored most times.",
		func(ctx: SimContext, team: int) -> Vector3:
			return ctx.pitch.penalty_spot(team),
		func(ctx: SimContext, team: int) -> void:
			SimSetPiece.penalty(ctx, team))


## A throw in the final third, which is the one restart the engine takes most of.
static func throw_final_third() -> SimScenario:
	return _restart("throw-in", "a throw-in in the final third",
		"Thrown to feet and kept. Possession, not a clearance.",
		func(ctx: SimContext, team: int) -> Vector3:
			return Vector3((ctx.pitch.half_length - 24.0) * ctx.pitch.attack_dir(team), 0.0,
				ctx.pitch.half_width),
		func(ctx: SimContext, team: int) -> void:
			SimSetPiece.throw_in(ctx, team,
				Vector3((ctx.pitch.half_length - 24.0) * ctx.pitch.attack_dir(team), 0.0,
					ctx.pitch.half_width)))


## Playing out from the back. `none` is the good outcome, as in `build-up`, and
## like `build-up` it stops at the top of the defending third -- see
## `SimScenario.escape_x`.
static func goal_kick() -> SimScenario:
	return _restart("goal-kick", "a goal kick, played out",
		"Played short and out through the press to the middle third.",
		func(ctx: SimContext, team: int) -> Vector3:
			return ctx.pitch.own_goal(team) + Vector3(-signf(ctx.pitch.own_goal(team).x) * 5.5, 0.0, 0.0),
		func(ctx: SimContext, team: int) -> void:
			SimSetPiece.goal_kick(ctx, team),
		-1.0 / 3.0)


## The shared body of a restart scenario: settle the shape, then hand the whole
## situation to `SimSetPiece`, which overwrites the state with its own.
## `about` is where the restart will be taken from, and both sides are settled
## around it before the routine starts.
##
## The point matters more than it looks. Settled around the middle of the
## attacking third instead, a throw-in on the touchline had no teammate inside
## `SimSetPiece.throw_range` of the taker, `_throw_target` returned null, and
## nine throws in ten came out as `SimTouch.clearance` -- the row was measuring
## its own bad placement. Settled around the spot, the side is standing where it
## would be standing, and the routine walks it the rest of the way.
## `escape_frac` is `SimScenario.escape_x` as a share of the half length, set
## here because the pitch is not to hand where a scenario is built. Zero for the
## rows that have no such line, which is all of them but `goal-kick`.
static func _restart(name: String, title: String, expect: String, about: Callable,
		begin: Callable, escape_frac := 0.0) -> SimScenario:
	# Sixteen seconds: a corner or a free kick waits for everyone to be set
	# and two more for the signal, which is most of twelve.
	return _make(name, title, expect, 16.0, func(sc: SimScenario, ctx: SimContext) -> void:
		var team := sc.attacking_team
		sc.settle(ctx, about.call(ctx, team), _furthest_forward(ctx, team))
		begin.call(ctx, team)
		sc.escape_x = INF if escape_frac == 0.0 else ctx.pitch.half_length * escape_frac
		ctx.update_possession())


# --- The drills -------------------------------------------------------------


## Training-ground shapes, each with one thing a coach would be watching for.
## Most take everyone else off the pitch (`_only`), because a drill is a small
## game and the rest of the side would be a different question. The keepers
## stay on: `SimTeam.keeper` and the shot model both expect one.


## Five of ours round the ball, two of theirs in the middle, nobody else.
##
## Reads backwards like `build-up`: `none` is the ball kept for the whole clock.
## Nothing in the engine knows it is in a rondo, so the five are free to leave
## the circle for their stations. Whether they keep it anyway is the question.
static func rondo() -> SimScenario:
	return _make("rondo", "five round the ball, two in the middle",
		"Short passes round the circle, first or second touch; the two in the middle chase and rarely win it.", 8.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3(-6.0 * dir, 0.0, 0.0)
			var five := (_of_role(ctx, team, SimRole.CM) + _of_role(ctx, team, SimRole.DM)
				+ _of_role(ctx, team, SimRole.AM) + _of_role(ctx, team, SimRole.FB)
				+ _of_role(ctx, team, SimRole.CB)).slice(0, 5)
			sc.settle(ctx, at, five[0])
			for i in five.size():
				var angle := TAU * float(i) / float(five.size())
				var p: SimPlayer = five[i]
				p.pos = at + Vector3(cos(angle), 0.0, sin(angle)) * 7.0
				_face(p, at)
			# The holder stands on the ball, which `settle` put at the centre.
			ctx.ball.reset(Vector3(five[0].pos.x - dir * 0.6, SimConsts.BALL_RADIUS, five[0].pos.z))
			var two := (_of_role(ctx, SimConsts.other_team(team), SimRole.CM)
				+ _of_role(ctx, SimConsts.other_team(team), SimRole.ST)).slice(0, 2)
			for i in two.size():
				var q: SimPlayer = two[i]
				q.pos = at + Vector3(dir * 2.5, 0.0, -1.5 + 3.0 * float(i))
				_face(q, at)
			_only(ctx, five + two)
			ctx.offside_on = false
			ctx.update_possession())


## Two of ours against one defender and the keeper, from thirty metres.
static func two_v_one() -> SimScenario:
	return _make("2v1", "two against one, thirty metres out",
		"The carrier runs at the defender, draws him, and slips the free man in to shoot.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 30.0) * dir, 0.0, -5.0)
			var carrier := _one(ctx, team, [SimRole.AM, SimRole.CM])
			var mate := _one(ctx, team, [SimRole.ST])
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), carrier)
			carrier.pos = at
			carrier.vel = Vector3(dir * 4.0, 0.0, 0.0)
			_face(carrier, ctx.pitch.target_goal(team))
			mate.pos = at + Vector3(0.0, 0.0, 12.0)
			mate.vel = Vector3(dir * 4.0, 0.0, 0.0)
			_face(mate, ctx.pitch.target_goal(team))
			var cb := _one(ctx, SimConsts.other_team(team), [SimRole.CB])
			cb.pos = at + Vector3(dir * 11.0, 0.0, 5.0)
			_face(cb, at)
			_only(ctx, [carrier, mate, cb])
			ctx.update_possession())


## Three of ours breaking against two, from thirty-five metres.
static func three_v_two() -> SimScenario:
	return _make("3v2", "three breaking against two",
		"The ball moves across the front until the spare man is free, and he shoots.", 7.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 35.0) * dir, 0.0, 0.0)
			var carrier := _one(ctx, team, [SimRole.CM, SimRole.AM])
			var left := _widest(ctx, team, -14.0, at)
			var right := _widest(ctx, team, 14.0, at)
			if right == left:
				right = _one(ctx, team, [SimRole.ST])
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), carrier)
			carrier.pos = at
			left.pos = at + Vector3(-dir * 2.0, 0.0, -14.0)
			right.pos = at + Vector3(-dir * 2.0, 0.0, 14.0)
			for p in [carrier, left, right]:
				p.vel = Vector3(dir * 5.0, 0.0, 0.0)
				_face(p, ctx.pitch.target_goal(team))
			var cbs := _of_role(ctx, SimConsts.other_team(team), SimRole.CB).slice(0, 2)
			for i in cbs.size():
				var q: SimPlayer = cbs[i]
				q.pos = at + Vector3(dir * 14.0, 0.0, -5.0 + 10.0 * float(i))
				q.vel = Vector3(dir * RECOVERY_PACE, 0.0, 0.0)
				_face(q, at)
			_only(ctx, [carrier, left, right] + cbs)
			ctx.update_possession())


## A winger on the ball wide in the final third, his full-back arriving behind
## him, their full-back on the winger. The rest of the match is left in place.
static func overlap_drill() -> SimScenario:
	return _make("overlap", "winger held up wide, full-back coming round",
		"The full-back runs round the outside, the winger slips him in, and he crosses.", 7.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 30.0) * dir, 0.0, 22.0)
			var w := _widest(ctx, team, 22.0, at)
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), w)
			w.pos = at
			_face(w, ctx.pitch.target_goal(team))
			var fb: SimPlayer = null
			for p in _of_role(ctx, team, SimRole.FB):
				if fb == null or absf(p.pos.z - 22.0) < absf(fb.pos.z - 22.0):
					fb = p
			if fb != null and fb != w:
				fb.pos = at + Vector3(-dir * 10.0, 0.0, 3.0)
				fb.vel = Vector3(dir * 5.5, 0.0, 0.0)
				_face(fb, ctx.pitch.target_goal(team))
			var their_fb := _nearest_outfielder(ctx, SimConsts.other_team(team), at)
			if their_fb != null:
				their_fb.pos = at + Vector3(dir * 2.0, 0.0, -1.0)
				_face(their_fb, at)
			ctx.update_possession())


## A midfielder on the ball with a man in front of him and a striker free
## ten metres ahead: the wall pass.
static func wall_pass() -> SimScenario:
	return _make("wall-pass", "a man in front, a striker to bounce it off",
		"Plays it into the striker, runs past his man, and gets it straight back.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 34.0) * dir, 0.0, -3.0)
			var mid := _one(ctx, team, [SimRole.CM, SimRole.AM])
			var st := _one(ctx, team, [SimRole.ST])
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), mid)
			mid.pos = at
			mid.vel = Vector3(dir * 3.0, 0.0, 0.0)
			_face(mid, ctx.pitch.target_goal(team))
			st.pos = at + Vector3(dir * 10.0, 0.0, 4.0)
			_face(st, at)
			# Showing for it, committed: left to the assignment loop he set off
			# on a box run on tick three, the ball offered him was led fourteen
			# metres into space past the blocker, and there was no wall to
			# bounce it off. See `SimOffBall.plant`.
			SimOffBall.plant(ctx, st, SimOffBall.SHOW, st.pos - Vector3(dir * 1.5, 0.0, 0.0), 3.0)
			var blocker := _nearest_outfielder(ctx, SimConsts.other_team(team), at)
			if blocker != null:
				blocker.pos = at + Vector3(dir * 4.0, 0.0, 0.0)
				_face(blocker, at)
			_only(ctx, [mid, st, blocker] + _of_role(ctx, SimConsts.other_team(team), SimRole.CB).slice(0, 2))
			ctx.update_possession())


## A centre-back on the ball, a striker dropping short, a midfielder running
## beyond him: the ball in to the striker and set for the third man.
static func third_man() -> SimScenario:
	return _make("third-man", "into the striker, set for the man running past",
		"Into the striker's feet, laid off first time to the man running beyond him.", 7.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3(-4.0 * dir, 0.0, 2.0)
			var cm := _one(ctx, team, [SimRole.CM, SimRole.DM])
			var st := _one(ctx, team, [SimRole.ST])
			var runner := _one(ctx, team, [SimRole.AM, SimRole.CM], 1)
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), cm)
			cm.pos = at
			_face(cm, ctx.pitch.target_goal(team))
			st.pos = at + Vector3(dir * 16.0, 0.0, -2.0)
			st.vel = Vector3(-dir * 3.0, 0.0, 0.0)
			_face(st, at)
			if runner != cm and runner != st:
				runner.pos = at + Vector3(dir * 8.0, 0.0, 8.0)
				runner.vel = Vector3(dir * 5.0, 0.0, -1.0)
				_face(runner, ctx.pitch.target_goal(team))
			var marker := _nearest_outfielder(ctx, SimConsts.other_team(team), st.pos)
			if marker != null:
				marker.pos = st.pos + Vector3(dir * 1.5, 0.0, 0.0)
				_face(marker, st.pos)
			ctx.update_possession())


## Ours has just lost it in their half: one of theirs on the ball, three of
## ours within ten metres. `SimScenario.defending`.
static func counter_press() -> SimScenario:
	var s := _make("counter-press", "lost it high, three of ours near the ball",
		"The nearest two close the new carrier at once and win it back inside a few seconds.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var them := SimConsts.other_team(team)
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 30.0) * dir, 0.0, 8.0)
			var carrier := _one(ctx, them, [SimRole.CM, SimRole.DM])
			sc.settle(ctx, at + Vector3(-dir * 0.6, 0.0, 0.0), carrier)
			carrier.pos = at
			_face(carrier, ctx.pitch.target_goal(them))
			var i := 0
			for p in _nearest_three(ctx, team, at):
				p.pos = at + Vector3(dir * (3.0 + 2.0 * float(i)), 0.0, -6.0 + 6.0 * float(i))
				_face(p, at)
				i += 1
			ctx.update_possession())
	s.defending = true
	return s


## A carrier running at a centre-back, thirty metres out, with the other
## centre-back level and wide of him. The partner is the cover the step-in
## needs (`SimDefending._covered`): a lone last man never steps in, he delays.
##
## The centre-back starts inside the range he jockeys from
## (`SimDefending.JOCKEY_FAR`), because the row is his question and from
## further off the carrier never brings it to him. Started nine metres off,
## the carry straight at him is priced at nothing at the first decision (it
## ends on the defender), so the carrier goes square and then away: more than
## ten metres wide in 31 trials of 40 and behind where he started in 23, with
## the defender chasing. The checks then held when the chase happened to
## catch him (23 trials of 40, and 14 once the ball's law changed under the
## carry), which read like a mechanism failing and was the row. The switch
## is the distance, for setting the old row beside this one.
static var jockey_gap := 4.5


static func jockey_drill() -> SimScenario:
	return _make("jockey", "a carrier running at a centre-back, his partner covering",
		"The defender stands off side-on, shows him wide, and steps in when he knocks it too far.", 6.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3((ctx.pitch.half_length - 34.0) * dir, 0.0, 0.0)
			var carrier := _one(ctx, team, [SimRole.ST, SimRole.AM])
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), carrier)
			carrier.pos = at
			carrier.vel = Vector3(dir * 4.5, 0.0, 0.0)
			_face(carrier, ctx.pitch.target_goal(team))
			var cb := _one(ctx, SimConsts.other_team(team), [SimRole.CB])
			cb.pos = at + Vector3(dir * jockey_gap, 0.0, 0.5)
			_face(cb, at)
			var partner := _one(ctx, SimConsts.other_team(team), [SimRole.CB], 1)
			partner.pos = at + Vector3(dir * (jockey_gap + 1.0), 0.0, -9.0)
			_face(partner, at)
			_only(ctx, [carrier, cb, partner])
			ctx.update_possession())


## A goal down with four minutes left, on the ball at halfway (**34**,
## `SimGameState`).
static func late_chase() -> SimScenario:
	return _make("late-chase", "a goal down, four minutes left, ball at halfway",
		"Bodies pour forward past the ball and it goes long early. A side chasing the game.", 7.0,
		func(sc: SimScenario, ctx: SimContext) -> void:
			var team := sc.attacking_team
			var dir := ctx.pitch.attack_dir(team)
			var at := Vector3(-4.0 * dir, 0.0, 0.0)
			var holder := _one(ctx, team, [SimRole.CB, SimRole.DM])
			# The score and the clock before the side is placed: it has been
			# chasing for a while, and stands like it.
			ctx.period = SimConsts.Period.SECOND_HALF
			ctx.clock = ctx.config.minutes * 60.0 - 240.0
			ctx.score = [0, 1] if team == SimConsts.TEAM_HOME else [1, 0]
			SimGameState.apply(ctx)
			sc.settle(ctx, at + Vector3(dir * 0.6, 0.0, 0.0), holder)
			holder.pos = at
			_face(holder, ctx.pitch.target_goal(team))
			ctx.update_possession())


## Takes everyone off the pitch except `keep` and the two keepers.
static func _only(ctx: SimContext, keep: Array) -> void:
	for p in ctx.players:
		if not p.is_keeper and not keep.has(p):
			p.on_pitch = false


static func _nearest_three(ctx: SimContext, team: int, to: Vector3) -> Array:
	var out := []
	for p in ctx.players:
		if p.team == team and not p.is_keeper:
			out.append(p)
	out.sort_custom(func(a: SimPlayer, b: SimPlayer) -> bool: return a.dist_to(to) < b.dist_to(to))
	return out.slice(0, 3)
