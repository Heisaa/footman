class_name SimPassOptions
extends RefCounted
## The passes, crosses and pull-backs as candidates, and who is on the passer's list.


## A ball to feet is aimed a step off the marker, to the receiver's free side.
## The passer leads a run (`SimPassModel.lead_point`) and the receiver's first touch buys a
## better spot after it arrives; nothing put the ball itself on the safe side of
## a tight marker, so a marked man was served on the marker's toes. A stride, so
## it stays a ball to feet -- and it is priced from the shifted point, so
## `control_at_pass` and the lane see the same ball that gets struck.
const FREE_SIDE_STEP := 1.1
## How near the arrival point the marker has to be for the shift to be worth it.
const FREE_SIDE_RANGE := 4.5


## **45 to 55, 2026-08-23** (owner). The old ceiling was shorter than football's
## own long ball: a switch from one touchline to the other on a 68 m pitch is
## fifty-odd metres and a goalkeeper's kick is more, and `switch` measured what
## that costs -- the free man on the far side was 54 m away, so the ball the
## scenario is named for was never a candidate and the first decision of every
## trial was twelve carries and a hold. `SimStrikeModel.strike_range` still caps every
## ball by the man striking it, so this is a ceiling on the act and not a promise
## about anybody's leg.
const MAX_LOFTED_PASS := 55.0
## Experiment switch: a long lofted ball's success is the side having it after
## the drop, not the man it is aimed at controlling it. Priced as his control
## alone, a ball from the back to a forward on halfway read 0.00-0.01 and a
## side never went long; played anyway the man it was for won none of 58 and
## the next touch was ours 20-29% (`docs/PROPOSAL_HONEST_PRICES.md`, open
## item 3). With it, what he does not win is his side's by the race to the
## grass it comes down on, `SECOND_BALL_AFTER` after the drop, from
## `SECOND_BALL_FROM` up. In matches long lofted balls went 2 -> 20 over five
## half-hours, about half of them ours at the next touch, and the ground the
## side on the ball gained in six seconds fell 2 m (`branch`, t -2.2). On since
## 2026-10-25; false is the engine before it.
static var second_ball := true
## Experiment switch: the clipped ball over a man is offered from
## `SHORT_LOFT_FROM`, not only past `SimDecision.LOFTED_FROM` (or into the
## box). Real moments put in the engine (`tools/_real_moments.gd`,
## `docs/reference/real_moments.md`): half of the professionals' completed
## balls in the air were under 19 m and a quarter under 10, and the engine
## had none of them on its list -- every ball under 24 m went along the
## grass. Off: offered, the clipped ball was chosen and lost -- `switch` lost
## 42% -> 62% of 40, lofted passes lost 4 -> 11. True is the change.
static var short_loft := false
const SHORT_LOFT_FROM := 10.0
const SECOND_BALL_FROM := 30.0
const SECOND_BALL_AFTER := 0.6


## How much more of the lane the bent ball must survive before the driven
## candidate becomes the curled one. `OPENING_MIN`'s shape and reason: below
## this it is the same option and the bend is theatre.
const CURL_MIN := 0.05


## The floor on the length prior for a pass whose value is the receiver's shot.
const SHOT_PASS_LENGTH := 0.8


## Probability a ground pass reaches its target: the receiving side must win the
## arrival point, and nobody may cut the line off on the way.
## How much earlier than the ball a receiver has to reach the point for the pass
## to be priced as one to feet. A stride: enough to have stopped and turned.
const THERE_FIRST_MARGIN := 0.35


## The layoff: the redirect share below which a first-time ball to a man facing
## play is preferred. The bias is the give-and-go's argument: a bounce to the man
## who can see the pitch is a ball whose decision was made before it arrived.
const LAYOFF_SHARE := 0.45
const LAYOFF_BIAS := 1.35


## What a pass to a man the passer can see is offside keeps of its success.
## Not zero: the whistle is only certain if the flagged man plays the ball, and
## a passer under pressure will still chance it.
const OFFSIDE_DISCOUNT := 0.12


## How far short of the last defender a ball can still be aimed and count as one
## played in behind. A metre, because the line is not a wall: a ball rolled into
## the channel level with the last man is played in behind by anybody's eye, and
## the defender is turning while the runner is not.
const BEHIND_BREAK := 1.0


## The stride of slack past which the runner is judged to beat the ball to its
## aim, and the strike stops being slowed for his chase.
const BEHIND_EARLY := 3.0


## What a pass into the box keeps of the receiver's own shot: he still has to
## take it and hit it. See the square-ball note in `SimPassOptions.add_passes`.
const SQUARE_CONVERT := 0.6
## Experiment switch: the shot a ball into the box buys priced when the ball
## gets there. Off, the receiver's shot is priced as if struck now, from the
## ball's point, with the defence where it stands at the decision, so a ball
## across the face reads the open goal it will not find (the cap, 0.92) and a
## square ball priced 0.15 to arrive took the whole softmax in the `block` row.
## On, it is priced after the wind-up and the flight, as the carry toward a
## shot is (`SimCarryOptions.carry_shot_gain`). It lost the cut-back while
## the cut-back's pass was priced at its point and not where it is met
## (`SimPassModel.space_met`); with that, `cross-byline` cuts it back in 98%
## of 40 trials. The keeper moves only once it is struck, and to his station
## rather than narrowed (`expected_goals`' `keeper_run`). On since
## 2026-10-23; false is the shot struck now.
static var shot_when_met := true


## What a ball into the box is worth as the shot its man takes on it: struck
## now from its point, or (`shot_when_met`) when and where he meets it.
static func _shot_on_arrival(ctx: SimContext, player: SimPlayer, mate: SimPlayer, from: Vector3,
		to: Vector3, travel: float, windup: float, first_time: bool) -> float:
	if not shot_when_met:
		return SimShotOptions.goals_at_best(ctx, mate, to, first_time, 0.0, travel)
	var met := SimPassModel.meeting(ctx, from, to, travel, windup, mate)
	var at := Vector3(met.x, to.y, met.z)
	return SimShotOptions.goals_at_best(ctx, mate, at, first_time, met.w, maxf(met.w - windup, 0.0))


## The share of the last lofted ball priced that gets through its flight:
## its `rising` part, as `SimPassModel.lofted_success` noted it.
static func _through_flight() -> float:
	if SimDecision._parts.size() != SimDecision.PARTS:
		return 1.0
	return SimDecision._parts[SimDecision.PART_LANE]


## A lofted ball's success with the race for the drop:
## of the ball that gets through its flight, what is not his is his side's by
## `after`.
static func _with_second_ball(success: float, through: float, after: float) -> float:
	if through <= 1e-4:
		return success
	var core := clampf(success / through, 0.0, 1.0)
	return through * (core + (1.0 - core) * after)


## How long the ball struck after taking an arriving one down waits, for
## its price.
static func _set_wait(player: SimPlayer, windup: float) -> float:
	return player.touch_cooldown_length() + windup


