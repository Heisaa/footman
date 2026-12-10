class_name SimExecution
extends RefCounted
## Carrying out the chosen action: the wind-up, the planted foot, the strike and the hold.


# --- Execution --------------------------------------------------------------


static func execute(ctx: SimContext, player: SimPlayer, c: Dictionary, uncontrolled: bool) -> void:
	var action: int = c["action"]
	match action:
		SimDecision.Action.SHOOT, SimDecision.Action.GROUND_PASS, SimDecision.Action.THROUGH_BALL, SimDecision.Action.LOFTED_PASS, SimDecision.Action.CROSS:
			# The planted foot: the decision plants him and the ball leaves at
			# the strike tick. A first-time strike has no wind-up and goes now.
			var seconds := windup_of(ctx, player, c)
			if seconds > 0.0:
				wind_up(ctx, player, c, seconds)
				SimReceiving.announce(ctx, player, c, seconds)
			else:
				SimReceiving.announce(ctx, player, c, 0.0)
				strike(ctx, player, c)
		SimDecision.Action.DRIBBLE:
			if c.has("opening"):
				ctx.tallies.decision.note_rare(SimDecisionTally.RARE_OPENING, true)
			if c.get("round_keeper", false):
				ctx.tallies.decision.note_rare(SimDecisionTally.RARE_ROUND, true)
			if SimCarryOptions.try_beat(ctx, player, c["dir"]):
				return  # The cut drew the foul; play is stopping.
			SimTouch.dribble(ctx, player, c["dir"], c["space"], float(c.get("push", 0.0)), float(c.get("away", 0.0)), float(c.get("max_ahead", INF)))
			player.move_target = c["point"]
			player.move_speed_cap = INF
		SimDecision.Action.FEINT:
			# The body sold at the man, the ball untouched for the hold, and
			# the man rolled for now: he has committed, and what he has
			# committed to is settled here. The knock past him is the next
			# decision's, with the man in recovery and the body to turn back.
			ctx.tallies.decision.note_rare(SimDecisionTally.RARE_FEINT, true)
			var sell: Vector3 = c["sell"]
			player.look_target = player.pos + sell * 2.0
			player.touch_cooldown = maxf(player.touch_cooldown, SimDecision.FEINT_HOLD)
			ctx.log_event(SimTelemetry.Ev.FEINT, {
				"player": player.id, "team": player.team, "pos": ctx.ball.ground_pos(),
			})
			var challenger := ctx.nearest_challenger(player)
			if challenger != null and challenger.recovery_ticks <= 0:
				var gap := challenger.dist_to(player.pos)
				if gap > 1e-3:
					var closing: float = challenger.vel.dot(
						SimConsts.horizontal(player.pos - challenger.pos) / gap)
					SimCarryOptions.beat_roll(ctx, player, challenger, closing, true)
		SimDecision.Action.CLEAR:
			SimTouch.clearance(ctx, player, c.get("out", Vector3.INF))
		SimDecision.Action.SET:
			# The setting touch: a metre out of the feet, onto the line of the
			# strike it was scored for. The turn happens as he steps onto it.
			player.settling = true
			ctx.tallies.decision.tally_set += 1
			SimTouch.settle(ctx, player, c["dir"], SimCarryModel.settle_room(ctx, player, c["dir"], SimHoldOptions.SET_AHEAD))
		SimDecision.Action.DUMMY:
			# He lets it run. No touch is played; the cooldown is what stops him
			# being a contender again while the ball goes past him.
			ctx.tallies.decision.tally_dummy += 1
			ctx.tallies.decision.note_rare(SimDecisionTally.RARE_DUMMY, true)
			player.touch_cooldown = maxf(player.touch_cooldown, float(c.get("wait", 0.4)))
		SimDecision.Action.HOLD:
			play_hold(ctx, player, uncontrolled, c.get("dir", Vector3.ZERO))
		_:
			play_hold(ctx, player, uncontrolled)


## The strike itself, the moment the ball leaves: the five footed acts of
## `execute`, from the ball where it is now. Called by `execute` for a
## first-time strike and by `fire` at the end of a wind-up.
static func strike(ctx: SimContext, player: SimPlayer, c: Dictionary) -> void:
	var xv: float = float(c.get("score", 0.0))
	var ft := bool(c.get("first_time", false))
	match int(c["action"]):
		SimDecision.Action.SHOOT:
			if c.get("chip", false):
				ctx.tallies.decision.note_rare(SimDecisionTally.RARE_CHIP, true)
			# The candidate's signed bend executes, as the pass's does.
			if c.has("curl"):
				ctx.tallies.decision.note_rare(SimDecisionTally.RARE_TRIVELA if c.get("trivela", false) else SimDecisionTally.RARE_BEND, true)
			SimTouch.shot(ctx, player, c["aim"], c["power"], c["first_time"], c["success"],
				bool(c.get("chip", false)), float(c.get("curl", NAN)),
				bool(c.get("trivela", false)), float(c.get("dip", 0.0)))
		SimDecision.Action.GROUND_PASS:
			if c.get("pullback", false):
				ctx.tallies.decision.note_rare(SimDecisionTally.RARE_PULLBACK, true)
			# The candidate's signed bend executes -- never `curl_for` re-read
			# here, where the foot could disagree with the one that was priced.
			if c.has("curl"):
				ctx.tallies.decision.note_rare(SimDecisionTally.RARE_TRIVELA if c.get("trivela", false) else SimDecisionTally.RARE_BEND, true)
			SimTouch.ground_pass(ctx, player, c["point"], c["pace"], c["target"],
				SimTelemetry.Touch.GROUND_PASS, xv, ft, float(c.get("curl", NAN)),
				bool(c.get("trivela", false)))
			SimReceiving.struck(ctx, player, int(c["target"]))
		SimDecision.Action.THROUGH_BALL:
			if c.has("curl"):
				ctx.tallies.decision.note_rare(SimDecisionTally.RARE_TRIVELA if c.get("trivela", false) else SimDecisionTally.RARE_BEND, true)
			SimTouch.ground_pass(ctx, player, c["point"], c["pace"], c["target"], SimTelemetry.Touch.THROUGH_BALL,
				xv, ft, float(c.get("curl", NAN)), bool(c.get("trivela", false)))
			SimReceiving.struck(ctx, player, int(c["target"]))
		SimDecision.Action.LOFTED_PASS:
			SimTouch.lofted_pass(ctx, player, c["point"], c["flight"], c["target"], SimTelemetry.Touch.LOFTED_PASS,
				SimStrikeModel.curl_for(ctx, player, c["point"] - ctx.ball.pos, SimStrikeModel.LOFT_CURL, SimStrikeModel.LOFT_CURL_SIGMA), xv, ft,
				bool(c.get("onto", false)))
		SimDecision.Action.CROSS:
			SimTouch.lofted_pass(ctx, player, c["point"], c["flight"], c["target"], SimTelemetry.Touch.CROSS,
				SimStrikeModel.curl_for(ctx, player, c["point"] - ctx.ball.pos, SimStrikeModel.CROSS_CURL, SimStrikeModel.CROSS_CURL_SIGMA), xv, ft)


