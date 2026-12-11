class_name SimDefending
extends RefCounted
## The defending acts: the offside trap, the escort, the jockey and the step-in, cover for a beaten man, and the support press.


## Support pressers close the passing lane behind the ball rather than piling in
## on it. Convergence on the ball is exactly the failure mode to avoid.
## The offside trap as an act. The line's standing height is a station
## (`_hold_the_line`, `offside_trap * 5` metres when the ball is far); this is
## the step -- the back four going up together on a trigger, for a moment, to
## leave the runner behind them. The triggers are football's: the ball played
## back or square, or the carrier closed down with his back to us, either of
## them with a runner near the line to catch. Rolled per refresh at
## `TRAP_PER_SECOND * offside_trap`, latched for `TRAP_HOLD` and eased in and
## out so the station does not teleport (INVARIANTS: a boolean is a station
## that teleports), with `TRAP_COOLDOWN` before the next. What catches the
## runner is that he believes a line that is `SEEN_MEMORY` stale.
const TRAP_STEP := 4.0
const TRAP_RISE := 0.25
const TRAP_HOLD := 1.2
const TRAP_FALL := 0.6
const TRAP_COOLDOWN := 4.0
const TRAP_PER_SECOND := 0.8
const TRAP_PACE := 0.85
## A step from the line at the call. Adding four metres to each man's
## station let the deepest defender keep retreating while the trap was on.
static var shared_trap := true
const TRAP_DEADBAND := 0.4
## The line has to be this far off its own goal line to step up, the ball this
## far ahead of the line, and a runner within this of the line.
const TRAP_MIN_DEPTH := 18.0
const TRAP_BALL_AHEAD := 8.0
const TRAP_BAIT := 5.0


## Metres the line is lifted by a live trap, 0 when none is.
static func trap_lift(ctx: SimContext, team: int) -> float:
	if ctx.trap_tick.size() != 2 or (shared_trap and is_inf(ctx.trap_line[team])):
		return 0.0
	var age: float = float(ctx.tick_index - ctx.trap_tick[team]) * SimConsts.DT
	if age < 0.0 or age > TRAP_RISE + TRAP_HOLD + TRAP_FALL:
		return 0.0
	if age < TRAP_RISE:
		return TRAP_STEP * age / TRAP_RISE
	if age < TRAP_RISE + TRAP_HOLD:
		return TRAP_STEP
	return TRAP_STEP * (1.0 - (age - TRAP_RISE - TRAP_HOLD) / TRAP_FALL)


## Keep the width of the mark, but take depth from the same call. A man
## already higher up needn't drop back to put an opponent offside.
static func trap_point(ctx: SimContext, p: SimPlayer, station: Vector3, lift: float) -> Vector3:
	if lift <= 0.0:
		return station
	var dir := ctx.pitch.attack_dir(p.team)
	if not shared_trap:
		return station + Vector3(dir * lift, 0.0, 0.0)
	var depth := minf(0.0, ctx.trap_line[p.team] * dir + TRAP_STEP)
	var age := float(ctx.tick_index - ctx.trap_tick[p.team]) * SimConsts.DT
	# Rise from where his feet are. His station may still be retreating.
	var start := p.pos.x if age < TRAP_RISE else station.x
	station.x = lerpf(start, maxf(depth, p.pos.x * dir) * dir, lift / TRAP_STEP)
	return station


## Release for the ball through the line. A square pass a few metres
## forward in midfield still leaves the runner to catch.
static func _trap_broken(ctx: SimContext, team: int) -> bool:
	var ball := ctx.ball
	if ball.last_touch_tick < ctx.trap_tick[team]:
		return false
	if ball.last_touch_team == team:
		return true
	var dir := ctx.pitch.attack_dir(team)
	if not SimTelemetry.is_pass_kind(ball.last_touch_kind) or ball.vel.x * dir >= 0.0:
		return false
	return ball.last_touch_kind == SimTelemetry.Touch.THROUGH_BALL \
		or (ctx.trajectory_now().position_at(TRAP_HOLD).x - ctx.trap_line[team]) * dir <= 0.0