static func add_passes(ctx: SimContext, player: SimPlayer, uncontrolled: bool, regain: float) -> void:
	var tactics := ctx.tactics(player.team)
	# Straight after a regain the simple ball is worth more than it looks. Only
	# the ground pass is lifted: securing possession means finding a man, not
	# hitting the same forty-metre ball you would have looked for in settled
	# play, so the through ball and the lofted pass keep their standing prices.
	# One reading of the counter for both halves of it, rather than the same
	# function called twice a few lines apart.
	var on := SimPossessionValue.break_on(ctx, player, regain)
	var secure: float = lerpf(1.0, 1.7, regain * (1.0 - on))
	var brk: float = lerpf(1.0, SimPossessionValue.BREAK_BIAS, on)
	ctx.tallies.decision.note_break(on, SimPossessionValue.turnover_exposure(ctx, SimConsts.other_team(player.team)), secure, regain)
	var from := ctx.ball.pos
	var attack_dir := ctx.pitch.attack_dir(player.team)
	SimHoldOptions.set_worth = 0.0
	ctx.tallies.decision.open_behind_gates(ctx, player)

	for mate_id in shortlist(ctx, player, from):
		var mate := ctx.players[mate_id]
		var believed := SimPerception.believed_pos(ctx, player, mate)
		# A man stood beyond the line is seen before he is priced. Only the
		# through ball used to ask, so a striker holding the shoulder a stride
		# too far got the ball to feet at full confidence and the flag went up
		# when he took it. Judged off the passer's picture of him, so a line
		# that stepped up since he last looked is still a mistake he can make.
		var flagged := SimReferee.would_be_offside(ctx, player.team, believed)
		var raw_distance := SimConsts.horizontal_length(believed - from)
		# How long a ball he can hit this way at all. A pass played across or
		# behind the body is not a shorter version of the same pass, it is a
		# different act with a fraction of the range -- see `SimStrikeModel.strike_scale`,
		# which `ground_pass` and `lofted_pass` clamp the struck ball to. Gating the
		# candidate on the same number is what stops the engine scoring a
		# forty-metre diagonal off a man's back foot, choosing it, and then playing
		# a fifteen-metre one. The way to the long ball is to turn and hit it.
		var ground_wind := SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, raw_distance, 0.0, uncontrolled)
		var air_wind := SimTouch.windup_for(SimTelemetry.Touch.LOFTED_PASS, raw_distance, 0.0, uncontrolled)
		if not uncontrolled:
			ground_wind = SimExecution.plant_wait(ctx, player, from, believed, ground_wind,
				SimExecution.lay_off_arc_for(raw_distance))
			air_wind = SimExecution.plant_wait(ctx, player, from, believed, air_wind)
		var ground_reach := SimStrikeModel.strike_range(player, believed - from, SimDecision.MAX_GROUND_PASS, ground_wind)
		var air_reach := SimStrikeModel.strike_range(player, believed - from, MAX_LOFTED_PASS, air_wind)
		# On a ball still arriving, the reach once he has taken it down and
		# wound up (`SimStrikeModel.swing_reach`): a ball inside it and past the
		# first-time reach is what taking it down buys, and only the take-down
		# is worth it (`_after_touch_only`). The wind-up's turn only: the touch
		# goes where the receive sends him, and in matches it left his hips
		# 90-150 degrees off the long ball as often as it turned them to it.
		var ground_after := ground_reach
		var air_after := air_reach
		if uncontrolled and SimStrikeModel.swing_reach:
			var g_set_w := SimExecution.plant_wait(ctx, player, from, believed,
				SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, raw_distance, 0.0, false),
				SimExecution.lay_off_arc_for(raw_distance))
			var a_set_w := SimExecution.plant_wait(ctx, player, from, believed,
				SimTouch.windup_for(SimTelemetry.Touch.LOFTED_PASS, raw_distance, 0.0, false))
			ground_after = SimStrikeModel.strike_range(player, believed - from, SimDecision.MAX_GROUND_PASS, g_set_w)
			air_after = SimStrikeModel.strike_range(player, believed - from, MAX_LOFTED_PASS, a_set_w)

		# A ball he cannot hit only because of where his body points is not
		# refused, it is deferred: the setting touch is the act that buys it.
		# Remember the best of them for `SimHoldOptions.add_set_touch`.
		if (raw_distance > ground_reach and raw_distance <= SimDecision.MAX_GROUND_PASS) \
				or (raw_distance > air_reach and raw_distance <= MAX_LOFTED_PASS):
			var deferred := ctx.value.xt_at(player.team, believed, ctx.pitch)
			# The ball itself, struck once he is set: on the grass to the
			# ground pass's length, in the air past it.
			var settled := SimHoldOptions.SET_SECONDS
			if raw_distance <= SimDecision.MAX_GROUND_PASS:
				var d_pace := SimPassModel.arrival_pace(ctx, raw_distance, player.team)
				var d_travel := ctx.ballistics.ground_travel_time(raw_distance,
					ctx.ballistics.ground_pass_speed(raw_distance, d_pace, ctx.env), ctx.env)
				deferred *= SimPassModel.pass_success(ctx, player, from, believed, d_travel, mate,
					false, false, 0.0, settled)
			else:
				deferred *= SimPassModel.lofted_success(ctx, player, believed,
					SimStrikeModel.lofted_flight(raw_distance), mate, SimDecision.Action.LOFTED_PASS, settled)
			if deferred > SimHoldOptions.set_worth:
				SimHoldOptions.set_worth = deferred
				SimHoldOptions.set_point = believed

		# --- Ground pass to feet -------------------------------------------
		var listed := SimDecision.candidates.size()
		var ground_out_of_reach := raw_distance > ground_reach
		if raw_distance <= ground_after:
			var pace := SimPassModel.arrival_pace(ctx, raw_distance, player.team)
			var travel := ctx.ballistics.ground_travel_time(
				raw_distance, ctx.ballistics.ground_pass_speed(raw_distance, pace, ctx.env), ctx.env)
			# The wind-up before the strike: the ball is struck that much
			# later, so the receiver is led by it and the lane charges it.
			var windup := SimExecution.plant_wait(ctx, player, from, believed,
				SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, raw_distance, 0.0, uncontrolled),
				SimExecution.lay_off_arc_for(raw_distance))
			var lead := SimPassModel.keep_in_play(ctx, SimPassModel.lead_point(ctx, mate, believed,
				travel + windup, false, player, windup))
			# A ground pass does not go in behind. `SimPassModel.lead_point` follows a
			# committed run wherever it goes, and a run in behind took the
			# ordinary pass past the line with it: the same ball as the through
			# ball beside it, struck at pass-to-feet weight -- the slow ball
			# into the channel with no chance of beating anyone (owner,
			# 2026-09-01), and the safer-priced twin that kept the real one
			# from ever scoring best. The ball in behind is the through ball's
			# act, and the loft's over the top; this one stops at the line.
			# But never behind where he already stands: a man level with or
			# beyond the line still takes a ball to his feet -- the first cut
			# clamped those back behind him and aimed passes at nobody. Only
			# the *lead* in behind is the through ball's.
			var behind_line := SimReferee.believed_offside_line(ctx, player) * attack_dir
			var lead_stop: float = maxf(behind_line - BEHIND_BREAK, believed.x * attack_dir)
			if lead.x * attack_dir > lead_stop:
				lead.x = lead_stop * attack_dir
				lead = SimPassModel.keep_in_play(ctx, lead)
			# Aiming ahead of a man lengthens the pass, so the flight time it was
			# aimed with is not the flight time it has. One correction is enough,
			# and without it a ball played into a run is judged against a shorter
			# journey than it makes -- which makes the runner look late for a ball
			# that would have reached him.
			var lead_distance := SimConsts.horizontal_length(lead - from)
			var lead_reach := SimStrikeModel.strike_range(player, lead - from, SimDecision.MAX_GROUND_PASS, windup)
			if lead_distance > lead_reach:
				ground_out_of_reach = true
			travel = ctx.ballistics.ground_travel_time(
				lead_distance, ctx.ballistics.ground_pass_speed(lead_distance, pace, ctx.env), ctx.env)
			# A ball put where a man is going is a ball into space, and arrival
			# there is a race rather than a delivery to a stationary target.
			# A ball put where a man is going is a ball into space -- unless he is
			# going to be standing there before it lands. Then it is a ball to
			# feet that happens to be aimed a few metres off him, and the contest
			# at the end is the one `AIMED_STEP_IN` prices: whoever else reaches
			# the spot has to take it off a man already on it. Priced as a race,
			# the arrival floor levelled him with any defender who could get
			# there by the time the ball did, and a full-back seven metres from
			# the touchline with his marker seven metres off read `space` 0.46.
			# `./run.sh control` row C is the same finding from the bench side:
			# a sprinting receiver at 0.39 to 0.73 while 88 to 100% arrived.
			var run_gap := SimConsts.horizontal_length(lead - believed)
			var there_first: bool = SimValueField.time_to_arrive(mate, lead, mate.reaction) \
				+ THERE_FIRST_MARGIN < travel + windup
			var into_space := run_gap > 2.0 and not there_first
			# The ball to feet, aimed off the marker: a step to the free side.
			if not into_space:
				var marker := ctx.nearest_to(lead, SimConsts.other_team(player.team))
				if marker != null and not marker.is_keeper and marker.dist_to(lead) < FREE_SIDE_RANGE:
					var free := SimConsts.horizontal(lead - SimPerception.believed_pos(ctx, player, marker))
					if free.length_squared() > 1e-6:
						lead = SimPassModel.keep_in_play(ctx, lead + free.normalized() * FREE_SIDE_STEP)
						lead_distance = SimConsts.horizontal_length(lead - from)
						travel = ctx.ballistics.ground_travel_time(
							lead_distance, ctx.ballistics.ground_pass_speed(lead_distance, pace, ctx.env), ctx.env)
			# Struck first-time, the ball is priced with the aim error the strike
			# will have (`SimTouch.first_time_aim`): the more the moving ball has
			# to be turned, the wider it goes, and the lane and the landing are
			# averaged over that. Nothing else is charged -- a flat cut for
			# playing it first time took a third to two thirds off balls that
			# arrived as often as controlled ones, and left the ball back to
			# its sender the cheapest on the list.
			var aim := SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), lead - from) if uncontrolled else 1.0
			# And the same ball struck once he has it under control, which is
			# what taking it down defers to (`SimDecision.hold_score`): no
			# first-time error, the full wind-up. Priced first so the parts the
			# debug overlay reads are the first-time ball's.
			var set_success := 0.0
			if uncontrolled:
				set_success = SimPassModel.pass_success(ctx, player, from, lead, travel, mate, into_space,
					false, 0.0, _set_wait(player,
						SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, raw_distance, 0.0, false)))
			var set_parts := _set_parts(uncontrolled)
			var success := SimPassModel.pass_success(ctx, player, from, lead, travel, mate, into_space,
				false, 0.0, windup, true, aim)
			var sp_dbg := SimPassModel.debug_space.duplicate() if SimDecisionTally.calib_logging else PackedFloat32Array()
			if flagged:
				success *= OFFSIDE_DISCOUNT
				set_success *= OFFSIDE_DISCOUNT
			# The layoff is worth preferring only when the man it goes to is
			# facing play; to a man with his own back to it, it has just moved
			# the problem.
			var layoff := 1.0
			if uncontrolled and SimTouch.redirect_share(SimTouch.first_time_incoming(ctx, player), lead - from) < LAYOFF_SHARE \
					and mate.heading_dir().x * attack_dir > 0.1:
				layoff = LAYOFF_BIAS
			var xt := ctx.value.xt_at(player.team, lead, ctx.pitch)
			var focus := tactics.focus_at(lead.z, ctx.pitch)
			var gain := xt * focus
			var arrival := SimPassModel.arrival_gain(ctx, player.team, lead, believed, mate, travel)
			gain += arrival
			# The square ball across the face, and the cutback. A pass to a man
			# in the box is worth what *his* shot is, and the map cannot say so:
			# expected threat prices the grass, and the grass beside an open goal
			# reads much like the grass beside a defended one. Only asked inside
			# the area, where the difference is the whole answer to the keeper's
			# one-on-one. (Folds into `gain` before the factors are noted, so the
			# chain's focus column is approximate for these rare candidates.)
			var for_a_shot := false
			var square_xg := -1.0
			if ctx.pitch.in_opponent_penalty_area(player.team, lead):
				square_xg = _shot_on_arrival(ctx, player, mate, from, lead, travel, windup, false)
				var square: float = square_xg * SQUARE_CONVERT
				for_a_shot = square > gain
				gain = maxf(gain, square)
			# The wall pass: a ball into a man ahead, with the passer's marker on
			# him, is worth the return behind the marker as well as the ball to
			# feet -- the one-two is one act, and priced as its first half the
			# ball into the wall lost to a carry every time (`wall-pass`).
			var one_two := SimExecution.one_two_gain(ctx, player, mate, tactics)
			var for_the_return := one_two > gain
			gain = maxf(gain, one_two)
			var length_bias := SimPassModel.plan_length(raw_distance, tactics.length_tax()) \
				* SimTempo.length_scale(ctx, player.team, raw_distance)
			# The prior is football's pass-length distribution, which is about
			# circulation. A ball played for the shot -- the square ball, the
			# cut-back from the byline -- is priced by the shot it buys, and at
			# 0.27 for thirteen metres the cut-back lost to a one-metre carry
			# every time the winger reached the line (51). The ball into the
			# wall is priced by the return it buys, and at 0.27 for ten metres
			# lost to a one-metre carry the same way (`wall-pass`).
			if for_a_shot or for_the_return:
				length_bias = maxf(length_bias, SHOT_PASS_LENGTH)
			var call := SimPassModel.call_bias(ctx, mate)
			var give_go := SimPassModel.give_and_go_bias(ctx, player, mate_id)
			# A pattern's nudge on the ball to the man it sent: the one-two's
			# return and the ball round the outside to the overlap are both on
			# the floor, and only the lofted ball carried it.
			var pattern := SimPatterns.pass_bias(ctx, player, mate_id, lead)
			var touch := SimPassModel.receiver_touch(ctx, player, mate, lead, travel + windup,
				SimPassModel.meeting_pace(mate, pace, into_space))
			SimDecision.note_factor(SimAblation.F_FOCUS, gain - arrival - xt)
			SimDecision.note_factor(SimAblation.F_ARRIVAL, arrival)
			SimDecision.note_factor(SimAblation.F_RETENTION, tactics.retention_bias())
			SimDecision.note_factor(SimAblation.F_LENGTH, length_bias)
			SimDecision.note_factor(SimAblation.F_SECURE, secure)
			SimDecision.note_factor(SimAblation.F_CALL, call)
			SimDecision.note_factor(SimAblation.F_GIVE_GO, give_go)
			SimDecision.note_factor(SimAblation.F_PATTERN, pattern)
			SimDecision.note_factor(SimAblation.F_TOUCH, touch)
			SimDecision.candidates.append({
				"action": SimDecision.Action.GROUND_PASS,
				"target": mate_id,
				"point": lead,
				"end": lead,
				"into_space": into_space,
				"first_time": uncontrolled,
				# The shot it buys on arrival, before `SQUARE_CONVERT`; -1 outside the area.
				"square_xg": square_xg,
				"success": success,
				# Read where the ball is going and nowhere else. The floor that
				# used to be here -- worth at least 85% of the grass it left --
				# handed the ball played backwards the value of the position it
				# was giving up, which is the option this whole section exists to
				# price honestly.
				"gain": gain,
				"loss": ctx.value.xt_at(SimConsts.other_team(player.team), lead, ctx.pitch),
				"pace": pace,
				# Football's pass-length distribution is heavily short. Without
				# this the engine plays a Hollywood ball every time.
				"bias": tactics.retention_bias() * length_bias * secure * call * give_go * touch * layoff
					* pattern,
			})
			if uncontrolled:
				# Controlled, it is no longer a layoff.
				SimDecision.candidates[-1]["set_success"] = set_success
				_keep_set_parts(SimDecision.candidates[-1], set_parts)
				SimDecision.candidates[-1]["set_bias"] = float(SimDecision.candidates[-1]["bias"]) / layoff
			if SimDecisionTally.calib_logging:
				SimDecision.candidates[-1]["sp_dbg"] = sp_dbg
			if for_the_return:
				SimDecision.candidates[-1]["return_to"] = SimExecution.one_two_to
			SimDecision.keep_parts()
			SimDecision.keep_factors()

			# --- The same ball, driven -------------------------------------
			#
			# Offered beside the roller, never instead of it: a footballer chooses
			# between the two and the softmax is where that choice belongs. Only
			# once the ball is long enough to leave the floor at all
			# (`SimBallistics.DRIVE_FROM`), because below that they are the same
			# strike and the engine would be offering one act twice.
			if raw_distance >= SimBallistics.DRIVE_FROM:
				var d_pace: float = minf(pace * SimDecision.DRIVEN_PACE, 12.0)
				var d_speed := ctx.ballistics.ground_pass_speed(lead_distance, d_pace, ctx.env)
				var d_travel := ctx.ballistics.ground_travel_time(lead_distance, d_speed, ctx.env)
				var d_windup := SimExecution.plant_wait(ctx, player, from, lead,
					SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, lead_distance, 1.0, uncontrolled))
				var can_drive := SimStrikeModel.swing_share(player, SimStrikeModel.faced_line(player, lead - from, d_windup)) > 0.0 \
					and lead_distance <= SimStrikeModel.strike_range(player, lead - from, SimDecision.MAX_GROUND_PASS, d_windup)
				if not can_drive:
					pass
				else:
					# The bend. Every driven ball carries its foot's bend as shape
					# (`SimTouch.pass_shape_curl`), so the plain driven candidate is
					# priced on that bowed path and not on the chord -- the ball the
					# model sees is the ball that is struck. The *meant* bend is a
					# variant *inside* the same candidate, never a third one beside
					# it -- the cross's whipped-and-fitted precedent; a
					# near-duplicate reads to the softmax as evidence for the act.
					# The foot picks the side (`curl_for`'s sign, off the same
					# comparison the strike is charged by), so what is chosen here
					# is whether, never which way. Offered only when the lifted,
					# whipped ball's lane is a real improvement on the shape's,
					# priced against the path the ball actually takes.
					var lane_tail: float = SimPassModel.LANE_TAIL if into_space else SimPassModel.FEET_TAIL
					var bend := _bend(ctx, player, from, lead, d_speed, d_travel, lane_tail)
					var curl: float = bend["curl"]
					var bow: float = bend["bow"]
					var trivela: bool = bend["trivela"]
					var d_set := 0.0
					if uncontrolled:
						d_set = SimPassModel.pass_success(ctx, player, from, lead, d_travel, mate,
							into_space, true, bow, _set_wait(player,
								SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, lead_distance, 1.0, false)))
					var d_parts := _set_parts(uncontrolled)
					var d_success := SimPassModel.pass_success(ctx, player, from, lead, d_travel, mate,
						into_space, true, bow, d_windup, true, aim)
					if trivela:
						d_success *= SimDecision.TRIVELA_CONTROL
						d_set *= SimDecision.TRIVELA_CONTROL
					if flagged:
						d_success *= OFFSIDE_DISCOUNT
						d_set *= OFFSIDE_DISCOUNT
					var d_arrival := SimPassModel.arrival_gain(ctx, player.team, lead, believed, mate, d_travel)
					var d_gain: float = xt * focus + d_arrival
					if ctx.pitch.in_opponent_penalty_area(player.team, lead):
						var d_xg := _shot_on_arrival(ctx, player, mate, from, lead, d_travel, d_windup, false)
						d_gain = maxf(d_gain, d_xg * SQUARE_CONVERT)
					d_gain = maxf(d_gain, one_two)
					SimDecision.note_factor(SimAblation.F_FOCUS, d_gain - d_arrival - xt)
					SimDecision.note_factor(SimAblation.F_ARRIVAL, d_arrival)
					SimDecision.note_factor(SimAblation.F_RETENTION, tactics.retention_bias())
					SimDecision.note_factor(SimAblation.F_LENGTH, length_bias)
					SimDecision.note_factor(SimAblation.F_SECURE, secure)
					SimDecision.note_factor(SimAblation.F_CALL, call)
					var d_touch := SimPassModel.receiver_touch(ctx, player, mate, lead, d_travel + d_windup,
						SimPassModel.meeting_pace(mate, d_pace, into_space))
					SimDecision.note_factor(SimAblation.F_TOUCH, d_touch)
					var driven_ball := {
						"action": SimDecision.Action.GROUND_PASS,
						"target": mate_id,
						"point": lead,
						"end": lead,
						"into_space": into_space,
						"first_time": uncontrolled,
						"success": d_success,
						"gain": d_gain,
						"loss": ctx.value.xt_at(SimConsts.other_team(player.team), lead, ctx.pitch),
						"pace": d_pace,
						"driven": true,
						# The receiver pays for it: a ball arriving at that pace is a
						# harder first touch, and `receiver_touch` prices it at the
						# pace it arrives.
						"bias": tactics.retention_bias() * length_bias * secure * call
							* give_go * d_touch * layoff * pattern,
					}
					if curl != 0.0:
						driven_ball["curl"] = curl
						if trivela:
							driven_ball["trivela"] = true
					if uncontrolled:
						driven_ball["set_success"] = d_set
						_keep_set_parts(driven_ball, d_parts)
						driven_ball["set_bias"] = float(driven_ball["bias"]) / layoff
					if one_two > 0.0 and d_gain <= one_two:
						driven_ball["return_to"] = SimExecution.one_two_to
					SimDecision.candidates.append(driven_ball)
					SimDecision.keep_parts()
					SimDecision.keep_factors()

		if ground_out_of_reach:
			if uncontrolled:
				_after_touch_only(listed, true)
			else:
				SimDecision.candidates.resize(listed)

		# --- Through ball in behind ----------------------------------------
		# Only worth considering for someone actually running in behind. A
		# through ball to a stationary midfielder is just a bad pass.
		var running_on: float = mate.vel.x * attack_dir
		# Role is the wrong test on its own, and it was the reason a through ball
		# was generated and then never chosen: it asks who is *usually* the man in
		# behind rather than who is going right now. A midfielder timing a run
		# past the last defender is exactly the pass this candidate is for, and
		# `making_run` is the movement layer saying so.
		var runner := SimRole.is_attacking(mate.role) or mate.making_run
		# The one-two's runner and the man he goes past, when the return is his.
		var one_two_to := SimPatterns.one_two_run(ctx, mate_id, player.id)
		var overlap_to := SimPatterns.overlap_run(ctx, player, mate_id)
		if overlap_to.is_finite():
			runner = true
		var one_two_marker: SimPlayer = null
		if not is_inf(one_two_to.x):
			runner = true
			one_two_marker = ctx.nearest_opponent(mate)
		# Each gate named once and read twice: by the candidate below, and by the
		# tally that says which of them refuses a man who is making the run.
		var near_enough := raw_distance < 45.0
		# And the velocity test is the same proxy the role test was, one gate along.
		# It asks whether he is *already* sprinting, and a man who has just set off
		# is not: he is a stride into a run he has committed to for the next three
		# and a half seconds, which is exactly the moment the ball wants playing.
		# Measured over two seeds, a fifth of all runs past the last defender were
		# refused a candidate here while the run was under way — the ball can only
		# be offered once he is at speed, by which time he is past the line and it
		# has to beat him to a spot he is already arriving at.
		#
		# So the committed run answers for itself and the velocity stays as the
		# test for everybody else: a striker drifting onto the shoulder without an
		# intent is still a man worth playing in behind.
		# And the same argument once more, for every other committed run.
		#
		# `is_running_in_behind` answers for one intent. A man committed to a run
		# into the box, or a man a pattern has sent, is equally a man who is going
		# somewhere forward — and equally likely to be a stride into it with a
		# velocity that has not caught up. `moving_on` refused 45% of every man
		# ahead of the ball, the largest single gate in front of the ball in
		# behind, and it was reading the one thing that lags what he has decided.
		#
		# `destination_for` is the layer saying where he is going, and since it
		# reads `movement_override` it answers for the pattern runner too. Forward
		# of him by three metres is the test, so a man drifting square or checking
		# back is still refused, which is what the gate is for.
		var going_to := SimOffBall.destination_for(ctx, mate)
		var committed_on := not is_inf(going_to.x) \
			and (going_to.x - mate.pos.x) * attack_dir > 3.0
		var moving_on := running_on > 1.2 or committed_on \
			or SimOffBall.is_running_in_behind(ctx, mate)
		ctx.tallies.decision.note_behind_gate(mate_id, SimDecisionTally.BEHIND_FAR if not near_enough
			else SimDecisionTally.BEHIND_STILL if not moving_on
			else SimDecisionTally.BEHIND_ROLE if not runner
			else SimDecisionTally.BEHIND_REACH)
		if not mate.is_keeper and near_enough and moving_on and runner:
			# Where he is going, and a projection down the pitch only as the guess
			# made in its absence. Aiming at the guess is how a through ball gets
			# played to a yard the runner was never heading for.
			var going := SimOffBall.destination_for(ctx, mate)
			if not is_inf(one_two_to.x):
				going = one_two_to
			elif overlap_to.is_finite():
				going = overlap_to
			elif not SimOffBall.is_running_in_behind(ctx, mate) or is_inf(going.x):
				going = believed + mate.vel * 0.4 \
					+ Vector3(attack_dir, 0.0, 0.0) * lerpf(7.0, 16.0, tactics.directness)
			var target := SimPassModel.behind_aim(ctx, player, mate, from, believed, going, tactics,
				uncontrolled)
			# A ball in behind has to go in behind somebody, and nothing here ever
			# asked. The gates in front of this are all about the receiver -- is he
			# a runner, is he moving, is he close enough -- and none of them looks
			# at the defence he is supposed to be running past, so the candidate
			# fired for any attacking man drifting forward in midfield. A through
			# ball to a man who is not going beyond anyone is a forward pass, which
			# the ground pass beside it already offers, at a weight suited to feet
			# and priced as the safer ball it is. That is most of why one pass in
			# seven in the match was a through ball.
			#
			# The line is the one the *passer* believes in, so playing a man in
			# against a line that has stepped up since he last looked is a mistake
			# he is allowed to make -- the same belief `would_be_offside` is judged
			# against a few lines below.
			var line := SimReferee.believed_offside_line(ctx, player) * attack_dir
			# The outside ball goes past the winger's man. It needn't beat
			# the centre-backs as well.
			if overlap_to.is_finite() and (target.z - from.z) * signf(overlap_to.z) > 0.0:
				line = from.x * attack_dir + BEHIND_BREAK
			if one_two_marker != null:
				# Behind his marker, and not behind the wall: a ball back is a
				# layoff to a man who has not gone, not the return.
				line = maxf(SimPerception.believed_pos(ctx, player, one_two_marker).x * attack_dir,
					from.x * attack_dir + BEHIND_BREAK)
			var t_distance := SimConsts.horizontal_length(target - from)
			var t_reach_w := SimTouch.windup_for(SimTelemetry.Touch.THROUGH_BALL, t_distance, 0.0, uncontrolled)
			if not uncontrolled:
				t_reach_w = SimExecution.plant_wait(ctx, player, from, target, t_reach_w)
			if target.x * attack_dir < line - BEHIND_BREAK:
				ctx.tallies.decision.note_behind_gate(mate_id, SimDecisionTally.BEHIND_SHORT)
			elif t_distance <= 4.0 or t_distance > SimStrikeModel.strike_range(player, target - from, SimDecision.MAX_GROUND_PASS + 6.0, t_reach_w):
				# Refused on range, and the distance is filed: the lofted ball
				# over the top serves 24-55 m, so a refusal inside that band is
				# a man another act can still reach.
				ctx.tallies.decision.behind_reach_sum += t_distance
				ctx.tallies.decision.behind_reach_n += 1
			else:
				ctx.tallies.decision.note_behind_gate(mate_id, SimDecisionTally.BEHIND_OFFERED)
				var t_pace := SimPassModel.behind_pace(ctx, t_distance, mate)
				var t_speed := ctx.ballistics.ground_pass_speed(t_distance, t_pace, ctx.env)
				var t_travel := ctx.ballistics.ground_travel_time(t_distance, t_speed, ctx.env)
				var t_windup := SimExecution.plant_wait(ctx, player, from, target,
					SimTouch.windup_for(SimTelemetry.Touch.THROUGH_BALL, t_distance, 0.0, uncontrolled))
				# A ball the runner beats to the spot is not a ball he chases.
				# `SimPassModel.BEHIND_ARRIVE` slows the strike so a chasing man can close on
				# it, and on an aim clamped inside the meeting point that
				# slowness is the ball that crawls into his back (owner,
				# 2026-09-01). When he is there first by a stride it is struck
				# as a pass to feet at the spot instead.
				var t_early := SimValueField.reach_in(mate, target - believed, t_travel + t_windup) \
						- SimConsts.horizontal_length(target - believed) > BEHIND_EARLY
				if t_early:
					# Firm, not fired: capped at the runner's own top speed. The
					# uncapped arrival read 11-12 m/s and the owner called it
					# way too hard in the same breath as the slow ones.
					t_pace = minf(SimPassModel.arrival_pace(ctx, t_distance, player.team), mate.max_speed())
					t_speed = ctx.ballistics.ground_pass_speed(t_distance, t_pace, ctx.env)
					t_travel = ctx.ballistics.ground_travel_time(t_distance, t_speed, ctx.env)
				# The runner beating everyone there is the whole question, and it
				# is asked once. Asking it twice -- once statically and once in
				# time -- squared a term that is small for every ball worth
				# playing in behind, and no through ball was ever chosen in a
				# match: 274 of them generated on one ten-minute seed, the best
				# at a 0.39 chance of arriving, and not one selected.
				# Bent round the man covering the run, when the ball is hit
				# hard enough to leave the grass: the driven ball's own bend.
				var t_bend := _bend(ctx, player, from, target, t_speed, t_travel,
					SimPassModel.LANE_TAIL)
				var t_bow: float = float(t_bend["bow"]) if float(t_bend["curl"]) != 0.0 else 0.0
				# Struck to his feet, he meets it as a ball to feet, and it is priced as one.
				var t_space := not t_early
				var t_set := 0.0
				if uncontrolled:
					t_set = SimPassModel.pass_success(ctx, player, from, target, t_travel, mate, t_space,
						false, t_bow, _set_wait(player,
							SimTouch.windup_for(SimTelemetry.Touch.THROUGH_BALL, t_distance, 0.0, false)), false)
				var t_parts := _set_parts(uncontrolled)
				var t_success := SimPassModel.pass_success(ctx, player, from, target, t_travel, mate, t_space,
					false, t_bow, t_windup, false,
					SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), target - from) if uncontrolled else 1.0)
				if bool(t_bend["trivela"]):
					t_success *= SimDecision.TRIVELA_CONTROL
					t_set *= SimDecision.TRIVELA_CONTROL
				# Offside is judged where the *receiver* stands when the ball is
				# struck, not where it is going -- that is the entire point of a
				# through ball, and testing the target instead flagged every one
				# of them, because a ball played in behind lands in behind by
				# definition. Judged off the passer's belief, so a ball played to
				# a man who has already gone is a mistake he can make.
				if flagged:
					t_success *= OFFSIDE_DISCOUNT
					t_set *= OFFSIDE_DISCOUNT
				# The one act whose whole point is the line, so the one place the
				# single-step map is corrected. `docs/THE_FOOTBALL.md` 8b.
				var t_xt := ctx.value.xt_at(player.team, target, ctx.pitch) \
					* SimValueField.line_broken(ctx, player.team, target, ctx.pitch)
				var t_focus := tactics.focus_at(target.z, ctx.pitch)
				var t_arrival := SimPassModel.arrival_gain(ctx, player.team, target, believed, mate, t_travel)
				var t_call := SimPassModel.call_bias(ctx, mate)
				var t_length := SimPassModel.behind_length_bias(t_distance, tactics.length_tax()) \
					* SimTempo.length_scale(ctx, player.team, t_distance)
				var t_touch := SimPassModel.receiver_touch(ctx, player, mate, target, t_travel + t_windup,
					SimPassModel.meeting_pace(mate, t_pace, true))
				SimDecision.note_factor(SimAblation.F_FOCUS, t_xt * t_focus - t_xt)
				SimDecision.note_factor(SimAblation.F_ARRIVAL, t_arrival)
				SimDecision.note_factor(SimAblation.F_DIRECT, tactics.direct_bias())
				SimDecision.note_factor(SimAblation.F_LENGTH, t_length)
				SimDecision.note_factor(SimAblation.F_CALL, t_call)
				SimDecision.note_factor(SimAblation.F_BREAK, brk)
				SimDecision.note_factor(SimAblation.F_TOUCH, t_touch)
				SimDecision.candidates.append({
					"action": SimDecision.Action.THROUGH_BALL,
					"target": mate_id,
					"point": target,
					"end": target,
					"first_time": uncontrolled,
					"success": t_success,
					"gain": t_xt * t_focus + t_arrival,
					"loss": ctx.value.xt_at(SimConsts.other_team(player.team), target, ctx.pitch),
					# The pace it was scored at. This was a flat 6.0 while
					# `t_travel` -- and through it `t_success` and the arrival
					# gain -- were computed from `t_pace`, so the ball that got
					# struck was not the ball the race had been judged on. The
					# same mismatch the carry had between its scored touch and
					# its played one, in the other half of the decision layer.
					"pace": t_pace,
					"bias": tactics.direct_bias() * t_length * t_call * brk * t_touch
						* SimPatterns.pass_bias(ctx, player, mate_id, target),
				})
				if float(t_bend["curl"]) != 0.0:
					SimDecision.candidates[-1]["curl"] = t_bend["curl"]
					if bool(t_bend["trivela"]):
						SimDecision.candidates[-1]["trivela"] = true
				if uncontrolled:
					SimDecision.candidates[-1]["set_success"] = t_set
					_keep_set_parts(SimDecision.candidates[-1], t_parts)
				if t_early:
					SimDecision.candidates[-1]["to_feet"] = true
				SimDecision.keep_parts()
				SimDecision.keep_factors()

		# --- Lofted pass or cross ------------------------------------------
		# A ball in the air is a choice, not a default: only over a distance
		# that a ground pass cannot cover, or into the box. Not to our own
		# keeper: he cannot handle a kicked back-pass (Law 12), and lofting an
		# aerial ball back toward our own goal was priced at 0.99 while losing
		# nearly half of them over the byline or off his head/chest.
		var box_target := ctx.pitch.in_opponent_penalty_area(player.team, believed)
		listed = SimDecision.candidates.size()
		if not mate.is_keeper and raw_distance <= air_after \
				and (raw_distance > SimDecision.LOFTED_FROM or (box_target and raw_distance > 12.0)
				or (short_loft and raw_distance > SHORT_LOFT_FROM)):
			# Flight time, which is the whole character of a ball in the air: ask
			# for a long one and the solver lobs it, ask for a short one and it
			# drives it. `SimStrikeModel.lofted_flight` owns the rule and its own note
			# has the knee it sits on -- it was a second copy here and a third in
			# `add_crosses`, and the accuracy model now needs the same number to
			# work out the angle the ball leaves at.
			var flight: float = SimStrikeModel.lofted_flight(raw_distance)
			# Where he is going, not where he is pointing. This was
			# `believed + mate.vel * flight * 0.55` -- dead reckoning on the
			# velocity he happens to have, which is the exact defect `SimPassModel.lead_point`
			# was written for and which the ground pass and the through ball have
			# both been fixed of. It fails in the case a ball over the top exists
			# for: a man who has committed to a run has not accelerated into it
			# yet, so his velocity is small and the ball is dropped on his head.
			# Measured, the lofted ball was aimed 4.3 m in front of its receiver
			# against 3.1 m for a square pass to feet -- a ball over the top that
			# was not over anything.
			#
			# `SimPassModel.lead_point` falls back to the same dead reckoning when he has no
			# destination, so the man who has committed to nothing is unaffected
			# and this only moves the ball that was worth moving.
			var l_windup := SimExecution.plant_wait(ctx, player, from, believed,
				SimTouch.windup_for(SimTelemetry.Touch.LOFTED_PASS, raw_distance, 0.0, uncontrolled))
			# The long one in the flight that suits it (`SimTouch.loft_onto`):
			# hung onto a man who will own the drop, low and running on to one
			# who will not, each by its own price.
			var onto := false
			# Hung onto its man only as far as his leg carries a ball in the
			# air all the way (`SimStrikeModel.strikable_flight`).
			var hang := SimStrikeModel.strikable_flight(player, raw_distance, SimTouch.loft_hang(raw_distance, true)) \
				if raw_distance >= SimTouch.LOFT_ONTO_FROM else INF
			if is_finite(hang):
				var hung := SimPassModel.lofted_success(ctx, player,
					SimPassModel.lofted_lead(ctx, mate, believed, hang + l_windup), hang, mate,
					SimDecision.Action.LOFTED_PASS, l_windup, 1.0, true)
				var low := SimPassModel.lofted_success(ctx, player,
					SimPassModel.lofted_lead(ctx, mate, believed, flight + l_windup), flight, mate,
					SimDecision.Action.LOFTED_PASS, l_windup)
				onto = hung > low
				if onto:
					flight = hang
			var lofted_target := SimPassModel.lofted_lead(ctx, mate, believed, flight + l_windup)
			var l_set := 0.0
			var l_set_through := 1.0
			if uncontrolled:
				l_set = SimPassModel.lofted_success(ctx, player, lofted_target, flight, mate,
					SimDecision.Action.LOFTED_PASS, _set_wait(player,
						SimTouch.windup_for(SimTelemetry.Touch.LOFTED_PASS, raw_distance, 0.0, false)), 1.0, onto)
			var l_parts := _set_parts(uncontrolled)
			if uncontrolled:
				l_set_through = _through_flight()
			var lofted_success := SimPassModel.lofted_success(ctx, player, lofted_target, flight, mate,
				SimDecision.Action.LOFTED_PASS, l_windup,
				SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), lofted_target - from) if uncontrolled else 1.0, onto)
			var l_through := _through_flight()
			if flagged:
				lofted_success *= OFFSIDE_DISCOUNT
				l_set *= OFFSIDE_DISCOUNT
			if second_ball and raw_distance >= SECOND_BALL_FROM:
				# Not his, the ball is still somebody's: the race to where it
				# comes down, his side against theirs. Only a ball that gets
				# through its flight comes down loose, and it comes down where
				# it touches down, not at the aim.
				var whole := SimConsts.horizontal(lofted_target - from)
				var down := SimTouch.loft_down(from, lofted_target, onto)
				var hangs := SimTouch.loft_hang(whole.length(), onto)
				if onto:
					var leg := SimStrikeModel.strikable_flight(player, whole.length(), hangs)
					hangs = leg if is_finite(leg) else hangs
				var after := ctx.value.control_at_time(ctx, down, player.team,
					hangs + l_windup + SECOND_BALL_AFTER, player.id)
				lofted_success = _with_second_ball(lofted_success, l_through, after)
				l_set = _with_second_ball(l_set, l_set_through, after)
			# The lofted ball over the top is the other act whose value is the line
			# it clears, so it gets the same correction as the through ball.
			# `docs/THE_FOOTBALL.md` 8b.
			var l_xt := ctx.value.xt_at(player.team, lofted_target, ctx.pitch)
			var l_focus := tactics.focus_at(lofted_target.z, ctx.pitch)
			var l_length := SimPassModel.plan_length(raw_distance, tactics.length_tax()) \
				* SimTempo.length_scale(ctx, player.team, raw_distance)
			var l_pattern := SimPatterns.pass_bias(ctx, player, mate_id, lofted_target)
			var l_call := SimPassModel.call_bias(ctx, mate)
			var l_break: float = brk if (lofted_target - from).x * attack_dir > 4.0 else 1.0
			# The map value the focus actually added, not the multiplier.
			SimDecision.note_factor(SimAblation.F_FOCUS, l_xt * l_focus - l_xt)
			SimDecision.note_factor(SimAblation.F_DIRECT, tactics.direct_bias())
			SimDecision.note_factor(SimAblation.F_LENGTH, l_length)
			SimDecision.note_factor(SimAblation.F_PATTERN, l_pattern)
			SimDecision.note_factor(SimAblation.F_CALL, l_call)
			SimDecision.note_factor(SimAblation.F_BREAK, l_break)
			# Not a cross, however deep it lands. The ball into the area is
			# `add_crosses` and only that: one act generated in one place, priced
			# with one prior. This branch used to re-label itself a cross when its
			# target happened to be in the box, so the same act existed twice with
			# different biases depending on which function had built it.
			SimDecision.candidates.append({
				"action": SimDecision.Action.LOFTED_PASS,
				"target": mate_id,
				"point": lofted_target,
				"end": lofted_target,
				"first_time": uncontrolled,
				"success": lofted_success,
				"gain": l_xt * l_focus,
				"loss": ctx.value.xt_at(SimConsts.other_team(player.team), lofted_target, ctx.pitch),
				"flight": flight,
				# `l_break` is only the ball that actually goes somewhere: a lofted
				# ball played square or back is not a counter, it is a reset.
				"bias": tactics.direct_bias() * l_length
					* l_pattern * l_call * l_break,
			})
			if onto:
				SimDecision.candidates[-1]["onto"] = true
			if uncontrolled:
				SimDecision.candidates[-1]["set_success"] = l_set
				_keep_set_parts(SimDecision.candidates[-1], l_parts)
			SimDecision.keep_parts()
			SimDecision.keep_factors()
		_after_touch_only(listed, raw_distance > air_reach)
	ctx.tallies.decision.close_behind_gates()