# --- The planted foot -------------------------------------------------------


## How far behind the ball the striker stands at the strike, along the line
## he is going to hit it: the plant foot beside it, the swing behind.
const PLANT_BEHIND := 0.45
## And beside it: the plant foot lands next to the ball, so the body stands
## this far off the line on the standing foot's side and the kicking foot
## swings through the ball.
const PLANT_BESIDE := 0.2
## A wind-up at whose end the ball is further than this from him is a ball
## he has lost; the strike is cancelled and he goes after it.
const PLANT_REACH := SimConsts.CONTROL_RANGE * 1.6
## The slowest he steps to the spot, m/s: a standing man takes a step onto
## the ball, a running man keeps his pace, and either goes flat out if that
## is what it takes to be stood still on the plant foot before the strike.
const PLANT_PACE := 2.5
## Seconds he is stood on the plant foot before the strike when the run gets
## him there in time: the last stride lands on it and the swing follows.
const PLANT_HOLD := 0.15
## The hop through the ball, m/s along the hips at the strike: the
## follow-through carries him on so he runs out of a strike instead of
## starting from a standstill. A hard strike's; a light one gets half.
const STRIKE_CARRY := 2.0


## The seconds of wind-up this candidate takes, or 0 for a strike that goes at
## once. `SimTouch.windup_for` is the one function; this maps the candidate onto it.
static func windup_of(ctx: SimContext, player: SimPlayer, c: Dictionary) -> float:
	var seconds := _windup_for(ctx, c)
	if seconds <= 0.0 or not c.has("aim") and not c.has("point"):
		return seconds
	var target := strike_target(c)
	var arc := PLANT_ARC
	if int(c["action"]) == SimDecision.Action.GROUND_PASS:
		if bool(c.get("pullback", false)):
			arc = pullback_plant_arc(player, target - ctx.ball.pos)
		elif not bool(c.get("driven", false)):
			arc = lay_off_arc_for(SimConsts.horizontal_length(target - ctx.ball.pos))
	elif int(c["action"]) == SimDecision.Action.CROSS:
		arc = cross_plant_arc(player, target - ctx.ball.pos)
	return plant_wait(ctx, player, ctx.ball.pos, target, seconds, arc)


static func _windup_for(ctx: SimContext, c: Dictionary) -> float:
	var ft := bool(c.get("first_time", false))
	var from := ctx.ball.pos
	match int(c["action"]):
		SimDecision.Action.SHOOT:
			return SimTouch.windup_for(SimTelemetry.Touch.SHOT,
				SimConsts.horizontal_length(c["aim"] - from), float(c.get("power", 0.5)), ft)
		SimDecision.Action.LOFTED_PASS:
			return SimTouch.windup_for(SimTelemetry.Touch.LOFTED_PASS,
				SimConsts.horizontal_length(c["point"] - from), 0.0, ft)
		SimDecision.Action.CROSS:
			return SimTouch.windup_for(SimTelemetry.Touch.CROSS,
				SimConsts.horizontal_length(c["point"] - from), 0.0, ft)
		SimDecision.Action.GROUND_PASS:
			return SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS,
				SimConsts.horizontal_length(c["point"] - from),
				1.0 if bool(c.get("driven", false)) else 0.0, ft)
		SimDecision.Action.THROUGH_BALL:
			return SimTouch.windup_for(SimTelemetry.Touch.THROUGH_BALL,
				SimConsts.horizontal_length(c["point"] - from), 0.0, ft)
	return 0.0


## The longest a wind-up is stretched for the plant.
const PLANT_WAIT := 1.2
## Past this off the strike's line, from him, the ball is behind his hips once
## the run-up has turned them onto it, and he has to come round it.
const PLANT_ARC := deg_to_rad(100.0)
## Experiment switch: a short ground ball to feet is struck across the body
## out to `LAY_OFF_ARC` -- the hips swivel and the inside of the foot plays
## it back the way he came, as a man under pressure lays it off -- rather
## than walked round past `PLANT_ARC` (`SimStrikeModel.facing_penalty`
## charges the aim for the angle). Off, in the receive drill a man pressed
## within 2 m had a third of his passes under 15 m going back across his
## body, each waiting a median 0.7 s to come round the ball while the
## presser reached it (priced about 0.2), and with a free man 6-15 m off in
## an open lane at 169 of 302 such decisions he carried. On since
## 2026-10-27; false is `PLANT_ARC` for every strike.
static var lay_off_arc := true
const LAY_OFF_ARC := deg_to_rad(150.0)
const LAY_OFF_LENGTH := 12.0
## Wrap-around arc for a cross from deep when the crosser's hips are already
## turned toward the box: running down the touchline leaves the ball slightly
## ahead of the line to the far post (`~100-125 deg`), which is wrapped on the
## run rather than walked round for 0.8 s.
const CROSS_PLANT_ARC := deg_to_rad(130.0)
## Wrap-around arc for a byline pull-back when the passer's hips are already
## turned inside toward the box: running down the flank leaves the ball ahead
## of the cut-back line (~125-150 deg), which is hooked/cut back on the stride
## rather than walked round for 0.8 s.
const PULLBACK_PLANT_ARC := deg_to_rad(150.0)


