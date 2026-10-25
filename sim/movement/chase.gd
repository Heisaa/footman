class_name SimChase
extends RefCounted
## Who goes to the ball: the chase assignment, and the anti-swarm guard that keeps it to a chosen few.


# --- Chase assignment -------------------------------------------------------


## Scratch, reused every tick so the movement path allocates nothing.
static var _rank_ids := PackedInt32Array()
static var _rank_times := PackedFloat32Array()
static var _near_ids := PackedInt32Array()
static var _near_scores := PackedFloat32Array()


## How many players per team get the full interception model. Beyond the
## nearest handful, nobody is winning a race to the ball.
const CHASE_CANDIDATES := 5


## Decides, per team, who goes to the ball, and writes it into `_chase_role`.
##
## This is the anti-swarm mechanism. The number of players allowed to leave
## shape comes from the pressing intensity, so a low block sends one and a high
## press sends three -- and nobody else moves toward the ball at all.
static func assign_chasers(ctx: SimContext) -> void:
	var n := ctx.players.size()
	if ctx.chase_role.size() != n:
		ctx.chase_role.resize(n)
		ctx.chase_time.resize(n)
		ctx.press_side.resize(n)
		ctx.press_lane.resize(n)
		ctx.contest_latch.resize(n)
		for i in n:
			ctx.contest_latch[i] = 0
			ctx.press_lane[i] = -1
	for i in n:
		ctx.chase_role[i] = SimMovement.CHASE_NONE
		ctx.chase_time[i] = INF

	var ball_ground := ctx.ball.ground_pos()
	var carrier := ctx.possession_player
	var receiver := ctx.ball.intended_target
	# Rank against where the ball is going rather than where it is.
	_gather_forecast(ctx)
	# A ball nobody has is there to be won, and who is closest to it is a
	# different question from who should leave his station to press a man.
	var loose := SimMovement.ball_is_loose(ctx)
	# A ball over everyone's heads is contested by more than one man a side, and
	# it is contested at the ball rather than in the lane behind it.
	var aerial := not ctx.ball.grounded and SimAerial.is_aerial(ctx)
	for team in 2:
		var tactics := ctx.tactics(team)
		var allowed := tactics.press_commitment()
		if SimPatterns.pressing_restart(ctx, team):
			allowed += 2
		if ctx.possession_team == team:
			# In possession, only the player nearest the ball goes to it.
			allowed = 1
		if aerial:
			allowed = maxi(allowed, AERIAL_CHASERS)
		# Two passes. A squared distance to where the ball is heading is enough
		# to rule out most of the team, and the real interception model -- which
		# walks the forecast for every candidate -- then runs only for the few
		# who could plausibly get there. Running it for all eleven was the single
		# most expensive thing in the engine.
		_near_ids.clear()
		_near_scores.clear()
		for pid in ctx.team_players[team]:
			var p := ctx.players[pid]
			if not p.on_pitch or p.is_keeper:
				continue
			var proxy := _proxy_distance(p)
			if pid == receiver:
				proxy *= 0.4
			_insert_near(pid, proxy)

		_rank_ids.clear()
		_rank_times.clear()
		var in_box := SimDefending.box_carrier_weight(ctx, team)
		var considered: int = mini(CHASE_CANDIDATES, _near_ids.size())
		for i in considered:
			var pid: int = _near_ids[i]
			var p := ctx.players[pid]
			var t := intercept_time(ctx, p)
			# Their man on the ball in front of our goal is reached at the ball,
			# not down his touch's free roll: that roll went past him toward
			# a midfielder behind him, who was sent while the centre-back
			# goal-side of him was not (`volley`). Faded by the box ramp.
			if in_box > 0.0:
				t = lerpf(t, SimValueField.time_to_arrive(p, ball_ground, p.reaction), in_box)
			# Kept before the adjustments below, which are preferences about who
			# ought to go rather than statements about who can get there. Only
			# the physical time means anything to a race.
			ctx.chase_time[pid] = t
			# Players who should be holding a defensive station are reluctant to
			# leave it, so the nearest body is not automatically the presser.
			#
			# Only against a man in possession. Getting in front of a ball that
			# belongs to nobody is the most valuable thing a defender does, and
			# charging him three-quarters of a second for it meant the quickest
			# man to a loose ball stood and watched a midfielder arrive from
			# further away. Measured, that was 41% of every occasion the slower
			# man was sent.
			#
			# Except in front of his own goal, where the man on the ball is the
			# station: charged there, a centre-back goal-side of a striker who
			# had just taken a ball down handed him to a midfielder behind him
			# and went to cut a passing lane nine metres off (`volley`). Faded
			# by the box defence's own ramp.
			if SimRole.is_defensive(p.role) and ctx.possession_team != team and not loose:
				t += 0.7 * (1.0 - SimDefending.box_lane_weight(ctx, team, ball_ground))
			# The player a pass was aimed at goes to meet it. Without this, the
			# passer is still the closest body to the ball and ends up chasing
			# his own pass while the intended receiver holds shape.
			if pid == receiver:
				t -= 1.2
			# A man who has just had it taken off him is beaten, and the nearest
			# body is the wrong way to pick a presser at that moment. He is standing
			# next to the ball by definition, so without this he always leads the
			# press, wins it straight back off the man who has just turned away from
			# him, and the turnover simply reverses: the same two players trade the
			# ball in one square metre and the passage of play goes nowhere. He
			# still goes if nobody else is near -- this changes who is picked, not
			# whether anyone presses.
			if ctx.tick_index - p.dispossessed_tick < SimMovement.BEATEN_TICKS:
				t += SimMovement.BEATEN_PENALTY
			_insert_ranked(pid, t)
		var limit: int = mini(allowed, _rank_ids.size())
		for i in limit:
			# The nearest player always goes. Anyone beyond the first only joins
			# if the ball is inside the plan's engagement distance -- this is
			# what stops a whole team converging on it.
			if i == 0:
				ctx.chase_role[_rank_ids[i]] = SimMovement.CHASE_PRIMARY
				continue
			# A ball in the air has no lane behind it to close, so the second and
			# third men go at the ball as well. This is what makes a near post, a
			# far post and a second ball exist at all.
			if aerial:
				ctx.chase_role[_rank_ids[i]] = SimMovement.CHASE_SECOND \
					if second_ball_off and _open_play_drop(ctx, _rank_ids[0]) else SimMovement.CHASE_PRIMARY
				continue
			var p := ctx.players[_rank_ids[i]]
			if p.dist_to(ball_ground) <= tactics.engage_distance():
				ctx.chase_role[_rank_ids[i]] = SimMovement.CHASE_SUPPORT
		# The man on the ball goes to the ball whatever the ranking said, because
		# he is chasing his own touch. Not the man who has just passed it: his
		# touch was played to somebody else, and it is that man's to go and get.
		#
		# `possession_player` is derived from the last touch and stays with the
		# passer while the ball is within three metres of him and uncontested --
		# most of the flight of a short pass, and almost none of a long one. So
		# this line used to hand the passer a second CHASE_PRIMARY in a phase
		# whose cap is one, and he set off after the ball he had just played.
		# Measured on seed 7: on passes under twelve metres the passer was a
		# designated chaser for 42% of the flight, and his side had two primary
		# chasers for 35% of it, against 12% and 11% for a pass of 12 to 25 m.
		var passed_it_on := ctx.ball.intended_target >= 0 \
			and ctx.ball.intended_target != carrier
		if carrier >= 0 and ctx.players[carrier].team == team \
				and ctx.chase_role[carrier] == SimMovement.CHASE_NONE and not passed_it_on:
			ctx.chase_role[carrier] = SimMovement.CHASE_PRIMARY
		if loose:
			_add_nearby_chaser(ctx, team, receiver, ball_ground)
		if not aerial:
			_add_lane_legs(ctx, team, receiver)
		SimDefending.pick_cover(ctx, team)
		SimDefending.consider_trap(ctx, team)
	# A man who is not a support presser has no side to close. Cleared here so
	# that the next press he is given picks one afresh, rather than inheriting
	# whichever side he happened to be on in some earlier phase.
	for i in n:
		if ctx.chase_role[i] != SimMovement.CHASE_SUPPORT:
			ctx.press_side[i] = 0.0
			ctx.press_lane[i] = -1


