class_name SimReceiving
extends RefCounted
## The receive: a ground pass is two men's act, agreed before it is struck.
##
## The man it is for learns it at the plant (`SimExecution.wind_up`) if he can
## see the passer (`SimPerception.saw_recently`, the reaction clock's own test),
## and at the strike if he cannot. From then until his first touch his errand
## is to meet it (`SimMovement.Errand.RECEIVE`): the run he was on stops, he
## goes to a point on the ball's road he can reach with `MARGIN` in hand, comes
## toward the ball along it when a man could get there with it, and a ball led
## into space is met on the run, through its point. It replaced the loose-ball
## chase, which found the earliest grass he could just make at the pace that
## just made it, and only after the strike.
##
## The meeting is one function with two callers: the legs go where `meet`
## says, and `SimPassModel.meeting` prices the ball where `meet` says. They
## differ only in the road they hand it -- the planned line for the price and
## the wind-up, the shared forecast once the ball is moving.
##
## The state is the context's (`receive_*`): one ball, so one pass.
## `receive_through` is the step a ball led along his run carries him past
## its point, latched at the plant; zero for a ball to feet.


## How early he means to be there, in seconds: set, so a ball a metre off its
## aim is a step and not a miss.
const MARGIN := 0.25
## A man who could be where the receiver would let it come within this long
## after the ball draws him toward the ball by a share; one who could be there
## with the ball, all the way to the earliest point he can be set.
const COME_LATE := 0.6
## Past this from the road, no opponent is asked.
const COME_RANGE := 8.0
## A leg on the road this long after the ball is there still takes it; and
## the receiver meets it this many samples short of the first one that does.
const THREAT_LATE := 0.1
const THREAT_BUFFER := 1
## The share of a ball to feet's road the meeting is searched from, and how
## finely. A man who would meet it in the first two fifths is not the man it
## was played to.
const FROM := 0.4
const SAMPLES := 24
## How far past its point a ball led along his run carries him, and how far
## the point has to be in front of him at the plant to be a ball he meets on
## the run rather than one to his feet. `SimMovement.RUN_ON_THROUGH`'s rule,
## for every led ball.
const THROUGH := 3.0
const THROUGH_AHEAD := 2.0
## A receiver at or under this share of his top speed is set: the contest at
## the arrival does not hand the man running in the closing-speed term
## against him (`SimDuel._resolve_contest`).
const SET_PACE := 0.5

## When the defence reads the pass: the share of the wind-up after the plant at
## which a defender who has the passer in his eyes starts his reaction clock.
## 1 is the strike -- he reacts to the flight, as he always has -- and 0 the
## plant, the receiver's own warning. `DEFENCE_MARKER_ONLY` gives it only to
## the man nearest the receiver at the plant. The lane prices it
## (`defence_head`); the marker-only read is not priced.
##
## The owner's call (`docs/PROPOSAL_RECEIVE.md`, question 2). Over ten matches
## at 0.6 v 0.6 a read at the plant, half-way through the wind-up, or by the
## marker alone each lost 28.4-28.8% of ground passes to a man, against 25.8%
## at the strike; the three are within noise of each other.
const DEFENCE_READ := 1.0
const DEFENCE_MARKER_ONLY := false


## The road `meet` reads, scratch reused by every call: (x, y, z, seconds from
## now). `_aim_k` is the sample nearest the ball's point.
static var _path := PackedVector4Array()
static var _slack := PackedFloat32Array()
static var _aim_k := 0
## The margin the last `meet` was solved to, for the pace.
static var meet_margin := 0.0
## The sample `_threat` found, -1 for none.
static var _threat_k := -1
## Instrument switch: off, nobody runs the errand.
static var errand_on := true


# --- The pass agreed ---------------------------------------------------------