## The parts of the price just made, when they are kept
## (`SimDecision.debug_set_parts`).
static func _set_parts(uncontrolled: bool) -> PackedFloat32Array:
	if not uncontrolled or not SimDecision.debug_set_parts:
		return PackedFloat32Array()
	var out := SimDecision._parts.duplicate()
	out.append_array(SimPassModel.lane_kinds)
	return out


static func _keep_set_parts(c: Dictionary, parts: PackedFloat32Array) -> void:
	if not parts.is_empty():
		c["set_parts"] = parts


## When `moved`, takes the candidates listed since `listed` off the list and
## into the take-down's continuation (`SimDecision._after_touch`), priced as
## struck once he has the ball down: a ball he can hit only after the touch
## has turned him (`SimStrikeModel.swing_reach`).
static func _after_touch_only(listed: int, moved: bool) -> void:
	if not moved:
		return
	for i in range(listed, SimDecision.candidates.size()):
		SimDecision._after_touch.append(SimDecision.as_controlled(SimDecision.candidates[i]))
	SimDecision.candidates.resize(listed)


## The bend on a ball along the grass, as `{curl, bow, trivela}`: what the
## ball is struck with and the bow it is priced on.
##
## Every driven ball carries its foot's bend as shape
## (`SimTouch.pass_shape_curl`), so the plain driven ball is priced on that
## bowed path and not on the chord -- the ball the model sees is the ball that
## is struck. The *meant* bend is a variant *inside* the same candidate, never
## a third one beside it -- the cross's whipped-and-fitted precedent; a
## near-duplicate reads to the softmax as evidence for the act. The foot picks
## the side (`curl_for`'s sign, off the same comparison the strike is charged
## by), so what is chosen here is whether, never which way. Offered only when
## the lifted, whipped ball's lane is a real improvement on the shape's, priced
## against the path the ball actually takes; the outside of the boot when the
## game is closed on the side his foot bends and open on the other. A ball
## that never leaves the grass does not bend at all (`SimBall._flight_step`).
static func _bend(ctx: SimContext, player: SimPlayer, from: Vector3, to: Vector3, speed: float,
		travel: float, lane_tail: float) -> Dictionary:
	var out := {"curl": 0.0, "bow": 0.0, "trivela": false}
	if SimBallistics.drive_loft(speed) <= 0.0:
		return out
	var distance := SimConsts.horizontal_length(to - from)
	var meant := SimTouch.pass_shape_curl(player, to - from)
	out["bow"] = SimBallistics.curl_bow(meant, speed, distance, SimBallistics.DRIVEN_BOW_SHARE)
	var b := SimBallistics.curl_bow(meant, speed, distance, SimBallistics.BEND_BOW_SHARE)
	var lane_straight := SimPassModel.lane_survival(ctx, player, from, to, travel,
		lane_tail, -1, out["bow"], speed)
	var lane_bent := SimPassModel.lane_survival(ctx, player, from, to, travel, lane_tail, -1, b, speed)
	var straight_buy := maxf(lerpf(lane_straight, 1.0, SimDecision.DRIVEN_LANE), 0.001)
	if lane_bent >= lane_straight + CURL_MIN:
		out["curl"] = meant
		out["bow"] = b
		ctx.tallies.decision.note_rare(SimDecisionTally.RARE_BEND, false)
		# What the bend is worth to `success`: the exact multiplier the lane
		# term gains from it, after the `DRIVEN_LANE` buy-back both lanes get,
		# so `--ablate` can take the bend back out.
		SimDecision.note_factor(SimAblation.F_CURL,
			lerpf(lane_bent, 1.0, SimDecision.DRIVEN_LANE) / straight_buy)
		return out
	var lane_flip := SimPassModel.lane_survival(ctx, player, from, to, travel, lane_tail, -1, -b, speed)
	if lane_flip >= lane_straight + CURL_MIN:
		out["curl"] = -meant
		out["bow"] = -b
		out["trivela"] = true
		ctx.tallies.decision.note_rare(SimDecisionTally.RARE_TRIVELA, false)
		SimDecision.note_factor(SimAblation.F_CURL,
			lerpf(lane_flip, 1.0, SimDecision.DRIVEN_LANE) / straight_buy * SimDecision.TRIVELA_CONTROL)
	return out