static func cross_plant_arc(player: SimPlayer, line: Vector3) -> float:
	if not SimPassOptions.cross_priced:
		return PLANT_ARC
	var flat := SimConsts.horizontal(line)
	if flat.length_squared() < 1e-6:
		return PLANT_ARC
	var owed := absf(angle_difference(player.facing, atan2(flat.z, flat.x)))
	return CROSS_PLANT_ARC if owed <= SimStrikeModel.SWING_ARC else PLANT_ARC


static func pullback_plant_arc(player: SimPlayer, line: Vector3) -> float:
	if not SimPassOptions.byline_priced:
		return PLANT_ARC
	var flat := SimConsts.horizontal(line)
	if flat.length_squared() < 1e-6:
		return PLANT_ARC
	var owed := absf(angle_difference(player.facing, atan2(flat.z, flat.x)))
	return PULLBACK_PLANT_ARC if owed <= SimStrikeModel.SWING_ARC else PLANT_ARC


## Whether this strike is a ball laid off across the body: past `PLANT_ARC`
## off his way to the ball and inside the lay-off's. `lay_off_arc`.
static func _lays_off(ctx: SimContext, player: SimPlayer, c: Dictionary, at: Vector3, line_dir: Vector3) -> bool:
	if int(c["action"]) != SimDecision.Action.GROUND_PASS:
		return false
	if bool(c.get("pullback", false)):
		if not SimPassOptions.byline_priced:
			return false
		var pb_arc := pullback_plant_arc(player, strike_target(c) - at)
		if pb_arc <= PLANT_ARC:
			return false
		var pb_to := SimConsts.horizontal(at - player.pos)
		var pb_off := pb_to.dot(line_dir)
		return pb_off < cos(PLANT_ARC) * pb_to.length() and pb_off >= cos(pb_arc) * pb_to.length()
	if not lay_off_arc or bool(c.get("driven", false)):
		return false
	if SimConsts.horizontal_length(strike_target(c) - at) > LAY_OFF_LENGTH:
		return false
	var to_ball := SimConsts.horizontal(at - player.pos)
	var off := to_ball.dot(line_dir)
	return off < cos(PLANT_ARC) * to_ball.length() and off >= cos(LAY_OFF_ARC) * to_ball.length()


## The arc a ground ball to feet of `length` is struck across. `lay_off_arc`.
static func lay_off_arc_for(length: float) -> float:
	return LAY_OFF_ARC if lay_off_arc and length <= LAY_OFF_LENGTH else PLANT_ARC


## The wind-up a strike at `target` needs for a man with
## the ball more than `PLANT_ARC` off the line from him to come round it to the spot `wind_up`
## plants him on -- `PLANT_BEHIND` behind where the ball will be, on the line --
## and stand on it `PLANT_HOLD`, if that is longer than `seconds`. Solved twice, since the spot is where a rolling ball has got to by
## then. The act's wind-up and every price of a strike read it, so the ball is
## priced as late as it goes. A strike priced from anywhere but the ball
## (`from`) is a hypothetical one, and keeps `seconds`.
static func plant_wait(ctx: SimContext, player: SimPlayer, from: Vector3, target: Vector3,
		seconds: float, arc := PLANT_ARC) -> float:
	if seconds <= 0.0 \
			or SimConsts.horizontal_length(from - ctx.ball.pos) > 0.05:
		return seconds
	var forecast := ctx.trajectory_now()
	var out := seconds
	for _i in 2:
		var at := forecast.position_at(out, SimTrajectory.bend_read(player)) \
			if forecast.count > 0 else ctx.ball.pos
		var line := SimConsts.horizontal(target - at)
		if line.length_squared() < 1e-6:
			return out
		var line_dir := line.normalized()
		var want := out
		# Turned onto the line, the ball is in front of his hips or beside them:
		# the run-up strikes it as it is, across the body if need be.
		var to_ball := SimConsts.horizontal(at - player.pos)
		if to_ball.dot(line_dir) < cos(arc) * to_ball.length():
			var stand := SimConsts.horizontal(at) - line_dir * PLANT_BEHIND
			want = maxf(want, clampf(SimValueField.time_to_arrive(player, stand) + PLANT_HOLD, seconds, PLANT_WAIT))
		var allow := SimStrikeModel.PUSH_ARC if arc > PLANT_ARC else SimStrikeModel.SWING_ARC
		var owed := absf(angle_difference(player.facing, atan2(line_dir.z, line_dir.x)))
		if owed > allow:
			var turn_need := (owed - allow) / maxf(player.turn_rate(player.speed()), 0.5)
			want = maxf(want, clampf(turn_need, seconds, PLANT_WAIT))
		if want <= out + 1e-4:
			return out
		out = want
	return out


## The touch kind a candidate's strike is logged as.
static func _strike_kind(c: Dictionary) -> int:
	match int(c["action"]):
		SimDecision.Action.SHOOT:
			return SimTelemetry.Touch.SHOT
		SimDecision.Action.LOFTED_PASS:
			return SimTelemetry.Touch.LOFTED_PASS
		SimDecision.Action.CROSS:
			return SimTelemetry.Touch.CROSS
		SimDecision.Action.THROUGH_BALL:
			return SimTelemetry.Touch.THROUGH_BALL
	return SimTelemetry.Touch.GROUND_PASS