## How many men a side sends at a ball in the air.
##
## In possession the cap is one, and one is right for a ball at somebody's feet.
## It is also the whole reason a cross used to arrive at nobody: the man it was
## aimed at went for it, and the near post, the far post and the second ball were
## covered by players holding a shape. A ball hung up in the air is the moment a
## side stops keeping the ball and attacks a space, and the side defending it
## does the same -- so both get the floor, whatever the plan says about pressing.
##
## Two. Two men going up for a cross is a contest; four is the swarm the guard
## exists to prevent, and the box would empty out behind them.
const AERIAL_CHASERS := 2


## Experiment switch: outside both penalty areas a side's second man at a
## ball in the air does not go up for it; he waits `SECOND_BALL_OFF` goal-side
## of the drop for what comes off the header (`SimMovement.CHASE_SECOND`).
## Inside them both go, as `AERIAL_CHASERS` says. Off, a ball skied in
## midfield had two of each side under it and their markers with them: in
## `view3d --world 4` at 6:36-7:30 ten men within 4 m of one man and up to 19
## pairs within 1.5 m, for a minute of the clock (`tools/_clump_probe.gd`).
## On, over 45 minutes the seconds with seven or more men within 4 m of one
## went 78 -> 0 and 82 -> 10 (seeds 1, 2); `branch` parts 42% of moments,
## shots for the side on the ball +0.014 (t 2.0), nothing else past noise.
## On since 2026-10-25; false is two men up for every ball.
static var second_ball_off := true
const SECOND_BALL_OFF := 6.0