## How wide he has to be before he is looking to cross, as a fraction of the half
## width. `tools/diagnostics.gd` `CROSS_WIDE` is the same number, so the chain's
## population and the candidate are drawn on one line.
const CROSS_WIDE := 0.45
## And how far the ball has to travel to be a cross rather than a pass.
##
## **Where the cross now stands, measured at n=20 twice in one day.** Of 1791
## wide-in-their-half situations a cross was offered in 211 (11.8%), scored best in
## 85, was played 83 times, and **19 of those reached the penalty area (22.9%)**,
## from which 17 shots and 6 goals. Against the morning's figures the played count
## went 46 to 83 and the goals 2 to 6, so the chain works and carries the box work.
##
## Two links are still thin and they are different problems. The offer rate has not
## moved at all (11.7% to 11.8%) and is a generation question. The last one is
## **delivery**: a cross reaches the area under a quarter of the time, and the
## reason is `SimStrikeModel.long_sigma`, whose range error at 20-40 m was *measured
## against the integrator* by `./run.sh strike` and is the authority. So it is not
## a bug to be fixed here -- it is either a physical statement the engine should
## keep and the aim points should respect, or a tuning-freeze decision
## (`PLAN.md` §11.1.1). It is not `crossing`: that attribute is read, in
## `SimTouch` and in `aim_sigma` both.
const CROSS_FROM := 12.0
## How late a man can be for the ball and still be attacking it. He does not have
## to be standing there when it is struck -- that was the whole defect -- but a
## cross to somebody who arrives a second and a half after it lands is a cross to
## nobody, and naming him as the target would put the referee's offside check on a
## man who was never in the move.
const CROSS_LATE := 0.8
## The lift a ball into the area carries over the same ball anywhere else.
##
## And it is the whole prior on the act, which is why the plan's length lean
## is not applied to it. A cross is long and in the air by definition; charging
## it for that is charging it for being itself. Whether anybody wins the ball at the far end is a question `success`
## already answers, and answers honestly, because the target is a fixed point in
## the six-yard area rather than a man's feet.
const CROSS_BIAS := 1.15