## Where a candidate's strike is going, for the line the body is set on.
static func strike_target(c: Dictionary) -> Vector3:
	return c["aim"] if int(c["action"]) == SimDecision.Action.SHOOT else c["point"]


## A cross as the block reads it: its pace off the boot and how fast it climbs.
const CROSS_BLOCK_SPEED := 20.0
const CROSS_BLOCK_CLIMB := 6.0


## Plants him: the strike is queued for `seconds` from now and the body is
## committed for the wind-up (`SimPlayer.commit_move`, planted). The ball is
## forecast to the strike tick and he is carried to stand `PLANT_BEHIND`
## behind where it will be, on the line of the strike, so a ball he is
## running with is struck on the run and a ball at his feet from the spot.
## No steering and no re-decision reach him until `fire`. `restart` marks a
## dead-ball kick, whose release is `SimSetPiece.release`.
static func wind_up(ctx: SimContext, player: SimPlayer, c: Dictionary, seconds: float,
		restart := false) -> void:
	var ticks := SimStrikeModel.windup_ticks(seconds)
	seconds = float(ticks) * SimConsts.DT
	player.strike_at = ctx.tick_index + ticks
	player.strike_act = {"c": c, "restart": restart, "seconds": seconds, "ticks": ticks,
		"planted": ctx.tick_index}
	var forecast := ctx.trajectory_now()
	var at := forecast.position_at(seconds, SimTrajectory.bend_read(player)) \
		if forecast.count > 0 else ctx.ball.pos
	var line := SimConsts.horizontal(strike_target(c) - at)
	if line.length_squared() < 1e-6:
		line = SimConsts.horizontal(player.heading_dir())
	var line_dir := line.normalized()
	# The foot the strike will be on, read on the body after the run-up's
	# turn -- the same line the strike reads. The backswing is posed on it.
	var foot := SimStrikeModel.striking_foot(player, SimStrikeModel.faced_line(player, line, seconds))
	player.anim_foot = foot
	# +Z is his right when he faces +X (`SimStrikeModel.lateral_of`); the plant
	# foot is the other one, and he stands to its side.
	var right := line_dir.cross(Vector3.UP)
	var beside := right * (-PLANT_BESIDE if foot == SimAttributes.FOOT_RIGHT else PLANT_BESIDE)
	var stand := SimConsts.horizontal(at) - line_dir * PLANT_BEHIND + beside
	# Laid off across the body (`lay_off_arc`): he swivels where he stands
	# rather than coming round to the spot behind it.
	if _lays_off(ctx, player, c, at, line_dir):
		stand = SimConsts.horizontal(player.pos)
	var disp := SimConsts.horizontal(stand - player.pos)
	var dist := disp.length()
	# Schedule the last step before contact. Locomotion approaches this spot
	# with the body's own acceleration and brakes; the deadline cannot snap
	# him onto it or stop a runner who has no room to pull up.
	var cap := player.max_speed()
	var run_ticks := 0
	if dist > 0.01:
		var window := maxf(seconds - PLANT_HOLD, SimConsts.DT)
		var pace := clampf(dist / window, PLANT_PACE, cap)
		run_ticks = mini(int(ceil(dist / (pace * SimConsts.DT))), ticks)
		# The whole wind-up up to the plant is his run to the spot, or from a
		# standstill he covers half of it and stops.
		run_ticks = maxi(run_ticks, ticks - int(round(PLANT_HOLD / SimConsts.DT)))
	var plant_seconds := float(ticks - run_ticks) * SimConsts.DT
	player.strike_act["plant_tick"] = ctx.tick_index + run_ticks
	# The run-up turns the hips onto the line, by the turn the price read
	# (`SimStrikeModel.windup_turn`), spread over the wind-up and landed on the
	# strike tick.
	var turn := SimStrikeModel.windup_turn(player, line, seconds)
	# Committed a tick past the strike: the strike tick's own step is still
	# his, and `fire` ends the commit. Uncommitted for that one step, the
	# steer had him for a tick before the swing.
	player.commit_move(player.vel, seconds + SimConsts.DT, false, 0.0, true, plant_seconds + SimConsts.DT)
	player.plant_target = stand
	player.anim_plant_tick = int(player.strike_act["plant_tick"])
	player.anim_contact = at
	player.anim_strike_line = line_dir
	player.plant_face = player.facing + turn
	player.plant_turn = turn / float(ticks)
	if turn_keeps_ball:
		player.strike_act["face"] = player.plant_face
		_keep_ball_in_reach(ctx, player)
	var kind := _strike_kind(c)
	player.anim_sidefoot = kind in [SimTelemetry.Touch.GROUND_PASS, SimTelemetry.Touch.THROUGH_BALL] \
		and not bool(c.get("trivela", false))
	player.anim_strike_style = SimTouch.strike_style(kind, c)
	var distance := SimConsts.horizontal_length(strike_target(c) - at)
	if kind == SimTelemetry.Touch.SHOT:
		# The bodies in front of the strike read the backlift and throw
		# themselves now, on the line the ball is forecast to leave on.
		SimDuel.commit_blocks(ctx, player, at, line.normalized(),
			SimShotOptions.struck_pace(player, float(c.get("power", 0.5)), strike_target(c) - at, seconds),
			at.y, 0.0, seconds)
	elif kind == SimTelemetry.Touch.CROSS:
		# And the man closing a crosser reads his backlift the same way. With
		# `cross_priced`, read the cross's actual horizontal speed and climb so
		# a chipped/hung cross clears a nearby full-back as the struck ball does.
		var cx_speed := CROSS_BLOCK_SPEED
		var cx_climb := CROSS_BLOCK_CLIMB
		if SimPassOptions.cross_priced:
			var fl: float = maxf(float(c.get("flight", 1.2)), 0.35)
			cx_speed = distance / fl
			cx_climb = (SimStrikeModel.CROSS_ARRIVE - at.y + 0.5 * SimConsts.GRAVITY * fl * fl) / fl
		SimDuel.commit_blocks(ctx, player, at, line.normalized(), cx_speed,
			at.y, cx_climb, seconds)
	var power := float(c.get("power", 1.0 if bool(c.get("driven", false)) else 0.0))
	player.strike_act["anim"] = SimTouch.windup_anim(kind, distance, power)
	if run_ticks == 0:
		_plant_anim(player)
	ctx.tallies.decision.tally_windup += 1
	ctx.log_event(SimTelemetry.Ev.WINDUP, {
		"p": player.id,
		"team": player.team,
		"kind": kind,
		"seconds": seconds,
		"restart": restart,
		"pos": ctx.ball.ground_pos(),
	})