## Whether the ball in the air comes down, where `first` meets it, outside
## both penalty areas.
static func _open_play_drop(ctx: SimContext, first: int) -> bool:
	var at := SimMovement.intercept_at(ctx, ctx.players[first])
	var drop := Vector3(at.x, 0.0, at.z)
	return not ctx.pitch.in_own_penalty_area(0, drop) and not ctx.pitch.in_own_penalty_area(1, drop)

## A loose ball this close in time, and this close in metres, is a man's to go
## and get whatever the press cap says.
const NEARBY_SECONDS := 1.1
const NEARBY_RANGE := 9.0
## And this is the fastest it may be moving. Past it, the ball is not rolling
## past him, it is flying past him, and the man it goes by is not the man who
## wins it — he is the man who gets pulled out of shape by every driven pass in
## the match.
const NEARBY_SPEED := 8.0
## How many men it may add per side. One. And he takes the chase over rather
## than joining it: two teammates converging on the same loose ball run into
## each other, and the collision is how it gets lost. Opponents settle a close
## race by running (`SimMovement.contest_pace`); teammates settle it by the call, and the
## call goes to the man already going unless the other is clearly quicker.
const NEARBY_EXTRA := 1


## The one exception to the press cap: a ball nobody owns, dying within a stride
## or two of a man who can reach it.
##
## The cap in `assign_chasers` is right about pressing -- a side does not send
## five men at a carrier -- and wrong about this, because going to a loose ball
## at your feet is not a decision to leave a station. Measured against the
## complaint that players ignore balls rolling slowly beside them, the reason was
## always the same: the man was the second-ranked chaser and `allowed` was one,
## which in possession it always is.
##
## All four conditions carry weight. Loose, or a marker abandons the press to
## stand over a ball the carrier has under his foot; slow and near, or a driven
## pass drags whoever it passes out of shape; in time, or this is just a bigger
## cap by another name. And not for the side a pass is already travelling to,
## whose man is on his way to meet it -- a second body converging on the same
## ball is the swarm, not an interception.
##
## The same reasoning applies inside the team, and that is the call. A teammate
## is only added over the head of the primary already going if he is clearly
## quicker -- quicker by more than the dead-heat window -- and then the primary
## stands down to support instead of arriving second into the back of him. Two
## teammates never race each other to a ball: one of them owns it the moment
## the assignment is made, which is what the shout does on a real pitch.
static func _add_nearby_chaser(ctx: SimContext, team: int, receiver: int, ball_ground: Vector3) -> void:
	if ctx.ball.ground_speed() > NEARBY_SPEED:
		return
	if receiver >= 0 and receiver < ctx.players.size() and ctx.players[receiver].team == team:
		return
	# The man already called for it, and how quick he is. Raw time: the call is
	# about who gets there, not who ought to.
	var going := -1
	var going_t := INF
	for pid in _rank_ids:
		if ctx.chase_role[pid] == SimMovement.CHASE_PRIMARY and ctx.chase_time[pid] < going_t:
			going = pid
			going_t = ctx.chase_time[pid]
	var added := 0
	for pid in _rank_ids:
		if added >= NEARBY_EXTRA:
			return
		if ctx.chase_role[pid] != SimMovement.CHASE_NONE:
			continue
		if ctx.chase_time[pid] > NEARBY_SECONDS:
			continue
		if ctx.players[pid].dist_to(ball_ground) > NEARBY_RANGE:
			continue
		if ctx.chase_time[pid] + SimMovement.CONTEST_DEAD_HEAT >= going_t:
			continue
		if going >= 0:
			ctx.chase_role[going] = SimMovement.CHASE_SUPPORT
		ctx.chase_role[pid] = SimMovement.CHASE_PRIMARY
		added += 1