static func consider_trap(ctx: SimContext, team: int) -> void:
	if ctx.trap_tick.size() != 2:
		ctx.trap_tick = PackedInt32Array([-100000, -100000])
	# Off the last touch, not `possession_player`: that is -1 for most of a
	# pass's flight, and the pass played back is the trigger.
	var ball := ctx.ball
	if shared_trap and is_finite(ctx.trap_line[team]) \
			and (trap_lift(ctx, team) <= 0.0 or _trap_broken(ctx, team)):
		ctx.trap_line[team] = INF
	if ball.last_touch_team != SimConsts.other_team(team) or ball.last_touch_player < 0 \
			or ball.last_touch_player >= ctx.players.size() or not ctx.offside_on:
		return
	if float(ctx.tick_index - ctx.trap_tick[team]) * SimConsts.DT < TRAP_COOLDOWN:
		return
	var tactics := ctx.tactics(team)
	if tactics.offside_trap <= 0.05:
		return
	var dir := ctx.pitch.attack_dir(team)
	var own_x := ctx.pitch.own_goal(team).x
	var line_x := SimReferee.offside_line(ctx, SimConsts.other_team(team))
	if shared_trap and line_x * dir >= 0.0:
		return  # Already at halfway. Stepping up cannot catch anyone.
	var line_depth: float = (line_x - own_x) * dir
	if line_depth < TRAP_MIN_DEPTH:
		return
	var at := ball.ground_pos()
	if (at.x - line_x) * dir < TRAP_BALL_AHEAD:
		return
	# The trigger.
	var carrier := ctx.players[ball.last_touch_player]
	var played_back: bool = ball.vel.x * dir > 1.5 and carrier.dist_to(at) > SimConsts.CONTROL_RANGE
	var pressed_back: bool = carrier.dist_to(at) <= SimConsts.CONTROL_RANGE \
		and ctx.pressure_on(carrier) > 1.0 and carrier.heading_dir().x * dir > 0.3
	if not (played_back or pressed_back):
		return
	# And somebody to catch.
	var bait := false
	for oid in ctx.opponent_ids(team):
		var o := ctx.players[oid]
		if o.on_pitch and not o.is_keeper and o.id != carrier.id \
				and absf(o.pos.x - line_x) <= TRAP_BAIT:
			bait = true
			break
	if not bait:
		return
	ctx.tallies.movement.trap_triggers += 1
	if not ctx.rng.chance(TRAP_PER_SECOND * tactics.offside_trap * float(SimMovement.CHASE_TICKS) * SimConsts.DT):
		return
	ctx.trap_tick[team] = ctx.tick_index
	ctx.trap_line[team] = line_x
	ctx.tallies.movement.traps_sprung += 1
	ctx.log_event(SimTelemetry.Ev.TRAP, {"team": team, "line": line_x})


## The escort. A ball the forecast has going out of play, last touched by
## them -- so the restart is ours -- is not played, it is walked out: the
## nearest of ours puts his body between it and whoever wants it and lets it
## run. Any touch of his would be a clearance from the byline or a throw
## given away. Only while it is still going out inside `ESCORT_HORIZON`, and
## only if he can be there before it is; a ball that stops short of the line
## is a loose ball again and he plays it like anyone.
const ESCORT_HORIZON := 2.5
const ESCORT_GAP := 0.7


static func escort_wanted(ctx: SimContext, p: SimPlayer) -> bool:
	var ball := ctx.ball
	if ball.last_touch_team < 0 or ball.last_touch_team == p.team:
		return false
	if not SimMovement.ball_is_loose(ctx) or ball.pos.y > 1.0:
		return false
	var traj := ctx.trajectory_now()
	if traj.out_index < 0:
		return false
	var out_t := traj.time_of_index(traj.out_index)
	if out_t > ESCORT_HORIZON:
		return false
	# Going into our own goal is not a ball to escort.
	var out := traj.points[traj.out_index]
	var own_goal := ctx.pitch.own_goal(p.team)
	if absf(out.x - own_goal.x) < 1.0 and absf(out.z) <= ctx.pitch.goal_half_width + 1.0:
		return false
	# He has to be there before it is.
	return SimChase.intercept_time(ctx, p) <= out_t


static func escort_point(ctx: SimContext, p: SimPlayer) -> Vector3:
	var at := ctx.ball.ground_pos()
	var threat := ctx.nearest_to(at, SimConsts.other_team(p.team))
	var toward: Vector3
	if threat != null and threat.dist_to(at) < 12.0:
		toward = SimConsts.horizontal(threat.pos - at)
	else:
		toward = SimConsts.horizontal(-at)
	if toward.length() < 0.1:
		toward = SimConsts.horizontal(ctx.pitch.target_goal(p.team) - at)
	return ctx.pitch.clamp_to_pitch(at + toward.normalized() * ESCORT_GAP, 0.2)


## The jockey. A defender who has reached the carrier used to keep running at
## the ball -- the intercept point, read half a touch ahead of the hips -- and
## soft separation held him off; so he either went for it or, at his station,
## did nothing. A footballer who has arrived stands off the ball a stride and a
## half, faces the man, shuffles with him side-on, and stands a little inside
## the line to goal so the easy way is the touchline. The body frame makes it:
## the look holds the hips on the carrier and `SimPlayer.STRAFE_SHARE` caps
## the shuffle, and when the carrier goes past at pace the target outruns the
## cap, the body slaves to the run and he turns and chases.
##
## `JOCKEY_STANDOFF` sits outside `CONTROL_RANGE` and inside
## `SimDuel.CHALLENGE_RADIUS`, so the commit roll still fires from there.
const JOCKEY_STANDOFF := 1.9
## Fully a jockey inside `JOCKEY_NEAR` of the ball, nothing beyond
## `JOCKEY_FAR`: outside that he is still arriving.
const JOCKEY_NEAR := 3.2
const JOCKEY_FAR := 5.0
## He has to be goal-side of the carrier to jockey him: the dot of his offset
## with the line to his own goal, ramped between these.
const JOCKEY_SIDE_LOW := 0.2
const JOCKEY_SIDE_HIGH := 0.6
## How far inside the line to goal he stands, as the tangent of the angle,
## and how far from the centre line the ball has to be before there is a
## wide side to show.
const SHOW_WIDE := 0.35
const SHOW_WIDE_FROM := 4.0