## The plant, or the decision of a first-time ball: the pass becomes news to
## the man it is for if he can see the passer, and to any defender reading the
## wind-up. Everyone else learns it at the strike.
static func announce(ctx: SimContext, passer: SimPlayer, c: Dictionary, seconds: float) -> void:
	var n := ctx.players.size()
	if ctx.receive_news.size() != n:
		ctx.receive_news.resize(n)
	ctx.receive_news.fill(-1)
	ctx.receive_for = -1
	ctx.receive_led = false
	var through_ball := int(c["action"]) == SimDecision.Action.THROUGH_BALL and through_met
	if int(c["action"]) != SimDecision.Action.GROUND_PASS and not through_ball:
		return
	var tid := int(c.get("target", -1))
	if tid < 0 or tid >= n:
		return
	var mate := ctx.players[tid]
	# The run in behind keeps its own timing and offside handling.
	if mate.is_keeper or mate.team != passer.team or SimOffBall.is_running_in_behind(ctx, mate):
		return
	var from := passer.anim_contact if seconds > 0.0 and not is_inf(passer.anim_contact.x) else ctx.ball.pos
	var point: Vector3 = c["point"]
	var length := SimConsts.horizontal_length(point - from)
	ctx.receive_for = tid
	ctx.receive_from = passer.id
	ctx.receive_planted = ctx.tick_index
	ctx.receive_struck = -1
	ctx.receive_point = Vector3(point.x, 0.0, point.z)
	ctx.receive_speed = ctx.ballistics.ground_pass_speed(maxf(length, 0.6), float(c.get("pace", 0.0)), ctx.env)
	# Led along his run: the point well in front of him, which way he meets it.
	ctx.receive_through = Vector3.ZERO
	if through_ball:
		# Struck at his pace to a point solved on his run (`behind_aim`): he
		# runs onto it there, through it.
		var ahead := SimConsts.horizontal(ctx.receive_point - mate.pos)
		ctx.receive_through = ahead.normalized() * THROUGH if ahead.length() > 0.1 else Vector3.ZERO
		ctx.receive_led = true
	elif bool(c.get("into_space", false)):
		var ahead := SimConsts.horizontal(ctx.receive_point - mate.pos)
		if ahead.length() > THROUGH_AHEAD:
			ctx.receive_through = ahead.normalized() * THROUGH
	if warned_by(ctx, mate, passer, seconds):
		ctx.receive_news[tid] = ctx.tick_index
		mate.next_decision_tick = ctx.tick_index
	if DEFENCE_READ >= 1.0 or seconds <= 0.0:
		return
	var read_tick := ctx.tick_index + int(round(DEFENCE_READ * seconds / SimConsts.DT))
	var marker: SimPlayer = ctx.nearest_to(mate.pos, SimConsts.other_team(passer.team)) \
		if DEFENCE_MARKER_ONLY else null
	for oid in ctx.opponent_ids(passer.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper or (DEFENCE_MARKER_ONLY and o != marker):
			continue
		if SimPerception.saw_recently(ctx, o, passer):
			ctx.receive_news[oid] = read_tick


## The strike of the pass that was agreed: the man it is for who could not see
## the plant learns it now, and he re-reads the ball off its real road.
static func struck(ctx: SimContext, passer: SimPlayer, target_id: int) -> void:
	if ctx.receive_for < 0:
		return
	if ctx.receive_from != passer.id or ctx.receive_for != target_id or ctx.receive_struck >= 0:
		ctx.receive_for = -1
		return
	ctx.receive_struck = ctx.tick_index
	ctx.players[target_id].next_decision_tick = ctx.tick_index


## The wind-up let go before the strike: nothing was agreed.
static func cancelled(ctx: SimContext, passer: SimPlayer) -> void:
	if ctx.receive_for >= 0 and ctx.receive_from == passer.id and ctx.receive_struck < 0:
		ctx.receive_for = -1


## Whether the pass agreed is still the pass in play: the wind-up it was agreed
## in is still running, or the ball has not been touched since its strike.
static func active(ctx: SimContext) -> bool:
	if ctx.receive_for < 0:
		return false
	if ctx.receive_struck < 0:
		var passer := ctx.players[ctx.receive_from]
		return passer.strike_at >= 0 and int(passer.strike_act.get("planted", -1)) == ctx.receive_planted
	var ball := ctx.ball
	return ball.last_touch_player == ctx.receive_from and ball.last_touch_tick == ctx.receive_struck \
		and ball.intended_target == ctx.receive_for


## Whether this man is receiving the pass now: it is his, and he knows.
static func receiving(ctx: SimContext, p: SimPlayer) -> bool:
	if not errand_on:
		return false
	if p.id != ctx.receive_for or not active(ctx):
		return false
	return ctx.receive_struck >= 0 or ctx.receive_news[p.id] >= 0


## Whether this man is the one a pass is on its way to, or agreed with: the
## eases that hold an offer back until the ball is his release on it.
static func announced(ctx: SimContext, p: SimPlayer) -> bool:
	return ctx.ball.intended_target == p.id or receiving(ctx, p)


## The tick the struck pass became news to him before its strike, or -1: the
## reaction clock's start (`SimDuel.ball_news_age`).
static func news_tick(ctx: SimContext, p: SimPlayer) -> int:
	if ctx.receive_for < 0 or ctx.receive_struck < 0 or p.id >= ctx.receive_news.size():
		return -1
	var told := ctx.receive_news[p.id]
	if told < 0 or not active(ctx):
		return -1
	return told


## Whether the man a ground pass is for knows it at the plant: he can see the
## passer, or there is no wind-up to see. The price reads it
## (`SimPassModel.pass_success`, `lead_point`) as `announce` does.
static func warned_by(ctx: SimContext, mate: SimPlayer, passer: SimPlayer, windup: float) -> bool:
	return windup <= 0.0 or SimPerception.saw_recently(ctx, mate, passer)


## Seconds of the wind-up a defender reads before the strike, for the price
## (`SimPassModel.cut_chance`): what `announce` will give him.
static func defence_head(ctx: SimContext, passer: SimPlayer, o: SimPlayer, windup: float) -> float:
	if DEFENCE_READ >= 1.0 or DEFENCE_MARKER_ONLY or windup <= 0.0:
		return 0.0
	if not SimPerception.saw_recently(ctx, o, passer):
		return 0.0
	return windup * (1.0 - DEFENCE_READ)


# --- The meeting -------------------------------------------------------------


## The road of a ball struck from `from` to `to` at `speed`, `t0` seconds from
## now, from `FROM` of the way: the price's road, and the receiver's in the
## wind-up.
static func line_path(ctx: SimContext, from: Vector3, to: Vector3, speed: float, t0: float) -> void:
	_path.resize(SAMPLES + 1)
	var line := SimConsts.horizontal(to - from)
	var length := maxf(line.length(), 0.01)
	var dir := line / length
	var start := SimConsts.horizontal(from)
	for k in SAMPLES + 1:
		var along := length * lerpf(FROM, 1.0, float(k) / float(SAMPLES))
		var pt := start + dir * along
		_path[k] = Vector4(pt.x, 0.0, pt.z, t0 + ctx.ballistics.ground_travel_time(along, speed, ctx.env))
	_aim_k = SAMPLES


## The struck ball's road, off the shared forecast as he reads it, from `FROM`
## of the way to its point.
static func forecast_path(ctx: SimContext, p: SimPlayer) -> void:
	_path.clear()
	var traj := ctx.trajectory_now()
	var read := SimTrajectory.bend_read(p)
	var origin := SimConsts.horizontal(ctx.ball.last_touch_pos)
	var length := SimConsts.horizontal_length(ctx.receive_point - origin)
	var near := INF
	_aim_k = 0
	for i in range(0, traj.count, 2):
		if traj.out_index >= 0 and i >= traj.out_index:
			break
		var s := traj.at(i, read)
		if s.y > p.head_reach():
			continue
		if SimConsts.horizontal_length(s - origin) < FROM * length:
			continue
		var d := SimConsts.horizontal_length(s - ctx.receive_point)
		if d < near:
			near = d
			_aim_k = _path.size()
		_path.append(Vector4(s.x, s.y, s.z, traj.time_of_index(i)))


## Where and when he meets the ball on the road last built, as the point in
## `xyz` and the ball's time in `w`; INF with no road.
##
## The last point at or short of the ball's point he can reach `MARGIN` early
## is where he lets it come. But not behind a defender: the first point of the
## road an opponent can get a leg to with the ball (`_threat`) is where it is
## lost, so he meets it set in front of that, or as far toward it as he can
## get at all. And with a man who could be on him where he lets it come, he
## comes toward the ball by as much (`_come`). Set nowhere, the earliest point
## he can reach at all -- the loose-ball rule -- and nowhere at all, the point
## he is least late to. A ball `led` along his run is met at its point.
##
## `late` is the reaction he is charged on top of his legs: none for a man who
## knew it at the plant, the wind-up for one who learns it at the strike.
static func meet(ctx: SimContext, p: SimPlayer, late: float, led: bool) -> Vector4:
	var n := _path.size()
	meet_margin = 0.0
	if n == 0:
		return Vector4(INF, 0.0, INF, 0.0)
	_slack.resize(n)
	var first_any := -1
	var first_set := -1
	var best := 0
	for k in n:
		var s := _path[k]
		_slack[k] = s.w - SimValueField.time_to_arrive(p, Vector3(s.x, 0.0, s.z), late)
		if _slack[k] > _slack[best]:
			best = k
		if _slack[k] >= 0.0 and first_any < 0:
			first_any = k
		if _slack[k] >= MARGIN and first_set < 0:
			first_set = k
	var k := best
	if led:
		k = _aim_k if _slack[_aim_k] >= 0.0 else (first_any if first_any >= 0 else best)
	elif first_any >= 0:
		# In front of the first grass a defender gets a leg to, a stride's
		# worth of samples short of it.
		var stop := mini(_threat(ctx, p), _aim_k)
		var late_set := -1
		for j in range(stop, -1, -1):
			if _slack[j] >= MARGIN:
				late_set = j
				break
		if late_set >= 0:
			k = int(round(lerpf(float(late_set), float(mini(first_set, late_set)),
				_come(ctx, p, _path[late_set]))))
			meet_margin = clampf(_slack[k], 0.0, MARGIN)
		else:
			k = first_any
	var at := _path[k]
	return Vector4(at.x, 0.0, at.z, at.w)


## The first sample of the road short of its point that an opponent can get a
## leg to by the time the ball is there (`SimChase.leg_point`), less
## `THREAT_BUFFER`; past the point when nobody can. His reaction is what he has
## left of it (`SimDuel.ball_news_age`): all of it before the strike.
static func _threat(ctx: SimContext, p: SimPlayer) -> int:
	_threat_k = -1
	var a := _path[0]
	var b := _path[_aim_k]
	var seg_a := Vector3(a.x, 0.0, a.z)
	var seg := Vector3(b.x, 0.0, b.z) - seg_a
	var seg_len2 := maxf(seg.length_squared(), 1e-6)
	var passing := ctx.receive_struck >= 0 and SimChase.a_pass_in_flight(ctx)
	for oid in ctx.opponent_ids(p.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper or o.recovery_ticks > 0:
			continue
		var u := clampf(SimConsts.horizontal(o.pos - seg_a).dot(seg) / seg_len2, 0.0, 1.0)
		if SimConsts.horizontal_length(o.pos - (seg_a + seg * u)) > COME_RANGE:
			continue
		var reaction := SimValueField.reaction_of(o)
		var news := SimDuel.ball_news_age(ctx, o) if passing else INF
		if not is_inf(news) and news >= 0.0:
			reaction = maxf(reaction - news, 0.0)
		var limit := _aim_k if _threat_k < 0 else _threat_k
		for j in limit + 1:
			var s := _path[j]
			var leg := SimChase.leg_point(o, Vector3(s.x, 0.0, s.z), true)
			if SimValueField.time_to_arrive(o, leg, reaction) <= s.w + THREAT_LATE:
				_threat_k = j
				break
	if _threat_k < 0:
		return _path.size()
	return _threat_k - THREAT_BUFFER


## How far he should come in front of the point where he would let it come:
## 0 with nobody near it, 1 with a man who could be there with the ball.
static func _come(ctx: SimContext, p: SimPlayer, s: Vector4) -> float:
	var pt := Vector3(s.x, 0.0, s.z)
	var come := 0.0
	for oid in ctx.opponent_ids(p.team):
		var o := ctx.players[oid]
		if not o.on_pitch or o.is_keeper or o.recovery_ticks > 0:
			continue
		if o.dist_to(pt) > COME_RANGE:
			continue
		var t := SimValueField.time_to_arrive(o, pt, SimValueField.reaction_of(o))
		come = maxf(come, clampf((s.w + COME_LATE - t) / COME_LATE, 0.0, 1.0))
	return come


## The pass model's meeting: `meet` on the planned line.
static func meet_line(ctx: SimContext, p: SimPlayer, from: Vector3, to: Vector3, speed: float,
		t0: float, late: float) -> Vector4:
	line_path(ctx, from, to, speed, t0)
	return meet(ctx, p, late, false)


# --- The errand --------------------------------------------------------------


## Sets his target and pace for the receive. In the wind-up the ball's road is
## the line it is about to be struck on; once struck, the forecast.
static func steer(ctx: SimContext, p: SimPlayer) -> void:
	if ctx.receive_struck < 0:
		var passer := ctx.players[ctx.receive_from]
		var from := passer.anim_contact if not is_inf(passer.anim_contact.x) else ctx.ball.pos
		var left := maxf(float(passer.strike_at - ctx.tick_index) * SimConsts.DT, 0.0)
		line_path(ctx, from, ctx.receive_point, ctx.receive_speed, left)
	else:
		forecast_path(ctx, p)
	var led := ctx.receive_through != Vector3.ZERO and (not no_through or ctx.receive_led)
	var met := meet(ctx, p, 0.0, led)
	if is_inf(met.x):
		met = Vector4(ctx.receive_point.x, 0.0, ctx.receive_point.z, 1.0)
	var point := Vector3(met.x, 0.0, met.z)
	ctx.receive_meet_in = met.w
	ctx.receive_meet_tick = ctx.tick_index
	var gap := p.dist_to(point)
	var when := maxf(met.w - meet_margin, 0.2)
	p.move_speed_cap = clampf(gap / when * 1.15, p.max_speed() * 0.35, p.max_speed())
	if early:
		# There first and set: the pace that has him there with `EARLY` of
		# the time in hand, at least a run.
		p.move_speed_cap = clampf(gap / maxf(when * (1.0 - EARLY), 0.15), p.max_speed() * 0.6, p.max_speed())
	if led:
		var step := _through(ctx)
		point += step
		# Met on the run: the pace is for the point and the step past it
		# together, so he is not still short of the road when the ball is on it.
		if through_paced and step != Vector3.ZERO:
			p.move_speed_cap = clampf((gap + step.length()) / when * 1.15, p.max_speed() * 0.35, p.max_speed())
	p.move_target = point
	p.move_deadband = 0.25


## Experiment switch: the step through a led ball's point is taken along the
## ball's road, by the share of his run that goes that way, rather than along
## his run. Run across the road, the old step put his target a metre or two
## beside it and he ran alongside the ball out of reach (`tools/_keepball.gd`
## 3v1, trial 0). False is the football.
static var through_on_road := false
## Experiment switch: he goes to meet it at the pace that has him there with
## this share of the time to spare, not at the pace that just makes it. A man
## who arrives with the ball crosses its line in the last stride, and a stride
## out is a miss. False is the football.
static var early := false
## Experiment switches: the led ball paced for its step too (off), and no led
## ball at all -- every ground ball met where `meet` meets a ball to feet (on
## since 2026-10-19: the step through had the receiver run a line beside the
## ball, `tools/_keepball.gd` 3v1 22% to 48% kept).
static var through_paced := false
static var no_through := true
## Experiment switch: the through ball is a receive too. Off, it is not
## announced, and a man not already on a run in behind takes it as a loose
## ball: the chase sends him to the first grass on its road he can reach,
## so he checks his run and the ball, struck to a point ten metres past him
## at his pace, goes by him at 16 m/s (`tools/_through_drill.gd`, trial 7).
## On, he learns it at the plant like a ground pass and meets it on the run
## at its point, whatever `no_through` says of led ground balls. On since
## 2026-10-19; false is the loose-ball chase.
static var through_met := true
const EARLY := 0.4


static func _through(ctx: SimContext) -> Vector3:
	if not through_on_road:
		return ctx.receive_through
	# A ball that dies at its point is not run through: the step past it is
	# grass the ball never reaches. Asked of the road last built -- the
	# forecast once struck -- by whether it carries on beyond the point.
	if ctx.receive_struck >= 0 and _aim_k >= _path.size() - 2:
		return Vector3.ZERO
	var origin := SimConsts.horizontal(ctx.ball.last_touch_pos) if ctx.receive_struck >= 0 \
		else SimConsts.horizontal(ctx.ball.pos)
	var road := SimConsts.horizontal(ctx.receive_point - origin)
	if road.length_squared() < 1e-6:
		return ctx.receive_through
	road = road.normalized()
	var share := clampf(ctx.receive_through.normalized().dot(road), 0.0, 1.0)
	return road * THROUGH * share


## Whether the man a ground pass is aimed at is set for it: on its road and
## standing, or near enough.
static func is_set(p: SimPlayer) -> bool:
	return SimConsts.horizontal_length(p.vel) <= p.max_speed() * SET_PACE