## How many men a side may send into the lane of the other side's pass on top
## of its chaser.
const LANE_LEGS := 2
## And how much sooner than the man it is for he has to get a leg to it: a
## dead heat with the receiver is the receiver's ball and the chaser's contest,
## not a ball cut out on its way.
const LANE_LEG_MARGIN := 0.15
## Experiment switch: who goes into the lane of their pass is asked the
## lane's own question (`SimPassModel.station_reach`) along the ball's
## forecast, heights and all, up to where its receiver means to meet it --
## the function the pass was priced with. Off, the chase asked
## `intercept_time` and a centre-back the lane rated 0.97 to cut a through
## ball was given three seconds and left marking: a defender priced over 0.8
## took the ball 80% of the time when sent, 14% when not
## (`tools/_through_drill.gd`). With it the lane prices a ball in the air
## above a leg as the body's, and over `LANE_BODY_TOP` as nobody's. On since
## 2026-10-19; false is the two models apart.
static var one_reach := true


## `_add_lane_legs` on `SimPassModel.station_reach`: a man is sent if he gets
## to some point of the ball's road before it does, and before its receiver
## means to meet it.
static func _add_lane_legs_by_reach(ctx: SimContext, team: int, rec: SimPlayer) -> void:
	var striker := ctx.players[ctx.ball.last_touch_player]
	var traj := ctx.trajectory_now()
	var until := INF
	if SimReceiving.receiving(ctx, rec) and ctx.receive_meet_tick >= 0:
		until = ctx.receive_meet_in - float(ctx.tick_index - ctx.receive_meet_tick) * SimConsts.DT
	else:
		until = intercept_time(ctx, rec)
	var added := 0
	for pid in _rank_ids:
		if added >= LANE_LEGS:
			return
		if ctx.chase_role[pid] == SimMovement.CHASE_PRIMARY:
			continue
		var o := ctx.players[pid]
		var reaction := SimDuel.reaction_now(ctx, o)
		var news := SimDuel.ball_news_age(ctx, o)
		if news >= 0.0 and not is_inf(news):
			reaction = maxf(reaction - news, 0.0)
		var drift := reaction if SimPassModel.lane_drift else 0.0
		var at := o.pos + SimConsts.horizontal(o.vel) * drift
		var read := SimTrajectory.bend_read(o)
		for i in INTERCEPT_SAMPLES:
			if i >= traj.count:
				break
			var t := traj.time_of_index(i)
			if t + LANE_LEG_MARGIN >= until:
				break
			var s := traj.at(i, read)
			if SimPassModel.station_reach(ctx, striker, o, at, Vector3(s.x, 0.0, s.z), s.y, reaction, drift) <= t:
				ctx.chase_role[pid] = SimMovement.CHASE_PRIMARY
				added += 1
				break