## The ball into the box, aimed at the grass rather than at a shirt.
##
## The one candidate in the engine that is not generated from a teammate, and it
## has to be. `add_passes` builds every ball by walking the shortlist and asking
## what could be played to that man, so a cross could only exist where somebody
## was already standing in the penalty area -- and the chain measured what that
## costs: of 313 wide moments in the opponent's half across three seeds, **11%
## produced a cross candidate at all**, seven were played in thirty minutes of
## football and none of them produced a goal. No value knob could reach that:
## it cannot pick an option that was never on the list.
##
## Football does it the other way round. The near post, the penalty spot and the
## far post are the ball, and who attacks it is settled after it is in the air.
## So the targets here are fixed points off the goal, the receiver named on each
## is whoever can be there when it lands, and `SimPassModel.lofted_success` prices the
## arrival exactly as it does for any other ball in the air -- which is what says
## whether crossing into three defenders is worth anything.
## How deep the carrier has to be for the ball into the box to be a pull-back
## rather than a cross: inside the last `PULLBACK_DEEP` metres, which is the byline
## end of the penalty area and beyond.
const PULLBACK_DEEP := 12.0
## And where it is cut back to, measured out from the goal line. The penalty spot
## is 11 m; a pull-back is played behind the defence's eyeline, which is further
## out than that and is the whole point of the act.
const PULLBACK_BACK := 13.5
## How late a man can arrive and still be the target. Longer than `CROSS_LATE`,
## because a ball rolling across the face is available for longer than one
## dropping out of the air, which is the other half of why the act exists.
const PULLBACK_LATE := 1.1


## The pull-back: the ball cut back along the floor from the byline.
##
## `docs/THE_FOOTBALL.md` 29, and it is a different act from the three balls
## `add_crosses` offers rather than a fourth target for them. Those are lofted
## into the six-yard area and contested in the air, and the whole reason a
## footballer goes to the byline instead is to take the keeper and the back line
## out of the picture entirely: the ball goes *backwards* to a man arriving at the
## edge of the area, facing goal, with every defender turned the wrong way and
## nobody able to attack the ball because it is rolling away from them.
##
## Three things follow from that and none of them is true of a cross. It is struck
## along the ground, so `SimPassModel.lofted_success` is the wrong model and the ordinary pass
## one is right. Its target is behind the ball, so the `xt` of the point
## understates it badly — the same blindness the square ball in `add_passes`
## already corrects with `SQUARE_CONVERT`, and it is corrected the same way here.
## And the man it is for has longer to arrive, because a ball on the grass waits.
## Experiment switch (Gap 2 Step 2): honest pull-back & byline approach.
## - `add_pullback` evaluates cut-back spots (11 m and 14.5 m, central and near
##   channel, plus open box teammates behind the ball) with wrap-around plant
##   arc (`SimExecution.pullback_plant_arc`), `into_space` by arrival order,
##   `xt` floor on gain, and picks the best scored cut-back instead of dropping
##   open options when an earlier blocked spot claimed the same teammate.
## - `SimShotOptions.expected_goals` charges only `windup` (not pass `delay`)
##   for thrown lunge blocks on first-time future strikes.
## - `SimCarryOptions` passes stride-capped touch length to `in_play_odds` and
##   prices real cross/byline-cutback delivery value in `_carry_delivery_gain`.
## False is bit-identical to `e2337ed`.
static var byline_priced := true


static func add_pullback(ctx: SimContext, player: SimPlayer, uncontrolled: bool) -> void:
	if byline_priced:
		_add_pullback_priced(ctx, player, uncontrolled)
		return
	var from := ctx.ball.pos
	var attack_dir := ctx.pitch.attack_dir(player.team)
	var goal := ctx.pitch.target_goal(player.team)
	# Deep, and wide. Deeper than a cross by construction: level with the six-yard
	# box or beyond it, which is where the angle for a shot has gone and the angle
	# for this one has arrived.
	if absf(goal.x - from.x) > PULLBACK_DEEP:
		return
	if absf(from.z) <= ctx.pitch.half_width * CROSS_WIDE:
		return
	var tactics := ctx.tactics(player.team)
	# Cut back to the edge of the area, on the ball's own side and through the
	# middle. Two points rather than three: the far corner of the area is a
	# different pass and `add_passes` already offers it.
	var side: float = signf(from.z)
	if side == 0.0:
		side = 1.0
	var targets := [
		Vector3(goal.x - attack_dir * PULLBACK_BACK, 0.0, 0.0),
		Vector3(goal.x - attack_dir * PULLBACK_BACK, 0.0, side * ctx.pitch.penalty_half_width * 0.45),
	]
	# **Both points go on the list, and the score picks between them.** This used
	# to weigh them on `expected_goals` alone and append only the winner, which
	# reads as a value judgement and is not one: the central point is worth more
	# from anywhere, so it won every time, and whether the ball could actually get
	# there was then asked by `SimPassModel.pass_success` of the only option left. Measured on
	# `cross-pullback` seed 1, which is the scenario written for this act: the
	# point it offered was 21.4 m with a lane of **0.190** -- one defender 0.8 m
	# off the line of it -- and the point it threw away was 14.6 m with a lane of
	# **0.967**. The open cut-back was never a candidate, so no weight on the act
	# and no tuning of the lane could reach it. `docs/DIAGNOSTICS.md`: a value knob
	# cannot create an option that was never generated.
	#
	# Offering both is not offering more pull-backs. `SimPassModel.pass_success` prices the
	# blocked one at what it is worth and the softmax spends its weight on
	# whichever is open, which is the choice the footballer is making.
	var offered := false
	for point in targets:
		var distance := SimConsts.horizontal_length(point - from)
		if distance < 6.0 or distance > SimStrikeModel.strike_range(player, point - from, SimDecision.MAX_GROUND_PASS,
				SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, distance, 0.0, uncontrolled)):
			continue
		var pace := SimPassModel.arrival_pace(ctx, distance, player.team)
		var travel := ctx.ballistics.ground_travel_time(
			distance, ctx.ballistics.ground_pass_speed(distance, pace, ctx.env), ctx.env)
		# Who is arriving, not who is standing there — the same question the cross
		# asks, with a longer window because the ball keeps rolling.
		var mate := -1
		var soonest := INF
		for mid in ctx.teammate_ids(player.team):
			if mid == player.id:
				continue
			var m := ctx.players[mid]
			if not m.on_pitch or m.is_keeper:
				continue
			if SimValueField.time_to_arrive(m, point, SimValueField.reaction_of(m)) \
					> travel + PULLBACK_LATE:
				continue
			var t_arrive := SimValueField.time_to_arrive(m, point, SimValueField.reaction_of(m))
			if t_arrive < soonest:
				soonest = t_arrive
				mate = mid
		if mate < 0:
			continue
		# The same man can be the soonest to both points. Cutting the ball back to
		# where he is not going is not a second option, it is the same one twice,
		# and the softmax would read the pair as evidence for the act.
		if _has_pullback_to(mate):
			continue
		# Met first time by the man arriving onto it: no wind-up
		# for the bodies in front of him to read.
		var worth := _shot_on_arrival(ctx, player, ctx.players[mate], from, point, travel,
			SimExecution.plant_wait(ctx, player, from, point,
				SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, distance, 0.0, uncontrolled)),
			true)
		_emit_pullback(ctx, player, uncontrolled, tactics, from, point, mate, worth, travel, pace)
		offered = true
	# Once a decision, not once a point: the ratio this feeds is how often the act
	# was on the list at all, and counting the same moment twice would move it
	# without anything about the football changing.
	if offered:
		ctx.tallies.decision.note_rare(SimDecisionTally.RARE_PULLBACK, false)


## Whether a pull-back to this man is already on the list, by the mark
## `_emit_pullback` leaves.
static func _has_pullback_to(mate: int) -> bool:
	for c in SimDecision.candidates:
		if c.get("pullback", false) and int(c.get("target", -1)) == mate:
			return true
	return false