static func jockey_weight(ctx: SimContext, p: SimPlayer, holder: SimPlayer, at: Vector3) -> float:
	if not holder.on_pitch or not SimMovement.at_his_feet(ctx, holder):
		return 0.0
	var d := p.dist_to(at)
	var near: float = clampf((JOCKEY_FAR - d) / (JOCKEY_FAR - JOCKEY_NEAR), 0.0, 1.0)
	if near <= 0.0:
		return 0.0
	var to_goal := SimConsts.horizontal(ctx.pitch.own_goal(p.team) - at)
	var gd := to_goal.length()
	if gd < 1.0:
		return 0.0
	var offset := SimConsts.horizontal(p.pos - at)
	var od: float = maxf(offset.length(), 1e-3)
	var side: float = (offset / od).dot(to_goal / gd)
	var goal_side: float = clampf((side - JOCKEY_SIDE_LOW) / (JOCKEY_SIDE_HIGH - JOCKEY_SIDE_LOW), 0.0, 1.0)
	return near * goal_side


## The step-in: the jockey's other half. Standing off is right for a carrier
## who has stopped, is shielding or has his back to goal. A carrier running
## straight at a defender who has arrived is met: the defender goes for the
## ball as it is pushed at him, and the duel's commit roll goes with him
## (`SimDuel.STEP_IN_COMMIT`). A band on the carrier's pace toward him: a
## walk is not met, a jog is half met, a run is met, and a sprint is not --
## nobody steps in on a man at full pace with the ball under him, he retreats
## and delays. Measured before the band, `1v1-chased` went `lost` 61% to 38%
## with the chaser diving in on a 5.5 m/s striker and losing. Not as the last
## man either: with nobody level or behind him to cover, he delays, which is
## the jockey.
##
## One function for the body and the roll, read by both (INVARIANTS: the
## contact rule and the lane model read the same body).
const STEP_IN_CLOSE_LOW := 1.5
const STEP_IN_CLOSE_HIGH := 3.0
const STEP_IN_SPRINT_LOW := 4.0
const STEP_IN_SPRINT_HIGH := 5.0
## Who counts as cover: a teammate this near, no further from our goal than
## the defender by more than the slack. Level counts; two centre-backs side
## by side cover each other, and the one the carrier runs at steps. Fifteen
## metres because the man stepping is usually a midfielder with the back line
## ten metres behind him: at eight, ten match-minutes read zero step-ins.
const STEP_IN_COVER_RANGE := 15.0
const STEP_IN_COVER_SLACK := 2.0
## And when he goes: the touch that pushes the ball off the carrier's foot.
## The body steps on the carrier's pace; the roll fires on the ball being
## this far from him, ramped up to a control range. Under the sole, he edges.
const STEP_IN_AHEAD_LOW := 0.45
const STEP_IN_AHEAD_HIGH := SimConsts.CONTROL_RANGE


static func step_in_weight(ctx: SimContext, p: SimPlayer, holder: SimPlayer, at: Vector3) -> float:
	return _step_in(ctx, p, holder, at).x


## Why the step-in did not fire, as one of `STEP_IN_GATES`, or "" when it did.
## The same function as the weight, so the instrument cannot drift from the
## mechanic (`SimScenarioChecks`, "where the chain broke").
const STEP_IN_GATES := ["not arrived goal-side", "on top of him", "not run at", "carrier sprinting", "no cover"]


static func step_in_refusal(ctx: SimContext, p: SimPlayer, holder: SimPlayer, at: Vector3) -> String:
	var gate := int(_step_in(ctx, p, holder, at).y)
	return STEP_IN_GATES[gate] if gate >= 0 else ""