## The other exception to the cap: their pass, rolling past a man who can get
## a leg to it before it reaches the man it is for.
##
## The cap sends one man at a ball, and for a pass that is the man who meets it
## first -- often the marker at the far end, closing the receiver. The man it
## rolls past on the way is nobody's errand, so he went on tracking his runner
## while the ball went by his feet: a defender half a metre off the line of a
## ground pass at the strike had it come within his reach 65% of the time, and
## the lane model was pricing him as sticking a leg out every time
## (`tools/_pass_explore_probe.gd`, 24). Going for a ball in his lane is not
## leaving a station to press; it is one stride, and on a real pitch both men
## react to the pass.
##
## Only for a ball struck by the other side toward one of its own and moving
## away from the striker's foot, only for a man who meets it sooner than its
## receiver does, and never for the side the ball is travelling to.
static func _add_lane_legs(ctx: SimContext, team: int, receiver: int) -> void:
	var ball := ctx.ball
	if receiver < 0 or receiver >= ctx.players.size():
		return
	var rec := ctx.players[receiver]
	if rec.team == team or ball.last_touch_team == team:
		return
	var striker := ball.last_touch_player
	if striker < 0 or ctx.players[striker].dist_to(ball.pos) <= SimConsts.CONTROL_RANGE:
		return
	if one_reach:
		_add_lane_legs_by_reach(ctx, team, rec)
		return
	var rec_t := intercept_time(ctx, rec)
	var added := 0
	for pid in _rank_ids:
		if added >= LANE_LEGS:
			return
		if ctx.chase_role[pid] == SimMovement.CHASE_PRIMARY:
			continue
		if ctx.chase_time[pid] + LANE_LEG_MARGIN >= rec_t:
			continue
		ctx.chase_role[pid] = SimMovement.CHASE_PRIMARY
		added += 1


## Points along the forecast the prefilter measures players against, with the
## time each is reached. Gathered once per assignment and shared by both teams.
static var _forecast_pts := PackedVector3Array()
static var _forecast_ts := PackedFloat32Array()


## Collects the reachable part of the ball's forecast.
##
## The prefilter used to measure everybody against a single point -- where the
## ball would be in six tenths of a second -- and that is not where a chase is
## decided. A cleared ball or a long pass is caught up with at its landing spot,
## twenty or thirty metres from that instant, so the men actually in the race
## were ranked as though they were nowhere near it and the five who got the real
## interception model were the wrong five. The nearest point of the whole
## forecast is the question the real model answers, so it is the question the
## prefilter should approximate.
static func _gather_forecast(ctx: SimContext) -> void:
	_forecast_pts.clear()
	_forecast_ts.clear()
	var traj := ctx.trajectory_now()
	for i in range(0, traj.count, PROXY_STEP):
		var sample := traj.points[i]
		if sample.y > SimConsts.HEAD_REACH_HEIGHT:
			continue
		_forecast_pts.append(sample)
		_forecast_ts.append(traj.time_of_index(i))
	if _forecast_pts.is_empty() and traj.count > 0:
		# Every sample is above head height: the ball is in the air throughout
		# the forecast, and the place to be is wherever it comes down.
		_forecast_pts.append(traj.points[traj.count - 1])
		_forecast_ts.append(traj.time_of_index(traj.count - 1))


## How far ahead the cheap prefilter is willing to project a player's own
## momentum when measuring him against the ball.
const PROXY_LOOKAHEAD := 1.0


## Squared distance from where this player can be to the nearest point of the
## forecast -- his own momentum counted, because a committed runner judged as
## though he were standing still is exactly who this filter used to drop.
static func _proxy_distance(p: SimPlayer) -> float:
	var best := INF
	for i in _forecast_pts.size():
		var lead: float = minf(_forecast_ts[i], PROXY_LOOKAHEAD)
		var dx := p.pos.x + p.vel.x * lead - _forecast_pts[i].x
		var dz := p.pos.z + p.vel.z * lead - _forecast_pts[i].z
		best = minf(best, dx * dx + dz * dz)
	return best


## Stride through the forecast when gathering the prefilter's points. Coarse:
## consecutive samples are a sixtieth of a second apart and the answer wanted is
## "roughly how near does this ball ever come to him".
const PROXY_STEP := 6


## Sample times along the forecast at which interception is tested. Coarse on
## purpose: the point is to rank players, not to solve the meeting exactly --
## but dense over the first half-second, where a ball rolls past a man a
## metre off its line in a handful of ticks. At 2, 8, 17 the whole of that
## window fell between two samples and the man in the lane was never tested
## while the ball was beside him.
const INTERCEPT_SAMPLES := [2, 5, 8, 11, 14, 17, 21, 25, 29, 36, 44, 53, 62]