## Experiment switch: the wind-up's turn stops where the ball would leave the
## arc his leg strikes it in (`PLANT_ARC` of his hips). The turn took the hips
## all the way onto the line wherever the ball was. A ball laid off across the
## body (`lay_off_arc`), a cross wrapped on the run and a pull-back are struck
## from where he stands with the ball up to 150 degrees off the line, so it
## was up to 150 degrees off the hips he struck it with; and a man whose
## momentum carried him past the spot the plan had him on (`wind_up`) turned
## his back on the ball. Stopped short he is side-on: the ball on one side of
## his hips, the pass going to the other. Read every tick of the wind-up off
## where he and the ball will be at the strike, so it follows the run he
## makes, not the one planned. The price still reads the whole turn
## (`SimStrikeModel.faced_line`), so where this binds the strike is made a few
## degrees further across his hips than it was priced. False is the whole
## turn.
static var turn_keeps_ball := true


## `turn` (signed, from his facing now) held to what leaves a ball `to_ball`
## from him inside `PLANT_ARC` of his hips. A ball at his feet is in reach of
## any hips, and a ball the turn cannot bring inside is turned toward in full.
static func turn_in_reach(player: SimPlayer, turn: float, to_ball: Vector3) -> float:
	if turn == 0.0 or to_ball.length_squared() <= SimDuel.AT_FEET * SimDuel.AT_FEET:
		return turn
	var side := signf(turn)
	var size := absf(turn)
	# The ball's bearing off his hips, measured the way he turns: the turn
	# takes it down from here, and it leaves the arc at minus `PLANT_ARC`.
	var bearing := side * angle_difference(player.facing, atan2(to_ball.z, to_ball.x))
	if bearing < -PLANT_ARC:
		# Behind him on the far side: the turn brings it round into the arc
		# from the other edge, or does not get there.
		return turn
	if size < bearing - PLANT_ARC:
		return turn
	return side * minf(size, bearing + PLANT_ARC)


## Holds the hips' target (`SimPlayer.plant_face`) to the priced one
## (`strike_act["face"]`) or as near it as keeps the ball in reach of his leg
## at the strike, from where each will be by then. `turn_keeps_ball`.
static func _keep_ball_in_reach(ctx: SimContext, player: SimPlayer) -> void:
	if not player.strike_act.has("face") or player.plant_face == INF:
		return
	var ticks_left := maxi(player.strike_at - ctx.tick_index, 0)
	var left := float(ticks_left) * SimConsts.DT
	var ball := ctx.ball.pos
	if ticks_left > 0:
		var forecast := ctx.trajectory_now()
		if forecast.count > 0:
			ball = forecast.position_at(left, SimTrajectory.bend_read(player))
	# Where the run-up has him by then: on his spot, or as far as his pace
	# carries him toward it.
	var step := SimConsts.horizontal(player.vel) * left
	var to_spot := SimConsts.horizontal(player.plant_target - player.pos)
	var him := player.pos + (step if step.length_squared() < to_spot.length_squared() else to_spot)
	var want := angle_difference(player.facing, float(player.strike_act["face"]))
	# No further than his hips turn in the ticks left (`windup_turn`'s rate),
	# so a ball that moves late does not snap him round at the strike.
	var most: float = player.turn_rate(player.speed()) * left
	var turn := clampf(turn_in_reach(player, want, SimConsts.horizontal(ball - him)), -most, most)
	player.plant_face = player.facing + turn
	player.plant_turn = turn / float(maxi(ticks_left, 1))


## Experiment switch: a wound-up strike is struck only at a ball his leg can
## reach -- inside `SimDuel.REACH_ARC` of the hips he strikes with, or at his
## feet (`SimDuel.AT_FEET`), the arc every other touch needs. `tick_windups`
## asked only that it was within `PLANT_REACH`, so a man who had run past the
## ball, or had not come round it in time, struck it from behind his own hips
## and through his own legs. Off the arc the strike is lost, as a ball out of
## `PLANT_REACH` is, and he goes after it. False is distance alone.
static var strike_in_reach := true


## Whether the ball is where the leg of a man at the end of his wind-up can
## strike it. `strike_in_reach`.
static func in_strike_reach(player: SimPlayer, ball: Vector3) -> bool:
	var to_ball := SimConsts.horizontal(ball - player.pos)
	if to_ball.length_squared() <= SimDuel.AT_FEET * SimDuel.AT_FEET:
		return true
	var hips := player.plant_face if player.plant_face != INF else player.facing
	return Vector3(cos(hips), 0.0, sin(hips)).dot(to_ball.normalized()) >= cos(SimDuel.REACH_ARC)


## The backswing is posed from the plant, not the decision: the kick anim
## starts when he stands on the plant foot (`strike_act["plant_tick"]`), so
## the view's `_kick_phase` draws the leg back over the plant and the run to
## the spot is the gait.
static func _plant_anim(player: SimPlayer) -> void:
	if player.strike_act.get("anim_played", false):
		return
	player.strike_act["anim_played"] = true
	player.play_anim(int(player.strike_act["anim"]),
		float(player.strike_at - player.strike_act["plant_tick"]) * SimConsts.DT + 0.25)