## The weight, and the first gate that zeroed it (-1 when none did).
static func _step_in(ctx: SimContext, p: SimPlayer, holder: SimPlayer, at: Vector3) -> Vector2:
	var arrived := jockey_weight(ctx, p, holder, at)
	if arrived <= 0.0:
		return Vector2(0.0, 0)
	var to_me := SimConsts.horizontal(p.pos - holder.pos)
	var d := to_me.length()
	if d < 1e-3:
		return Vector2(0.0, 1)
	# The gap closing, not the carrier's speed: a defender backpedalling with
	# him is not being run at.
	var closing: float = (holder.vel - p.vel).dot(to_me / d)
	var run: float = clampf((closing - STEP_IN_CLOSE_LOW) / (STEP_IN_CLOSE_HIGH - STEP_IN_CLOSE_LOW), 0.0, 1.0)
	if run <= 0.0:
		return Vector2(0.0, 2)
	# The sprint is the carrier's own pace at him. Read off the closing gap,
	# a defender still coming in on a jogging carrier read as a sprint and
	# never stepped: `jockey` 0 step-ins in 8 trials, closing 4.5-8 m/s.
	var pace: float = holder.vel.dot(to_me / d)
	run *= 1.0 - clampf((pace - STEP_IN_SPRINT_LOW) / (STEP_IN_SPRINT_HIGH - STEP_IN_SPRINT_LOW), 0.0, 1.0)
	if run <= 0.0:
		return Vector2(0.0, 3)
	if not _covered(ctx, p):
		return Vector2(0.0, 4)
	return Vector2(arrived * run, -1)


## Pressing: a side with the ball inside its line of engagement
## (`SimTactics.engagement`), with a man covering behind the presser, goes for
## the ball rather than standing off it. The jockey is the answer for a man with
## nobody behind him; a counter-press with two men around the ball and the lanes
## cut is the opposite situation, and standing off in it let the carrier dribble
## away and pass out in every `counter-press` trial -- no duel in any of them.
## Scaled by the plan's own press intensity.
##
## It used to press only *beyond* the press line, so the high press (0.82)
## stepped in nowhere but by their corner flag and the deep block (0.22) from
## its own third to their goal.
##
## And anywhere for a moment after the ball is lost: the counter-press, before
## the man who has just won it can look up. Fades to nothing over this long.
const COUNTER_PRESS_SECONDS := 3.0


static func press_on_weight(ctx: SimContext, p: SimPlayer) -> float:
	var tactics := ctx.tactics(p.team)
	var own_goal := ctx.pitch.own_goal(p.team)
	var from_goal := SimConsts.horizontal_length(ctx.ball.ground_pos() - own_goal) \
		/ (ctx.pitch.half_length * 2.0)
	var inside := tactics.engagement(from_goal)
	var fresh := 0.0
	if ctx.possession_team >= 0 and ctx.possession_team != p.team:
		var since := float(ctx.tick_index - ctx.possession_start_tick) * SimConsts.DT
		fresh = clampf(1.0 - since / COUNTER_PRESS_SECONDS, 0.0, 1.0)
	var on := maxf(inside, fresh)
	if on <= 0.0 or not _covered(ctx, p):
		return 0.0
	return on * tactics.press_intensity


## The roll's read: the body's weight, and the ball off the carrier's foot.
## `SimDuel._add_challengers` multiplies the commit by it.
static func step_in_go(ctx: SimContext, p: SimPlayer, holder: SimPlayer, at: Vector3) -> float:
	var body := step_in_weight(ctx, p, holder, at)
	if body <= 0.0:
		return 0.0
	var ahead: float = clampf((holder.dist_to(at) - STEP_IN_AHEAD_LOW)
		/ (STEP_IN_AHEAD_HIGH - STEP_IN_AHEAD_LOW), 0.0, 1.0)
	return body * ahead


## Whether somebody of ours is level with or behind this defender, near
## enough to pick up the man if he is beaten.
static func _covered(ctx: SimContext, p: SimPlayer) -> bool:
	var own_goal := ctx.pitch.own_goal(p.team)
	var mine := SimConsts.horizontal_length(own_goal - p.pos)
	for id in ctx.teammate_ids(p.team):
		if id == p.id:
			continue
		var q := ctx.players[id]
		if not q.on_pitch or q.is_keeper or q.recovery_ticks > 0:
			continue
		if q.dist_to(p.pos) > STEP_IN_COVER_RANGE:
			continue
		if SimConsts.horizontal_length(own_goal - q.pos) <= mine + STEP_IN_COVER_SLACK:
			return true
	return false


## Off the *man*, not the ball. A point relative to the ball moves at the
## speed of the ball (INVARIANTS), and a carrier's ball leaves his foot at
## several metres a second every quarter-second: read that way the jockey's
## target moved at 8-9 m/s and he twitched after it. The man moves at the
## pace of a man.
static func jockey_point(ctx: SimContext, p: SimPlayer, at: Vector3) -> Vector3:
	var to_goal := SimConsts.horizontal(ctx.pitch.own_goal(p.team) - at)
	var gd: float = maxf(to_goal.length(), 0.1)
	var dir := to_goal / gd
	if absf(at.z) > SHOW_WIDE_FROM:
		dir = (dir + Vector3(0.0, 0.0, -signf(at.z)) * SHOW_WIDE).normalized()
	return ctx.pitch.clamp_to_pitch(at + dir * minf(JOCKEY_STANDOFF, gd * 0.5), 0.3)