## One pull-back, priced and appended. Split out of `add_pullback` when the two
## target points stopped being a choice made before the scoring and became two
## candidates the scoring chooses between.
static func _emit_pullback(ctx: SimContext, player: SimPlayer, uncontrolled: bool,
		tactics: SimTactics, from: Vector3, point: Vector3, best_mate: int,
		best_worth: float, best_travel: float, pace: float) -> void:
	var mate: SimPlayer = ctx.players[best_mate]
	# Offside is judged where the receiver stands, like every other ball, and a
	# man cut back to is behind the ball and so onside by construction — but he is
	# judged rather than assumed, because the passer's belief can be wrong.
	var flagged := SimReferee.would_be_offside(ctx, player.team, mate.pos)
	var set_success := 0.0
	if uncontrolled:
		set_success = SimPassModel.pass_success(ctx, player, from, point, best_travel, mate, true, false, 0.0,
			_set_wait(player, SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS,
				SimConsts.horizontal_length(point - from), 0.0, false)), true)
	var success := SimPassModel.pass_success(ctx, player, from, point, best_travel, mate, true, false, 0.0,
		SimExecution.plant_wait(ctx, player, from, point, SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS,
			SimConsts.horizontal_length(point - from), 0.0, uncontrolled)), true,
		SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), point - from) if uncontrolled else 1.0)
	if flagged:
		success *= OFFSIDE_DISCOUNT
		set_success *= OFFSIDE_DISCOUNT
	# What it is worth is what *his* shot is worth, not what the grass is. A point
	# thirteen metres out reads much like any other patch of the D on the map, and
	# the difference — that he is facing goal and nobody is — is the whole act.
	var gain: float = best_worth
	var call := SimPassModel.call_bias(ctx, mate)
	var pattern := SimPatterns.pass_bias(ctx, player, best_mate, point)
	SimDecision.note_factor(SimAblation.F_CALL, call)
	SimDecision.note_factor(SimAblation.F_PATTERN, pattern)
	SimDecision.candidates.append({
		"action": SimDecision.Action.GROUND_PASS,
		"target": best_mate,
		"point": point,
		"end": point,
		"into_space": true,
		"first_time": uncontrolled,
		"success": success,
		"gain": gain,
		"loss": ctx.value.xt_at(SimConsts.other_team(player.team), point, ctx.pitch),
		"pace": pace,
		"bias": call * pattern,
		# So `_has_pullback_to` can tell this candidate from the ordinary pass to
		# the same man that `add_passes` may also have offered.
		"pullback": true,
	})
	if uncontrolled:
		SimDecision.candidates[-1]["set_success"] = set_success
	SimDecision.keep_parts()
	SimDecision.keep_factors()


static func _add_pullback_priced(ctx: SimContext, player: SimPlayer, uncontrolled: bool) -> void:
	var from := ctx.ball.pos
	var attack_dir := ctx.pitch.attack_dir(player.team)
	var goal := ctx.pitch.target_goal(player.team)
	if absf(goal.x - from.x) > PULLBACK_DEEP:
		return
	if absf(from.z) <= ctx.pitch.half_width * CROSS_WIDE:
		return
	var tactics := ctx.tactics(player.team)
	var side: float = signf(from.z)
	if side == 0.0:
		side = 1.0
	var targets: Array[Vector3] = [
		Vector3(goal.x - attack_dir * 11.0, 0.0, 0.0),
		Vector3(goal.x - attack_dir * 11.0, 0.0, side * ctx.pitch.penalty_half_width * 0.35),
		Vector3(goal.x - attack_dir * PULLBACK_BACK, 0.0, 0.0),
		Vector3(goal.x - attack_dir * PULLBACK_BACK, 0.0, side * ctx.pitch.penalty_half_width * 0.45),
	]
	# Also include arriving/open teammates already in the shooting pocket behind
	# the ball (within the central/half-space shooting corridor, not out wide
	# near the touchline) so a free man at the edge of the box is never missed.
	var pb_half_z := ctx.pitch.penalty_half_width * 0.65
	for mid in ctx.teammate_ids(player.team):
		if mid == player.id:
			continue
		var m := ctx.players[mid]
		if not m.on_pitch or m.is_keeper:
			continue
		var depth := (goal.x - m.pos.x) * attack_dir
		if depth < 6.5 or depth > 20.5 or absf(m.pos.z) > pb_half_z:
			continue
		if (from.x - m.pos.x) * attack_dir < 2.0:
			continue
		var p_dist := SimConsts.horizontal_length(m.pos - from)
		var p_pace := SimPassModel.arrival_pace(ctx, p_dist, player.team)
		var p_travel := ctx.ballistics.ground_travel_time(
			p_dist, ctx.ballistics.ground_pass_speed(p_dist, p_pace, ctx.env), ctx.env)
		var led := SimPassModel.keep_in_play(ctx, SimPassModel.lead_point(ctx, m, m.pos, p_travel))
		if (from.x - led.x) * attack_dir >= 1.5 and absf(led.z) <= pb_half_z:
			targets.append(Vector3(led.x, 0.0, led.z))

	var best_score := -INF
	var best_point := Vector3.ZERO
	var best_mate := -1
	var best_worth := 0.0
	var best_travel := 0.0
	var best_pace := 0.0
	var best_into := true
	var best_driven := false
	var keep_dbg := SimDecision.debug_score
	var keep_s_sum := ctx.tallies.decision.stretch_sum
	var keep_s_n := ctx.tallies.decision.stretch_n
	var keep_s_hi := ctx.tallies.decision.stretch_hi
	SimDecision.debug_score = false

	for point in targets:
		var distance := SimConsts.horizontal_length(point - from)
		if distance < 6.0:
			continue
		var base_pace := SimPassModel.arrival_pace(ctx, distance, player.team)
		var try_driven := [false]
		if distance >= SimBallistics.DRIVE_FROM:
			try_driven.append(true)
		for is_driven in try_driven:
			var pace: float = minf(base_pace * SimDecision.DRIVEN_PACE, 12.0) if is_driven else base_pace
			var base_wu := SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, distance,
				1.0 if is_driven else 0.0, uncontrolled)
			var wu := SimExecution.plant_wait(ctx, player, from, point, base_wu,
				SimExecution.pullback_plant_arc(player, point - from))
			if distance > SimStrikeModel.strike_range(player, point - from,
					SimDecision.MAX_GROUND_PASS, wu):
				continue
			if is_driven and SimStrikeModel.swing_share(player,
					SimStrikeModel.faced_line(player, point - from, wu)) <= 0.0:
				continue
			var travel := ctx.ballistics.ground_travel_time(
				distance, ctx.ballistics.ground_pass_speed(distance, pace, ctx.env), ctx.env)
			var mate := -1
			var soonest := INF
			for mid in ctx.teammate_ids(player.team):
				if mid == player.id:
					continue
				var m := ctx.players[mid]
				if not m.on_pitch or m.is_keeper:
					continue
				var t_arrive := SimValueField.time_to_arrive(m, point, SimValueField.reaction_of(m))
				if t_arrive > travel + wu + PULLBACK_LATE:
					continue
				if t_arrive < soonest:
					soonest = t_arrive
					mate = mid
			if mate < 0:
				continue
			var mate_p: SimPlayer = ctx.players[mate]
			var run_gap := SimConsts.horizontal_length(point - mate_p.pos)
			var there_first: bool = SimValueField.time_to_arrive(mate_p, point, mate_p.reaction) \
				+ THERE_FIRST_MARGIN < travel + wu
			var into_space := run_gap > 2.0 and not there_first
			var flagged := SimReferee.would_be_offside(ctx, player.team, mate_p.pos)
			var aim_scale := SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), point - from) if uncontrolled else 1.0
			var succ := SimPassModel.pass_success(ctx, player, from, point, travel, mate_p, into_space,
				is_driven, 0.0, wu, true, aim_scale)
			if flagged:
				succ *= OFFSIDE_DISCOUNT
			var shot_worth := _shot_on_arrival(ctx, player, mate_p, from, point, travel, wu, true)
			var xt := ctx.value.xt_at(player.team, point, ctx.pitch) * tactics.focus_at(point.z, ctx.pitch)
			var gain: float = maxf(xt, shot_worth)
			var call := SimPassModel.call_bias(ctx, mate_p)
			var pattern := SimPatterns.pass_bias(ctx, player, mate, point)
			var probe := {
				"action": SimDecision.Action.GROUND_PASS,
				"target": mate,
				"point": point,
				"end": point,
				"into_space": into_space,
				"first_time": uncontrolled,
				"success": succ,
				"gain": gain,
				"loss": ctx.value.xt_at(SimConsts.other_team(player.team), point, ctx.pitch),
				"pace": pace,
				"bias": call * pattern,
				"pullback": true,
			}
			if is_driven:
				probe["driven"] = true
			var sc := SimDecision.score_of(ctx, player, probe)
			if sc > best_score:
				best_score = sc
				best_point = point
				best_mate = mate
				best_worth = gain
				best_travel = travel
				best_pace = pace
				best_into = into_space
				best_driven = is_driven

	SimDecision.debug_score = keep_dbg
	ctx.tallies.decision.stretch_sum = keep_s_sum
	ctx.tallies.decision.stretch_n = keep_s_n
	ctx.tallies.decision.stretch_hi = keep_s_hi

	if best_mate < 0:
		return
	# Upgrade an identical regular ground pass (matching drivenness) to the
	# same teammate within 2.5 m in place so the softmax does not double-count
	# the same cut-back ball and parallel `cand_parts` / `_cand_factors` stay aligned.
	var replace_idx := -1
	for i in range(SimDecision.candidates.size() - 1, -1, -1):
		var prev: Dictionary = SimDecision.candidates[i]
		if int(prev["action"]) == SimDecision.Action.GROUND_PASS \
				and bool(prev.get("driven", false)) == best_driven \
				and not bool(prev.get("pullback", false)) \
				and int(prev.get("target", -1)) == best_mate \
				and SimConsts.horizontal_length((prev["point"] as Vector3) - best_point) < 2.5:
			replace_idx = i
			break
	_emit_pullback_priced(ctx, player, uncontrolled, from, best_point, best_mate,
		best_worth, best_travel, best_pace, best_into, best_driven, replace_idx)
	ctx.tallies.decision.note_rare(SimDecisionTally.RARE_PULLBACK, false)


static func _emit_pullback_priced(ctx: SimContext, player: SimPlayer, uncontrolled: bool,
		from: Vector3, point: Vector3, best_mate: int, gain: float,
		best_travel: float, pace: float, into_space: bool, is_driven: bool = false,
		replace_idx: int = -1) -> void:
	var mate: SimPlayer = ctx.players[best_mate]
	var distance := SimConsts.horizontal_length(point - from)
	var flagged := SimReferee.would_be_offside(ctx, player.team, mate.pos)
	var power := 1.0 if is_driven else 0.0
	var set_success := 0.0
	if uncontrolled:
		set_success = SimPassModel.pass_success(ctx, player, from, point, best_travel, mate, into_space, is_driven, 0.0,
			_set_wait(player, SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, distance, power, false)), true)
	var wu := SimExecution.plant_wait(ctx, player, from, point,
		SimTouch.windup_for(SimTelemetry.Touch.GROUND_PASS, distance, power, uncontrolled),
		SimExecution.pullback_plant_arc(player, point - from))
	var success := SimPassModel.pass_success(ctx, player, from, point, best_travel, mate, into_space, is_driven, 0.0,
		wu, true,
		SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), point - from) if uncontrolled else 1.0)
	if flagged:
		success *= OFFSIDE_DISCOUNT
		set_success *= OFFSIDE_DISCOUNT
	var call := SimPassModel.call_bias(ctx, mate)
	var pattern := SimPatterns.pass_bias(ctx, player, best_mate, point)
	SimDecision.note_factor(SimAblation.F_CALL, call)
	SimDecision.note_factor(SimAblation.F_PATTERN, pattern)
	var cand := {
		"action": SimDecision.Action.GROUND_PASS,
		"target": best_mate,
		"point": point,
		"end": point,
		"into_space": into_space,
		"first_time": uncontrolled,
		"success": success,
		"gain": gain,
		"loss": ctx.value.xt_at(SimConsts.other_team(player.team), point, ctx.pitch),
		"pace": pace,
		"bias": call * pattern,
		"pullback": true,
	}
	if is_driven:
		cand["driven"] = true
	if uncontrolled:
		cand["set_success"] = set_success
	if replace_idx >= 0:
		SimDecision.candidates[replace_idx] = cand
		SimDecision.keep_parts(replace_idx)
		SimDecision.keep_factors(replace_idx)
	else:
		SimDecision.candidates.append(cand)
		SimDecision.keep_parts()
		SimDecision.keep_factors()


## Experiment switch (Gap 2): honest cross delivery and pricing.
## - `SimPassModel.lofted_success` prices crosses at `CROSS_ARRIVE` (1.9 m) over
##   the 9-point drop scatter + keeper claim without `AIMED_STEP_IN` double-counting
##   or waiting-early auto-losses in `_drop_survival`.
## - `add_crosses` keeps whipped crosses alive (leading through wind-up), ranks
##   (target, flight) by scored value, and prices header xG on arrival.
## - `SimAerial._head` evaluates headers with `header_xg` (zero wind-up, real
##   header speed/arc), and `SimExecution` allows wrap-around deep cross plants.
## False is bit-identical to pre-Gap-2 golden (`ddbd5a6`).
static var cross_priced := true
## Furthest from goal a whipped cross meeting point may sit to count as a box
## delivery rather than an open-field lofted pass.
const CROSS_BOX_REACH := 20.0