## Lets go of a queued strike: the ball was taken, or the body thrown.
static func cancel_windup(ctx: SimContext, player: SimPlayer) -> void:
	if player.strike_at < 0:
		return
	SimReceiving.cancelled(ctx, player)
	player.strike_at = -1
	player.strike_act = {}
	player.anim_plant_tick = -1
	player.anim_contact = Vector3.INF
	if player.commit_planted:
		player.commit_ticks = 0
		player.commit_planted = false
		player.plant_face = INF
		player.plant_turn = 0.0
	ctx.tallies.decision.tally_cancelled += 1


## A dead ball cancels every wind-up: nobody strikes a ball that has stopped.
static func cancel_all(ctx: SimContext) -> void:
	for p in ctx.players:
		cancel_windup(ctx, p)


## Cancels every open-play wind-up whose ball somebody else has touched since
## the plant: `tick_windups`' own `taken`, for the ticks it does not run (the
## ball in a keeper's hands, `SimDuel.resolve_contacts`).
static func cancel_taken(ctx: SimContext) -> void:
	for p in ctx.players:
		if p.strike_at < 0 or bool(p.strike_act.get("restart", false)):
			continue
		if ctx.ball.last_touch_tick >= int(p.strike_act.get("planted", 0)) \
				and ctx.ball.last_touch_player != p.id:
			cancel_windup(ctx, p)


## The strike goes: at the end of the wind-up, or rushed by a challenge that
## landed inside it, `rushed` being the share of the swing left unswung.
## `strike_at` and the act stay set through the strike so `SimTouch.apply`
## can read the swing; they are cleared after.
static func fire(ctx: SimContext, player: SimPlayer, rushed := 0.0) -> void:
	var act := player.strike_act
	player.rushed = clampf(rushed, 0.0, 1.0)
	if player.rushed > 0.0:
		ctx.tallies.decision.tally_rushed += 1
	var stood: bool = player.commit_planted and SimConsts.horizontal_length(player.vel) < STRIKE_CARRY
	if player.commit_planted:
		# The hips land where the price said; a rushed strike goes with the
		# hips the ticks got him.
		if player.plant_face != INF and player.rushed <= 0.0:
			player.facing = player.plant_face
		player.commit_ticks = 0
		player.commit_planted = false
		player.plant_face = INF
		player.plant_turn = 0.0
	if bool(act.get("restart", false)):
		SimSetPiece.release(ctx, player, act["c"])
	else:
		strike(ctx, player, act["c"])
	# The follow-through carries him: a hop through the ball along the hips
	# (`STRIKE_CARRY`), after the strike has read the body he struck with.
	if stood and not player.down:
		var carry := STRIKE_CARRY if int(act.get("anim", -1)) == SimConsts.Anim.KICK_HARD else STRIKE_CARRY * 0.5
		player.follow_through_vel = player.vel + player.heading_dir() * carry * (1.0 - player.rushed)
		player.follow_through_ticks = int(ceil(0.18 * SimConsts.TICK_HZ))
	player.strike_at = -1
	player.strike_act = {}
	player.rushed = 0.0


## Runs every queued strike: fires the one whose tick has come, cancels the
## one whose ball is gone. Called once a tick, in play from
## `SimDuel.resolve_contacts` and over a dead ball from `SimSetPiece.update`.
## True when a strike went this tick, so the caller leaves the struck ball
## alone until it has moved.
static func tick_windups(ctx: SimContext) -> bool:
	for p in ctx.players:
		if p.strike_at < 0:
			continue
		var restart := bool(p.strike_act.get("restart", false))
		# Thrown by something else -- a foul's fall, a duel's slide -- or the
		# ball touched by somebody else since he planted: a loose ball he was
		# first to is his until then. The plant's own commit ends on the
		# strike tick.
		var thrown: bool = p.down or (p.commit_ticks > 0 and not p.commit_planted)
		var taken: bool = ctx.ball.last_touch_tick >= int(p.strike_act.get("planted", 0)) \
			and ctx.ball.last_touch_player != p.id
		var lost: bool = not p.on_pitch or thrown or (not restart and taken)
		if not lost and not restart and turn_keeps_ball:
			_keep_ball_in_reach(ctx, p)
		if not lost and ctx.tick_index >= p.strike_at and not restart \
				and p.dist_to(ctx.ball.pos) > PLANT_REACH:
			lost = true
		if not lost and strike_in_reach and ctx.tick_index >= p.strike_at and not restart \
				and not in_strike_reach(p, ctx.ball.pos):
			lost = true
			ctx.tallies.decision.tally_out_of_reach += 1
		if lost:
			cancel_windup(ctx, p)
			continue
		if ctx.tick_index >= int(p.strike_act.get("plant_tick", 0)):
			_plant_anim(p)
		if ctx.tick_index >= p.strike_at:
			fire(ctx, p, 0.0)
			return true
	return false