## Cover: when a man is beaten, somebody fills the space he lost. The chase
## ranking already penalises the beaten man (`BEATEN_PENALTY`); that chooses
## who presses next, and nobody stood in the lane he had been standing in. One
## man a side, latched for the length of the carry -- a cover recomputed every
## refresh from whoever is nearest is two men swapping the errand every third
## of a second. The point is `COVER_DEPTH` goal-side of the carrier, and it
## moves at his pace: this is about this pass, like the chase, and `Holding
## the shape` reads it under its own name.
const COVER_RANGE := 30.0
const COVER_DEPTH := 5.0
## A teammate this close to the carrier and this far behind him is beaten;
## 0 is directly behind, 1 square in front.
const COVER_BEATEN_RANGE := 4.5
const COVER_BEATEN_BEHIND := 0.35
## How far a man will come to cover.
const COVER_REACH := 14.0


## The opponent carrying the ball with one of ours beaten on him, or null.
static func _beaten_on(ctx: SimContext, team: int) -> SimPlayer:
	var holder := ctx.ball.last_touch_player
	if holder < 0 or holder >= ctx.players.size():
		return null
	var c := ctx.players[holder]
	if c.team == team or c.is_keeper or not c.on_pitch:
		return null
	var at := ctx.ball.ground_pos()
	if not SimMovement.at_his_feet(ctx, c):
		return null
	if SimConsts.horizontal_length(ctx.pitch.own_goal(team) - at) > COVER_RANGE:
		return null
	var heading := SimConsts.horizontal(c.vel)
	var running := heading.length() >= SimMovement.RECOVERY_MIN_CARRIER_SPEED
	if running:
		heading = heading.normalized()
	for pid in ctx.team_players[team]:
		var d := ctx.players[pid]
		if not d.on_pitch or d.is_keeper:
			continue
		var to := SimConsts.horizontal(d.pos - c.pos)
		var dist := to.length()
		if dist > COVER_BEATEN_RANGE or dist < 1e-3:
			continue
		if ctx.tick_index - d.dispossessed_tick < SimMovement.BEATEN_TICKS:
			return c
		if running and 0.5 * ((to / dist).dot(heading) + 1.0) < COVER_BEATEN_BEHIND:
			return c
	return null


## Where the cover stands: goal-side of the carrier.
static func cover_point(ctx: SimContext, team: int) -> Vector3:
	var at := ctx.ball.ground_pos()
	var to_goal := SimConsts.horizontal(ctx.pitch.own_goal(team) - at)
	var d: float = maxf(to_goal.length(), 0.1)
	return ctx.pitch.clamp_to_pitch(at + to_goal / d * minf(COVER_DEPTH, d * 0.6), 0.5)


## Chooses or keeps the cover man for `team`. Latched: the man already
## covering keeps it while the carrier is still beating somebody and he is
## still eligible.
static func pick_cover(ctx: SimContext, team: int) -> void:
	if ctx.cover.size() != 2:
		ctx.cover = PackedInt32Array([-1, -1])
	var carrier := _beaten_on(ctx, team)
	if carrier == null:
		ctx.cover[team] = -1
		return
	var point := cover_point(ctx, team)
	var current: int = ctx.cover[team]
	if current >= 0 and _cover_eligible(ctx, ctx.players[current], carrier, point):
		return
	var best := -1
	var best_d2 := COVER_REACH * COVER_REACH
	for pid in ctx.team_players[team]:
		var d := ctx.players[pid]
		if not _cover_eligible(ctx, d, carrier, point):
			continue
		var d2 := d.dist_sq_to(point)
		if d2 < best_d2:
			best_d2 = d2
			best = pid
	if best >= 0 and best != current:
		ctx.tallies.movement.covers_taken += 1
	ctx.cover[team] = best


static func _cover_eligible(ctx: SimContext, d: SimPlayer, carrier: SimPlayer, point: Vector3) -> bool:
	if not d.on_pitch or d.is_keeper or d.recovery_ticks > 0:
		return false
	if d.id < ctx.chase_role.size() and ctx.chase_role[d.id] == SimMovement.CHASE_PRIMARY:
		return false
	# Not the beaten man himself: he is behind the play.
	if ctx.tick_index - d.dispossessed_tick < SimMovement.BEATEN_TICKS:
		return false
	if d.dist_to(carrier.pos) <= COVER_BEATEN_RANGE:
		var heading := SimConsts.horizontal(carrier.vel)
		if heading.length() >= SimMovement.RECOVERY_MIN_CARRIER_SPEED:
			var to := SimConsts.horizontal(d.pos - carrier.pos)
			var dist: float = maxf(to.length(), 1e-3)
			if 0.5 * ((to / dist).dot(heading.normalized()) + 1.0) < COVER_BEATEN_BEHIND:
				return false
	return d.dist_to(point) <= COVER_REACH