## A ball along the floor is played from a leg's length off its line, not by
## standing on it: the contact rule takes any ball inside `CONTROL_RANGE` of
## him (`SimDuel.resolve_contacts`), and the lane model prices the defender the
## same way (`SimPassModel.cut_chance`: the first `CONTROL_RANGE` of the gap is
## free). The chase asked when he could stand on the path, which for a man
## half a metre off a pass is never before the ball has gone by, so the man in
## the lane was not the man sent and went on with his errand while the ball
## rolled past his feet -- 35% of ground balls played within half a metre of an
## opponent reached him at all (`tools/_pass_explore_probe.gd`, 24). The point
## tested is the nearest grass to him from which the ball is in reach.
##
## Only for a pass on its way (`passing`, from `a_pass_in_flight`): a loose
## ball and a carrier's touch are still run to and stood on, because a ball
## there to be won is controlled, not stuck out at -- counted for every chase,
## the leg made every presser the first to a carrier's rolled touch and shots
## fell by two fifths. And only for a ball low enough for a foot; above it the
## header's reach is `SimAerial`'s, and the leap is its own act.
const LEG_HEIGHT := 0.6


## Whether the ball is a pass struck and gone from the man who struck it --
## the ball a defender gets a leg to rather than runs onto.
static func a_pass_in_flight(ctx: SimContext) -> bool:
	var ball := ctx.ball
	if not SimTelemetry.is_pass_kind(ball.last_touch_kind):
		return false
	var striker := ball.last_touch_player
	return striker >= 0 and ctx.players[striker].dist_to(ball.pos) > SimConsts.CONTROL_RANGE


static func leg_point(p: SimPlayer, sample: Vector3, passing: bool) -> Vector3:
	var ground := Vector3(sample.x, 0.0, sample.z)
	if not passing or sample.y > LEG_HEIGHT:
		return ground
	var to := SimConsts.horizontal(p.pos - ground)
	var d := to.length()
	if d <= SimConsts.CONTROL_RANGE:
		return Vector3(p.pos.x, 0.0, p.pos.z)
	return ground + to / d * SimConsts.CONTROL_RANGE


## Earliest time at which `p` could meet the ball, given where the ball is
## actually going. Ranking on the ball's *current* position instead is the
## classic way to end up with nobody running onto a pass.
##
## He is charged the reaction he has left, not the whole of it: the clock runs
## from when the ball became news to him (`SimDuel.ball_news_age`, the contact
## rule's and the legs' own). Charged in full at every assignment, a man who
## had reacted was told again that he had yet to, and the nearer the ball came
## the likelier that made him too late: a centre-back 0.6 m off the line of a
## pass at the strike was sent into the lane, then dropped 0.35 s later with
## the ball 10 m off, and walked back to his man while it rolled past 2 m from
## him (seed 117, tick 14860). A ball at a carrier's feet is not news on that
## clock, and is charged in full as before.
static func intercept_time(ctx: SimContext, p: SimPlayer) -> float:
	var traj := ctx.trajectory_now()
	var read := SimTrajectory.bend_read(p)
	var passing := a_pass_in_flight(ctx)
	var reaction := SimDuel.reaction_now(ctx, p)
	var news := SimDuel.ball_news_age(ctx, p)
	if news >= 0.0 and not is_inf(news):
		reaction = maxf(reaction - news, 0.0)
	for i in INTERCEPT_SAMPLES:
		if i >= traj.count:
			break
		var sample := traj.at(i, read)
		if sample.y > p.head_reach():
			continue
		var t := traj.time_of_index(i)
		if SimValueField.time_to_arrive(p, leg_point(p, sample, passing), reaction) <= t:
			return t
	var last := traj.at(traj.count - 1, read)
	return SimValueField.time_to_arrive(p, last, reaction)


static func _insert_near(pid: int, score: float) -> void:
	var i := 0
	while i < _near_scores.size() and _near_scores[i] <= score:
		i += 1
	_near_ids.insert(i, pid)
	_near_scores.insert(i, score)


static func _insert_ranked(pid: int, t: float) -> void:
	var i := 0
	while i < _rank_times.size() and _rank_times[i] <= t:
		i += 1
	_rank_ids.insert(i, pid)
	_rank_times.insert(i, t)