## Plays the hold: a settling touch that leaves the ball where it is.
##
## The size is the whole of this function, and it used to be `space` 0.15, which
## is a 2.2 m knock. A hold is scored as the ball *not moving* -- `SimHoldOptions.add_hold`
## reads its gain and its loss at the player's own feet, and calls itself "safe
## but goes nowhere" -- and it was then executed as two metres of ground covered
## in a direction no candidate had been scored for. Measured on seed 7, three
## quarters of every carry touch in the match came out of here rather than out of
## the eight scored probes: 403 of 527, one every 0.47 s, 2.08 m at a time.
##
## Both halves of "he runs into people and off the side of the pitch" are that
## number. Nothing on this path asks what is in front of him, nothing asks where
## the touchline is, and nothing shortens the touch in the penalty area, because
## all three of those live in `SimCarryOptions.add_dribbles` and this is not `SimCarryOptions.add_dribbles`.
## Split by which path played them, the carries that went out of play near a line
## were *all* holds, and holds were three times as likely as a scored dribble to
## be knocked into a body four to fifteen metres up the lane -- which lost the
## ball inside two seconds about 45% of the time, against 15% for a clear one.
##
## So the hold is a hold: the smallest touch the engine has, which is what makes
## the scored option and the played one the same option again. Covering ground is
## `SimCarryOptions.add_dribbles`' job, it is offered on every decision, and it is priced.
## `close_control` is not consulted because it could not bite -- a hold is
## already shorter than the touch it would shorten to -- but `carry_room` is,
## because a metre played at a line the man is standing on is still a metre too
## far.
static func play_hold(ctx: SimContext, player: SimPlayer, uncontrolled: bool,
		recv_dir := Vector3.ZERO) -> void:
	if uncontrolled:
		# The direction the candidate was scored on (`receive_direction`), so
		# the spot the option priced is the spot the touch goes to.
		var chosen := recv_dir if recv_dir != Vector3.ZERO \
			else safe_direction(ctx, player, SimDecision.HOLD_AHEAD)
		SimReceive.first_touch(ctx, player, chosen)
		return
	var dir := safe_direction(ctx, player, SimDecision.HOLD_AHEAD)
	player.settling = true
	# A hold with a challenger on it is a shield: the body goes between the man
	# and the ball. The flag is what the duel reads, and what marks the touch so
	# the log can tell holding a man off from standing over the ball.
	if ctx.challenge_on(player) > SimCarryModel.SHIELD_ON:
		player.shielding = true
		ctx.tallies.decision.tally_shield += 1
	SimTouch.settle(ctx, player, dir, SimCarryModel.settle_room(ctx, player, dir, SimDecision.HOLD_AHEAD))


## Where to take a settling touch: forward if the way is clear and there is grass
## for it, out of the way of whoever is in it otherwise.
##
## Sheltering the ball is not allowed to cost ground, and that restriction is
## the whole of this function's difficulty. A hold is scored as keeping the ball
## where it is and then *executed* as a real touch, so whatever direction comes
## back here the ball actually travels along it -- a metre now, and two before
## `play_hold` made the touch the size the score assumed. Read literally, "away
## from the nearest man" points at one's own goal for as long as he is goal-side
## -- which, since the recovery run went in, is most of the time a carrier is
## under pressure. Ten holds in a row is then a twenty-metre retreat to one's own
## byline that no candidate was ever scored for and no decision was ever taken:
## measured on seed 1 it ran six seconds and 22 metres, with the man on his back
## the whole way.
##
## What is left once the retreating component is stripped out is the act the
## original was reaching for. The ball goes *across* the man rather than away
## from him -- side-on, out of his reach, conceding nothing behind. Dropping
## back with the ball is still available; it is available where it belongs, in
## the eight scored dribble probes and in a pass, both of which price the ground
## they give up.
## Public because `SimAerial` asks the same question of a ball taken down off the
## chest: he is not choosing between candidates, he is putting the ball somewhere
## he can still play it.
static func safe_direction(ctx: SimContext, player: SimPlayer, ahead: float) -> Vector3:
	var forward := SimConsts.horizontal(ctx.pitch.target_goal(player.team) - player.pos)
	if forward.length() < 0.1:
		return player.heading_dir()
	forward = forward.normalized()
	var blocker := _hold_obstacle(ctx, player, forward, ahead)
	if blocker == null and _hold_fits(ctx, player, forward, ahead):
		return forward
	if blocker != null:
		var away := SimConsts.horizontal(player.pos - blocker.pos)
		if away.length() >= 0.1:
			var dir := forward * 0.4 + away.normalized()
			dir -= forward * minf(dir.dot(forward), 0.0)
			if dir.length() > 0.2:
				dir = dir.normalized()
				if _hold_fits(ctx, player, dir, ahead):
					return dir
	# He is squarely between the carrier and the goal, so there is no forward
	# component of "away" left to keep -- or the way out is at a line. The ball
	# goes square, to whichever side has the pitch to take it: a hold that
	# shelters the ball into the touchline is a throw-in with extra steps.
	var square := Vector3(-forward.z, 0.0, forward.x)
	if ctx.pitch.run_room(player.pos, square, 1.0) < ctx.pitch.run_room(player.pos, -square, 1.0):
		square = -square
	return square


## Whether a settling touch this way has the grass to be played at all.
##
## The same question `SimCarryOptions.add_dribbles` asks of each of its eight probes, and the
## same gate: a direction with no room for even the smallest touch is not a
## direction the ball can go. Nothing on the hold path asked it, which is why
## every carry that went out of play beside a line was one -- the forward branch
## returned "at the goal" from two metres inside the byline and the touch was
## played with nothing to shorten it.
static func _hold_fits(ctx: SimContext, player: SimPlayer, dir: Vector3, ahead: float) -> bool:
	return SimCarryModel.settle_room(ctx, player, dir, ahead) >= SimTouch.DRIBBLE_AHEAD_FLOOR


## The man a settling touch has to be sheltered from: whoever is close enough to
## reach it, either standing over the carrier already or waiting down the line
## the ball is about to be played along.
##
## The second half is the new one. This used to be `nearest_opponent` inside four
## metres, full stop, and that is both too short and the wrong shape. Too short:
## `CHALLENGE_SIGHT` is 5.5 m, so a man the rest of the engine already considers
## an imminent challenge did not register here at all. Wrong shape: it is the
## nearest man in *any* direction, so a marker three metres behind the carrier
## moved the touch and a defender six metres dead in front of him did not.
## Measured, that is where the ball went -- 28% of holds were knocked into a body
## four to fifteen metres up the lane, and they lost it inside two seconds about
## 45% of the time.
##
## How far down the lane to look is not a constant, because the answer depends on
## how fast the man is going: the ball runs further from a moving carrier for the
## same touch, and `carry_travel` already says how much further. A standing
## player looks about five metres, a man at full pace about ten, from one rule
## rather than two. The floor is the old radius, which is the man on his back.
const HOLD_SHELTER := 4.0
## Half the width of the lane, a body and a step either side of the line the ball
## takes.
const HOLD_LANE := 3.0