## Defending the penalty area. Inside `BOX_DEFEND_RANGE` of his own goal the
## man closing the ball does it from goal-side, `LANE_STANDOFF` in front of
## it, and the second man drops onto the line of the shot instead of five
## metres to the side of it. The ramp is what stops it being a mode: at
## `BOX_DEFEND_FADE` and beyond it is worth nothing.
const BOX_DEFEND_RANGE := 20.0
const BOX_DEFEND_FADE := 30.0
const LANE_STANDOFF := 1.3
## What is left of the support presser's sideways fan-out in front of goal:
## two men on the line of the shot stand shoulder to shoulder, not on each
## other.
const PRESS_FAN_NEAR := 1.6
const PRESS_FAN_FAR := 5.0


## How much the box defence applies to a ball at `at`, 0 to 1.
static func box_lane_weight(ctx: SimContext, team: int, at: Vector3) -> float:
	var own_goal := ctx.pitch.own_goal(team)
	var d := SimConsts.horizontal_length(own_goal - at)
	return clampf((BOX_DEFEND_FADE - d) / (BOX_DEFEND_FADE - BOX_DEFEND_RANGE), 0.0, 1.0)


## Closing the receiver. A ball of theirs in the air or rolling, which a man of
## theirs will reach before this one can: the chase took him to the earliest
## point of the ball's flight he could reach, which is past their man, and paced
## him to arrive there -- where the ball goes if nobody plays it. In front of
## goal he goes to the man instead, at a sprint, and stands `LANE_STANDOFF`
## goal-side of where that man meets it: there as the ball is taken down.
## Measured on `volley` before this, a centre-back 5.8 m goal-side of a striker
## was still 5.5 m off him at his first touch, and at his third.
##
## Weighted by how clearly the race is lost -- a dead heat is a race and
## `SimMovement.contest_pace` runs it; `CLOSE_LOST_BY` past it, lost -- and by
## `box_lane_weight` at the man's point, the box defence's own ramp. Lost is
## not the contest's whole window: at 1.1 s a centre-back beaten to the drop
## by 0.7 s was still half running at the grass past the striker. The x, y, z
## are the point and w the weight; w is 0 when there is nothing to close.
const CLOSE_LOST_BY := 0.3


## Experiment switch: a man clearly second under a ball in the air closes the
## man it is for and does not go up for it. Their man is set where he meets
## it, this one gets there `SimMovement.CONTEST_DEAD_HEAT` and more after him,
## and cannot be set there himself `SECOND_SET` before it comes down (each in
## full from `CLOSE_LOST_BY` past that): he goes `SECOND_STANDOFF` goal-side
## of the spot, there as it is taken down, and is no contender for it
## (`SimDuel.resolve_contacts`). Set under it in time, he goes up as before,
## whoever was there first: that is a duel. In front of his own goal he goes
## up regardless (`box_lane_weight`). Off, the nearest of theirs always ran to
## the ball's own spot: under a long ball hung to a man 7 m from where it
## landed, one of theirs 13.5 m off was there with the ball and took the first
## touch 26% of the time, and our man headed 70 of the 95 he reached first
## Clearly second under a dropping pass: he closes goal-side of the receiver
## rather than contesting a header he cannot set for (`second_under`).
const SECOND_STANDOFF := 3.0
## How much sooner on its way the ball has to reach him than their man for it
## to be a different ball: his to meet, not theirs to be closed.
const SECOND_SAME_SPOT := 0.1
## How long before the ball he has to be under it to go up for it: the plant
## and the leap.
const SECOND_SET := 0.3


## How clearly a man is second under a ball: `behind` their man at the spot,
## and there himself with `spare` before it comes down. 0 to 1.
static func second_by(behind: float, spare: float) -> float:
	return minf(clampf((behind - SimMovement.CONTEST_DEAD_HEAT) / CLOSE_LOST_BY, 0.0, 1.0),
		clampf((SECOND_SET - spare) / CLOSE_LOST_BY, 0.0, 1.0))


## `close_second`'s question for `p`: the point he closes to and, in w, how
## clearly he is second (0 when he is not, or it is not that ball).
static func second_under(ctx: SimContext, p: SimPlayer) -> Vector4:
	var ball := ctx.ball
	if ball.last_touch_team < 0 or ball.last_touch_team == p.team:
		return Vector4.ZERO
	# A pass of theirs still over a man's head: on the floor it is a race.
	if ball.pos.y <= SimAerial.HEADER_FROM or not SimChase.a_pass_in_flight(ctx):
		return Vector4.ZERO
	# Their man under it soonest, among the men their side sent.
	var meet := Vector3.ZERO
	var his := INF
	var lands := INF
	for oid in ctx.opponent_ids(p.team):
		var o := ctx.players[oid]
		if ctx.chase_role[oid] == SimMovement.CHASE_NONE or not o.on_pitch:
			continue
		var at := SimMovement.intercept_at(ctx, o)
		var spot := Vector3(at.x, 0.0, at.z)
		var ready := SimValueField.time_to_arrive(o, spot, 0.0)
		# Set there before it comes down, or it is nobody's yet.
		if ready > at.w:
			continue
		if ready < his:
			his = ready
			meet = spot
			lands = at.w
	if is_inf(his):
		return Vector4.ZERO
	# The ball comes to this one first, further up its way: it is his to meet.
	if SimMovement.intercept_at(ctx, p).w < lands - SECOND_SAME_SPOT:
		return Vector4.ZERO
	var mine := SimValueField.time_to_arrive(p, meet, 0.0)
	var second := second_by(mine - his, lands - mine) * (1.0 - box_lane_weight(ctx, p.team, meet))
	if second <= 0.0:
		return Vector4.ZERO
	var to_goal := SimConsts.horizontal(ctx.pitch.own_goal(p.team) - meet)
	var gd := to_goal.length()
	var at_point := meet
	if gd > SECOND_STANDOFF + 0.5:
		at_point = meet + to_goal / gd * SECOND_STANDOFF
	at_point = ctx.pitch.clamp_to_pitch(at_point, 0.3)
	return Vector4(at_point.x, 0.0, at_point.z, second)