static func add_crosses(ctx: SimContext, player: SimPlayer, uncontrolled: bool) -> void:
	if cross_priced:
		_add_crosses_priced(ctx, player, uncontrolled)
		return
	var from := ctx.ball.pos
	var attack_dir := ctx.pitch.attack_dir(player.team)
	# In the final third, and wide. Both are about the man on the ball rather
	# than about any target, so they are asked once.
	#
	# The third rather than the half, and the mean cross length is why: measured
	# at the halfway line it came out at 37.7 m, which is a diagonal and not a
	# cross. The lofted pass already covers that ball. `tools/diagnostics.gd`
	# takes the whole of their half as the population it asks the question over,
	# deliberately -- an instrument that adopts every gate the mechanic has can
	# never report the mechanic refusing to fire.
	if from.x * attack_dir <= ctx.pitch.half_length / 3.0 \
			or absf(from.z) <= ctx.pitch.half_width * CROSS_WIDE:
		return
	var tactics := ctx.tactics(player.team)
	var goal := ctx.pitch.target_goal(player.team)
	var side: float = signf(from.z)
	if side == 0.0:
		side = 1.0
	# Near post, penalty spot, far post. The far one is pulled back and past the
	# post because that is where the ball hangs up for somebody arriving. Read
	# from `SimOffBall` rather than written out again here, because the ball and
	# the run have to be aimed at the same three points or neither is worth
	# anything -- which is what they were, in two copies, until one of them moved.
	var targets := SimOfferPoints.box_targets(ctx, player.team, from)

	# One candidate, not three. Three balls into the same area are one act as far
	# as the softmax is concerned, and offering them separately would give the
	# cross three shares of the weight against one for the carry beside it.
	var best_point := Vector3.ZERO
	var best_mate := -1
	var best_flight := 0.0
	var best_worth := 0.0
	for i in targets.size():
		var point: Vector3 = targets[i]
		var distance := SimConsts.horizontal_length(point - from)
		if distance < CROSS_FROM or distance > SimStrikeModel.strike_range(player, point - from, MAX_LOFTED_PASS,
				SimTouch.windup_for(SimTelemetry.Touch.CROSS, distance, 0.0, uncontrolled)):
			continue
		# The two flights this ball could have: whipped in, or hung up. Which one
		# is struck is decided below by the man it is for. Neither flatter than
		# his leg can strike it (`SimStrikeModel.strikable_flight`).
		var whipped: float = SimStrikeModel.strikable_flight(player, distance, SimStrikeModel.cross_flight(distance),
			SimStrikeModel.CROSS_ARRIVE - from.y)
		if is_inf(whipped):
			continue
		var hung: float = maxf(SimStrikeModel.cross_hang(distance), whipped)
		# Who is attacking it, and the man who has claimed the point is that man.
		# `SimOfferPoints.box_claimant` is the run being made right now; the race below
		# is the fallback for a ball into an area nobody has set off for yet, which
		# is still a cross a footballer plays.
		var mate := SimOfferPoints.box_claimant(ctx, player.team, from, i)
		var arrive := INF
		if mate >= 0 and mate != player.id:
			arrive = SimValueField.time_to_arrive(ctx.players[mate], point,
				SimValueField.reaction_of(ctx.players[mate]))
		# He has to be able to get there, claim or no claim -- but the ball can
		# wait for him, up to the hung flight, so what he is measured against is
		# the slowest ball rather than the fastest. The run's own window
		# (`SimOfferPoints.BOX_WINDOW`) allows a man four seconds away and no cross
		# hangs that long.
		if mate == player.id or arrive > hung + CROSS_LATE:
			mate = -1
			arrive = INF
		if mate < 0:
			for mid in ctx.teammate_ids(player.team):
				if mid == player.id:
					continue
				var m := ctx.players[mid]
				if not m.on_pitch or m.is_keeper:
					continue
				var t_arrive := SimValueField.time_to_arrive(m, point, SimValueField.reaction_of(m))
				if t_arrive > hung + CROSS_LATE:
					continue
				if t_arrive < arrive:
					arrive = t_arrive
					mate = mid
		if mate < 0:
			continue
		# **Both balls are scored, and the better one is played.** Whipped in, and
		# hung up long enough for the man it is for to arrive -- the same point,
		# two different questions, and the value model is what decides between
		# them. Fitting the flight to him and leaving it there was the first
		# version and it hangs the ball into an empty six-yard box, because the
		# only man who can get there is two seconds away and nothing was asked
		# what the goalkeeper would do in the meantime. He is a body in
		# `control_at_time` like any other, so asked, it answers.
		#
		# This is the whole of the owner's *aimed at where team mates are going to
		# end up, or areas where they dominate by just being more players*
		# (2026-08-23). The crowd term puts everyone who can reach a hung ball on
		# level terms -- so the point where we have the bodies wins the ranking on
		# the hung ball, and the man who is already there wins it on the whipped
		# one. Nothing here counts heads: the count was always in the model, and a
		# flight that could not vary was what stopped it saying anything.
		var fitted: float = clampf(arrive, whipped, hung)
		for flight in [whipped, fitted]:
			# A ball he cannot reach is not this ball, whatever it is worth.
			if arrive > flight + CROSS_LATE:
				continue
			# **And it is dropped on him rather than on the point he is running
			# at.** Measured on `cross-loaded`: the ball came down 7.3 m from the
			# man it was for and, 90% of the time, *in front of him* -- two metres
			# nearer the goal, which is two metres on the side the defenders are
			# already standing (owner, 2026-08-23: *the crosses are hit too far
			# forward, so the attacking players do not really have a chance*).
			#
			# The point is where his run is going and the ball is put where he
			# will be when it comes down, which is the same distinction the
			# through ball makes and the cross did not. Asked of
			# `SimValueField.time_to_arrive`, the function that decided the flight
			# in the first place, so the two halves cannot disagree about him.
			var aim_point := _meet_point(ctx, ctx.players[mate], point, flight)
			# **Built, measured and reverted: ranking the three points by what a
			# header from each would be worth** (`expected_goals` in place of the
			# value map here), on the argument that the field barely separates
			# three points a few metres apart -- and it does not: measured, the
			# ball went to the penalty spot on every cross in 40 trials, 11.0 m
			# from the goal line, and the header that followed was struck from
			# 12.6 m. Ranked by the header instead, the ball goes nearer the goal
			# and into worse company: `cross-loaded` `lost` 49% to **60%**, the
			# ball coming down 3.5 m from the nearest of ours to 4.3, and the
			# goals unmoved at n=100. `cross-deep` liked it -- 6% goals to 10% --
			# and paid the same way, 4.5 m to 6.3. What the near post is worth is
			# a value-map question (**8b**) and not one to settle from here.
			var worth: float = ctx.value.xt_at(player.team, aim_point, ctx.pitch) \
				* ctx.value.control_at_time(
					ctx, aim_point, player.team, flight, player.id)
			if worth > best_worth:
				best_worth = worth
				best_point = aim_point
				best_mate = mate
				best_flight = flight
	if best_mate < 0:
		return

	var mate: SimPlayer = ctx.players[best_mate]
	var distance := SimConsts.horizontal_length(best_point - from)
	var set_success := 0.0
	if uncontrolled:
		set_success = SimPassModel.lofted_success(ctx, player, best_point, best_flight, mate, SimDecision.Action.CROSS,
			_set_wait(player,
				SimTouch.windup_for(SimTelemetry.Touch.CROSS, distance, 0.0, false)))
	var success := SimPassModel.lofted_success(ctx, player, best_point, best_flight, mate, SimDecision.Action.CROSS,
		SimExecution.plant_wait(ctx, player, from, best_point,
			SimTouch.windup_for(SimTelemetry.Touch.CROSS, distance, 0.0, uncontrolled)),
		SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), best_point - from) if uncontrolled else 1.0)
	var best_xt := ctx.value.xt_at(player.team, best_point, ctx.pitch)
	var focus := tactics.focus_at(best_point.z, ctx.pitch)
	var pattern := SimPatterns.pass_bias(ctx, player, best_mate, best_point)
	var call := SimPassModel.call_bias(ctx, mate)
	SimDecision.note_factor(SimAblation.F_FOCUS, (best_xt * focus - best_xt) * CROSS_BIAS)
	SimDecision.note_factor(SimAblation.F_DIRECT, tactics.direct_bias())
	SimDecision.note_factor(SimAblation.F_PATTERN, pattern)
	SimDecision.note_factor(SimAblation.F_CALL, call)
	SimDecision.candidates.append({
		"action": SimDecision.Action.CROSS,
		"target": best_mate,
		"point": best_point,
		"end": best_point,
		"first_time": uncontrolled,
		"success": success,
		"gain": best_xt * focus * CROSS_BIAS,
		"loss": ctx.value.xt_at(SimConsts.other_team(player.team), best_point, ctx.pitch),
		"flight": best_flight,
		"bias": tactics.direct_bias() * pattern * call,
	})
	if uncontrolled:
		SimDecision.candidates[-1]["set_success"] = set_success
	SimDecision.keep_parts()
	SimDecision.keep_factors()