static func _hold_obstacle(ctx: SimContext, player: SimPlayer, forward: Vector3, ahead: float) -> SimPlayer:
	var look := SimCarryModel.carry_travel(ctx, player, forward, ahead) + HOLD_SHELTER
	var best: SimPlayer = null
	var best_d := INF
	for j in ctx.opponent_ids(player.team):
		var o: SimPlayer = ctx.players[j]
		if not o.on_pitch:
			continue
		var to := SimConsts.horizontal(o.pos - player.pos)
		var d := to.length()
		if d >= best_d:
			continue
		if d < HOLD_SHELTER:
			best = o
			best_d = d
			continue
		var along := to.dot(forward)
		if along > 0.0 and along < look and absf(to.x * -forward.z + to.z * forward.x) < HOLD_LANE:
			best = o
			best_d = d
	return best


## True if `point` lies within `radius` of the segment from `a` to `b` -- or,
## given a `bow`, of the curled path over the same chord: offset by
## 4*bow*t*(1-t) at each station, positive toward the striker's left
## (`SimBallistics.curl_bow`'s sign). The station stays the chord projection,
## the same approximation `SimPassModel.cut_chance` accepts and says why.
static func near_segment(point: Vector3, a: Vector3, b: Vector3, radius: float, bow: float = 0.0) -> bool:
	var ab := SimConsts.horizontal(b - a)
	var length_sq: float = ab.length_squared()
	if length_sq < 1e-6:
		return SimConsts.horizontal_length(point - a) <= radius
	var t: float = clampf(SimConsts.horizontal(point - a).dot(ab) / length_sq, 0.0, 1.0)
	var at := a + ab * t
	if bow != 0.0:
		var dir := ab / sqrt(length_sq)
		at += Vector3(-dir.z, 0.0, dir.x) * (-4.0 * bow * t * (1.0 - t))
	return SimConsts.horizontal_length(point - at) <= radius


## The one-two, priced as one act: what the return behind the passer's marker
## is worth, if the side has the pattern and the geometry is the pattern's own
## (`SimPatterns._try_one_two`, which then runs it). `ONE_TWO_RETURN` is the
## share of it the return is expected to deliver, and `ONE_TWO_TIME` how long
## after the first ball the return lands, for the contest at that point.
##
## The return is a ball to a runner, and is worth what any ball to a runner is:
## the grass and the run he arrives on it with (`SimPassModel.arrival_gain`),
## here the passer's own, from where he stands through the point beyond his
## marker. Priced as the grass alone, the return two metres past the wall read
## below the ball to the wall's feet (0.017 against 0.043 in `wall-pass`), so
## the act was never worth more than its first half.
const ONE_TWO_RETURN := 0.6
const ONE_TWO_TIME := 1.6


## Where the last priced return was aimed (`one_two_gain`), for the wall's
## way out (`SimDecision.onward_loss`). Scratch, read straight after.
static var one_two_to := Vector3.INF


static func one_two_gain(ctx: SimContext, player: SimPlayer, mate: SimPlayer, tactics: SimTactics) -> float:
	if not tactics.has_pattern(SimPattern.Kind.ONE_TWO):
		return 0.0
	var dir := ctx.pitch.attack_dir(player.team)
	var gap := player.dist_to(mate.pos)
	if gap < 5.0 or gap > SimPatterns.ONE_TWO_MAX:
		return 0.0
	if (mate.pos.x - player.pos.x) * dir < 2.0:
		return 0.0
	var marker := ctx.nearest_opponent(player)
	if marker == null or marker.is_keeper or marker.dist_to(player.pos) > SimPatterns.ONE_TWO_MARKED:
		return 0.0
	var target := ctx.pitch.clamp_to_pitch(Vector3(player.pos.x + dir * SimPatterns.ONE_TWO_AHEAD, 0.0,
		player.pos.z + signf(player.pos.z - marker.pos.z) * 3.0), 1.5)
	one_two_to = target
	var back := ctx.value.control_at_time(ctx, target, player.team, ONE_TWO_TIME, -1)
	var worth := ctx.value.xt_at(player.team, target, ctx.pitch) \
		+ SimPassModel.arrival_gain(ctx, player.team, target, player.pos, player, ONE_TWO_TIME)
	return worth * back * ONE_TWO_RETURN


## The body's charge on a carry along `dir`: the hips' (`SimStrikeModel.facing_control`),
## or the run's when he is going that way already, whichever is kinder.
##
## A carry is several touches along the run, and the first is the only one the
## hips have to be turned for; the turn itself is charged as time by the legs.
## Charged on the hips alone, a winger going down the line with them half open
## to the goal paid 0.63 to 0.72 on every carry toward the byline and nothing on
## the one infield, which is the largest steer `tools/_byline_probe.gd` found
## (51). Moving under `CARRY_RUN_SPEED` he has no run to play along.
const CARRY_RUN_SPEED := 2.0


static func carry_facing(player: SimPlayer, dir: Vector3) -> float:
	var hips := SimStrikeModel.facing_control(player, dir)
	var run := SimConsts.horizontal(player.vel)
	if run.length() < CARRY_RUN_SPEED:
		return hips
	var along := clampf(run.normalized().dot(dir.normalized()), 0.0, 1.0)
	return maxf(hips, lerpf(hips, 1.0, along * along))