static func close_receiver(ctx: SimContext, p: SimPlayer) -> Vector4:
	var ball := ctx.ball
	if ball.last_touch_team < 0 or ball.last_touch_team == p.team or not SimMovement.ball_is_loose(ctx):
		return Vector4.ZERO
	var boxed := _close_before_goal(ctx, p)
	var under := second_under(ctx, p)
	if under.w > boxed.w:
		return under
	return boxed


## `close_receiver` in front of his own goal.
static func _close_before_goal(ctx: SimContext, p: SimPlayer) -> Vector4:
	var ball := ctx.ball
	# Nowhere near our goal, now or where it is going: nothing to walk.
	var traj := ctx.trajectory_now()
	if box_lane_weight(ctx, p.team, ball.ground_pos()) <= 0.0 and (traj.count == 0
			or box_lane_weight(ctx, p.team, traj.points[traj.count - 1]) <= 0.0):
		return Vector4.ZERO
	# Their man first to it, among the men their side sent. Timed on the
	# fine walk the chase point is found by, not `chase_time`'s six samples:
	# those read 1.0 s, then 2.1 s, then 0.6 s for one striker under one
	# dropping ball, and a race read off them is lost and won by the sample.
	var them := Vector4.ZERO
	var theirs := INF
	for oid in ctx.opponent_ids(p.team):
		if ctx.chase_role[oid] == SimMovement.CHASE_NONE or not ctx.players[oid].on_pitch:
			continue
		var at := SimMovement.intercept_at(ctx, ctx.players[oid])
		if at.w < theirs:
			theirs = at.w
			them = at
	if is_inf(theirs):
		return Vector4.ZERO
	var mine := SimMovement.intercept_at(ctx, p).w
	var lost: float = clampf((mine - theirs - SimMovement.CONTEST_DEAD_HEAT) / CLOSE_LOST_BY, 0.0, 1.0)
	if lost <= 0.0:
		return Vector4.ZERO
	var meet := Vector3(them.x, 0.0, them.z)
	var weight := lost * box_lane_weight(ctx, p.team, meet)
	if weight <= 0.0:
		return Vector4.ZERO
	var to_goal := SimConsts.horizontal(ctx.pitch.own_goal(p.team) - meet)
	var gd := to_goal.length()
	var at := meet
	if gd > LANE_STANDOFF + 0.5:
		at = meet + to_goal / gd * LANE_STANDOFF
	at = ctx.pitch.clamp_to_pitch(at, 0.3)
	return Vector4(at.x, 0.0, at.z, weight)


## A man of theirs on the ball in front of our goal, 0 to 1: `box_lane_weight`
## at the ball while he has it at his feet. He is closed, and closed by the
## man who can get to him: `SimChase` ranks on the man rather than his touch's
## free roll, and the chaser runs.
static func box_carrier_weight(ctx: SimContext, team: int) -> float:
	var holder := ctx.ball.last_touch_player
	if holder < 0 or holder >= ctx.players.size():
		return 0.0
	var c := ctx.players[holder]
	if c.team == team or c.is_keeper or not c.on_pitch:
		return 0.0
	var at := ctx.ball.ground_pos()
	if not SimMovement.at_his_feet(ctx, c):
		return 0.0
	return box_lane_weight(ctx, team, at)


## Experiment switch: two support pressers do not latch the same side of the
## ball while the other is free.
static var press_sides_apart := true


## Whether another support presser of his side has latched `side`.
static func _press_side_taken(ctx: SimContext, p: SimPlayer, side: float) -> bool:
	for sid in ctx.team_players[p.team]:
		if sid == p.id or sid >= ctx.press_side.size():
			continue
		if ctx.chase_role[sid] == SimMovement.CHASE_SUPPORT and ctx.press_side[sid] == side:
			return true
	return false