static func _add_crosses_priced(ctx: SimContext, player: SimPlayer, uncontrolled: bool) -> void:
	var from := ctx.ball.pos
	var attack_dir := ctx.pitch.attack_dir(player.team)
	if from.x * attack_dir <= ctx.pitch.half_length / 3.0 \
			or absf(from.z) <= ctx.pitch.half_width * CROSS_WIDE:
		return
	var tactics := ctx.tactics(player.team)
	var goal := ctx.pitch.target_goal(player.team)
	var targets := SimOfferPoints.box_targets(ctx, player.team, from)

	# Rank each reachable (target, flight) by its actual scored value (real
	# rising/drop/keeper odds and header xG on arrival), emitting only the single
	# best cross candidate so the softmax sees one cross act.
	var best_point := Vector3.ZERO
	var best_mate := -1
	var best_flight := 0.0
	var best_score := -INF
	var keep_dbg := SimDecision.debug_score
	var keep_s_sum := ctx.tallies.decision.stretch_sum
	var keep_s_n := ctx.tallies.decision.stretch_n
	var keep_s_hi := ctx.tallies.decision.stretch_hi
	SimDecision.debug_score = false

	var claims := SimOfferPoints._box_claims(ctx, player.team, from)
	for i in targets.size():
		var point: Vector3 = targets[i]
		var raw_dist := SimConsts.horizontal_length(point - from)
		# Whipped in or hung up, and neither flatter than his leg can strike
		# it (`SimStrikeModel.strikable_flight`): a point past the furthest his pace
		# carries is not his to cross to.
		var rise := SimStrikeModel.CROSS_ARRIVE - from.y
		var whipped: float = SimStrikeModel.strikable_flight(player, raw_dist, SimStrikeModel.cross_flight(raw_dist), rise)
		if is_inf(whipped):
			continue
		var hung: float = maxf(SimStrikeModel.cross_hang(raw_dist), whipped)
		var mate := SimOfferPoints.box_claimant(ctx, player.team, from, i)
		var arrive := INF
		if mate >= 0 and mate != player.id:
			arrive = SimValueField.time_to_arrive(ctx.players[mate], point,
				SimValueField.reaction_of(ctx.players[mate]))
		var base_wu := SimTouch.windup_for(SimTelemetry.Touch.CROSS, raw_dist, 0.0, uncontrolled)
		if mate == player.id or arrive > hung + base_wu + CROSS_LATE:
			mate = -1
			arrive = INF
		if mate < 0:
			for mid in ctx.teammate_ids(player.team):
				if mid == player.id:
					continue
				# A teammate already claiming a different box post is running
				# there, not to this unclaimed post.
				if claims.has(mid) and int(claims[mid][1]) != i:
					continue
				var m := ctx.players[mid]
				if not m.on_pitch or m.is_keeper:
					continue
				var t_arrive := SimValueField.time_to_arrive(m, point, SimValueField.reaction_of(m))
				if t_arrive > hung + base_wu + CROSS_LATE:
					continue
				if t_arrive < arrive:
					arrive = t_arrive
					mate = mid
		if mate < 0:
			continue
		var mate_p: SimPlayer = ctx.players[mate]
		var fitted: float = clampf(maxf(arrive - base_wu, whipped), whipped, hung)
		var flights: Array[float] = [whipped]
		if absf(fitted - whipped) > 0.15:
			flights.append(fitted)
		if absf(hung - whipped) > 0.15 and absf(hung - fitted) > 0.15:
			flights.append(hung)
		for flight in flights:
			var est_wu := SimExecution.plant_wait(ctx, player, from, point,
				SimTouch.windup_for(SimTelemetry.Touch.CROSS, raw_dist, 0.0, uncontrolled),
				SimExecution.cross_plant_arc(player, point - from))
			var aim_point := _meet_point(ctx, mate_p, point, flight + est_wu)
			var distance := SimConsts.horizontal_length(aim_point - from)
			if distance < CROSS_FROM:
				continue
			if not ctx.pitch.in_opponent_penalty_area(player.team, aim_point) \
					and SimConsts.horizontal_length(goal - aim_point) > CROSS_BOX_REACH:
				continue
			var wu := SimExecution.plant_wait(ctx, player, from, aim_point,
				SimTouch.windup_for(SimTelemetry.Touch.CROSS, distance, 0.0, uncontrolled),
				SimExecution.cross_plant_arc(player, aim_point - from))
			if distance > SimStrikeModel.strike_range(player, aim_point - from, MAX_LOFTED_PASS, wu):
				continue
			# To where he meets it, which is not the point's distance.
			flight = SimStrikeModel.strikable_flight(player, distance, flight, rise)
			if is_inf(flight):
				continue
			var aim_scale := SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), aim_point - from) if uncontrolled else 1.0
			var succ := SimPassModel.lofted_success(ctx, player, aim_point, flight, mate_p,
				SimDecision.Action.CROSS, wu, aim_scale)
			var xt := ctx.value.xt_at(player.team, aim_point, ctx.pitch)
			var focus := tactics.focus_at(aim_point.z, ctx.pitch)
			var cross_speed := distance / maxf(flight, 0.5)
			var met := Vector3(aim_point.x, SimStrikeModel.CROSS_ARRIVE, aim_point.z)
			var hdr_xg := SimAerial.header_xg_best(ctx, mate_p, met,
				cross_speed, flight + wu, flight, SimAerial.cross_arriving(from, met, flight))
			var gain: float = maxf(xt * focus, hdr_xg) * CROSS_BIAS
			var pattern := SimPatterns.pass_bias(ctx, player, mate, aim_point)
			var call := SimPassModel.call_bias(ctx, mate_p)
			var probe := {
				"action": SimDecision.Action.CROSS,
				"target": mate,
				"point": aim_point,
				"end": aim_point,
				"first_time": uncontrolled,
				"success": succ,
				"gain": gain,
				"loss": ctx.value.xt_at(SimConsts.other_team(player.team), aim_point, ctx.pitch),
				"flight": flight,
				"seconds": flight,
				"bias": tactics.direct_bias() * pattern * call,
			}
			var sc := SimDecision.score_of(ctx, player, probe)
			if sc > best_score:
				best_score = sc
				best_point = aim_point
				best_mate = mate
				best_flight = flight

	SimDecision.debug_score = keep_dbg
	ctx.tallies.decision.stretch_sum = keep_s_sum
	ctx.tallies.decision.stretch_n = keep_s_n
	ctx.tallies.decision.stretch_hi = keep_s_hi

	if best_mate < 0:
		return

	var mate: SimPlayer = ctx.players[best_mate]
	var distance := SimConsts.horizontal_length(best_point - from)
	var set_success := 0.0
	if uncontrolled:
		set_success = SimPassModel.lofted_success(ctx, player, best_point, best_flight, mate, SimDecision.Action.CROSS,
			_set_wait(player,
				SimTouch.windup_for(SimTelemetry.Touch.CROSS, distance, 0.0, false)))
	var wu := SimExecution.plant_wait(ctx, player, from, best_point,
		SimTouch.windup_for(SimTelemetry.Touch.CROSS, distance, 0.0, uncontrolled),
		SimExecution.cross_plant_arc(player, best_point - from))
	var success := SimPassModel.lofted_success(ctx, player, best_point, best_flight, mate, SimDecision.Action.CROSS,
		wu, SimTouch.first_time_aim(SimTouch.first_time_incoming(ctx, player), best_point - from) if uncontrolled else 1.0)
	var best_xt := ctx.value.xt_at(player.team, best_point, ctx.pitch)
	var focus := tactics.focus_at(best_point.z, ctx.pitch)
	var cross_speed := distance / maxf(best_flight, 0.5)
	var met := Vector3(best_point.x, SimStrikeModel.CROSS_ARRIVE, best_point.z)
	var hdr_xg := SimAerial.header_xg_best(ctx, mate, met,
		cross_speed, best_flight + wu, best_flight, SimAerial.cross_arriving(from, met, best_flight))
	var gain: float = maxf(best_xt * focus, hdr_xg) * CROSS_BIAS
	var pattern := SimPatterns.pass_bias(ctx, player, best_mate, best_point)
	var call := SimPassModel.call_bias(ctx, mate)
	SimDecision.note_factor(SimAblation.F_FOCUS, (best_xt * focus - best_xt) * CROSS_BIAS)
	SimDecision.note_factor(SimAblation.F_DIRECT, tactics.direct_bias())
	SimDecision.note_factor(SimAblation.F_PATTERN, pattern)
	SimDecision.note_factor(SimAblation.F_CALL, call)
	SimDecision.candidates.append({
		"action": SimDecision.Action.CROSS,
		"target": best_mate,
		"point": best_point,
		"end": best_point,
		"first_time": uncontrolled,
		"success": success,
		"gain": gain,
		"loss": ctx.value.xt_at(SimConsts.other_team(player.team), best_point, ctx.pitch),
		"flight": best_flight,
		"seconds": best_flight,
		"bias": tactics.direct_bias() * pattern * call,
	})
	if uncontrolled:
		SimDecision.candidates[-1]["set_success"] = set_success
	SimDecision.keep_parts()
	SimDecision.keep_factors()


## How far along his run to `point` a man actually gets in `flight` seconds.
##
## The ball is aimed there rather than at the point itself: a cross that arrives
## where he is *going* is a cross to the defender standing goal-side of him.
## Bisected against `time_to_arrive` rather than solved, because that function is
## the engine's own answer about his legs -- a closed form here would be a second
## opinion about the same man, and the two would drift.
static func _meet_point(ctx: SimContext, mate: SimPlayer, point: Vector3, flight: float) -> Vector3:
	var reaction := SimValueField.reaction_of(mate)
	if SimValueField.time_to_arrive(mate, point, reaction) <= flight:
		return point
	var low := 0.0
	var high := 1.0
	for _i in 6:
		var mid := (low + high) * 0.5
		if SimValueField.time_to_arrive(mate, mate.pos.lerp(point, mid), reaction) <= flight:
			low = mid
		else:
			high = mid
	var met := mate.pos.lerp(point, low)
	met.y = 0.0
	return met


## The teammates worth scoring as pass targets, cheaply chosen.
##
## The proxy uses only things already computed this tick -- the cached per-player
## expected threat and a squared distance -- so the filter itself is free.
static var _short_ids := PackedInt32Array()
static var _short_scores := PackedFloat32Array()


## The nearest teammates are always considered whatever the filter thinks, so a
## player under pressure never loses their safe ball.
const ALWAYS_KEEP_NEAREST := 2


## How many teammates get fully scored as pass targets.
##
## Scoring a pass properly costs a pitch-control evaluation, an interception
## sweep and an execution-accuracy estimate, so doing it for all ten teammates
## times three pass kinds is most of the cost of the whole engine. A cheap
## pre-filter over values already computed this tick throws away the options
## nobody was ever going to take, and the softmax cannot tell the difference.
##
## **Six was the cost of a saving that does not exist, and it is nine.** Measured
## once the tally beside it was built: at six the cap bound on **78% of decisions
## and threw away 2.6 men each**, so the passer's options were chosen by the proxy
## score above and its three guarantee patches rather than by the model. The
## paragraph above assumed a decision happens constantly; a full match holds about
## 650 of them, so the whole cap was saving about 1,700 pass scorings. A
## full-length `diagnose` on seed 7 runs 16.2 s at six and 16.6 s at nine, which is
## one run of a diverging match against another and therefore no measurable cost
## at all. At nine the cap binds on 20% and drops 0.9 men, which is a bound rather
## than a chooser.
const MAX_PASS_TARGETS := 9


static func shortlist(ctx: SimContext, player: SimPlayer, from: Vector3) -> PackedInt32Array:
	_short_ids.clear()
	_short_scores.clear()
	for mate_id in ctx.teammate_ids(player.team):
		if mate_id == player.id:
			continue
		var mate := ctx.players[mate_id]
		if not mate.on_pitch:
			continue
		# He cannot pass to a man he cannot see (`docs/THE_FOOTBALL.md` 12). The
		# gate is here rather than on the candidate because an option outside
		# perception should never be generated at all -- scoring it and then
		# discarding it would leave it in every tally as a ball he turned down.
		if not SimPerception.can_see(ctx, player, mate, 1.0 - SimTempo.tempo_of(ctx, player.team)):
			ctx.tallies.decision.note_shortlist_unseen()
			continue
		var dx := mate.pos.x - from.x
		var dz := mate.pos.z - from.z
		var d2 := dx * dx + dz * dz
		if d2 < 4.0 or d2 > 3600.0:
			continue
		var threat: float = ctx.player_threat[mate_id] if mate_id < ctx.player_threat.size() else 0.0
		# Ranked on where he is going, if he has committed to going anywhere.
		#
		# `player_threat` is the expected threat of the grass a man is standing on,
		# and for a man mid-run that is the grass he is trying to leave -- so the
		# run that is worth passing to was competing for a place on the list on the
		# strength of the position it was made *from*. Measured: 55% of moves into
		# space and 38% of runs past the last defender were never a scored candidate
		# at all. Not rejected -- never asked about.
		var offer := SimOffBall.destination_for(ctx, mate)
		if not is_inf(offer.x):
			threat = maxf(threat, ctx.value.xt_at(player.team, offer, ctx.pitch))
		# Forward and dangerous, or simply close. Both kinds of option matter.
		var score: float = threat * 3.0 + 1.0 / (1.0 + sqrt(d2) * 0.06)
		var i := 0
		while i < _short_scores.size() and _short_scores[i] >= score:
			i += 1
		ctx.tallies.decision.shortlisted += 1
		_short_ids.insert(i, mate_id)
		_short_scores.insert(i, score)

	ctx.tallies.decision.lists += 1
	if _short_ids.size() <= MAX_PASS_TARGETS:
		return _short_ids
	ctx.tallies.decision.lists_capped += 1
	# Keep the best few, but never drop the nearest couple: the safe ball has to
	# stay on the table even when it looks worthless.
	var kept := _short_ids.slice(0, MAX_PASS_TARGETS)
	# Nor the man going past the last defender. Ranking him at his destination
	# above gets him onto most lists; this is the guarantee, and it is worth
	# spending a slot on because the alternative is the best ball in football
	# being invisible. Bounded by the quota in `SimOffBall`, which allows two.
	for mate_id in _short_ids:
		var intent := SimOffBall.intent_of(ctx, ctx.players[mate_id])
		if (intent == SimOffBall.BEHIND or (SimOffBall.box_handshake and intent == SimOffBall.BOX)) \
				and not kept.has(mate_id):
			kept.append(mate_id)
	var nearest := PackedInt32Array()
	var nearest_d := PackedFloat32Array()
	for mate_id in _short_ids:
		var mate := ctx.players[mate_id]
		var d := mate.dist_to(from)
		var i := 0
		while i < nearest_d.size() and nearest_d[i] <= d:
			i += 1
		nearest.insert(i, mate_id)
		nearest_d.insert(i, d)
	for i in mini(ALWAYS_KEEP_NEAREST, nearest.size()):
		if not kept.has(nearest[i]):
			kept.append(nearest[i])
	# And the switch. In own-half build-up the ranking above fills the list
	# with the cluster around the ball -- proximity is half the score and
	# expected threat is flat back there -- so the free man on the far side
	# never makes it, and the only ball out of a crowd was the long one to the
	# front (DECISIONS.md, "Width in build-up"). The same argument as the
	# runner in behind: the best ball out of a collapse is invisible unless a
	# slot guarantees it. One slot, the widest free man across the pitch.
	if from.x * ctx.pitch.attack_dir(player.team) < 0.0:
		var switch_id := -1
		var switch_z := SimDecision.SWITCH_ACROSS
		for mate_id in _short_ids:
			if kept.has(mate_id):
				continue
			var mate := ctx.players[mate_id]
			var across: float = absf(mate.pos.z - from.z)
			if across <= switch_z:
				continue
			var near := ctx.nearest_to(mate.pos, SimConsts.other_team(player.team))
			if near != null and near.dist_to(mate.pos) < SimDecision.SWITCH_FREE_RADIUS:
				continue
			switch_id = mate_id
			switch_z = across
		if switch_id >= 0:
			kept.append(switch_id)
		for mate_id in _short_ids:
			if ctx.players[mate_id].is_keeper and not kept.has(mate_id):
				kept.append(mate_id)
				break
	ctx.tallies.decision.dropped += _short_ids.size() - kept.size()
	return kept