static func support_press_point(ctx: SimContext, p: SimPlayer) -> Vector3:
	var ball := ctx.ball.ground_pos()
	# With a man of theirs on the ball, the second and third men do not stand
	# behind the presser: each stands in the passing lane to one of his most
	# dangerous outlets, so the press closes the ball and the ball's way out
	# together. Standing seven metres goal-side as cover, the counter-press
	# closed the carrier and won it back one time in eight.
	var lane := _press_lane_point(ctx, p, ball)
	if lane != Vector3.INF:
		return lane
	var own_goal := ctx.pitch.own_goal(p.team)
	var toward_goal := (own_goal - ball)
	toward_goal.y = 0.0
	var d: float = maxf(toward_goal.length(), 0.1)
	var base := ball + toward_goal / d * 7.0
	# Fan out to the side of the ball this player already occupies, so two
	# support pressers do not stand on each other.
	#
	# Latched for the length of the press. Recomputed from his position every
	# tick, the sign flips whenever he is anywhere near the line through the ball
	# -- and the two points are ten metres apart, so his target crossed the pitch
	# and came back. It was the last errand naming a point nobody could stand on:
	# `Holding the shape` measured `press` at 4 to 9 m/s and changing its mind on
	# 34-40% of consecutive samples, where every other arm had come under 3.5.
	# The same fix, and the same reason, as the chase assignment's own stagger.
	var lateral := Vector3(-toward_goal.z, 0.0, toward_goal.x) / d
	var side: float = ctx.press_side[p.id] if p.id < ctx.press_side.size() else 0.0
	if is_zero_approx(side):
		side = signf(lateral.dot(p.pos - ball))
		if is_zero_approx(side):
			side = 1.0
		# One a side. Two men who came from the same side of the ball were
		# given the same point; the second to arrive takes the side nobody has.
		if press_sides_apart and _press_side_taken(ctx, p, side) \
				and not _press_side_taken(ctx, p, -side):
			side = -side
		if p.id < ctx.press_side.size():
			ctx.press_side[p.id] = side
	var fan: float = lerpf(PRESS_FAN_FAR, PRESS_FAN_NEAR, box_lane_weight(ctx, p.team, ball))
	return ctx.pitch.clamp_to_pitch(base + lateral * side * fan, 1.0)


## Which outlets a lane is cut to: teammates of the carrier within this of the
## ball, and where along the lane the presser stands, as a share of it from the
## ball.
const PRESS_LANE_RANGE := 25.0
const PRESS_LANE_SHARE := 0.4


## Experiment switch: the press's lanes are cut round the man on the ball for
## as long as he has it, the first presser on him or not.
static var press_lane_holds := true
## How near the ball its last toucher has to be for it to be his: the three
## metres `SimContext.update_possession` calls the ball leaving him.
const PRESS_CARRIER_REACH := 3.0


## Their man on the ball, for the lanes round him, or -1.
##
## Not `ctx.possession_player`: that is -1 the moment an opponent is within
## 2.2 m of the ball, which is the first presser arriving. Read off it, the
## second and third men left their lanes for the spot behind the ball as the
## press landed, and went back when he stepped off.
static func _pressed_carrier(ctx: SimContext, team: int) -> int:
	if not press_lane_holds:
		return ctx.possession_player
	var holder := ctx.ball.last_touch_player
	if holder < 0 or holder >= ctx.players.size():
		return -1
	var c := ctx.players[holder]
	if c.team == team or not c.on_pitch or ctx.ball.pos.y > c.head_reach() \
			or c.dist_to(ctx.ball.ground_pos()) > PRESS_CARRIER_REACH:
		return -1
	return holder


static func _press_lane_point(ctx: SimContext, p: SimPlayer, ball: Vector3) -> Vector3:
	var carrier := _pressed_carrier(ctx, p.team)
	if carrier < 0 or ctx.players[carrier].team == p.team or p.id >= ctx.press_lane.size():
		return Vector3.INF
	var them := SimConsts.other_team(p.team)
	var mate := ctx.press_lane[p.id]
	if mate < 0 or not ctx.players[mate].on_pitch or ctx.players[mate].team != them \
			or ctx.players[mate].dist_to(ball) > PRESS_LANE_RANGE:
		mate = -1
		var best := 0.0
		for oid in ctx.team_players[them]:
			var o := ctx.players[oid]
			if oid == carrier or o.is_keeper or not o.on_pitch:
				continue
			var d := o.dist_to(ball)
			if d > PRESS_LANE_RANGE or d < 3.0:
				continue
			# One lane each.
			var taken := false
			for sid in ctx.team_players[p.team]:
				if sid != p.id and sid < ctx.press_lane.size() and ctx.press_lane[sid] == oid:
					taken = true
					break
			if taken:
				continue
			var worth := ctx.value.xt_at(them, o.pos, ctx.pitch) / (1.0 + d / 15.0)
			if worth > best:
				best = worth
				mate = oid
		ctx.press_lane[p.id] = mate
	if mate < 0:
		return Vector3.INF
	var to := SimConsts.horizontal(ctx.players[mate].pos - ball)
	return ctx.pitch.clamp_to_pitch(ball + to * PRESS_LANE_SHARE, 1.0)
